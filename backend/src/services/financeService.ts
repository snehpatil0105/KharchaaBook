import type { AuthDatabase } from '../db/database.js';
import { generateId } from '../security/crypto.js';
import { AppError } from './authService.js';

export type TransactionType = 'expense' | 'income' | 'refund';
export type CaptureMethod = 'manual' | 'sms_auto' | 'notification_auto';

export interface TransactionDto {
  id: string;
  userId: string;
  amount: number;
  type: TransactionType;
  category: string;
  merchant: string;
  paymentSource: string;
  captureMethod: CaptureMethod;
  referenceId: string | null;
  note: string | null;
  occurredAt: string;
  createdAt: string;
  createdByUserId: string | null;
  isLockedByParent: boolean;
  categoryLocked: boolean;
  modeLocked: boolean;
}

interface TransactionRow {
  id: string;
  user_id: string;
  amount: number;
  type: string;
  category: string;
  merchant: string;
  payment_source: string;
  capture_method: string;
  reference_id: string | null;
  note: string | null;
  occurred_at: string;
  created_at: string;
  created_by_user_id?: string | null;
  category_locked?: number;
  mode_locked?: number;
}

export interface CreateTransactionInput {
  amount: number;
  type: TransactionType;
  category: string;
  merchant: string;
  paymentSource: string;
  captureMethod: CaptureMethod;
  referenceId?: string | null;
  note?: string | null;
  occurredAt?: string;
  categoryLocked?: boolean;
  modeLocked?: boolean;
}

export interface ArchivedCategoryTotalDto {
  category: string;
  type: TransactionType;
  amount: number;
  transactionCount: number;
}

export interface DashboardSummaryDto {
  month: string;
  monthlyBudget: number;
  budgetLockedByParent: boolean;
  budgetParentName: string | null;
  totalSpent: number;
  totalIncome: number;
  totalSaved: number;
  remainingBudget: number;
  budgetUsedPercent: number;
  autoCapturedCount: number;
  avgDailySpend: number;
  sevenDayTrend: Array<{ date: string; label: string; amount: number }>;
  categoryBreakdown: Array<{
    category: string;
    amount: number;
    percentage: number;
  }>;
  archivedCategoryTotals: ArchivedCategoryTotalDto[];
  recentTransactions: TransactionDto[];
}

const SEVEN_DAYS_MS = 7 * 24 * 60 * 60 * 1000;

export class FinanceService {
  private readonly now: () => number;

  constructor(
    private readonly database: AuthDatabase,
    clock?: () => number,
  ) {
    this.now = clock ?? (() => Date.now());
  }

  private static readonly KNOWN_UPI_APPS = new Set([
    'google pay',
    'phonepe',
    'paytm',
    'bhim upi',
    'amazon pay',
    'cred',
  ]);

  private inferCategoryLocked(
    captureMethod: string,
    category: string,
    explicit?: boolean,
  ): boolean {
    if (captureMethod === 'manual') return false;
    if (explicit !== undefined) return explicit;
    const norm = category.trim().toLowerCase();
    return norm !== 'others' && norm !== 'transfer received';
  }

  private inferModeLocked(
    captureMethod: string,
    paymentSource: string,
    explicit?: boolean,
  ): boolean {
    if (captureMethod === 'manual') return false;
    if (explicit !== undefined) return explicit;
    if (captureMethod === 'notification_auto') return true;
    return FinanceService.KNOWN_UPI_APPS.has(paymentSource.trim().toLowerCase());
  }

  private toDto(row: TransactionRow): TransactionDto {
    const createdBy = row.created_by_user_id ?? null;
    const isAuto = row.capture_method !== 'manual';
    const categoryLocked = isAuto
      ? row.category_locked === 1 ||
        this.inferCategoryLocked(row.capture_method, row.category)
      : false;
    const modeLocked = isAuto
      ? row.mode_locked === 1 ||
        this.inferModeLocked(row.capture_method, row.payment_source)
      : false;
    return {
      id: row.id,
      userId: row.user_id,
      amount: row.amount,
      type: row.type as TransactionType,
      category: row.category,
      merchant: row.merchant,
      paymentSource: row.payment_source,
      captureMethod: row.capture_method as CaptureMethod,
      referenceId: row.reference_id,
      note: row.note,
      occurredAt: row.occurred_at,
      createdAt: row.created_at,
      createdByUserId: createdBy,
      isLockedByParent: Boolean(createdBy && createdBy !== row.user_id),
      categoryLocked,
      modeLocked,
    };
  }

  public getEffectiveBudgetInfo(userId: string): {
    monthlyBudget: number;
    lockedByParent: boolean;
    parentName: string | null;
  } {
    const parentLink = this.database.db
      .prepare(
        `SELECT fl.monthly_budget, u.full_name as parent_name
         FROM family_links fl
         JOIN users u ON u.id = fl.parent_user_id
         LEFT JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.child_user_id = ? AND fl.status = 'active' AND COALESCE(pp.enabled, 1) = 1
         LIMIT 1`,
      )
      .get(userId) as
      | { monthly_budget: number; parent_name: string }
      | undefined;

    if (parentLink) {
      return {
        monthlyBudget: parentLink.monthly_budget,
        lockedByParent: true,
        parentName: parentLink.parent_name,
      };
    }

    return {
      monthlyBudget: this.getBudget(userId),
      lockedByParent: false,
      parentName: null,
    };
  }

  public getBudget(userId: string): number {
    const row = this.database.db
      .prepare('SELECT monthly_budget FROM user_budgets WHERE user_id = ?')
      .get(userId) as { monthly_budget: number } | undefined;
    return row?.monthly_budget ?? 20000;
  }

  public setBudget(userId: string, monthlyBudget: number): number {
    // Children under active Parental Control cannot modify their parent-assigned budget
    const activeParentLink = this.database.db
      .prepare(
        `SELECT fl.id FROM family_links fl
         LEFT JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.child_user_id = ? AND fl.status = 'active' AND COALESCE(pp.enabled, 1) = 1
         LIMIT 1`,
      )
      .get(userId);
    if (activeParentLink) {
      throw new AppError(
        403,
        'BUDGET_LOCKED_BY_PARENT',
        'Your monthly budget is managed by your Parent Admin and cannot be changed.',
      );
    }

    const nowIso = new Date().toISOString();
    this.database.db
      .prepare(
        `INSERT INTO user_budgets (user_id, monthly_budget, updated_at)
         VALUES (?, ?, ?)
         ON CONFLICT(user_id) DO UPDATE SET monthly_budget = excluded.monthly_budget, updated_at = excluded.updated_at`,
      )
      .run(userId, monthlyBudget, nowIso);
    return monthlyBudget;
  }

  private monthKeyFromIso(iso: string): string {
    const dt = new Date(iso);
    return `${dt.getUTCFullYear()}-${String(dt.getUTCMonth() + 1).padStart(2, '0')}`;
  }

  private upsertMonthlyRollup(params: {
    userId: string;
    month: string;
    type: string;
    category: string;
    amount: number;
    count: number;
    autoCount: number;
    nowIso: string;
  }): void {
    this.database.db
      .prepare(
        `INSERT INTO monthly_category_rollups
          (id, user_id, month, type, category, total_amount, transaction_count, auto_captured_count, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(user_id, month, type, category) DO UPDATE SET
           total_amount = total_amount + excluded.total_amount,
           transaction_count = transaction_count + excluded.transaction_count,
           auto_captured_count = auto_captured_count + excluded.auto_captured_count,
           updated_at = excluded.updated_at`,
      )
      .run(
        generateId(),
        params.userId,
        params.month,
        params.type,
        params.category,
        Math.round(params.amount * 100) / 100,
        params.count,
        params.autoCount,
        params.nowIso,
      );
  }

  /**
   * Enforces max 7-day individual transaction retention:
   * Any individual transaction older than 7 days is rolled up into
   * `monthly_category_rollups` (e.g., Food & Dining = ₹1,000) and then deleted
   * from `transactions` so monthly budgets stay 100% accurate without keeping
   * old item-by-item history.
   */
  public compactOlderThanOneWeek(userId: string): { archivedCount: number } {
    const nowMs = this.now();
    const cutoffIso = new Date(nowMs - SEVEN_DAYS_MS).toISOString();
    const nowIso = new Date(nowMs).toISOString();

    const oldRows = this.database.db
      .prepare(
        `SELECT * FROM transactions
         WHERE user_id = ? AND occurred_at < ?`,
      )
      .all(userId, cutoffIso) as unknown as TransactionRow[];

    if (oldRows.length === 0) return { archivedCount: 0 };

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      for (const row of oldRows) {
        const month = this.monthKeyFromIso(row.occurred_at);
        this.upsertMonthlyRollup({
          userId,
          month,
          type: row.type,
          category: row.category,
          amount: row.amount,
          count: 1,
          autoCount: row.capture_method !== 'manual' ? 1 : 0,
          nowIso,
        });

        if (row.reference_id && row.reference_id.trim().length > 0) {
          this.database.db
            .prepare(
              `INSERT OR IGNORE INTO archived_tx_fingerprints
                (id, user_id, reference_id, type, payment_source, archived_at)
               VALUES (?, ?, ?, ?, ?, ?)`,
            )
            .run(
              generateId(),
              userId,
              row.reference_id.trim(),
              row.type,
              row.payment_source.trim(),
              nowIso,
            );
        }
      }

      this.database.db
        .prepare(
          'DELETE FROM transactions WHERE user_id = ? AND occurred_at < ?',
        )
        .run(userId, cutoffIso);

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    return { archivedCount: oldRows.length };
  }

  public getMonthlyCategoryRollups(
    userId: string,
    month: string,
  ): Array<{
    category: string;
    type: TransactionType;
    amount: number;
    transactionCount: number;
    autoCapturedCount: number;
  }> {
    this.compactOlderThanOneWeek(userId);
    const rows = this.database.db
      .prepare(
        `SELECT category, type, total_amount, transaction_count, auto_captured_count
         FROM monthly_category_rollups
         WHERE user_id = ? AND month = ?
         ORDER BY total_amount DESC`,
      )
      .all(userId, month) as unknown as Array<{
      category: string;
      type: string;
      total_amount: number;
      transaction_count: number;
      auto_captured_count: number;
    }>;

    return rows.map((r) => ({
      category: r.category,
      type: r.type as TransactionType,
      amount: Math.round(r.total_amount * 100) / 100,
      transactionCount: r.transaction_count,
      autoCapturedCount: r.auto_captured_count,
    }));
  }

  private isDuplicate(
    userId: string,
    input: CreateTransactionInput,
    occurredIso: string,
  ): boolean {
    const cleanRef = input.referenceId?.trim() ?? '';
    const cleanSource = input.paymentSource.trim();
    if (cleanRef.length >= 6) {
      // Match by (user, referenceId, type) so if TWO bank SMS arrive for the same
      // self-transfer (e.g. SBI Debit + BOI Credit with same UTR), BOTH are preserved,
      // while duplicate alerts of the exact same Debit/Credit UTR are skipped.
      const refHit = this.database.db
        .prepare(
          `SELECT id FROM transactions
           WHERE user_id = ? AND reference_id = ? AND type = ? LIMIT 1`,
        )
        .get(userId, cleanRef, input.type);
      if (refHit) return true;

      const archivedHit = this.database.db
        .prepare(
          `SELECT id FROM archived_tx_fingerprints
           WHERE user_id = ? AND reference_id = ? AND type = ? LIMIT 1`,
        )
        .get(userId, cleanRef, input.type);
      return Boolean(archivedHit);
    }

    // Fallback when no ref/fingerprint exists: narrow 10-second window so
    // back-to-back bank messages for the same amount are BOTH read & saved!
    const occurredMs = new Date(occurredIso).getTime();
    const minIso = new Date(occurredMs - 10 * 1000).toISOString();
    const maxIso = new Date(occurredMs + 10 * 1000).toISOString();

    const nearHit = this.database.db
      .prepare(
        `SELECT id FROM transactions
         WHERE user_id = ? AND amount = ? AND type = ?
           AND LOWER(merchant) = LOWER(?)
           AND LOWER(payment_source) = LOWER(?)
           AND occurred_at >= ? AND occurred_at <= ?
         LIMIT 1`,
      )
      .get(
        userId,
        input.amount,
        input.type,
        input.merchant.trim(),
        cleanSource,
        minIso,
        maxIso,
      );

    return Boolean(nearHit);
  }

  public createTransaction(
    userId: string,
    input: CreateTransactionInput,
    deduplicate = true,
    createdByUserId?: string,
  ): { created: boolean; transaction: TransactionDto | null } {
    const nowMs = this.now();
    const occurredAt = input.occurredAt
      ? new Date(input.occurredAt).toISOString()
      : new Date(nowMs).toISOString();

    if (deduplicate && this.isDuplicate(userId, input, occurredAt)) {
      return { created: false, transaction: null };
    }

    const nowIso = new Date(nowMs).toISOString();
    const refId =
      input.referenceId && input.referenceId.trim().length > 0
        ? input.referenceId.trim()
        : null;

    // If a transaction is already older than 7 days, roll it straight into
    // monthly category totals instead of keeping an individual row.
    if (new Date(occurredAt).getTime() < nowMs - SEVEN_DAYS_MS) {
      const month = this.monthKeyFromIso(occurredAt);
      this.upsertMonthlyRollup({
        userId,
        month,
        type: input.type,
        category: input.category.trim(),
        amount: input.amount,
        count: 1,
        autoCount: input.captureMethod !== 'manual' ? 1 : 0,
        nowIso,
      });
      if (refId) {
        this.database.db
          .prepare(
            `INSERT OR IGNORE INTO archived_tx_fingerprints
              (id, user_id, reference_id, type, payment_source, archived_at)
             VALUES (?, ?, ?, ?, ?, ?)`,
          )
          .run(
            generateId(),
            userId,
            refId,
            input.type,
            input.paymentSource.trim(),
            nowIso,
          );
      }
      return { created: true, transaction: null };
    }

    const id = generateId();
    const note =
      input.note && input.note.trim().length > 0 ? input.note.trim() : null;
    const creatorId = createdByUserId ?? userId;
    const catLocked = this.inferCategoryLocked(
      input.captureMethod,
      input.category,
      input.categoryLocked,
    )
      ? 1
      : 0;
    const modeLocked = this.inferModeLocked(
      input.captureMethod,
      input.paymentSource,
      input.modeLocked,
    )
      ? 1
      : 0;

    this.database.db
      .prepare(
        `INSERT INTO transactions
          (id, user_id, amount, type, category, merchant, payment_source, capture_method, reference_id, note, occurred_at, created_at, created_by_user_id, category_locked, mode_locked)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        id,
        userId,
        input.amount,
        input.type,
        input.category.trim(),
        input.merchant.trim(),
        input.paymentSource.trim(),
        input.captureMethod,
        refId,
        note,
        occurredAt,
        nowIso,
        creatorId,
        catLocked,
        modeLocked,
      );

    const row = this.database.db
      .prepare('SELECT * FROM transactions WHERE id = ?')
      .get(id) as unknown as TransactionRow;

    return { created: true, transaction: this.toDto(row) };
  }

  public syncBatch(
    userId: string,
    items: CreateTransactionInput[],
  ): { insertedCount: number; skippedDuplicatesCount: number } {
    let insertedCount = 0;
    let skippedDuplicatesCount = 0;

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      for (const item of items) {
        const res = this.createTransaction(userId, item, true);
        if (res.created) insertedCount++;
        else skippedDuplicatesCount++;
      }
      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    return { insertedCount, skippedDuplicatesCount };
  }

  public listTransactions(
    userId: string,
    filters?: {
      month?: string;
      type?: string;
      category?: string;
      search?: string;
      limit?: number;
    },
  ): TransactionDto[] {
    this.compactOlderThanOneWeek(userId);
    const clauses = ['user_id = ?'];
    const params: Array<string | number> = [userId];

    if (filters?.month && /^\d{4}-\d{2}$/.test(filters.month)) {
      const [y, m] = filters.month.split('-').map(Number);
      const start = new Date(Date.UTC(y, m - 1, 1)).toISOString();
      const end = new Date(Date.UTC(y, m, 1)).toISOString();
      clauses.push('occurred_at >= ? AND occurred_at < ?');
      params.push(start, end);
    }
    if (filters?.type) {
      clauses.push('type = ?');
      params.push(filters.type);
    }
    if (filters?.category) {
      clauses.push('category = ?');
      params.push(filters.category);
    }
    if (filters?.search && filters.search.trim().length > 0) {
      const q = `%${filters.search.trim().toLowerCase()}%`;
      clauses.push(
        '(LOWER(merchant) LIKE ? OR LOWER(category) LIKE ? OR LOWER(payment_source) LIKE ? OR LOWER(COALESCE(note, \'\')) LIKE ?)',
      );
      params.push(q, q, q, q);
    }

    const limit = Math.min(Math.max(filters?.limit ?? 200, 1), 500);
    const sql = `SELECT * FROM transactions WHERE ${clauses.join(' AND ')} ORDER BY occurred_at DESC LIMIT ?`;
    params.push(limit);

    const rows = this.database.db
      .prepare(sql)
      .all(...params) as unknown as TransactionRow[];
    return rows.map((r) => this.toDto(r));
  }

  public updateTransaction(
    userId: string,
    txId: string,
    input: Partial<CreateTransactionInput>,
  ): TransactionDto {
    const existing = this.database.db
      .prepare('SELECT * FROM transactions WHERE id = ? AND user_id = ?')
      .get(txId, userId) as unknown as TransactionRow | undefined;

    if (!existing) {
      throw new AppError(404, 'TRANSACTION_NOT_FOUND', 'Transaction not found.');
    }
    if (existing.created_by_user_id && existing.created_by_user_id !== userId) {
      throw new AppError(
        403,
        'EXPENSE_LOCKED_BY_PARENT',
        'This expense was saved by your Parent Admin and cannot be modified.',
      );
    }

    // Issue 1: Enforce tamper protection on auto-captured SMS/UPI transactions.
    // Core verified fields (amount, type, merchant, date) cannot be altered;
    // decoded Category & decoded Mode are also locked; only unknown Category/Mode & Note may be edited.
    const isAuto = existing.capture_method !== 'manual';
    const existingDto = this.toDto(existing);
    if (isAuto) {
      if (
        (input.amount !== undefined && Math.abs(input.amount - existing.amount) > 0.001) ||
        (input.type !== undefined && input.type !== existing.type) ||
        (input.merchant !== undefined && input.merchant.trim() !== existing.merchant.trim())
      ) {
        throw new AppError(
          403,
          'AUTO_TX_CORE_LOCKED',
          'Auto-captured payment amount, type, and payee are verified from your alert and cannot be modified.',
        );
      }
      if (
        existingDto.categoryLocked &&
        input.category !== undefined &&
        input.category.trim().toLowerCase() !== existing.category.trim().toLowerCase()
      ) {
        throw new AppError(
          403,
          'CATEGORY_AUTO_LOCKED',
          'Category was automatically decoded from the payment message and cannot be changed.',
        );
      }
      if (
        existingDto.modeLocked &&
        input.paymentSource !== undefined &&
        input.paymentSource.trim().toLowerCase() !==
          existing.payment_source.trim().toLowerCase()
      ) {
        throw new AppError(
          403,
          'MODE_AUTO_LOCKED',
          'Payment mode was detected directly from the payment app notification and cannot be changed.',
        );
      }
    }

    this.database.db
      .prepare(
        `UPDATE transactions
         SET amount = ?, type = ?, category = ?, merchant = ?, payment_source = ?, note = ?, occurred_at = ?
         WHERE id = ? AND user_id = ?`,
      )
      .run(
        isAuto ? existing.amount : (input.amount ?? existing.amount),
        isAuto ? existing.type : (input.type ?? existing.type),
        existingDto.categoryLocked
          ? existing.category
          : (input.category?.trim() ?? existing.category),
        isAuto ? existing.merchant : (input.merchant?.trim() ?? existing.merchant),
        existingDto.modeLocked
          ? existing.payment_source
          : (input.paymentSource?.trim() ?? existing.payment_source),
        input.note !== undefined ? input.note : existing.note,
        isAuto
          ? existing.occurred_at
          : (input.occurredAt
              ? new Date(input.occurredAt).toISOString()
              : existing.occurred_at),
        txId,
        userId,
      );

    const updated = this.database.db
      .prepare('SELECT * FROM transactions WHERE id = ?')
      .get(txId) as unknown as TransactionRow;
    return this.toDto(updated);
  }

  public deleteTransaction(userId: string, txId: string): void {
    const existing = this.database.db
      .prepare('SELECT id, created_by_user_id FROM transactions WHERE id = ? AND user_id = ?')
      .get(txId, userId) as
      | { id: string; created_by_user_id?: string | null }
      | undefined;

    if (!existing) {
      throw new AppError(404, 'TRANSACTION_NOT_FOUND', 'Transaction not found.');
    }
    if (existing.created_by_user_id && existing.created_by_user_id !== userId) {
      throw new AppError(
        403,
        'EXPENSE_LOCKED_BY_PARENT',
        'This expense was saved by your Parent Admin and cannot be deleted.',
      );
    }

    this.database.db
      .prepare('DELETE FROM transactions WHERE id = ? AND user_id = ?')
      .run(txId, userId);
  }

  /**
   * Returns split share amounts that have ALREADY been received & settled
   * (`status = 'settled'`) for bills occurring in `month`.
   * Pending or unconfirmed splits are intentionally excluded so spent is only
   * reduced once the friend's payment is actually received.
   */
  public getSettledSplitDeductions(
    userId: string,
    month: string,
  ): {
    totalDeducted: number;
    byCategoryLower: Map<string, number>;
  } {
    if (!/^\d{4}-\d{2}$/.test(month)) {
      return { totalDeducted: 0, byCategoryLower: new Map() };
    }
    const [y, m] = month.split('-').map(Number);
    const start = new Date(Date.UTC(y, m - 1, 1)).toISOString();
    const end = new Date(Date.UTC(y, m, 1)).toISOString();

    const rows = this.database.db
      .prepare(
        `SELECT
           sp.share_amount,
           COALESCE(t.category, sb.category) AS category
         FROM split_participants sp
         JOIN split_bills sb ON sb.id = sp.split_bill_id
         LEFT JOIN transactions t ON t.id = sb.transaction_id
         WHERE sp.user_id = ?
           AND sp.status = 'settled'
           AND COALESCE(t.occurred_at, sb.created_at) >= ?
           AND COALESCE(t.occurred_at, sb.created_at) < ?`,
      )
      .all(userId, start, end) as unknown as Array<{
      share_amount: number;
      category: string;
    }>;

    let totalDeducted = 0;
    const byCategoryLower = new Map<string, number>();
    for (const r of rows) {
      const amt = Math.max(0, r.share_amount);
      totalDeducted += amt;
      const key = (r.category || 'others').trim().toLowerCase();
      byCategoryLower.set(key, (byCategoryLower.get(key) ?? 0) + amt);
    }

    return {
      totalDeducted: Math.round(totalDeducted * 100) / 100,
      byCategoryLower,
    };
  }

  public getDashboardSummary(userId: string, monthInput?: string): DashboardSummaryDto {
    this.compactOlderThanOneWeek(userId);
    const now = new Date(this.now());
    const month =
      monthInput && /^\d{4}-\d{2}$/.test(monthInput)
        ? monthInput
        : `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;

    const monthTxs = this.listTransactions(userId, { month, limit: 500 });
    const rollups = this.getMonthlyCategoryRollups(userId, month);
    const budgetInfo = this.getEffectiveBudgetInfo(userId);
    const monthlyBudget = budgetInfo.monthlyBudget;

    let totalSpent = 0;
    let totalIncome = 0;
    let autoCapturedCount = 0;
    const categoryTotals = new Map<string, number>();

    // 1. Add active last-7-days transactions in this month
    for (const tx of monthTxs) {
      if (tx.captureMethod !== 'manual') {
        autoCapturedCount++;
      }
      if (tx.type === 'expense') {
        totalSpent += tx.amount;
        categoryTotals.set(
          tx.category,
          (categoryTotals.get(tx.category) ?? 0) + tx.amount,
        );
      } else {
        totalIncome += tx.amount;
      }
    }

    // 2. Add archived category-wise monthly rollups (>7 days old in this month)
    const archivedCategoryTotals: ArchivedCategoryTotalDto[] = [];
    for (const r of rollups) {
      autoCapturedCount += r.autoCapturedCount;
      archivedCategoryTotals.push({
        category: r.category,
        type: r.type,
        amount: r.amount,
        transactionCount: r.transactionCount,
      });
      if (r.type === 'expense') {
        totalSpent += r.amount;
        categoryTotals.set(
          r.category,
          (categoryTotals.get(r.category) ?? 0) + r.amount,
        );
      } else {
        totalIncome += r.amount;
      }
    }

    // 3. Deduct received (settled) split shares — pending splits do NOT reduce spent
    const settledSplits = this.getSettledSplitDeductions(userId, month);
    if (settledSplits.totalDeducted > 0) {
      totalSpent = Math.max(0, totalSpent - settledSplits.totalDeducted);
      for (const [catName, rawAmount] of Array.from(categoryTotals.entries())) {
        const deduct =
          settledSplits.byCategoryLower.get(catName.trim().toLowerCase()) ?? 0;
        if (deduct > 0) {
          const nextAmount = Math.max(0, rawAmount - deduct);
          if (nextAmount <= 0.001) {
            categoryTotals.delete(catName);
          } else {
            categoryTotals.set(catName, nextAmount);
          }
        }
      }
    }

    const remainingBudget = Math.max(0, monthlyBudget - totalSpent);
    const totalSaved = totalIncome - totalSpent;
    const budgetUsedPercent =
      monthlyBudget > 0
        ? Math.min(999, Math.round((totalSpent / monthlyBudget) * 100))
        : 0;

    // Last 7 days daily spend trend (always anchored to today for live insight)
    const dayLabels = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
    const sevenDayStart = new Date(
      now.getFullYear(),
      now.getMonth(),
      now.getDate() - 6,
    );
    const recentRows = this.database.db
      .prepare(
        `SELECT amount, occurred_at FROM transactions
         WHERE user_id = ? AND type = 'expense' AND occurred_at >= ?`,
      )
      .all(userId, sevenDayStart.toISOString()) as unknown as Array<{
      amount: number;
      occurred_at: string;
    }>;

    const recentSettledSplits = this.database.db
      .prepare(
        `SELECT
           sp.share_amount,
           COALESCE(t.occurred_at, sb.created_at) AS bill_date
         FROM split_participants sp
         JOIN split_bills sb ON sb.id = sp.split_bill_id
         LEFT JOIN transactions t ON t.id = sb.transaction_id
         WHERE sp.user_id = ?
           AND sp.status = 'settled'
           AND COALESCE(t.occurred_at, sb.created_at) >= ?`,
      )
      .all(userId, sevenDayStart.toISOString()) as unknown as Array<{
      share_amount: number;
      bill_date: string;
    }>;

    const sevenDayTrend: Array<{ date: string; label: string; amount: number }> =
      [];
    let sevenDayTotal = 0;

    for (let i = 6; i >= 0; i--) {
      const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i);
      const next = new Date(
        now.getFullYear(),
        now.getMonth(),
        now.getDate() - i + 1,
      );
      let daySum = 0;
      for (const r of recentRows) {
        const t = new Date(r.occurred_at).getTime();
        if (t >= d.getTime() && t < next.getTime()) {
          daySum += r.amount;
        }
      }
      for (const s of recentSettledSplits) {
        const t = new Date(s.bill_date).getTime();
        if (t >= d.getTime() && t < next.getTime()) {
          daySum -= s.share_amount;
        }
      }
      daySum = Math.max(0, daySum);
      sevenDayTotal += daySum;
      sevenDayTrend.push({
        date: `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
        label: dayLabels[d.getDay()],
        amount: Math.round(daySum * 100) / 100,
      });
    }

    const categoryBreakdown = Array.from(categoryTotals.entries())
      .sort((a, b) => b[1] - a[1])
      .map(([category, amount]) => ({
        category,
        amount: Math.round(amount * 100) / 100,
        percentage:
          totalSpent > 0 ? Math.round((amount / totalSpent) * 100) : 0,
      }));

    return {
      month,
      monthlyBudget,
      budgetLockedByParent: budgetInfo.lockedByParent,
      budgetParentName: budgetInfo.parentName,
      totalSpent: Math.round(totalSpent * 100) / 100,
      totalIncome: Math.round(totalIncome * 100) / 100,
      totalSaved: Math.round(totalSaved * 100) / 100,
      remainingBudget: Math.round(remainingBudget * 100) / 100,
      budgetUsedPercent,
      autoCapturedCount,
      avgDailySpend: Math.round((sevenDayTotal / 7) * 100) / 100,
      sevenDayTrend,
      categoryBreakdown,
      archivedCategoryTotals,
      recentTransactions: monthTxs.slice(0, 6),
    };
  }
}
