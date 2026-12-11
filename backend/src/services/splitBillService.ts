import type { AuthDatabase } from '../db/database.js';
import { generateId } from '../security/crypto.js';
import { AppError } from './authService.js';

export type SplitParticipantStatus =
  | 'pending'
  | 'awaiting_confirmation'
  | 'settled';

export interface SplitParticipantDto {
  id: string;
  splitBillId: string;
  friendName: string;
  shareAmount: number;
  status: SplitParticipantStatus;
  matchedTransactionId: string | null;
  matchedAmount: number | null;
  matchedSender: string | null;
  matchedAt: string | null;
  settledVia: string | null;
  settledAt: string | null;
  reminderSentAt: string | null;
  daysPending: number;
  isOverdueWeek: boolean;
  createdAt: string;
}

export interface SplitBillDto {
  id: string;
  transactionId: string | null;
  title: string;
  totalAmount: number;
  category: string;
  createdAt: string;
  participants: SplitParticipantDto[];
  pendingTotal: number;
  settledTotal: number;
  awaitingConfirmationCount: number;
  allSettled: boolean;
}

export interface SplitCreditCandidateDto {
  id: string;
  amount: number;
  merchant: string;
  paymentSource: string;
  occurredAt: string;
  nameMatches: boolean;
  amountMatches: boolean;
  matchLabel: 'Best Match' | 'Name Match' | 'Amount Match' | 'Other Sender';
}

export interface SplitSummaryDto {
  bills: SplitBillDto[];
  totalPendingAmount: number;
  awaitingConfirmationCount: number;
  overdueWeekCount: number;
  pendingParticipantsCount: number;
}

interface SplitBillRow {
  id: string;
  user_id: string;
  transaction_id: string | null;
  title: string;
  total_amount: number;
  category: string;
  created_at: string;
  updated_at: string;
}

interface SplitParticipantRow {
  id: string;
  split_bill_id: string;
  user_id: string;
  friend_name: string;
  share_amount: number;
  status: string;
  matched_transaction_id: string | null;
  matched_amount: number | null;
  matched_sender: string | null;
  matched_at: string | null;
  ignored_tx_ids: string;
  settled_via: string | null;
  settled_at: string | null;
  reminder_sent_at: string | null;
  created_at: string;
  updated_at: string;
}

interface CreditTxRow {
  id: string;
  amount: number;
  merchant: string;
  payment_source: string;
  occurred_at: string;
}

const SEVEN_DAYS_MS = 7 * 24 * 60 * 60 * 1000;

function formatInr(amount: number): string {
  return `₹${Math.round(amount).toLocaleString('en-IN')}`;
}

function normalizeName(value: string): string {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function namesMatch(friendName: string, senderName: string): boolean {
  const f = normalizeName(friendName);
  const s = normalizeName(senderName);
  if (f.length < 2 || s.length < 2) return false;
  if (s.includes(f) || f.includes(s)) return true;

  const fTokens = f.split(' ').filter((t) => t.length >= 2);
  const sTokens = s.split(' ').filter((t) => t.length >= 2);
  if (fTokens.length === 0 || sTokens.length === 0) return false;

  // All friend name tokens appear in sender name (e.g., "Riya Patil" in "RIYA S PATIL")
  if (fTokens.every((ft) => sTokens.some((st) => st.includes(ft) || ft.includes(st)))) {
    return true;
  }

  // First name exact token match (>= 3 chars, e.g., "Riya" <-> "Riya Sharma")
  if (fTokens[0].length >= 3 && sTokens.includes(fTokens[0])) {
    return true;
  }

  return false;
}

export class SplitBillService {
  private readonly now: () => number;

  constructor(
    private readonly database: AuthDatabase,
    clock?: () => number,
  ) {
    this.now = clock ?? (() => Date.now());
  }

  private toParticipantDto(row: SplitParticipantRow): SplitParticipantDto {
    const nowMs = this.now();
    const createdMs = new Date(row.created_at).getTime();
    const daysPending =
      row.status === 'settled'
        ? 0
        : Math.max(0, Math.floor((nowMs - createdMs) / (24 * 60 * 60 * 1000)));
    return {
      id: row.id,
      splitBillId: row.split_bill_id,
      friendName: row.friend_name,
      shareAmount: Math.round(row.share_amount * 100) / 100,
      status: row.status as SplitParticipantStatus,
      matchedTransactionId: row.matched_transaction_id,
      matchedAmount: row.matched_amount,
      matchedSender: row.matched_sender,
      matchedAt: row.matched_at,
      settledVia: row.settled_via,
      settledAt: row.settled_at,
      reminderSentAt: row.reminder_sent_at,
      daysPending,
      isOverdueWeek: row.status === 'pending' && daysPending >= 7,
      createdAt: row.created_at,
    };
  }

  public createSplitBill(
    userId: string,
    input: {
      transactionId?: string | null;
      title: string;
      totalAmount: number;
      category: string;
      participants: Array<{ friendName: string; shareAmount: number }>;
    },
  ): SplitBillDto {
    if (input.participants.length === 0) {
      throw new AppError(
        400,
        'NO_PARTICIPANTS',
        'Add at least one friend or sender name to split the bill.',
      );
    }

    const totalShares = input.participants.reduce(
      (sum, p) => sum + p.shareAmount,
      0,
    );
    if (totalShares > input.totalAmount + 0.01) {
      throw new AppError(
        400,
        'SHARES_EXCEED_TOTAL',
        'Total of friends’ shares cannot exceed the bill total amount.',
      );
    }

    // Enforce: one payment can only be split ONCE
    const cleanTxId =
      input.transactionId && input.transactionId.trim().length > 0
        ? input.transactionId.trim()
        : null;
    if (cleanTxId) {
      const existing = this.database.db
        .prepare(
          'SELECT id FROM split_bills WHERE user_id = ? AND transaction_id = ? LIMIT 1',
        )
        .get(userId, cleanTxId);
      if (existing) {
        throw new AppError(
          409,
          'PAYMENT_ALREADY_SPLIT',
          'This payment has already been split once.',
        );
      }
    }

    const nowIso = new Date(this.now()).toISOString();
    const billId = generateId();

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      this.database.db
        .prepare(
          `INSERT INTO split_bills
            (id, user_id, transaction_id, title, total_amount, category, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        )
        .run(
          billId,
          userId,
          cleanTxId,
          input.title.trim().slice(0, 120),
          Math.round(input.totalAmount * 100) / 100,
          input.category.trim().slice(0, 60),
          nowIso,
          nowIso,
        );

      const insertPart = this.database.db.prepare(
        `INSERT INTO split_participants
          (id, split_bill_id, user_id, friend_name, share_amount, status, ignored_tx_ids, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, 'pending', '[]', ?, ?)`,
      );

      for (const p of input.participants) {
        insertPart.run(
          generateId(),
          billId,
          userId,
          p.friendName.trim().slice(0, 80),
          Math.round(p.shareAmount * 100) / 100,
          nowIso,
          nowIso,
        );
      }

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    // Check immediately if a matching credit was just received
    this.matchIncomingCredits(userId);

    const summary = this.listSplitBills(userId);
    const created = summary.bills.find((b) => b.id === billId);
    if (!created) {
      throw new AppError(500, 'SPLIT_CREATE_FAILED', 'Unable to load created split bill.');
    }
    return created;
  }

  /**
   * Scans ALL incoming credit transactions (`type = 'income'`) for `userId` and
   * notifies whenever ANY credit arrives from a pending split participant's name
   * (exact, higher, or partial amount) so the user can confirm:
   * "Is this the split amount repayment or not?"
   */
  public matchIncomingCredits(userId: string): { matchedCount: number } {
    const pendingRows = this.database.db
      .prepare(
        `SELECT sp.*, sb.title AS bill_title
         FROM split_participants sp
         JOIN split_bills sb ON sb.id = sp.split_bill_id
         WHERE sp.user_id = ? AND sp.status = 'pending'
         ORDER BY sp.created_at ASC`,
      )
      .all(userId) as unknown as Array<SplitParticipantRow & { bill_title: string }>;

    if (pendingRows.length === 0) return { matchedCount: 0 };

    // Transactions already claimed by another confirmed or awaiting participant
    const claimedRows = this.database.db
      .prepare(
        `SELECT matched_transaction_id FROM split_participants
         WHERE user_id = ? AND matched_transaction_id IS NOT NULL AND status IN ('awaiting_confirmation', 'settled')`,
      )
      .all(userId) as unknown as Array<{ matched_transaction_id: string }>;
    const claimedTxIds = new Set(claimedRows.map((r) => r.matched_transaction_id));

    const creditRows = this.database.db
      .prepare(
        `SELECT id, amount, merchant, payment_source, occurred_at
         FROM transactions
         WHERE user_id = ? AND type = 'income'
         ORDER BY occurred_at DESC
         LIMIT 200`,
      )
      .all(userId) as unknown as CreditTxRow[];

    if (creditRows.length === 0) return { matchedCount: 0 };

    const nowIso = new Date(this.now()).toISOString();
    let matchedCount = 0;

    for (const part of pendingRows) {
      let ignoredIds: string[] = [];
      try {
        ignoredIds = JSON.parse(part.ignored_tx_ids || '[]') as string[];
      } catch {
        ignoredIds = [];
      }
      const partCreatedMs = new Date(part.created_at).getTime();
      // Allow credits received from 15 minutes before split creation onwards
      const minOccurredMs = partCreatedMs - 15 * 60 * 1000;

      // Match ANY incoming credit from that friend's name (prefer >= share first)
      const eligible = creditRows.filter((tx) => {
        if (claimedTxIds.has(tx.id)) return false;
        if (ignoredIds.includes(tx.id)) return false;
        const txMs = new Date(tx.occurred_at).getTime();
        if (txMs < minOccurredMs) return false;
        return namesMatch(part.friend_name, tx.merchant);
      });

      if (eligible.length === 0) continue;
      const hit =
        eligible.find((tx) => tx.amount + 0.001 >= part.share_amount) ??
        eligible[0];

      claimedTxIds.add(hit.id);
      this.database.db
        .prepare(
          `UPDATE split_participants
           SET status = 'awaiting_confirmation',
               matched_transaction_id = ?,
               matched_amount = ?,
               matched_sender = ?,
               matched_at = ?,
               updated_at = ?
           WHERE id = ? AND user_id = ?`,
        )
        .run(
          hit.id,
          hit.amount,
          hit.merchant,
          nowIso,
          nowIso,
          part.id,
          userId,
        );

      // Push an in-app notification asking if this credit is the split repayment
      const scopeKey = `split_match:${part.id}:${hit.id}`;
      const existingAlert = this.database.db
        .prepare(
          'SELECT id FROM parental_alerts WHERE recipient_user_id = ? AND scope_key = ? LIMIT 1',
        )
        .get(userId, scopeKey);

      if (!existingAlert) {
        const isFullOrMore = hit.amount + 0.001 >= part.share_amount;
        const alertMsg = isFullOrMore
          ? `Received ${formatInr(hit.amount)} from ${hit.merchant}. Is this ${part.friend_name}’s ${formatInr(part.share_amount)} split repayment for "${part.bill_title}"?`
          : `Received ${formatInr(hit.amount)} from ${hit.merchant} (split share is ${formatInr(part.share_amount)}). Is this ${part.friend_name}’s split repayment for "${part.bill_title}"?`;

        this.database.db
          .prepare(
            `INSERT INTO parental_alerts
              (id, recipient_user_id, link_id, child_user_id, alert_type, scope_key, title, message, spent_amount, limit_amount, category, email_sent, is_read, created_at)
             VALUES (?, ?, NULL, NULL, 'split_match_detected', ?, ?, ?, ?, ?, ?, 0, 0, ?)`,
          )
          .run(
            generateId(),
            userId,
            scopeKey,
            `Split Repayment from ${hit.merchant}?`,
            alertMsg,
            hit.amount,
            part.share_amount,
            part.id,
            nowIso,
          );
      }

      matchedCount++;
    }

    return { matchedCount };
  }

  /**
   * Generates a 7-day reminder notification for any split participant still
   * pending after 7 days (e.g., if they paid in cash or forgot).
   */
  public evaluateSevenDayReminders(userId: string): { remindersGenerated: number } {
    const nowMs = this.now();
    const cutoffIso = new Date(nowMs - SEVEN_DAYS_MS).toISOString();
    const nowIso = new Date(nowMs).toISOString();

    const overdue = this.database.db
      .prepare(
        `SELECT sp.*, sb.title AS bill_title
         FROM split_participants sp
         JOIN split_bills sb ON sb.id = sp.split_bill_id
         WHERE sp.user_id = ?
           AND sp.status = 'pending'
           AND sp.reminder_sent_at IS NULL
           AND sp.created_at <= ?`,
      )
      .all(userId, cutoffIso) as unknown as Array<
      SplitParticipantRow & { bill_title: string }
    >;

    if (overdue.length === 0) return { remindersGenerated: 0 };

    let remindersGenerated = 0;
    for (const part of overdue) {
      const scopeKey = `split_reminder_7d:${part.id}`;
      this.database.db
        .prepare(
          `UPDATE split_participants
           SET reminder_sent_at = ?, updated_at = ?
           WHERE id = ?`,
        )
        .run(nowIso, nowIso, part.id);

      const existing = this.database.db
        .prepare(
          'SELECT id FROM parental_alerts WHERE recipient_user_id = ? AND scope_key = ? LIMIT 1',
        )
        .get(userId, scopeKey);

      if (!existing) {
        this.database.db
          .prepare(
            `INSERT INTO parental_alerts
              (id, recipient_user_id, link_id, child_user_id, alert_type, scope_key, title, message, spent_amount, limit_amount, category, email_sent, is_read, created_at)
             VALUES (?, ?, NULL, NULL, 'split_reminder', ?, ?, ?, ?, ?, NULL, 0, 0, ?)`,
          )
          .run(
            generateId(),
            userId,
            scopeKey,
            `Pending Split (7+ Days): ${part.friend_name}`,
            `${formatInr(part.share_amount)} from ${part.friend_name} for "${part.bill_title}" has been pending for a week. Did they pay in cash? Open Split Bills to mark settled ✓.`,
            part.share_amount,
            part.share_amount,
            nowIso,
          );
        remindersGenerated++;
      }
    }

    return { remindersGenerated };
  }

  public confirmParticipantSettlement(
    userId: string,
    participantId: string,
  ): SplitParticipantDto {
    const row = this.database.db
      .prepare(
        'SELECT * FROM split_participants WHERE id = ? AND user_id = ? LIMIT 1',
      )
      .get(participantId, userId) as unknown as SplitParticipantRow | undefined;

    if (!row) {
      throw new AppError(404, 'PARTICIPANT_NOT_FOUND', 'Split participant not found.');
    }

    const nowIso = new Date(this.now()).toISOString();
    this.database.db
      .prepare(
        `UPDATE split_participants
         SET status = 'settled',
             settled_via = COALESCE(settled_via, 'upi_auto'),
             settled_at = ?,
             updated_at = ?
         WHERE id = ? AND user_id = ?`,
      )
      .run(nowIso, nowIso, participantId, userId);

    const updated = this.database.db
      .prepare('SELECT * FROM split_participants WHERE id = ?')
      .get(participantId) as unknown as SplitParticipantRow;
    return this.toParticipantDto(updated);
  }

  public dismissParticipantMatch(
    userId: string,
    participantId: string,
  ): SplitParticipantDto {
    const row = this.database.db
      .prepare(
        'SELECT * FROM split_participants WHERE id = ? AND user_id = ? LIMIT 1',
      )
      .get(participantId, userId) as unknown as SplitParticipantRow | undefined;

    if (!row) {
      throw new AppError(404, 'PARTICIPANT_NOT_FOUND', 'Split participant not found.');
    }

    let ignored: string[] = [];
    try {
      ignored = JSON.parse(row.ignored_tx_ids || '[]') as string[];
    } catch {
      ignored = [];
    }
    if (row.matched_transaction_id && !ignored.includes(row.matched_transaction_id)) {
      ignored.push(row.matched_transaction_id);
    }

    const nowIso = new Date(this.now()).toISOString();
    this.database.db
      .prepare(
        `UPDATE split_participants
         SET status = 'pending',
             matched_transaction_id = NULL,
             matched_amount = NULL,
             matched_sender = NULL,
             matched_at = NULL,
             ignored_tx_ids = ?,
             updated_at = ?
         WHERE id = ? AND user_id = ?`,
      )
      .run(JSON.stringify(ignored), nowIso, participantId, userId);

    // Try matching any other credit if one exists
    this.matchIncomingCredits(userId);

    const updated = this.database.db
      .prepare('SELECT * FROM split_participants WHERE id = ?')
      .get(participantId) as unknown as SplitParticipantRow;
    return this.toParticipantDto(updated);
  }

  public markParticipantSettledCash(
    userId: string,
    participantId: string,
  ): SplitParticipantDto {
    const row = this.database.db
      .prepare(
        'SELECT * FROM split_participants WHERE id = ? AND user_id = ? LIMIT 1',
      )
      .get(participantId, userId) as unknown as SplitParticipantRow | undefined;

    if (!row) {
      throw new AppError(404, 'PARTICIPANT_NOT_FOUND', 'Split participant not found.');
    }

    const nowIso = new Date(this.now()).toISOString();
    this.database.db
      .prepare(
        `UPDATE split_participants
         SET status = 'settled',
             settled_via = 'cash',
             settled_at = ?,
             updated_at = ?
         WHERE id = ? AND user_id = ?`,
      )
      .run(nowIso, nowIso, participantId, userId);

    const updated = this.database.db
      .prepare('SELECT * FROM split_participants WHERE id = ?')
      .get(participantId) as unknown as SplitParticipantRow;
    return this.toParticipantDto(updated);
  }

  /**
   * Lists recent incoming credit transactions that the user can tag as an
   * online repayment for `participantId` — ranking matching sender names first
   * while still allowing tagging payments sent from a different sender name.
   */
  public listCandidateCreditPayments(
    userId: string,
    participantId: string,
  ): {
    participant: SplitParticipantDto;
    candidates: SplitCreditCandidateDto[];
  } {
    const part = this.database.db
      .prepare(
        'SELECT * FROM split_participants WHERE id = ? AND user_id = ? LIMIT 1',
      )
      .get(participantId, userId) as unknown as SplitParticipantRow | undefined;

    if (!part) {
      throw new AppError(404, 'PARTICIPANT_NOT_FOUND', 'Split participant not found.');
    }

    const settledClaimed = this.database.db
      .prepare(
        `SELECT matched_transaction_id FROM split_participants
         WHERE user_id = ? AND id != ? AND status = 'settled' AND matched_transaction_id IS NOT NULL`,
      )
      .all(userId, participantId) as unknown as Array<{
      matched_transaction_id: string;
    }>;
    const claimedSet = new Set(settledClaimed.map((r) => r.matched_transaction_id));

    const creditRows = this.database.db
      .prepare(
        `SELECT id, amount, merchant, payment_source, occurred_at
         FROM transactions
         WHERE user_id = ? AND type IN ('income', 'refund')
         ORDER BY occurred_at DESC
         LIMIT 60`,
      )
      .all(userId) as unknown as CreditTxRow[];

    const scored = creditRows
      .filter((tx) => !claimedSet.has(tx.id))
      .map((tx) => {
        const nameMatches = namesMatch(part.friend_name, tx.merchant);
        const amountMatches = tx.amount + 0.001 >= part.share_amount;
        const exactAmount = Math.abs(tx.amount - part.share_amount) < 0.01;
        const score =
          (nameMatches ? 4 : 0) +
          (exactAmount ? 3 : amountMatches ? 2 : 0);
        const matchLabel: SplitCreditCandidateDto['matchLabel'] =
          nameMatches && amountMatches
            ? 'Best Match'
            : nameMatches
              ? 'Name Match'
              : amountMatches
                ? 'Amount Match'
                : 'Other Sender';
        return {
          score,
          dto: {
            id: tx.id,
            amount: Math.round(tx.amount * 100) / 100,
            merchant: tx.merchant,
            paymentSource: tx.payment_source,
            occurredAt: tx.occurred_at,
            nameMatches,
            amountMatches,
            matchLabel,
          } satisfies SplitCreditCandidateDto,
        };
      })
      .sort((a, b) => {
        if (b.score !== a.score) return b.score - a.score;
        return b.dto.occurredAt.localeCompare(a.dto.occurredAt);
      });

    return {
      participant: this.toParticipantDto(part),
      candidates: scored.map((s) => s.dto),
    };
  }

  /**
   * Marks a split participant settled via Online Payment, optionally tagging
   * any incoming credit transaction (even if sent from a different sender name).
   */
  public settleParticipantOnline(
    userId: string,
    participantId: string,
    input: { transactionId?: string | null; senderNote?: string | null },
  ): SplitParticipantDto {
    const row = this.database.db
      .prepare(
        'SELECT * FROM split_participants WHERE id = ? AND user_id = ? LIMIT 1',
      )
      .get(participantId, userId) as unknown as SplitParticipantRow | undefined;

    if (!row) {
      throw new AppError(404, 'PARTICIPANT_NOT_FOUND', 'Split participant not found.');
    }

    const nowIso = new Date(this.now()).toISOString();
    const cleanTxId =
      input.transactionId && input.transactionId.trim().length > 0
        ? input.transactionId.trim()
        : null;

    if (cleanTxId) {
      const tx = this.database.db
        .prepare(
          `SELECT id, amount, merchant, payment_source, occurred_at
           FROM transactions
           WHERE id = ? AND user_id = ? AND type IN ('income', 'refund')
           LIMIT 1`,
        )
        .get(cleanTxId, userId) as unknown as CreditTxRow | undefined;

      if (!tx) {
        throw new AppError(
          404,
          'CREDIT_TX_NOT_FOUND',
          'Selected incoming credit transaction was not found.',
        );
      }

      const alreadyClaimed = this.database.db
        .prepare(
          `SELECT id FROM split_participants
           WHERE user_id = ? AND id != ? AND status = 'settled' AND matched_transaction_id = ?
           LIMIT 1`,
        )
        .get(userId, participantId, tx.id);

      if (alreadyClaimed) {
        throw new AppError(
          409,
          'CREDIT_ALREADY_TAGGED',
          'That incoming payment is already tagged to another settled split.',
        );
      }

      this.database.db
        .prepare(
          `UPDATE split_participants
           SET status = 'settled',
               settled_via = 'online_tagged',
               matched_transaction_id = ?,
               matched_amount = ?,
               matched_sender = ?,
               matched_at = ?,
               settled_at = ?,
               updated_at = ?
           WHERE id = ? AND user_id = ?`,
        )
        .run(
          tx.id,
          tx.amount,
          tx.merchant,
          nowIso,
          nowIso,
          nowIso,
          participantId,
          userId,
        );
    } else {
      const sender =
        input.senderNote && input.senderNote.trim().length > 0
          ? input.senderNote.trim().slice(0, 80)
          : row.friend_name;
      this.database.db
        .prepare(
          `UPDATE split_participants
           SET status = 'settled',
               settled_via = 'online_manual',
               matched_sender = ?,
               matched_amount = ?,
               settled_at = ?,
               updated_at = ?
           WHERE id = ? AND user_id = ?`,
        )
        .run(sender, row.share_amount, nowIso, nowIso, participantId, userId);
    }

    const updated = this.database.db
      .prepare('SELECT * FROM split_participants WHERE id = ?')
      .get(participantId) as unknown as SplitParticipantRow;
    return this.toParticipantDto(updated);
  }

  public deleteSplitBill(userId: string, splitBillId: string): void {
    const res = this.database.db
      .prepare('DELETE FROM split_bills WHERE id = ? AND user_id = ?')
      .run(splitBillId, userId);
    if (res.changes === 0) {
      throw new AppError(404, 'SPLIT_BILL_NOT_FOUND', 'Split bill not found.');
    }
  }

  public listSplitBills(userId: string): SplitSummaryDto {
    this.matchIncomingCredits(userId);
    this.evaluateSevenDayReminders(userId);

    const billRows = this.database.db
      .prepare(
        'SELECT * FROM split_bills WHERE user_id = ? ORDER BY created_at DESC LIMIT 100',
      )
      .all(userId) as unknown as SplitBillRow[];

    const partRows = this.database.db
      .prepare(
        'SELECT * FROM split_participants WHERE user_id = ? ORDER BY created_at ASC',
      )
      .all(userId) as unknown as SplitParticipantRow[];

    const byBill = new Map<string, SplitParticipantDto[]>();
    for (const r of partRows) {
      const dto = this.toParticipantDto(r);
      const list = byBill.get(r.split_bill_id) ?? [];
      list.push(dto);
      byBill.set(r.split_bill_id, list);
    }

    let totalPendingAmount = 0;
    let awaitingConfirmationCount = 0;
    let overdueWeekCount = 0;
    let pendingParticipantsCount = 0;

    const bills: SplitBillDto[] = billRows.map((b) => {
      const participants = byBill.get(b.id) ?? [];
      let pendingTotal = 0;
      let settledTotal = 0;
      let billAwaiting = 0;

      for (const p of participants) {
        if (p.status === 'settled') {
          settledTotal += p.shareAmount;
        } else {
          pendingTotal += p.shareAmount;
          totalPendingAmount += p.shareAmount;
          pendingParticipantsCount++;
          if (p.status === 'awaiting_confirmation') {
            billAwaiting++;
            awaitingConfirmationCount++;
          }
          if (p.isOverdueWeek) {
            overdueWeekCount++;
          }
        }
      }

      return {
        id: b.id,
        transactionId: b.transaction_id,
        title: b.title,
        totalAmount: Math.round(b.total_amount * 100) / 100,
        category: b.category,
        createdAt: b.created_at,
        participants,
        pendingTotal: Math.round(pendingTotal * 100) / 100,
        settledTotal: Math.round(settledTotal * 100) / 100,
        awaitingConfirmationCount: billAwaiting,
        allSettled:
          participants.length > 0 &&
          participants.every((p) => p.status === 'settled'),
      };
    });

    return {
      bills,
      totalPendingAmount: Math.round(totalPendingAmount * 100) / 100,
      awaitingConfirmationCount,
      overdueWeekCount,
      pendingParticipantsCount,
    };
  }
}
