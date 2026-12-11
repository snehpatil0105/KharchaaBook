import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

export class AuthDatabase {
  public readonly db: DatabaseSync;

  constructor(databasePath: string) {
    if (databasePath !== ':memory:') {
      const dir = path.dirname(path.resolve(databasePath));
      fs.mkdirSync(dir, { recursive: true });
    }

    this.db = new DatabaseSync(databasePath);
    this.db.exec('PRAGMA journal_mode = WAL;');
    this.db.exec('PRAGMA foreign_keys = ON;');
    this.db.exec('PRAGMA busy_timeout = 5000;');
    this.migrate();
  }

  private migrate(): void {
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        email_verified INTEGER NOT NULL DEFAULT 1,
        account_status TEXT NOT NULL DEFAULT 'active',
        terms_accepted_at TEXT NOT NULL,
        privacy_accepted_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        last_login_at TEXT
      );

      CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);

      -- Holds Stage 1 personal info before OTP verification & password creation.
      -- No user record exists in "users" until Stage 2 & Stage 3 succeed.
      CREATE TABLE IF NOT EXISTS pending_registrations (
        id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_pending_reg_email
        ON pending_registrations(email);

      CREATE TABLE IF NOT EXISTS sessions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        refresh_token_hash TEXT NOT NULL UNIQUE,
        remember_me INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        revoked_at TEXT,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id);

      CREATE TABLE IF NOT EXISTS otp_challenges (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        email TEXT NOT NULL,
        purpose TEXT NOT NULL,
        otp_hash TEXT NOT NULL,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        max_attempts INTEGER NOT NULL DEFAULT 5,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        resend_available_at TEXT NOT NULL,
        verified_at TEXT,
        consumed_at TEXT,
        invalidated_at TEXT
      );

      CREATE INDEX IF NOT EXISTS idx_otp_email_purpose
        ON otp_challenges(email, purpose, created_at);

      -- Short-lived, single-use, email-bound registration token issued ONLY
      -- after Stage 2 backend OTP verification succeeds.
      CREATE TABLE IF NOT EXISTS registration_tokens (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL,
        full_name TEXT NOT NULL,
        token_hash TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        consumed_at TEXT,
        invalidated_at TEXT
      );

      CREATE INDEX IF NOT EXISTS idx_reg_tokens_email
        ON registration_tokens(email);

      CREATE TABLE IF NOT EXISTS password_reset_tokens (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        token_hash TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        consumed_at TEXT,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS email_delivery_logs (
        id TEXT PRIMARY KEY,
        email_type TEXT NOT NULL,
        recipient_hash TEXT NOT NULL,
        recipient_masked TEXT NOT NULL,
        status TEXT NOT NULL,
        attempt_count INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        delivered_at TEXT,
        failure_reason TEXT
      );

      -- Phase 2: Real persistent user transactions (auto SMS/UPI & manual)
      CREATE TABLE IF NOT EXISTS transactions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL,
        merchant TEXT NOT NULL,
        payment_source TEXT NOT NULL,
        capture_method TEXT NOT NULL,
        reference_id TEXT,
        note TEXT,
        occurred_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_tx_user_occurred
        ON transactions(user_id, occurred_at DESC);

      CREATE INDEX IF NOT EXISTS idx_tx_user_ref
        ON transactions(user_id, reference_id);

      CREATE TABLE IF NOT EXISTS user_budgets (
        user_id TEXT PRIMARY KEY,
        monthly_budget REAL NOT NULL DEFAULT 20000,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      -- Phase 3: Multi-Child Family Admin & Parental Supervision
      CREATE TABLE IF NOT EXISTS parental_profiles (
        user_id TEXT PRIMARY KEY,
        enabled INTEGER NOT NULL DEFAULT 0,
        role TEXT NOT NULL DEFAULT 'none',
        family_name TEXT NOT NULL DEFAULT 'My Family',
        in_app_alerts_enabled INTEGER NOT NULL DEFAULT 1,
        email_alerts_enabled INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS family_links (
        id TEXT PRIMARY KEY,
        parent_user_id TEXT NOT NULL,
        child_user_id TEXT NOT NULL,
        relationship TEXT NOT NULL DEFAULT 'Child',
        status TEXT NOT NULL DEFAULT 'active',
        monthly_budget REAL NOT NULL DEFAULT 5000,
        alert_in_app INTEGER NOT NULL DEFAULT 1,
        alert_email INTEGER NOT NULL DEFAULT 1,
        verified_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (parent_user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (child_user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_family_links_parent
        ON family_links(parent_user_id, status);

      CREATE INDEX IF NOT EXISTS idx_family_links_child
        ON family_links(child_user_id, status);

      CREATE TABLE IF NOT EXISTS family_link_invites (
        id TEXT PRIMARY KEY,
        parent_user_id TEXT NOT NULL,
        child_user_id TEXT NOT NULL,
        child_email TEXT NOT NULL,
        relationship TEXT NOT NULL DEFAULT 'Child',
        otp_hash TEXT NOT NULL,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        max_attempts INTEGER NOT NULL DEFAULT 5,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        resend_available_at TEXT NOT NULL,
        verified_at TEXT,
        invalidated_at TEXT,
        FOREIGN KEY (parent_user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (child_user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_family_invites_parent
        ON family_link_invites(parent_user_id, created_at DESC);

      CREATE INDEX IF NOT EXISTS idx_family_invites_child
        ON family_link_invites(child_user_id, created_at DESC);

      CREATE TABLE IF NOT EXISTS family_sub_budgets (
        id TEXT PRIMARY KEY,
        link_id TEXT NOT NULL,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        limit_amount REAL NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (link_id) REFERENCES family_links(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_sub_budgets_link
        ON family_sub_budgets(link_id);

      CREATE TABLE IF NOT EXISTS parental_alerts (
        id TEXT PRIMARY KEY,
        recipient_user_id TEXT NOT NULL,
        link_id TEXT,
        child_user_id TEXT,
        alert_type TEXT NOT NULL,
        scope_key TEXT NOT NULL,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        spent_amount REAL,
        limit_amount REAL,
        category TEXT,
        email_sent INTEGER NOT NULL DEFAULT 0,
        is_read INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (recipient_user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (link_id) REFERENCES family_links(id) ON DELETE SET NULL
      );

      CREATE INDEX IF NOT EXISTS idx_parental_alerts_recipient
        ON parental_alerts(recipient_user_id, created_at DESC);

      CREATE INDEX IF NOT EXISTS idx_parental_alerts_scope
        ON parental_alerts(recipient_user_id, scope_key);

      -- Phase 4: Split Bills with Auto-Settlement Matching & 7-Day Reminders
      CREATE TABLE IF NOT EXISTS split_bills (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        transaction_id TEXT,
        title TEXT NOT NULL,
        total_amount REAL NOT NULL,
        category TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE SET NULL
      );

      CREATE INDEX IF NOT EXISTS idx_split_bills_user
        ON split_bills(user_id, created_at DESC);

      CREATE UNIQUE INDEX IF NOT EXISTS idx_split_bills_unique_tx
        ON split_bills(user_id, transaction_id)
        WHERE transaction_id IS NOT NULL;

      CREATE TABLE IF NOT EXISTS split_participants (
        id TEXT PRIMARY KEY,
        split_bill_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        friend_name TEXT NOT NULL,
        share_amount REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        matched_transaction_id TEXT,
        matched_amount REAL,
        matched_sender TEXT,
        matched_at TEXT,
        ignored_tx_ids TEXT NOT NULL DEFAULT '[]',
        settled_via TEXT,
        settled_at TEXT,
        reminder_sent_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (split_bill_id) REFERENCES split_bills(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_split_part_user_status
        ON split_participants(user_id, status);

      -- Phase 4: Child Sub-Budget / Monthly Budget Top-Up Requests
      CREATE TABLE IF NOT EXISTS budget_topup_requests (
        id TEXT PRIMARY KEY,
        link_id TEXT NOT NULL,
        parent_user_id TEXT NOT NULL,
        child_user_id TEXT NOT NULL,
        sub_budget_id TEXT,
        target_label TEXT NOT NULL,
        requested_amount REAL NOT NULL,
        reason TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        response_note TEXT,
        decided_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (link_id) REFERENCES family_links(id) ON DELETE CASCADE,
        FOREIGN KEY (parent_user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (child_user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_topup_parent_status
        ON budget_topup_requests(parent_user_id, status, created_at DESC);

      CREATE INDEX IF NOT EXISTS idx_topup_child
        ON budget_topup_requests(child_user_id, created_at DESC);

      -- Phase 5: 7-day individual transaction retention with monthly category-wise rollups
      CREATE TABLE IF NOT EXISTS monthly_category_rollups (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        month TEXT NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL,
        total_amount REAL NOT NULL DEFAULT 0,
        transaction_count INTEGER NOT NULL DEFAULT 0,
        auto_captured_count INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        UNIQUE(user_id, month, type, category),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_monthly_rollups_user_month
        ON monthly_category_rollups(user_id, month);

      CREATE TABLE IF NOT EXISTS archived_tx_fingerprints (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        reference_id TEXT NOT NULL,
        type TEXT NOT NULL,
        payment_source TEXT NOT NULL,
        archived_at TEXT NOT NULL,
        UNIQUE(user_id, reference_id, type, payment_source),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    `);

    // Safe additive column migration for existing SQLite databases:
    // Track who created a transaction so expenses saved by a Parent Admin
    // cannot be edited or deleted by a Child node.
    const txCols = this.db
      .prepare('PRAGMA table_info(transactions)')
      .all() as unknown as Array<{ name: string }>;
    if (!txCols.some((c) => c.name === 'created_by_user_id')) {
      this.db.exec('ALTER TABLE transactions ADD COLUMN created_by_user_id TEXT;');
    }
    if (!txCols.some((c) => c.name === 'category_locked')) {
      this.db.exec(
        'ALTER TABLE transactions ADD COLUMN category_locked INTEGER NOT NULL DEFAULT 0;',
      );
    }
    if (!txCols.some((c) => c.name === 'mode_locked')) {
      this.db.exec(
        'ALTER TABLE transactions ADD COLUMN mode_locked INTEGER NOT NULL DEFAULT 0;',
      );
    }

    // Self-heal consistency: if any Parent Admin already has Parental Control OFF
    // (enabled = 0), ensure all their children are released & unlocked immediately.
    const nowIso = new Date().toISOString();
    const orphaned = this.db
      .prepare(
        `SELECT fl.id, fl.child_user_id
         FROM family_links fl
         JOIN parental_profiles pp ON pp.user_id = fl.parent_user_id
         WHERE fl.status = 'active' AND pp.enabled = 0`,
      )
      .all() as unknown as Array<{ id: string; child_user_id: string }>;

    if (orphaned.length > 0) {
      this.db.exec('BEGIN IMMEDIATE');
      try {
        for (const row of orphaned) {
          this.db
            .prepare(
              `UPDATE family_links SET status = 'revoked', updated_at = ? WHERE id = ?`,
            )
            .run(nowIso, row.id);
          this.db
            .prepare(
              `UPDATE parental_profiles SET enabled = 0, role = 'none', updated_at = ? WHERE user_id = ?`,
            )
            .run(nowIso, row.child_user_id);
        }
        this.db.exec('COMMIT');
      } catch {
        this.db.exec('ROLLBACK');
      }
    }
  }

  public close(): void {
    this.db.close();
  }
}
