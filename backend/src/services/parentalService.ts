import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import type { EmailService } from '../email/emailService.js';
import {
  buildBudgetOverspendEmail,
  buildChildBudgetOverspendEmail,
  buildParentalLinkOtpEmail,
  buildPersonalBudgetOverspendEmail,
  buildTopUpDecisionEmail,
  buildTopUpRequestEmail,
} from '../email/templates.js';
import {
  generateId,
  generateSecureSixDigitOtp,
  hashOtpVerifier,
  maskEmail,
  timingSafeEqualHex,
} from '../security/crypto.js';
import { AppError } from './authService.js';
import type { FinanceService } from './financeService.js';

export type ParentalRole = 'none' | 'parent' | 'child';

export interface ParentalProfileDto {
  enabled: boolean;
  role: ParentalRole;
  familyName: string;
  inAppAlertsEnabled: boolean;
  emailAlertsEnabled: boolean;
}

export interface SubBudgetProgressDto {
  id: string;
  name: string;
  category: string;
  limitAmount: number;
  spentAmount: number;
  remainingAmount: number;
  usedPercent: number;
  isCrossed: boolean;
}

export interface CategorySpendSummaryDto {
  category: string;
  amount: number;
  percentage: number;
  transactionCount: number;
}

export interface ChildNodeDto {
  linkId: string;
  childUserId: string;
  childName: string;
  childEmail: string;
  relationship: string;
  verifiedAt: string;
  monthlyBudget: number;
  totalSpent: number;
  remainingBudget: number;
  usedPercent: number;
  isOverallCrossed: boolean;
  alertInApp: boolean;
  alertEmail: boolean;
  totalSubAllocated: number;
  unallocatedBudget: number;
  subBudgets: SubBudgetProgressDto[];
  categoryBreakdown: CategorySpendSummaryDto[];
}

export interface ChildSupervisionDto {
  linkId: string;
  parentUserId: string;
  parentName: string;
  parentEmail: string;
  relationship: string;
  verifiedAt: string;
  monthlyBudget: number;
  totalSpent: number;
  remainingBudget: number;
  usedPercent: number;
  isOverallCrossed: boolean;
  alertInApp: boolean;
  alertEmail: boolean;
  totalSubAllocated: number;
  unallocatedBudget: number;
  subBudgets: SubBudgetProgressDto[];
}

export interface PendingInviteDto {
  inviteId: string;
  otherPartyName: string;
  otherPartyEmail: string;
  otherPartyEmailMasked: string;
  relationship: string;
  expiresAt: string;
  resendCooldownSeconds: number;
}

export interface FamilySummaryDto {
  totalAllocatedBudget: number;
  totalSpent: number;
  remainingBudget: number;
  usedPercent: number;
  totalMembers: number;
  overspentMembersCount: number;
}

export interface TopUpRequestDto {
  id: string;
  linkId: string;
  parentUserId: string;
  childUserId: string;
  childName: string;
  parentName: string;
  subBudgetId: string | null;
  targetLabel: string;
  requestedAmount: number;
  reason: string;
  status: 'pending' | 'approved' | 'declined';
  responseNote: string | null;
  decidedAt: string | null;
  createdAt: string;
}

export interface ParentalOverviewDto {
  month: string;
  profile: ParentalProfileDto;
  familySummary: FamilySummaryDto;
  children: ChildNodeDto[];
  pendingInvitesSent: PendingInviteDto[];
  childSupervision: ChildSupervisionDto | null;
  pendingInvitesReceived: PendingInviteDto[];
  topUpRequests: TopUpRequestDto[];
  unreadAlertsCount: number;
}

export interface ParentalAlertDto {
  id: string;
  linkId: string | null;
  childUserId: string | null;
  alertType: string;
  title: string;
  message: string;
  spentAmount: number | null;
  limitAmount: number | null;
  category: string | null;
  emailSent: boolean;
  isRead: boolean;
  createdAt: string;
}

export interface SubBudgetInput {
  name: string;
  category: string;
  limitAmount: number;
}

interface UserRow {
  id: string;
  full_name: string;
  email: string;
  email_verified: number;
  account_status: string;
}

interface ProfileRow {
  user_id: string;
  enabled: number;
  role: string;
  family_name: string;
  in_app_alerts_enabled: number;
  email_alerts_enabled: number;
}

interface LinkRow {
  id: string;
  parent_user_id: string;
  child_user_id: string;
  relationship: string;
  status: string;
  monthly_budget: number;
  alert_in_app: number;
  alert_email: number;
  verified_at: string;
}

interface InviteRow {
  id: string;
  parent_user_id: string;
  child_user_id: string;
  child_email: string;
  relationship: string;
  otp_hash: string;
  attempt_count: number;
  max_attempts: number;
  created_at: string;
  expires_at: string;
  resend_available_at: string;
  verified_at: string | null;
  invalidated_at: string | null;
}

interface SubBudgetRow {
  id: string;
  link_id: string;
  name: string;
  category: string;
  limit_amount: number;
}

interface AlertRow {
  id: string;
  recipient_user_id: string;
  link_id: string | null;
  child_user_id: string | null;
  alert_type: string;
  scope_key: string;
  title: string;
  message: string;
  spent_amount: number | null;
  limit_amount: number | null;
  category: string | null;
  email_sent: number;
  is_read: number;
  created_at: string;
}

interface TopUpRequestRow {
  id: string;
  link_id: string;
  parent_user_id: string;
  child_user_id: string;
  sub_budget_id: string | null;
  target_label: string;
  requested_amount: number;
  reason: string;
  status: string;
  response_note: string | null;
  decided_at: string | null;
  created_at: string;
}

const MAX_CHILDREN_PER_ADMIN = 10;
const LINK_OTP_PURPOSE = 'parental_link_otp';
const LINK_OTP_TTL_SECONDS = 600; // 10 minutes
const ALERT_RETENTION_MS = 7 * 24 * 60 * 60 * 1000; // Max 1 week notification history

export class ParentalService {
  private readonly now: () => number;

  constructor(
    private readonly config: AppConfig,
    private readonly database: AuthDatabase,
    private readonly emailService: EmailService,
    private readonly financeService: FinanceService,
    clock?: () => number,
  ) {
    this.now = clock ?? (() => Date.now());
  }

  private currentMonthKey(): string {
    const dt = new Date(this.now());
    return `${dt.getFullYear()}-${String(dt.getMonth() + 1).padStart(2, '0')}`;
  }

  private normalizeMonth(monthInput?: string): string {
    if (monthInput && /^\d{4}-\d{2}$/.test(monthInput)) {
      return monthInput;
    }
    return this.currentMonthKey();
  }

  private ensureProfileRow(userId: string): ProfileRow {
    const existing = this.database.db
      .prepare('SELECT * FROM parental_profiles WHERE user_id = ?')
      .get(userId) as unknown as ProfileRow | undefined;
    if (existing) return existing;

    const nowIso = new Date(this.now()).toISOString();
    this.database.db
      .prepare(
        `INSERT INTO parental_profiles
          (user_id, enabled, role, family_name, in_app_alerts_enabled, email_alerts_enabled, updated_at)
         VALUES (?, 0, 'none', 'My Family', 1, 1, ?)`,
      )
      .run(userId, nowIso);

    return {
      user_id: userId,
      enabled: 0,
      role: 'none',
      family_name: 'My Family',
      in_app_alerts_enabled: 1,
      email_alerts_enabled: 1,
    };
  }

  private toProfileDto(row: ProfileRow): ParentalProfileDto {
    return {
      enabled: row.enabled === 1,
      role: (row.role as ParentalRole) || 'none',
      familyName: row.family_name || 'My Family',
      inAppAlertsEnabled: row.in_app_alerts_enabled === 1,
      emailAlertsEnabled: row.email_alerts_enabled === 1,
    };
  }

  private getUserById(userId: string): UserRow | undefined {
    return this.database.db
      .prepare(
        'SELECT id, full_name, email, email_verified, account_status FROM users WHERE id = ?',
      )
      .get(userId) as unknown as UserRow | undefined;
  }

  private getChildExpenseStats(childUserId: string, month: string): {
    totalSpent: number;
    byCategory: Map<string, number>;
    categoryBreakdown: CategorySpendSummaryDto[];
  } {
    const txs = this.financeService.listTransactions(childUserId, {
      month,
      type: 'expense',
      limit: 500,
    });
    const rollups = this.financeService
      .getMonthlyCategoryRollups(childUserId, month)
      .filter((r) => r.type === 'expense');

    let totalSpent = 0;
    const byCategory = new Map<string, number>();
    const displayMap = new Map<
      string,
      { label: string; amount: number; count: number }
    >();
    for (const tx of txs) {
      totalSpent += tx.amount;
      const key = tx.category.trim().toLowerCase();
      byCategory.set(key, (byCategory.get(key) ?? 0) + tx.amount);
      const prev = displayMap.get(key);
      if (prev) {
        prev.amount += tx.amount;
        prev.count += 1;
      } else {
        displayMap.set(key, {
          label: tx.category.trim(),
          amount: tx.amount,
          count: 1,
        });
      }
    }
    for (const r of rollups) {
      totalSpent += r.amount;
      const key = r.category.trim().toLowerCase();
      byCategory.set(key, (byCategory.get(key) ?? 0) + r.amount);
      const prev = displayMap.get(key);
      if (prev) {
        prev.amount += r.amount;
        prev.count += r.transactionCount;
      } else {
        displayMap.set(key, {
          label: r.category.trim(),
          amount: r.amount,
          count: r.transactionCount,
        });
      }
    }

    // Deduct received (settled) split shares — pending splits do NOT reduce spent
    const settledSplits = this.financeService.getSettledSplitDeductions(
      childUserId,
      month,
    );
    if (settledSplits.totalDeducted > 0) {
      totalSpent = Math.max(0, totalSpent - settledSplits.totalDeducted);
      for (const [key, deduct] of settledSplits.byCategoryLower.entries()) {
        if (byCategory.has(key)) {
          byCategory.set(key, Math.max(0, (byCategory.get(key) ?? 0) - deduct));
        }
        const disp = displayMap.get(key);
        if (disp) {
          disp.amount = Math.max(0, disp.amount - deduct);
          if (disp.amount <= 0.001) {
            displayMap.delete(key);
          }
        }
      }
    }

    const roundedTotal = Math.round(totalSpent * 100) / 100;
    const categoryBreakdown: CategorySpendSummaryDto[] = Array.from(
      displayMap.values(),
    )
      .sort((a, b) => b.amount - a.amount)
      .map((entry) => ({
        category: entry.label,
        amount: Math.round(entry.amount * 100) / 100,
        percentage:
          roundedTotal > 0
            ? Math.round((entry.amount / roundedTotal) * 100)
            : 0,
        transactionCount: entry.count,
      }));

    return {
      totalSpent: roundedTotal,
      byCategory,
      categoryBreakdown,
    };
  }

  private buildSubBudgetsProgress(
    linkId: string,
    byCategory: Map<string, number>,
  ): {
    subBudgets: SubBudgetProgressDto[];
    totalSubAllocated: number;
  } {
    const rows = this.database.db
      .prepare(
        'SELECT id, link_id, name, category, limit_amount FROM family_sub_budgets WHERE link_id = ? ORDER BY created_at ASC',
      )
      .all(linkId) as unknown as SubBudgetRow[];

    let totalSubAllocated = 0;
    const subBudgets: SubBudgetProgressDto[] = rows.map((row) => {
      totalSubAllocated += row.limit_amount;
      const spent =
        Math.round((byCategory.get(row.category.trim().toLowerCase()) ?? 0) * 100) /
        100;
      const limit = Math.round(row.limit_amount * 100) / 100;
      const remaining = Math.max(0, Math.round((limit - spent) * 100) / 100);
      const usedPercent =
        limit > 0 ? Math.min(999, Math.round((spent / limit) * 100)) : 0;
      return {
        id: row.id,
        name: row.name,
        category: row.category,
        limitAmount: limit,
        spentAmount: spent,
        remainingAmount: remaining,
        usedPercent,
        isCrossed: limit > 0 && spent > limit,
      };
    });

    return {
      subBudgets,
      totalSubAllocated: Math.round(totalSubAllocated * 100) / 100,
    };
  }

  /**
   * Self-healing safeguard: guarantees that if a Parent Admin has Parental
   * Control turned OFF (enabled = 0), none of their children remain trapped
   * in an active link or locked role.
   */
  private releaseLinksForDisabledParents(): void {
    const stale = this.database.db
      .prepare(
        `SELECT fl.id, fl.child_user_id
         FROM family_links fl
         JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.status = 'active' AND pp.enabled = 0`,
      )
      .all() as unknown as Array<{ id: string; child_user_id: string }>;

    if (stale.length === 0) return;

    const nowIso = new Date(this.now()).toISOString();
    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      for (const row of stale) {
        this.database.db
          .prepare(
            `UPDATE family_links SET status = 'revoked', updated_at = ? WHERE id = ?`,
          )
          .run(nowIso, row.id);
        this.database.db
          .prepare(
            `UPDATE parental_profiles SET enabled = 0, role = 'none', updated_at = ? WHERE user_id = ?`,
          )
          .run(nowIso, row.child_user_id);
      }
      this.database.db.exec('COMMIT');
    } catch {
      this.database.db.exec('ROLLBACK');
    }
  }

  public getOverview(userId: string, monthInput?: string): ParentalOverviewDto {
    this.releaseLinksForDisabledParents();
    const month = this.normalizeMonth(monthInput);
    const profileRow = this.ensureProfileRow(userId);
    const nowMs = this.now();
    const nowIso = new Date(nowMs).toISOString();

    // 1. Active children under this user (Parent Admin view)
    const childLinks = this.database.db
      .prepare(
        `SELECT * FROM family_links
         WHERE parent_user_id = ? AND status = 'active'
         ORDER BY created_at ASC`,
      )
      .all(userId) as unknown as LinkRow[];

    let totalAllocatedBudget = 0;
    let totalFamilySpent = 0;
    let overspentMembersCount = 0;

    const children: ChildNodeDto[] = [];
    for (const link of childLinks) {
      const childUser = this.getUserById(link.child_user_id);
      if (!childUser) continue;
      const stats = this.getChildExpenseStats(link.child_user_id, month);
      const { subBudgets, totalSubAllocated } = this.buildSubBudgetsProgress(
        link.id,
        stats.byCategory,
      );

      const monthlyBudget = Math.round(link.monthly_budget * 100) / 100;
      const remainingBudget = Math.max(
        0,
        Math.round((monthlyBudget - stats.totalSpent) * 100) / 100,
      );
      const usedPercent =
        monthlyBudget > 0
          ? Math.min(999, Math.round((stats.totalSpent / monthlyBudget) * 100))
          : 0;
      const isOverallCrossed =
        monthlyBudget > 0 && stats.totalSpent > monthlyBudget;
      const anySubCrossed = subBudgets.some((s) => s.isCrossed);

      totalAllocatedBudget += monthlyBudget;
      totalFamilySpent += stats.totalSpent;
      if (isOverallCrossed || anySubCrossed) {
        overspentMembersCount++;
      }

      children.push({
        linkId: link.id,
        childUserId: childUser.id,
        childName: childUser.full_name,
        childEmail: childUser.email,
        relationship: link.relationship,
        verifiedAt: link.verified_at,
        monthlyBudget,
        totalSpent: stats.totalSpent,
        remainingBudget,
        usedPercent,
        isOverallCrossed,
        alertInApp: link.alert_in_app === 1,
        alertEmail: link.alert_email === 1,
        totalSubAllocated,
        unallocatedBudget: Math.max(
          0,
          Math.round((monthlyBudget - totalSubAllocated) * 100) / 100,
        ),
        subBudgets,
        categoryBreakdown: stats.categoryBreakdown,
      });
    }

    const familySummary: FamilySummaryDto = {
      totalAllocatedBudget: Math.round(totalAllocatedBudget * 100) / 100,
      totalSpent: Math.round(totalFamilySpent * 100) / 100,
      remainingBudget: Math.max(
        0,
        Math.round((totalAllocatedBudget - totalFamilySpent) * 100) / 100,
      ),
      usedPercent:
        totalAllocatedBudget > 0
          ? Math.min(
              999,
              Math.round((totalFamilySpent / totalAllocatedBudget) * 100),
            )
          : 0,
      totalMembers: children.length,
      overspentMembersCount,
    };

    // 2. Pending OTP invites sent by this parent
    const sentInvitesRows = this.database.db
      .prepare(
        `SELECT * FROM family_link_invites
         WHERE parent_user_id = ?
           AND verified_at IS NULL
           AND invalidated_at IS NULL
           AND expires_at > ?
         ORDER BY created_at DESC`,
      )
      .all(userId, nowIso) as unknown as InviteRow[];

    const pendingInvitesSent: PendingInviteDto[] = sentInvitesRows
      .map((inv) => {
        const child = this.getUserById(inv.child_user_id);
        if (!child) return null;
        const cooldownMs = new Date(inv.resend_available_at).getTime() - nowMs;
        return {
          inviteId: inv.id,
          otherPartyName: child.full_name,
          otherPartyEmail: child.email,
          otherPartyEmailMasked: maskEmail(child.email),
          relationship: inv.relationship,
          expiresAt: inv.expires_at,
          resendCooldownSeconds: Math.max(0, Math.ceil(cooldownMs / 1000)),
        };
      })
      .filter((x): x is PendingInviteDto => x !== null);

    // 3. Active supervision if THIS user is a child node (ONLY while parent has Parental Control ON)
    const myAdminLink = this.database.db
      .prepare(
        `SELECT fl.* FROM family_links fl
         LEFT JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.child_user_id = ? AND fl.status = 'active' AND COALESCE(pp.enabled, 1) = 1
         LIMIT 1`,
      )
      .get(userId) as unknown as LinkRow | undefined;

    let childSupervision: ChildSupervisionDto | null = null;
    if (myAdminLink) {
      const parentUser = this.getUserById(myAdminLink.parent_user_id);
      if (parentUser) {
        const stats = this.getChildExpenseStats(userId, month);
        const { subBudgets, totalSubAllocated } = this.buildSubBudgetsProgress(
          myAdminLink.id,
          stats.byCategory,
        );
        const monthlyBudget = Math.round(myAdminLink.monthly_budget * 100) / 100;
        childSupervision = {
          linkId: myAdminLink.id,
          parentUserId: parentUser.id,
          parentName: parentUser.full_name,
          parentEmail: parentUser.email,
          relationship: myAdminLink.relationship,
          verifiedAt: myAdminLink.verified_at,
          monthlyBudget,
          totalSpent: stats.totalSpent,
          remainingBudget: Math.max(
            0,
            Math.round((monthlyBudget - stats.totalSpent) * 100) / 100,
          ),
          usedPercent:
            monthlyBudget > 0
              ? Math.min(999, Math.round((stats.totalSpent / monthlyBudget) * 100))
              : 0,
          isOverallCrossed:
            monthlyBudget > 0 && stats.totalSpent > monthlyBudget,
          alertInApp: myAdminLink.alert_in_app === 1,
          alertEmail: myAdminLink.alert_email === 1,
          totalSubAllocated,
          unallocatedBudget: Math.max(
            0,
            Math.round((monthlyBudget - totalSubAllocated) * 100) / 100,
          ),
          subBudgets,
        };
      }
    }

    // 4. Pending OTP invites received by this user (as Child)
    const receivedInvitesRows = this.database.db
      .prepare(
        `SELECT * FROM family_link_invites
         WHERE child_user_id = ?
           AND verified_at IS NULL
           AND invalidated_at IS NULL
           AND expires_at > ?
         ORDER BY created_at DESC`,
      )
      .all(userId, nowIso) as unknown as InviteRow[];

    const pendingInvitesReceived: PendingInviteDto[] = receivedInvitesRows
      .map((inv) => {
        const parent = this.getUserById(inv.parent_user_id);
        if (!parent) return null;
        return {
          inviteId: inv.id,
          otherPartyName: parent.full_name,
          otherPartyEmail: parent.email,
          otherPartyEmailMasked: maskEmail(parent.email),
          relationship: inv.relationship,
          expiresAt: inv.expires_at,
          resendCooldownSeconds: 0,
        };
      })
      .filter((x): x is PendingInviteDto => x !== null);

    // 5. Top-up requests (as Parent Admin OR as Child Node)
    const topUpRequests = this.listTopUpRequests(userId);

    // 6. Unread alerts count (strictly within the last 7 days)
    this.pruneExpiredAlerts(userId);
    const unreadRow = this.database.db
      .prepare(
        'SELECT COUNT(*) as cnt FROM parental_alerts WHERE recipient_user_id = ? AND is_read = 0',
      )
      .get(userId) as unknown as { cnt: number };

    return {
      month,
      profile: this.toProfileDto(profileRow),
      familySummary,
      children,
      pendingInvitesSent,
      childSupervision,
      pendingInvitesReceived,
      topUpRequests,
      unreadAlertsCount: unreadRow?.cnt ?? 0,
    };
  }

  public updateSettings(
    userId: string,
    input: {
      enabled?: boolean;
      role?: ParentalRole;
      familyName?: string;
      inAppAlertsEnabled?: boolean;
      emailAlertsEnabled?: boolean;
    },
  ): ParentalProfileDto {
    this.releaseLinksForDisabledParents();
    const current = this.ensureProfileRow(userId);
    const nextEnabled =
      input.enabled !== undefined ? (input.enabled ? 1 : 0) : current.enabled;
    let nextRole = (input.role ?? current.role) as ParentalRole;

    // Rule 1: Linked children CANNOT disable Parental Control or leave/switch away from Child mode
    const isLinkedChild = this.database.db
      .prepare(
        `SELECT fl.id FROM family_links fl
         LEFT JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.child_user_id = ? AND fl.status = 'active' AND COALESCE(pp.enabled, 1) = 1
         LIMIT 1`,
      )
      .get(userId);

    if (isLinkedChild) {
      if (input.enabled === false) {
        throw new AppError(
          403,
          'CHILD_CANNOT_DISABLE_PARENTAL',
          'Parental Control is managed by your Parent Admin and cannot be turned off.',
        );
      }
      if (input.role !== undefined && input.role !== 'child') {
        throw new AppError(
          403,
          'CHILD_CANNOT_CHANGE_ROLE',
          'Only your Parent Admin can remove you before changing your account role.',
        );
      }
    }

    if (nextEnabled === 1 && nextRole === 'none') {
      // Preserve or default to parent when toggled ON for the first time
      nextRole = 'parent';
    }

    // Enforce strict One-Admin -> Many-Child-Nodes hierarchy
    if (nextRole === 'child') {
      const hasChildren = this.database.db
        .prepare(
          `SELECT id FROM family_links WHERE parent_user_id = ? AND status = 'active' LIMIT 1`,
        )
        .get(userId);
      if (hasChildren) {
        throw new AppError(
          409,
          'ROLE_CONFLICT_ADMIN_HAS_CHILDREN',
          'You currently supervise linked family members. Remove them before switching to Child mode.',
        );
      }
    }

    const nextFamilyName =
      input.familyName && input.familyName.trim().length > 0
        ? input.familyName.trim().slice(0, 60)
        : current.family_name;
    const nextInApp =
      input.inAppAlertsEnabled !== undefined
        ? input.inAppAlertsEnabled
          ? 1
          : 0
        : current.in_app_alerts_enabled;
    const nextEmail =
      input.emailAlertsEnabled !== undefined
        ? input.emailAlertsEnabled
          ? 1
          : 0
        : current.email_alerts_enabled;
    const nowIso = new Date(this.now()).toISOString();

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      this.database.db
        .prepare(
          `UPDATE parental_profiles
           SET enabled = ?, role = ?, family_name = ?, in_app_alerts_enabled = ?, email_alerts_enabled = ?, updated_at = ?
           WHERE user_id = ?`,
        )
        .run(
          nextEnabled,
          nextRole,
          nextFamilyName,
          nextInApp,
          nextEmail,
          nowIso,
          userId,
        );

      // Issue 2: When a Parent Admin turns OFF Parental Control, release ALL
      // linked children immediately so they can freely manage & set their own budgets.
      if (input.enabled === false) {
        const parentUser = this.getUserById(userId);
        const activeChildren = this.database.db
          .prepare(
            `SELECT id, child_user_id FROM family_links
             WHERE parent_user_id = ? AND status = 'active'`,
          )
          .all(userId) as unknown as Array<{
          id: string;
          child_user_id: string;
        }>;

        if (activeChildren.length > 0) {
          this.database.db
            .prepare(
              `UPDATE family_links
               SET status = 'revoked', updated_at = ?
               WHERE parent_user_id = ? AND status = 'active'`,
            )
            .run(nowIso, userId);

          for (const link of activeChildren) {
            this.database.db
              .prepare(
                `UPDATE parental_profiles
                 SET enabled = 0, role = 'none', updated_at = ?
                 WHERE user_id = ?`,
              )
              .run(nowIso, link.child_user_id);

            this.insertAlert({
              recipientUserId: link.child_user_id,
              linkId: link.id,
              childUserId: link.child_user_id,
              alertType: 'link_released',
              scopeKey: `release:${link.id}:${nowIso}`,
              title: 'Parental Control Turned Off',
              message: `${parentUser?.full_name ?? 'Your Parent Admin'} turned off Parental Control. You have been released and can now set your own monthly budget.`,
              spentAmount: null,
              limitAmount: null,
              category: null,
              emailSent: false,
            });
          }
        }

        // Also cancel any pending unverified invites sent by this parent
        this.database.db
          .prepare(
            `UPDATE family_link_invites
             SET invalidated_at = ?
             WHERE parent_user_id = ? AND verified_at IS NULL AND invalidated_at IS NULL`,
          )
          .run(nowIso, userId);
      }

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    return this.toProfileDto(this.ensureProfileRow(userId));
  }

  public async requestChildLinkOtp(
    parentUserId: string,
    input: { childEmail: string; relationship?: string },
  ): Promise<{
    inviteId: string;
    childName: string;
    childEmailMasked: string;
    relationship: string;
    expiresInSeconds: number;
    resendCooldownSeconds: number;
  }> {
    const parentUser = this.getUserById(parentUserId);
    if (!parentUser) {
      throw new AppError(404, 'USER_NOT_FOUND', 'Account not found.');
    }

    // Ensure parent is not currently linked as a child node
    const parentIsChild = this.database.db
      .prepare(
        `SELECT id FROM family_links WHERE child_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(parentUserId);
    if (parentIsChild) {
      throw new AppError(
        409,
        'ROLE_CONFLICT_LINKED_CHILD',
        'A linked Child account cannot add other children. Only a Family Admin (Parent) can link members.',
      );
    }

    // Ensure parental profile is enabled as 'parent'
    this.updateSettings(parentUserId, { enabled: true, role: 'parent' });

    const normalizedEmail = input.childEmail.trim().toLowerCase();
    if (normalizedEmail === parentUser.email.trim().toLowerCase()) {
      throw new AppError(
        400,
        'CANNOT_LINK_SELF',
        'You cannot link your own email as a child node. Enter your child or family member’s KharchaaBook email.',
      );
    }

    const childUser = this.database.db
      .prepare(
        `SELECT id, full_name, email, email_verified, account_status
         FROM users WHERE LOWER(email) = ? LIMIT 1`,
      )
      .get(normalizedEmail) as unknown as UserRow | undefined;

    if (!childUser || childUser.email_verified !== 1 || childUser.account_status !== 'active') {
      throw new AppError(
        404,
        'CHILD_ACCOUNT_NOT_FOUND',
        'No verified KharchaaBook account found with this email. Ask them to sign up on KharchaaBook first.',
      );
    }

    // Check max children cap
    const countRow = this.database.db
      .prepare(
        `SELECT COUNT(*) as cnt FROM family_links WHERE parent_user_id = ? AND status = 'active'`,
      )
      .get(parentUserId) as unknown as { cnt: number };
    if ((countRow?.cnt ?? 0) >= MAX_CHILDREN_PER_ADMIN) {
      throw new AppError(
        400,
        'MAX_FAMILY_MEMBERS_REACHED',
        `You can link up to ${MAX_CHILDREN_PER_ADMIN} child/family nodes under one admin account.`,
      );
    }

    // Check if child is already linked to this parent or another admin
    const existingLink = this.database.db
      .prepare(
        `SELECT parent_user_id FROM family_links WHERE child_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(childUser.id) as unknown as { parent_user_id: string } | undefined;

    if (existingLink) {
      if (existingLink.parent_user_id === parentUserId) {
        throw new AppError(
          409,
          'CHILD_ALREADY_LINKED',
          `${childUser.full_name} is already linked to your family.`,
        );
      }
      throw new AppError(
        409,
        'CHILD_LINKED_TO_OTHER_ADMIN',
        'This account is already supervised by another Family Admin.',
      );
    }

    // Ensure child is not themselves an admin with active children (keeps tree strictly 1 admin -> child nodes)
    const childIsAdmin = this.database.db
      .prepare(
        `SELECT id FROM family_links WHERE parent_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(childUser.id);
    if (childIsAdmin) {
      throw new AppError(
        409,
        'TARGET_IS_FAMILY_ADMIN',
        'This account is already a Family Admin managing other members and cannot be linked as a child node.',
      );
    }

    // Enforce 60-second resend cooldown per (parent, child)
    const nowMs = this.now();
    const nowIso = new Date(nowMs).toISOString();
    const latestInvite = this.database.db
      .prepare(
        `SELECT resend_available_at FROM family_link_invites
         WHERE parent_user_id = ? AND child_user_id = ? AND verified_at IS NULL AND invalidated_at IS NULL
         ORDER BY created_at DESC LIMIT 1`,
      )
      .get(parentUserId, childUser.id) as unknown as
      | { resend_available_at: string }
      | undefined;

    if (latestInvite) {
      const waitMs = new Date(latestInvite.resend_available_at).getTime() - nowMs;
      if (waitMs > 0) {
        const waitSec = Math.ceil(waitMs / 1000);
        throw new AppError(
          429,
          'OTP_COOLDOWN_ACTIVE',
          `Please wait ${waitSec}s before sending another verification code to ${childUser.full_name}.`,
        );
      }
    }

    // Invalidate older pending invites for same pair
    this.database.db
      .prepare(
        `UPDATE family_link_invites
         SET invalidated_at = ?
         WHERE parent_user_id = ? AND child_user_id = ? AND verified_at IS NULL AND invalidated_at IS NULL`,
      )
      .run(nowIso, parentUserId, childUser.id);

    const inviteId = generateId();
    const otp = generateSecureSixDigitOtp();
    const otpHash = hashOtpVerifier(
      otp,
      inviteId,
      childUser.email,
      LINK_OTP_PURPOSE,
      this.config.otpHmacSecret,
    );
    const relationship =
      input.relationship && input.relationship.trim().length > 0
        ? input.relationship.trim().slice(0, 32)
        : 'Child';
    const expiresAt = new Date(nowMs + LINK_OTP_TTL_SECONDS * 1000).toISOString();
    const resendCooldown = this.config.otpResendCooldownSeconds;
    const resendAvailableAt = new Date(nowMs + resendCooldown * 1000).toISOString();

    this.database.db
      .prepare(
        `INSERT INTO family_link_invites
          (id, parent_user_id, child_user_id, child_email, relationship, otp_hash, attempt_count, max_attempts, created_at, expires_at, resend_available_at)
         VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?)`,
      )
      .run(
        inviteId,
        parentUserId,
        childUser.id,
        childUser.email,
        relationship,
        otpHash,
        this.config.otpMaxAttempts,
        nowIso,
        expiresAt,
        resendAvailableAt,
      );

    // Send real email from official KharchaaBook Gmail to the child
    try {
      await this.emailService.send({
        emailType: 'parental_link_otp',
        to: childUser.email,
        rendered: buildParentalLinkOtpEmail({
          childName: childUser.full_name,
          parentName: parentUser.full_name,
          parentEmail: parentUser.email,
          relationship,
          otp,
          expiresMinutes: Math.round(LINK_OTP_TTL_SECONDS / 60),
          supportEmail: this.config.email.supportEmail,
        }),
      });
    } catch (err) {
      // Invalidate invite if email failed so user isn't stuck
      this.database.db
        .prepare('UPDATE family_link_invites SET invalidated_at = ? WHERE id = ?')
        .run(new Date(this.now()).toISOString(), inviteId);
      throw err;
    }

    return {
      inviteId,
      childName: childUser.full_name,
      childEmailMasked: maskEmail(childUser.email),
      relationship,
      expiresInSeconds: LINK_OTP_TTL_SECONDS,
      resendCooldownSeconds: resendCooldown,
    };
  }

  public verifyChildLinkOtp(
    parentUserId: string,
    input: { inviteId: string; otp: string },
  ): { linkId: string; childName: string; childEmail: string; relationship: string } {
    const invite = this.database.db
      .prepare(
        `SELECT * FROM family_link_invites
         WHERE id = ? AND parent_user_id = ? LIMIT 1`,
      )
      .get(input.inviteId, parentUserId) as unknown as InviteRow | undefined;

    if (!invite || invite.invalidated_at) {
      throw new AppError(
        400,
        'INVITE_INVALID',
        'This linking invitation is no longer valid. Please send a new OTP.',
      );
    }
    if (invite.verified_at) {
      throw new AppError(
        409,
        'INVITE_ALREADY_VERIFIED',
        'This child account is already verified and linked.',
      );
    }

    const nowMs = this.now();
    const nowIso = new Date(nowMs).toISOString();
    if (new Date(invite.expires_at).getTime() <= nowMs) {
      this.database.db
        .prepare('UPDATE family_link_invites SET invalidated_at = ? WHERE id = ?')
        .run(nowIso, invite.id);
      throw new AppError(
        400,
        'OTP_EXPIRED',
        'Verification code has expired. Please send a fresh OTP to the child.',
      );
    }

    if (invite.attempt_count >= invite.max_attempts) {
      this.database.db
        .prepare('UPDATE family_link_invites SET invalidated_at = ? WHERE id = ?')
        .run(nowIso, invite.id);
      throw new AppError(
        429,
        'OTP_MAX_ATTEMPTS',
        'Too many incorrect attempts. Please request a new verification code.',
      );
    }

    const expectedHash = hashOtpVerifier(
      input.otp.trim(),
      invite.id,
      invite.child_email,
      LINK_OTP_PURPOSE,
      this.config.otpHmacSecret,
    );

    if (!timingSafeEqualHex(expectedHash, invite.otp_hash)) {
      const nextAttempts = invite.attempt_count + 1;
      const remaining = Math.max(0, invite.max_attempts - nextAttempts);
      this.database.db
        .prepare('UPDATE family_link_invites SET attempt_count = ? WHERE id = ?')
        .run(nextAttempts, invite.id);
      throw new AppError(
        400,
        'OTP_INCORRECT',
        remaining > 0
          ? `Incorrect OTP. ${remaining} attempt${remaining === 1 ? '' : 's'} left.`
          : 'Too many incorrect attempts. Please request a new OTP.',
      );
    }

    // Re-verify child isn't linked to someone else while invite was pending
    const raceLink = this.database.db
      .prepare(
        `SELECT id FROM family_links WHERE child_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(invite.child_user_id);
    if (raceLink) {
      throw new AppError(
        409,
        'CHILD_ALREADY_LINKED',
        'This account is already linked to a Family Admin.',
      );
    }

    const parentUser = this.getUserById(parentUserId);
    const childUser = this.getUserById(invite.child_user_id);
    if (!parentUser || !childUser) {
      throw new AppError(404, 'USER_NOT_FOUND', 'Account no longer exists.');
    }

    const linkId = generateId();

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      this.database.db
        .prepare('UPDATE family_link_invites SET verified_at = ? WHERE id = ?')
        .run(nowIso, invite.id);

      this.database.db
        .prepare(
          `INSERT INTO family_links
            (id, parent_user_id, child_user_id, relationship, status, monthly_budget, alert_in_app, alert_email, verified_at, created_at, updated_at)
           VALUES (?, ?, ?, ?, 'active', 5000, 1, 1, ?, ?, ?)`,
        )
        .run(
          linkId,
          parentUserId,
          invite.child_user_id,
          invite.relationship,
          nowIso,
          nowIso,
          nowIso,
        );

      // Automatically activate Child role on the child's parental profile
      this.database.db
        .prepare(
          `INSERT INTO parental_profiles
            (user_id, enabled, role, family_name, in_app_alerts_enabled, email_alerts_enabled, updated_at)
           VALUES (?, 1, 'child', 'My Family', 1, 1, ?)
           ON CONFLICT(user_id) DO UPDATE SET enabled = 1, role = 'child', updated_at = excluded.updated_at`,
        )
        .run(invite.child_user_id, nowIso);

      // In-app confirmation notifications for both Parent & Child
      this.insertAlert({
        recipientUserId: parentUserId,
        linkId,
        childUserId: childUser.id,
        alertType: 'link_verified',
        scopeKey: `link:${linkId}:parent`,
        title: `${childUser.full_name} linked to your family`,
        message: `${childUser.full_name} (${invite.relationship}) verified via OTP. You can now set their monthly limit and divide it into sub-budgets.`,
        spentAmount: null,
        limitAmount: 5000,
        category: null,
        emailSent: false,
      });

      this.insertAlert({
        recipientUserId: childUser.id,
        linkId,
        childUserId: childUser.id,
        alertType: 'link_verified',
        scopeKey: `link:${linkId}:child`,
        title: `Linked with ${parentUser.full_name}`,
        message: `Your account is now supervised by ${parentUser.full_name} (${invite.relationship}). Check Parental & Family in Profile to track your budgets.`,
        spentAmount: null,
        limitAmount: 5000,
        category: null,
        emailSent: false,
      });

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    return {
      linkId,
      childName: childUser.full_name,
      childEmail: childUser.email,
      relationship: invite.relationship,
    };
  }

  public cancelInvite(userId: string, inviteId: string): void {
    const nowIso = new Date(this.now()).toISOString();
    const res = this.database.db
      .prepare(
        `UPDATE family_link_invites
         SET invalidated_at = ?
         WHERE id = ? AND (parent_user_id = ? OR child_user_id = ?) AND verified_at IS NULL`,
      )
      .run(nowIso, inviteId, userId, userId);

    if (res.changes === 0) {
      throw new AppError(404, 'INVITE_NOT_FOUND', 'Pending invite not found.');
    }
  }

  public unlinkMember(userId: string, linkId: string): void {
    const existing = this.database.db
      .prepare(
        `SELECT parent_user_id, child_user_id FROM family_links WHERE id = ? AND status = 'active' LIMIT 1`,
      )
      .get(linkId) as
      | { parent_user_id: string; child_user_id: string }
      | undefined;

    if (!existing) {
      throw new AppError(404, 'LINK_NOT_FOUND', 'Active family link not found.');
    }

    // Rule 1: ONLY the Parent Admin can remove a child; children cannot remove themselves or leave.
    if (existing.parent_user_id !== userId) {
      throw new AppError(
        403,
        'ONLY_PARENT_CAN_REMOVE',
        'Only your Parent (Family Admin) can remove you from family supervision.',
      );
    }

    const nowIso = new Date(this.now()).toISOString();
    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      this.database.db
        .prepare(
          `UPDATE family_links
           SET status = 'revoked', updated_at = ?
           WHERE id = ? AND parent_user_id = ? AND status = 'active'`,
        )
        .run(nowIso, linkId, userId);

      this.database.db
        .prepare(
          `UPDATE parental_profiles
           SET enabled = 0, role = 'none', updated_at = ?
           WHERE user_id = ?`,
        )
        .run(nowIso, existing.child_user_id);

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }
  }

  /**
   * Rule 2: Allows a Parent Admin to record an expense onto a linked child's
   * account. The expense is displayed on the child's Dashboard and locked
   * (`created_by_user_id = parentUserId`) so the child cannot edit or delete it.
   */
  public async addLockedExpenseForChild(
    parentUserId: string,
    linkId: string,
    input: {
      amount: number;
      category: string;
      merchant: string;
      note?: string | null;
      occurredAt?: string;
    },
  ): Promise<ChildNodeDto> {
    const link = this.database.db
      .prepare(
        `SELECT * FROM family_links
         WHERE id = ? AND parent_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(linkId, parentUserId) as unknown as LinkRow | undefined;

    if (!link) {
      throw new AppError(404, 'LINK_NOT_FOUND', 'Linked child node not found.');
    }

    this.financeService.createTransaction(
      link.child_user_id,
      {
        amount: input.amount,
        type: 'expense',
        category: input.category,
        merchant: input.merchant,
        paymentSource: 'Added by Parent',
        captureMethod: 'manual',
        note: input.note ?? null,
        occurredAt: input.occurredAt,
      },
      false,
      parentUserId,
    );

    await this.evaluateOverspendForChild(link.child_user_id);

    const overview = this.getOverview(parentUserId);
    const updated = overview.children.find((c) => c.linkId === linkId);
    if (!updated) {
      throw new AppError(404, 'LINK_NOT_FOUND', 'Linked child node not found.');
    }
    return updated;
  }

  public async updateChildBudgetAndSplits(
    parentUserId: string,
    linkId: string,
    input: {
      monthlyBudget: number;
      relationship?: string;
      alertInApp?: boolean;
      alertEmail?: boolean;
      subBudgets: SubBudgetInput[];
    },
  ): Promise<ChildNodeDto> {
    const link = this.database.db
      .prepare(
        `SELECT * FROM family_links
         WHERE id = ? AND parent_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(linkId, parentUserId) as unknown as LinkRow | undefined;

    if (!link) {
      throw new AppError(404, 'LINK_NOT_FOUND', 'Linked child node not found.');
    }

    const totalSplit = input.subBudgets.reduce((acc, s) => acc + s.limitAmount, 0);
    if (totalSplit > input.monthlyBudget + 0.01) {
      throw new AppError(
        400,
        'SUB_BUDGET_EXCEEDS_TOTAL',
        `Divided budget parts total ₹${Math.round(totalSplit).toLocaleString('en-IN')}, which exceeds the monthly budget of ₹${Math.round(input.monthlyBudget).toLocaleString('en-IN')}.`,
      );
    }

    const nowIso = new Date(this.now()).toISOString();
    const nextRel =
      input.relationship && input.relationship.trim().length > 0
        ? input.relationship.trim().slice(0, 32)
        : link.relationship;
    const nextInApp =
      input.alertInApp !== undefined ? (input.alertInApp ? 1 : 0) : link.alert_in_app;
    const nextEmail =
      input.alertEmail !== undefined ? (input.alertEmail ? 1 : 0) : link.alert_email;

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      this.database.db
        .prepare(
          `UPDATE family_links
           SET monthly_budget = ?, relationship = ?, alert_in_app = ?, alert_email = ?, updated_at = ?
           WHERE id = ?`,
        )
        .run(
          input.monthlyBudget,
          nextRel,
          nextInApp,
          nextEmail,
          nowIso,
          linkId,
        );

      this.database.db
        .prepare('DELETE FROM family_sub_budgets WHERE link_id = ?')
        .run(linkId);

      const insertSub = this.database.db.prepare(
        `INSERT INTO family_sub_budgets (id, link_id, name, category, limit_amount, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      );

      for (const sub of input.subBudgets) {
        insertSub.run(
          generateId(),
          linkId,
          sub.name.trim().slice(0, 50),
          sub.category.trim().slice(0, 50),
          Math.round(sub.limitAmount * 100) / 100,
          nowIso,
          nowIso,
        );
      }

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    // Re-evaluate overspend right away in case existing spend already exceeds the new limits
    await this.evaluateOverspendForChild(link.child_user_id);

    const overview = this.getOverview(parentUserId);
    const updated = overview.children.find((c) => c.linkId === linkId);
    if (!updated) {
      throw new AppError(404, 'LINK_NOT_FOUND', 'Linked child node not found.');
    }
    return updated;
  }

  /**
   * Evaluates whether a child node has crossed either their overall monthly budget
   * or any individual divided sub-budget part. Triggers deduplicated in-app alerts
   * (for both Parent Admin & Child) and official KharchaaBook Gmail alert emails
   * to the Parent Admin.
   */
  public async evaluateOverspendForChild(
    childUserId: string,
    monthInput?: string,
  ): Promise<{ alertsTriggered: number; emailsSent: number }> {
    const link = this.database.db
      .prepare(
        `SELECT * FROM family_links
         WHERE child_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(childUserId) as unknown as LinkRow | undefined;

    if (!link) return { alertsTriggered: 0, emailsSent: 0 };

    const parentProfile = this.ensureProfileRow(link.parent_user_id);
    if (parentProfile.enabled !== 1) {
      return { alertsTriggered: 0, emailsSent: 0 };
    }

    const parentUser = this.getUserById(link.parent_user_id);
    const childUser = this.getUserById(childUserId);
    if (!parentUser || !childUser) return { alertsTriggered: 0, emailsSent: 0 };

    const month = this.normalizeMonth(monthInput);
    const stats = this.getChildExpenseStats(childUserId, month);
    const { subBudgets } = this.buildSubBudgetsProgress(link.id, stats.byCategory);

    const allowInApp =
      link.alert_in_app === 1 && parentProfile.in_app_alerts_enabled === 1;
    const allowEmail =
      link.alert_email === 1 && parentProfile.email_alerts_enabled === 1;

    interface CrossedBreach {
      alertType: 'overall_crossed' | 'sub_budget_crossed';
      scopeKey: string;
      scopeLabel: string;
      spentAmount: number;
      limitAmount: number;
      category: string | null;
    }

    const breaches: CrossedBreach[] = [];

    if (link.monthly_budget > 0 && stats.totalSpent > link.monthly_budget) {
      breaches.push({
        alertType: 'overall_crossed',
        scopeKey: `${month}:overall:${Math.round(link.monthly_budget)}`,
        scopeLabel: 'Overall Monthly Budget',
        spentAmount: stats.totalSpent,
        limitAmount: link.monthly_budget,
        category: null,
      });
    }

    for (const sub of subBudgets) {
      if (sub.isCrossed) {
        breaches.push({
          alertType: 'sub_budget_crossed',
          scopeKey: `${month}:sub:${sub.id}:${Math.round(sub.limitAmount)}`,
          scopeLabel: `${sub.name} (${sub.category})`,
          spentAmount: sub.spentAmount,
          limitAmount: sub.limitAmount,
          category: sub.category,
        });
      }
    }

    let alertsTriggered = 0;
    let emailsSent = 0;

    for (const b of breaches) {
      // Deduplicate per (parent, scopeKey) so we don't spam repeated alerts for the same limit
      const existing = this.database.db
        .prepare(
          `SELECT id FROM parental_alerts
           WHERE recipient_user_id = ? AND scope_key = ? LIMIT 1`,
        )
        .get(parentUser.id, b.scopeKey);
      if (existing) continue;

      let parentEmailSent = false;
      let childEmailSent = false;
      if (allowEmail) {
        // Rule 4 & 5: Send official KharchaaBook Gmail alert to BOTH Parent AND Child
        try {
          await this.emailService.send({
            emailType: 'budget_overspend_alert',
            to: parentUser.email,
            rendered: buildBudgetOverspendEmail({
              parentName: parentUser.full_name,
              childName: childUser.full_name,
              childEmail: childUser.email,
              relationship: link.relationship,
              scopeLabel: b.scopeLabel,
              month,
              spentAmount: b.spentAmount,
              limitAmount: b.limitAmount,
              overallSpent: stats.totalSpent,
              overallLimit: link.monthly_budget,
              supportEmail: this.config.email.supportEmail,
            }),
          });
          parentEmailSent = true;
          emailsSent++;
        } catch {
          parentEmailSent = false;
        }

        try {
          await this.emailService.send({
            emailType: 'budget_overspend_alert',
            to: childUser.email,
            rendered: buildChildBudgetOverspendEmail({
              childName: childUser.full_name,
              parentName: parentUser.full_name,
              scopeLabel: b.scopeLabel,
              month,
              spentAmount: b.spentAmount,
              limitAmount: b.limitAmount,
              overallSpent: stats.totalSpent,
              overallLimit: link.monthly_budget,
              supportEmail: this.config.email.supportEmail,
            }),
          });
          childEmailSent = true;
          emailsSent++;
        } catch {
          childEmailSent = false;
        }
      }

      const spentStr = `₹${Math.round(b.spentAmount).toLocaleString('en-IN')}`;
      const limitStr = `₹${Math.round(b.limitAmount).toLocaleString('en-IN')}`;
      const excessStr = `₹${Math.round(b.spentAmount - b.limitAmount).toLocaleString('en-IN')}`;

      if (allowInApp || parentEmailSent) {
        this.insertAlert({
          recipientUserId: parentUser.id,
          linkId: link.id,
          childUserId: childUser.id,
          alertType: b.alertType,
          scopeKey: b.scopeKey,
          title: `${childUser.full_name} crossed ${b.scopeLabel}`,
          message: `Spent ${spentStr} against ${limitStr} limit (+${excessStr} over)${parentEmailSent ? ' • Email sent to Parent & Child' : ''}.`,
          spentAmount: b.spentAmount,
          limitAmount: b.limitAmount,
          category: b.category,
          emailSent: parentEmailSent,
        });
        alertsTriggered++;
      }

      // Also notify the child in-app so they know immediately
      const childExisting = this.database.db
        .prepare(
          `SELECT id FROM parental_alerts
           WHERE recipient_user_id = ? AND scope_key = ? LIMIT 1`,
        )
        .get(childUser.id, b.scopeKey);
      if (!childExisting) {
        this.insertAlert({
          recipientUserId: childUser.id,
          linkId: link.id,
          childUserId: childUser.id,
          alertType: b.alertType,
          scopeKey: b.scopeKey,
          title: `You crossed your ${b.scopeLabel}`,
          message: `Your spend reached ${spentStr} (limit ${limitStr}). ${parentUser.full_name} has been notified${childEmailSent ? ' & email sent' : ''}.`,
          spentAmount: b.spentAmount,
          limitAmount: b.limitAmount,
          category: b.category,
          emailSent: childEmailSent,
        });
      }
    }

    return { alertsTriggered, emailsSent };
  }

  /**
   * Rule 5: Also checks standalone/personal monthly budgets so whenever ANY user
   * crosses their own monthly budget, an in-app notification & official Gmail
   * alert from kharchaabook@gmail.com are sent automatically.
   */
  public async evaluateAllOverspendsForUser(
    userId: string,
    monthInput?: string,
  ): Promise<{ alertsTriggered: number; emailsSent: number }> {
    const activeChildLink = this.database.db
      .prepare(
        `SELECT id FROM family_links WHERE child_user_id = ? AND status = 'active' LIMIT 1`,
      )
      .get(userId);

    if (activeChildLink) {
      return this.evaluateOverspendForChild(userId, monthInput);
    }

    const user = this.getUserById(userId);
    if (!user) return { alertsTriggered: 0, emailsSent: 0 };

    const month = this.normalizeMonth(monthInput);
    const monthlyBudget = this.financeService.getBudget(userId);
    if (monthlyBudget <= 0) return { alertsTriggered: 0, emailsSent: 0 };

    const stats = this.getChildExpenseStats(userId, month);
    if (stats.totalSpent <= monthlyBudget) {
      return { alertsTriggered: 0, emailsSent: 0 };
    }

    const scopeKey = `${month}:personal:${Math.round(monthlyBudget)}`;
    const existing = this.database.db
      .prepare(
        `SELECT id FROM parental_alerts
         WHERE recipient_user_id = ? AND scope_key = ? LIMIT 1`,
      )
      .get(userId, scopeKey);
    if (existing) return { alertsTriggered: 0, emailsSent: 0 };

    let emailSent = false;
    try {
      await this.emailService.send({
        emailType: 'budget_overspend_alert',
        to: user.email,
        rendered: buildPersonalBudgetOverspendEmail({
          fullName: user.full_name,
          month,
          spentAmount: stats.totalSpent,
          limitAmount: monthlyBudget,
          supportEmail: this.config.email.supportEmail,
        }),
      });
      emailSent = true;
    } catch {
      emailSent = false;
    }

    const spentStr = `₹${Math.round(stats.totalSpent).toLocaleString('en-IN')}`;
    const limitStr = `₹${Math.round(monthlyBudget).toLocaleString('en-IN')}`;
    const excessStr = `₹${Math.round(stats.totalSpent - monthlyBudget).toLocaleString('en-IN')}`;

    this.insertAlert({
      recipientUserId: userId,
      linkId: null,
      childUserId: userId,
      alertType: 'overall_crossed',
      scopeKey,
      title: 'Monthly Budget Crossed',
      message: `Your spending reached ${spentStr} against your ${limitStr} monthly limit (+${excessStr} over)${emailSent ? ' • Email sent' : ''}.`,
      spentAmount: stats.totalSpent,
      limitAmount: monthlyBudget,
      category: null,
      emailSent,
    });

    return { alertsTriggered: 1, emailsSent: emailSent ? 1 : 0 };
  }

  private insertAlert(params: {
    recipientUserId: string;
    linkId: string | null;
    childUserId: string | null;
    alertType: string;
    scopeKey: string;
    title: string;
    message: string;
    spentAmount: number | null;
    limitAmount: number | null;
    category: string | null;
    emailSent: boolean;
  }): void {
    this.pruneExpiredAlerts(params.recipientUserId);
    const nowIso = new Date(this.now()).toISOString();
    this.database.db
      .prepare(
        `INSERT INTO parental_alerts
          (id, recipient_user_id, link_id, child_user_id, alert_type, scope_key, title, message, spent_amount, limit_amount, category, email_sent, is_read, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)`,
      )
      .run(
        generateId(),
        params.recipientUserId,
        params.linkId,
        params.childUserId,
        params.alertType,
        params.scopeKey,
        params.title,
        params.message,
        params.spentAmount,
        params.limitAmount,
        params.category,
        params.emailSent ? 1 : 0,
        nowIso,
      );
  }

  public listTopUpRequests(userId: string): TopUpRequestDto[] {
    const rows = this.database.db
      .prepare(
        `SELECT * FROM budget_topup_requests
         WHERE parent_user_id = ? OR child_user_id = ?
         ORDER BY
           CASE WHEN status = 'pending' THEN 0 ELSE 1 END,
           created_at DESC
         LIMIT 30`,
      )
      .all(userId, userId) as unknown as TopUpRequestRow[];

    return rows.map((r) => {
      const child = this.getUserById(r.child_user_id);
      const parent = this.getUserById(r.parent_user_id);
      return {
        id: r.id,
        linkId: r.link_id,
        parentUserId: r.parent_user_id,
        childUserId: r.child_user_id,
        childName: child?.full_name ?? 'Child',
        parentName: parent?.full_name ?? 'Parent Admin',
        subBudgetId: r.sub_budget_id,
        targetLabel: r.target_label,
        requestedAmount: Math.round(r.requested_amount * 100) / 100,
        reason: r.reason,
        status: r.status as 'pending' | 'approved' | 'declined',
        responseNote: r.response_note,
        decidedAt: r.decided_at,
        createdAt: r.created_at,
      };
    });
  }

  public async createTopUpRequest(
    childUserId: string,
    input: {
      subBudgetId?: string | null;
      requestedAmount: number;
      reason: string;
    },
  ): Promise<TopUpRequestDto> {
    this.releaseLinksForDisabledParents();
    const link = this.database.db
      .prepare(
        `SELECT fl.* FROM family_links fl
         LEFT JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.child_user_id = ? AND fl.status = 'active' AND COALESCE(pp.enabled, 1) = 1
         LIMIT 1`,
      )
      .get(childUserId) as unknown as LinkRow | undefined;

    if (!link) {
      throw new AppError(
        403,
        'NOT_SUPERVISED_CHILD',
        'You must be linked under a Parent Admin to request a budget top-up.',
      );
    }

    const childUser = this.getUserById(childUserId);
    const parentUser = this.getUserById(link.parent_user_id);
    if (!childUser || !parentUser) {
      throw new AppError(404, 'USER_NOT_FOUND', 'Account not found.');
    }

    let subBudgetId: string | null = null;
    let targetLabel = 'Overall Monthly Budget';

    if (input.subBudgetId && input.subBudgetId.trim().length > 0) {
      const sub = this.database.db
        .prepare(
          'SELECT id, name, category FROM family_sub_budgets WHERE id = ? AND link_id = ? LIMIT 1',
        )
        .get(input.subBudgetId.trim(), link.id) as unknown as
        | { id: string; name: string; category: string }
        | undefined;
      if (!sub) {
        throw new AppError(
          404,
          'SUB_BUDGET_NOT_FOUND',
          'Selected sub-budget was not found.',
        );
      }
      subBudgetId = sub.id;
      targetLabel = `${sub.name} (${sub.category})`;
    }

    const id = generateId();
    const nowIso = new Date(this.now()).toISOString();
    const amount = Math.round(input.requestedAmount * 100) / 100;
    const reason = input.reason.trim().slice(0, 240);

    this.database.db
      .prepare(
        `INSERT INTO budget_topup_requests
          (id, link_id, parent_user_id, child_user_id, sub_budget_id, target_label, requested_amount, reason, status, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?, ?)`,
      )
      .run(
        id,
        link.id,
        link.parent_user_id,
        childUserId,
        subBudgetId,
        targetLabel,
        amount,
        reason,
        nowIso,
        nowIso,
      );

    let emailSent = false;
    try {
      await this.emailService.send({
        emailType: 'topup_request',
        to: parentUser.email,
        rendered: buildTopUpRequestEmail({
          parentName: parentUser.full_name,
          childName: childUser.full_name,
          targetLabel,
          requestedAmount: amount,
          reason,
          supportEmail: this.config.email.supportEmail,
        }),
      });
      emailSent = true;
    } catch {
      emailSent = false;
    }

    const amtStr = `₹${Math.round(amount).toLocaleString('en-IN')}`;
    this.insertAlert({
      recipientUserId: parentUser.id,
      linkId: link.id,
      childUserId: childUser.id,
      alertType: 'topup_requested',
      scopeKey: `topup_req:${id}`,
      title: `Top-Up Request: ${childUser.full_name} (+${amtStr})`,
      message: `${childUser.full_name} requested +${amtStr} for ${targetLabel}. Reason: "${reason}". Open Profile to Approve or Decline.`,
      spentAmount: amount,
      limitAmount: link.monthly_budget,
      category: targetLabel,
      emailSent,
    });

    const created = this.listTopUpRequests(childUserId).find((r) => r.id === id);
    if (!created) {
      throw new AppError(500, 'TOPUP_CREATE_FAILED', 'Could not create top-up request.');
    }
    return created;
  }

  public async decideTopUpRequest(
    parentUserId: string,
    requestId: string,
    input: { decision: 'approved' | 'declined'; responseNote?: string },
  ): Promise<TopUpRequestDto> {
    const reqRow = this.database.db
      .prepare(
        `SELECT * FROM budget_topup_requests
         WHERE id = ? AND parent_user_id = ? LIMIT 1`,
      )
      .get(requestId, parentUserId) as unknown as TopUpRequestRow | undefined;

    if (!reqRow) {
      throw new AppError(404, 'TOPUP_NOT_FOUND', 'Top-up request not found.');
    }
    if (reqRow.status !== 'pending') {
      throw new AppError(
        409,
        'TOPUP_ALREADY_DECIDED',
        `This top-up request was already ${reqRow.status}.`,
      );
    }

    const parentUser = this.getUserById(parentUserId);
    const childUser = this.getUserById(reqRow.child_user_id);
    if (!parentUser || !childUser) {
      throw new AppError(404, 'USER_NOT_FOUND', 'Account not found.');
    }

    const nowIso = new Date(this.now()).toISOString();
    const note =
      input.responseNote && input.responseNote.trim().length > 0
        ? input.responseNote.trim().slice(0, 200)
        : null;

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      this.database.db
        .prepare(
          `UPDATE budget_topup_requests
           SET status = ?, response_note = ?, decided_at = ?, updated_at = ?
           WHERE id = ?`,
        )
        .run(input.decision, note, nowIso, nowIso, requestId);

      if (input.decision === 'approved') {
        if (reqRow.sub_budget_id) {
          this.database.db
            .prepare(
              `UPDATE family_sub_budgets
               SET limit_amount = limit_amount + ?, updated_at = ?
               WHERE id = ? AND link_id = ?`,
            )
            .run(
              reqRow.requested_amount,
              nowIso,
              reqRow.sub_budget_id,
              reqRow.link_id,
            );
        }

        // Always bump overall monthly limit by the approved top-up amount
        // so divided parts never exceed overall limit & Dashboard updates cleanly.
        this.database.db
          .prepare(
            `UPDATE family_links
             SET monthly_budget = monthly_budget + ?, updated_at = ?
             WHERE id = ? AND status = 'active'`,
          )
          .run(reqRow.requested_amount, nowIso, reqRow.link_id);
      }

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    let emailSent = false;
    try {
      await this.emailService.send({
        emailType: 'topup_decision',
        to: childUser.email,
        rendered: buildTopUpDecisionEmail({
          childName: childUser.full_name,
          parentName: parentUser.full_name,
          targetLabel: reqRow.target_label,
          requestedAmount: reqRow.requested_amount,
          approved: input.decision === 'approved',
          responseNote: note,
          supportEmail: this.config.email.supportEmail,
        }),
      });
      emailSent = true;
    } catch {
      emailSent = false;
    }

    const amtStr = `₹${Math.round(reqRow.requested_amount).toLocaleString('en-IN')}`;
    const approved = input.decision === 'approved';
    this.insertAlert({
      recipientUserId: childUser.id,
      linkId: reqRow.link_id,
      childUserId: childUser.id,
      alertType: approved ? 'topup_approved' : 'topup_declined',
      scopeKey: `topup_dec:${requestId}`,
      title: approved
        ? `Top-Up Approved (+${amtStr})`
        : `Top-Up Declined (${amtStr})`,
      message: approved
        ? `${parentUser.full_name} approved +${amtStr} for ${reqRow.target_label}.${note ? ` Note: "${note}"` : ''}`
        : `${parentUser.full_name} declined your ${amtStr} request for ${reqRow.target_label}.${note ? ` Note: "${note}"` : ''}`,
      spentAmount: reqRow.requested_amount,
      limitAmount: null,
      category: reqRow.target_label,
      emailSent,
    });

    const updated = this.listTopUpRequests(parentUserId).find(
      (r) => r.id === requestId,
    );
    if (!updated) {
      throw new AppError(404, 'TOPUP_NOT_FOUND', 'Top-up request not found.');
    }
    return updated;
  }

  /**
   * Enforces max 1-week (7-day) notification retention by deleting expired alerts.
   */
  public pruneExpiredAlerts(userId?: string): number {
    const cutoffIso = new Date(this.now() - ALERT_RETENTION_MS).toISOString();
    if (userId) {
      const res = this.database.db
        .prepare(
          'DELETE FROM parental_alerts WHERE recipient_user_id = ? AND created_at < ?',
        )
        .run(userId, cutoffIso);
      return Number(res.changes ?? 0);
    }
    const res = this.database.db
      .prepare('DELETE FROM parental_alerts WHERE created_at < ?')
      .run(cutoffIso);
    return Number(res.changes ?? 0);
  }

  public listAlerts(userId: string, limit = 40): ParentalAlertDto[] {
    this.pruneExpiredAlerts(userId);
    const rows = this.database.db
      .prepare(
        `SELECT * FROM parental_alerts
         WHERE recipient_user_id = ?
         ORDER BY created_at DESC LIMIT ?`,
      )
      .all(userId, Math.min(Math.max(limit, 1), 100)) as unknown as AlertRow[];

    return rows.map((r) => ({
      id: r.id,
      linkId: r.link_id,
      childUserId: r.child_user_id,
      alertType: r.alert_type,
      title: r.title,
      message: r.message,
      spentAmount: r.spent_amount,
      limitAmount: r.limit_amount,
      category: r.category,
      emailSent: r.email_sent === 1,
      isRead: r.is_read === 1,
      createdAt: r.created_at,
    }));
  }

  public markAlertsRead(userId: string, alertId?: string): void {
    this.pruneExpiredAlerts(userId);
    if (alertId) {
      this.database.db
        .prepare(
          'UPDATE parental_alerts SET is_read = 1 WHERE id = ? AND recipient_user_id = ?',
        )
        .run(alertId, userId);
    } else {
      this.database.db
        .prepare(
          'UPDATE parental_alerts SET is_read = 1 WHERE recipient_user_id = ?',
        )
        .run(userId);
    }
  }

  public deleteAlert(userId: string, alertId: string): void {
    const res = this.database.db
      .prepare(
        'DELETE FROM parental_alerts WHERE id = ? AND recipient_user_id = ?',
      )
      .run(alertId, userId);
    if (Number(res.changes ?? 0) === 0) {
      throw new AppError(404, 'ALERT_NOT_FOUND', 'Notification not found.');
    }
  }

  public deleteAllAlerts(userId: string): number {
    const res = this.database.db
      .prepare('DELETE FROM parental_alerts WHERE recipient_user_id = ?')
      .run(userId);
    return Number(res.changes ?? 0);
  }
}
