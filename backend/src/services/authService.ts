import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import {
  EmailDeliveryError,
  type EmailService,
} from '../email/emailService.js';
import {
  buildPasswordChangedEmail,
  buildPasswordResetOtpEmail,
  buildRegistrationOtpEmail,
  buildWelcomeEmail,
} from '../email/templates.js';
import {
  generateId,
  generateOpaqueToken,
  generateSecureSixDigitOtp,
  hashOtpVerifier,
  hashPassword,
  maskEmail,
  sha256Hex,
  timingSafeEqualHex,
  verifyPassword,
} from '../security/crypto.js';
import { signAccessToken } from '../security/jwt.js';

export type OtpPurpose = 'registration' | 'password_reset';

export class AppError extends Error {
  constructor(
    public readonly statusCode: number,
    public readonly code: string,
    message: string,
    public readonly details?: Record<string, unknown>,
  ) {
    super(message);
    this.name = 'AppError';
  }
}

export interface UserProfileDto {
  id: string;
  fullName: string;
  email: string;
  emailVerified: boolean;
  accountStatus: string;
  termsAcceptedAt: string;
  privacyAcceptedAt: string;
  createdAt: string;
  updatedAt: string;
  lastLoginAt: string | null;
}

export interface OtpDispatchDto {
  email: string;
  maskedEmail: string;
  expiresInSeconds: number;
  resendCooldownSeconds: number;
  expiresAt: string;
  resendAvailableAt: string;
}

interface UserRow {
  id: string;
  full_name: string;
  email: string;
  password_hash: string;
  email_verified: number;
  account_status: string;
  terms_accepted_at: string;
  privacy_accepted_at: string;
  created_at: string;
  updated_at: string;
  last_login_at: string | null;
}

interface PendingRegRow {
  id: string;
  full_name: string;
  email: string;
  created_at: string;
  updated_at: string;
}

interface OtpChallengeRow {
  id: string;
  user_id: string | null;
  email: string;
  purpose: string;
  otp_hash: string;
  attempt_count: number;
  max_attempts: number;
  created_at: string;
  expires_at: string;
  resend_available_at: string;
  verified_at: string | null;
  consumed_at: string | null;
  invalidated_at: string | null;
}

interface RegistrationTokenRow {
  id: string;
  email: string;
  full_name: string;
  token_hash: string;
  created_at: string;
  expires_at: string;
  consumed_at: string | null;
  invalidated_at: string | null;
}

export class AuthService {
  constructor(
    private readonly config: AppConfig,
    private readonly database: AuthDatabase,
    private readonly emailService: EmailService,
    private readonly clock: () => number = () => Date.now(),
  ) {}

  private toUserDto(row: UserRow): UserProfileDto {
    return {
      id: row.id,
      fullName: row.full_name,
      email: row.email,
      emailVerified: row.email_verified === 1,
      accountStatus: row.account_status,
      termsAcceptedAt: row.terms_accepted_at,
      privacyAcceptedAt: row.privacy_accepted_at,
      createdAt: row.created_at,
      updatedAt: row.updated_at,
      lastLoginAt: row.last_login_at,
    };
  }

  // ===========================================================================
  // STAGE 1: Request Registration OTP (Full Name + Email ONLY — no password yet)
  // ===========================================================================
  public async requestRegistrationOtp(input: {
    fullName: string;
    email: string;
  }): Promise<OtpDispatchDto> {
    const email = input.email.trim().toLowerCase();
    const fullName = input.fullName.trim();
    const nowIso = new Date(this.clock()).toISOString();

    const existingUser = this.database.db
      .prepare('SELECT id, email_verified FROM users WHERE email = ?')
      .get(email) as { id: string; email_verified: number } | undefined;

    if (existingUser) {
      throw new AppError(
        409,
        'EMAIL_ALREADY_EXISTS',
        'An account with this email address already exists. Please sign in.',
      );
    }

    const existingPending = this.database.db
      .prepare('SELECT * FROM pending_registrations WHERE email = ?')
      .get(email) as unknown as PendingRegRow | undefined;

    if (existingPending) {
      this.database.db
        .prepare(
          'UPDATE pending_registrations SET full_name = ?, updated_at = ? WHERE id = ?',
        )
        .run(fullName, nowIso, existingPending.id);
    } else {
      this.database.db
        .prepare(
          `INSERT INTO pending_registrations (id, full_name, email, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?)`,
        )
        .run(generateId(), fullName, email, nowIso, nowIso);
    }

    // Invalidate any previous unconsumed registration tokens for this email
    this.database.db
      .prepare(
        `UPDATE registration_tokens
         SET invalidated_at = ?
         WHERE email = ? AND consumed_at IS NULL AND invalidated_at IS NULL`,
      )
      .run(nowIso, email);

    return this.issueAndEmailOtp({
      userId: null,
      fullName,
      email,
      purpose: 'registration',
      enforceCooldown: true,
    });
  }

  // ===========================================================================
  // STAGE 2A: Resend Registration or Password-Reset OTP (60s server cooldown)
  // ===========================================================================
  public async resendOtp(input: {
    email: string;
    purpose: OtpPurpose;
  }): Promise<OtpDispatchDto> {
    const email = input.email.trim().toLowerCase();

    if (input.purpose === 'registration') {
      const existingUser = this.database.db
        .prepare('SELECT id FROM users WHERE email = ?')
        .get(email) as { id: string } | undefined;
      if (existingUser) {
        throw new AppError(
          409,
          'EMAIL_ALREADY_EXISTS',
          'This email address is already registered. Please sign in.',
        );
      }

      const pending = this.database.db
        .prepare('SELECT * FROM pending_registrations WHERE email = ?')
        .get(email) as unknown as PendingRegRow | undefined;
      if (!pending) {
        throw new AppError(
          404,
          'PENDING_REGISTRATION_NOT_FOUND',
          'Registration session not found. Please start sign up again.',
        );
      }

      return this.issueAndEmailOtp({
        userId: null,
        fullName: pending.full_name,
        email,
        purpose: 'registration',
        enforceCooldown: true,
      });
    }

    // Password reset resend (anti-enumeration generic response if unknown)
    const user = this.database.db
      .prepare('SELECT * FROM users WHERE email = ?')
      .get(email) as unknown as UserRow | undefined;

    if (!user || user.email_verified !== 1) {
      const nowMs = this.clock();
      return {
        email,
        maskedEmail: maskEmail(email),
        expiresInSeconds: this.config.otpTtlSeconds,
        resendCooldownSeconds: this.config.otpResendCooldownSeconds,
        expiresAt: new Date(nowMs + this.config.otpTtlSeconds * 1000).toISOString(),
        resendAvailableAt: new Date(
          nowMs + this.config.otpResendCooldownSeconds * 1000,
        ).toISOString(),
      };
    }

    return this.issueAndEmailOtp({
      userId: user.id,
      fullName: user.full_name,
      email,
      purpose: 'password_reset',
      enforceCooldown: true,
    });
  }

  // ===========================================================================
  // STAGE 2B: Verify Registration OTP -> Issue single-use email-bound token
  // ===========================================================================
  public verifyRegistrationOtp(input: {
    email: string;
    otp: string;
  }): {
    registrationToken: string;
    verifiedEmail: string;
    fullName: string;
    expiresInSeconds: number;
  } {
    const email = input.email.trim().toLowerCase();
    const pending = this.database.db
      .prepare('SELECT * FROM pending_registrations WHERE email = ?')
      .get(email) as unknown as PendingRegRow | undefined;

    if (!pending) {
      throw new AppError(
        404,
        'PENDING_REGISTRATION_NOT_FOUND',
        'No active registration found for this email. Please start again.',
      );
    }

    // Atomically verify & consume OTP challenge
    this.consumeAndVerifyOtp({
      email,
      otp: input.otp.trim(),
      purpose: 'registration',
    });

    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();
    const ttlSeconds = this.config.passwordResetTokenTtlSeconds; // 10 min
    const expiresIso = new Date(nowMs + ttlSeconds * 1000).toISOString();

    // Invalidate any prior registration tokens for this email
    this.database.db
      .prepare(
        `UPDATE registration_tokens
         SET invalidated_at = ?
         WHERE email = ? AND consumed_at IS NULL AND invalidated_at IS NULL`,
      )
      .run(nowIso, email);

    const registrationToken = generateOpaqueToken(36);
    const tokenHash = sha256Hex(registrationToken);

    this.database.db
      .prepare(
        `INSERT INTO registration_tokens
          (id, email, full_name, token_hash, created_at, expires_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .run(
        generateId(),
        email,
        pending.full_name,
        tokenHash,
        nowIso,
        expiresIso,
      );

    return {
      registrationToken,
      verifiedEmail: email,
      fullName: pending.full_name,
      expiresInSeconds: ttlSeconds,
    };
  }

  // ===========================================================================
  // Cancel Pending Verification (when user chooses "Change Email Address")
  // ===========================================================================
  public cancelPendingRegistration(emailInput: string): void {
    const email = emailInput.trim().toLowerCase();
    const nowIso = new Date(this.clock()).toISOString();
    this.database.db
      .prepare(
        `UPDATE otp_challenges
         SET invalidated_at = ?
         WHERE email = ? AND purpose = 'registration' AND consumed_at IS NULL AND invalidated_at IS NULL`,
      )
      .run(nowIso, email);
    this.database.db
      .prepare(
        `UPDATE registration_tokens
         SET invalidated_at = ?
         WHERE email = ? AND consumed_at IS NULL AND invalidated_at IS NULL`,
      )
      .run(nowIso, email);
  }

  // ===========================================================================
  // STAGE 3: Complete Registration (Create Password + Create Verified Account)
  // ===========================================================================
  public async completeRegistration(input: {
    registrationToken: string;
    email: string;
    password: string;
    acceptedTerms: boolean;
    acceptedPrivacy: boolean;
  }): Promise<{ user: UserProfileDto; message: string }> {
    if (!input.acceptedTerms || !input.acceptedPrivacy) {
      throw new AppError(
        400,
        'CONSENT_REQUIRED',
        'Please accept the Terms & Conditions and Privacy Policy to create your account.',
      );
    }

    const email = input.email.trim().toLowerCase();
    const tokenHash = sha256Hex(input.registrationToken.trim());
    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();

    // Hash password before acquiring write lock
    const passwordHash = await hashPassword(input.password);

    this.database.db.exec('BEGIN IMMEDIATE');
    let createdUserId: string;
    let verifiedFullName: string;
    try {
      const tokenRow = this.database.db
        .prepare('SELECT * FROM registration_tokens WHERE token_hash = ?')
        .get(tokenHash) as unknown as RegistrationTokenRow | undefined;

      if (
        !tokenRow ||
        tokenRow.consumed_at !== null ||
        tokenRow.invalidated_at !== null ||
        new Date(tokenRow.expires_at).getTime() <= nowMs
      ) {
        this.database.db.exec('ROLLBACK');
        throw new AppError(
          401,
          'INVALID_REGISTRATION_TOKEN',
          'Your email verification session has expired or was already used. Please verify your email again.',
        );
      }

      // Strictly bind registration token to the verified email address
      if (tokenRow.email !== email) {
        this.database.db.exec('ROLLBACK');
        throw new AppError(
          403,
          'EMAIL_MISMATCH',
          'Email verification token does not match the provided email address.',
        );
      }

      const duplicate = this.database.db
        .prepare('SELECT id FROM users WHERE email = ?')
        .get(email) as { id: string } | undefined;

      if (duplicate) {
        this.database.db.exec('ROLLBACK');
        throw new AppError(
          409,
          'EMAIL_ALREADY_EXISTS',
          'An account with this email address already exists. Please sign in.',
        );
      }

      // Consume registration token atomically (single-use)
      this.database.db
        .prepare('UPDATE registration_tokens SET consumed_at = ? WHERE id = ?')
        .run(nowIso, tokenRow.id);

      createdUserId = generateId();
      verifiedFullName = tokenRow.full_name;

      // Create the verified, active user record
      this.database.db
        .prepare(
          `INSERT INTO users
            (id, full_name, email, password_hash, email_verified, account_status, terms_accepted_at, privacy_accepted_at, created_at, updated_at)
           VALUES (?, ?, ?, ?, 1, 'active', ?, ?, ?, ?)`,
        )
        .run(
          createdUserId,
          verifiedFullName,
          email,
          passwordHash,
          nowIso,
          nowIso,
          nowIso,
          nowIso,
        );

      // Clean up pending registration record
      this.database.db
        .prepare('DELETE FROM pending_registrations WHERE email = ?')
        .run(email);

      this.database.db.exec('COMMIT');
    } catch (err) {
      if (err instanceof AppError) throw err;
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    const createdUser = this.database.db
      .prepare('SELECT * FROM users WHERE id = ?')
      .get(createdUserId) as unknown as UserRow;

    // Send branded Welcome email (best effort; account is already finalized)
    try {
      await this.emailService.send({
        emailType: 'welcome',
        to: email,
        rendered: buildWelcomeEmail({
          fullName: verifiedFullName,
          supportEmail: this.config.email.supportEmail,
        }),
      });
    } catch {
      // Failure recorded in email_delivery_logs
    }

    return {
      user: this.toUserDto(createdUser),
      message:
        'Your KharchaaBook account has been created successfully! Please sign in.',
    };
  }

  // ===========================================================================
  // SIGN IN, SESSION REFRESH, PROFILE & LOGOUT
  // ===========================================================================
  public async login(input: {
    email: string;
    password: string;
    rememberMe: boolean;
  }): Promise<{
    accessToken: string;
    refreshToken: string;
    expiresInSeconds: number;
    user: UserProfileDto;
  }> {
    const email = input.email.trim().toLowerCase();
    const user = this.database.db
      .prepare('SELECT * FROM users WHERE email = ?')
      .get(email) as unknown as UserRow | undefined;

    if (!user) {
      throw new AppError(
        401,
        'INVALID_CREDENTIALS',
        'Invalid email address or password.',
      );
    }

    const validPassword = await verifyPassword(input.password, user.password_hash);
    if (!validPassword) {
      throw new AppError(
        401,
        'INVALID_CREDENTIALS',
        'Invalid email address or password.',
      );
    }

    if (user.email_verified !== 1) {
      throw new AppError(
        403,
        'EMAIL_NOT_VERIFIED',
        'Please complete email verification before signing in.',
      );
    }

    if (user.account_status !== 'active') {
      throw new AppError(
        403,
        'ACCOUNT_INACTIVE',
        'Your account is currently inactive. Please contact KharchaaBook support.',
      );
    }

    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();
    const sessionId = generateId();
    const refreshToken = generateOpaqueToken(40);
    const refreshTokenHash = sha256Hex(refreshToken);
    const refreshTtl = input.rememberMe
      ? this.config.rememberMeRefreshTtlSeconds
      : this.config.refreshTokenTtlSeconds;
    const refreshExpiresIso = new Date(nowMs + refreshTtl * 1000).toISOString();

    this.database.db
      .prepare(
        `INSERT INTO sessions
          (id, user_id, refresh_token_hash, remember_me, created_at, expires_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .run(
        sessionId,
        user.id,
        refreshTokenHash,
        input.rememberMe ? 1 : 0,
        nowIso,
        refreshExpiresIso,
      );

    this.database.db
      .prepare('UPDATE users SET last_login_at = ?, updated_at = ? WHERE id = ?')
      .run(nowIso, nowIso, user.id);

    const updatedUser = this.database.db
      .prepare('SELECT * FROM users WHERE id = ?')
      .get(user.id) as unknown as UserRow;

    const accessToken = signAccessToken(
      { sub: user.id, sid: sessionId, email: user.email },
      this.config.jwtAccessSecret,
      this.config.accessTokenTtlSeconds,
      nowMs,
    );

    return {
      accessToken,
      refreshToken,
      expiresInSeconds: this.config.accessTokenTtlSeconds,
      user: this.toUserDto(updatedUser),
    };
  }

  public refreshSession(refreshToken: string): {
    accessToken: string;
    refreshToken: string;
    expiresInSeconds: number;
    user: UserProfileDto;
  } {
    const tokenHash = sha256Hex(refreshToken.trim());
    const nowMs = this.clock();

    const session = this.database.db
      .prepare(
        `SELECT id, user_id, remember_me, expires_at, revoked_at
         FROM sessions WHERE refresh_token_hash = ?`,
      )
      .get(tokenHash) as
      | {
          id: string;
          user_id: string;
          remember_me: number;
          expires_at: string;
          revoked_at: string | null;
        }
      | undefined;

    if (
      !session ||
      session.revoked_at !== null ||
      new Date(session.expires_at).getTime() <= nowMs
    ) {
      throw new AppError(
        401,
        'SESSION_EXPIRED',
        'Your session has expired. Please sign in again.',
      );
    }

    const user = this.database.db
      .prepare('SELECT * FROM users WHERE id = ?')
      .get(session.user_id) as unknown as UserRow | undefined;

    if (!user || user.email_verified !== 1 || user.account_status !== 'active') {
      throw new AppError(
        401,
        'SESSION_EXPIRED',
        'Account is no longer active. Please sign in again.',
      );
    }

    const newRefreshToken = generateOpaqueToken(40);
    const newRefreshHash = sha256Hex(newRefreshToken);
    const refreshTtl =
      session.remember_me === 1
        ? this.config.rememberMeRefreshTtlSeconds
        : this.config.refreshTokenTtlSeconds;
    const newExpiresIso = new Date(nowMs + refreshTtl * 1000).toISOString();

    this.database.db
      .prepare(
        `UPDATE sessions SET refresh_token_hash = ?, expires_at = ? WHERE id = ?`,
      )
      .run(newRefreshHash, newExpiresIso, session.id);

    const accessToken = signAccessToken(
      { sub: user.id, sid: session.id, email: user.email },
      this.config.jwtAccessSecret,
      this.config.accessTokenTtlSeconds,
      nowMs,
    );

    return {
      accessToken,
      refreshToken: newRefreshToken,
      expiresInSeconds: this.config.accessTokenTtlSeconds,
      user: this.toUserDto(user),
    };
  }

  public getCurrentUser(userId: string): UserProfileDto {
    const user = this.database.db
      .prepare('SELECT * FROM users WHERE id = ?')
      .get(userId) as unknown as UserRow | undefined;
    if (!user) {
      throw new AppError(404, 'USER_NOT_FOUND', 'User profile not found.');
    }
    return this.toUserDto(user);
  }

  public logout(sessionId: string): void {
    const nowIso = new Date(this.clock()).toISOString();
    this.database.db
      .prepare('UPDATE sessions SET revoked_at = ? WHERE id = ?')
      .run(nowIso, sessionId);
  }

  /**
   * Permanently deletes the authenticated user's account and all associated data
   * after verifying their current password.
   *
   * Security & Family Safeguards:
   * - Supervised child nodes cannot bypass Parental Control via self-deletion.
   * - Deleting a Parent Admin cleanly releases all linked children first so they
   *   regain full control of their budgets and accounts.
   */
  public async deleteAccount(
    userId: string,
    password: string,
  ): Promise<{ deleted: true; message: string }> {
    const user = this.database.db
      .prepare('SELECT * FROM users WHERE id = ?')
      .get(userId) as unknown as UserRow | undefined;

    if (!user) {
      throw new AppError(404, 'USER_NOT_FOUND', 'User account not found.');
    }

    const passwordOk = await verifyPassword(password, user.password_hash);
    if (!passwordOk) {
      throw new AppError(
        401,
        'INVALID_PASSWORD',
        'Incorrect password. Please enter your current password to confirm deletion.',
      );
    }

    // Supervised child cannot bypass active Parental Control by deleting account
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
        'CHILD_SUPERVISED_DELETE_BLOCKED',
        'Your account is currently under Parental Control. Ask your Parent Admin to remove supervision before deleting your account.',
      );
    }

    const nowIso = new Date(this.clock()).toISOString();

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      // If user is a Parent Admin, release all linked children cleanly first
      const activeChildren = this.database.db
        .prepare(
          `SELECT id, child_user_id FROM family_links
           WHERE parent_user_id = ? AND status = 'active'`,
        )
        .all(userId) as unknown as Array<{
        id: string;
        child_user_id: string;
      }>;

      for (const link of activeChildren) {
        this.database.db
          .prepare(
            `UPDATE parental_profiles
             SET enabled = 0, role = 'none', updated_at = ?
             WHERE user_id = ?`,
          )
          .run(nowIso, link.child_user_id);

        this.database.db
          .prepare(
            `INSERT INTO parental_alerts
              (id, recipient_user_id, link_id, child_user_id, alert_type, scope_key, title, message, spent_amount, limit_amount, category, email_sent, is_read, created_at)
             VALUES (?, ?, NULL, ?, 'link_released', ?, 'Parental Control Ended', ?, NULL, NULL, NULL, 0, 0, ?)`,
          )
          .run(
            generateId(),
            link.child_user_id,
            link.child_user_id,
            `parent_deleted:${link.id}:${nowIso}`,
            `${user.full_name} deleted their Parent Admin account. You are now released and can manage your own monthly budget.`,
            nowIso,
          );
      }

      // Clean up non-FK email-keyed auth tables
      this.database.db
        .prepare(
          'DELETE FROM otp_challenges WHERE user_id = ? OR LOWER(email) = LOWER(?)',
        )
        .run(userId, user.email);
      this.database.db
        .prepare('DELETE FROM pending_registrations WHERE LOWER(email) = LOWER(?)')
        .run(user.email);
      this.database.db
        .prepare('DELETE FROM registration_tokens WHERE LOWER(email) = LOWER(?)')
        .run(user.email);

      // Delete the user row — ON DELETE CASCADE cleans sessions, transactions,
      // budgets, rollups, splits, parental links, invites, alerts, and top-up requests.
      this.database.db.prepare('DELETE FROM users WHERE id = ?').run(userId);

      this.database.db.exec('COMMIT');
    } catch (err) {
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    return {
      deleted: true,
      message: 'Your KharchaaBook account has been permanently deleted.',
    };
  }

  // ===========================================================================
  // FORGOT PASSWORD & PASSWORD RESET
  // ===========================================================================
  public async requestPasswordReset(
    emailInput: string,
  ): Promise<OtpDispatchDto & { message: string }> {
    const email = emailInput.trim().toLowerCase();
    const user = this.database.db
      .prepare('SELECT * FROM users WHERE email = ?')
      .get(email) as unknown as UserRow | undefined;

    let dispatch: OtpDispatchDto;
    if (user && user.email_verified === 1 && user.account_status === 'active') {
      dispatch = await this.issueAndEmailOtp({
        userId: user.id,
        fullName: user.full_name,
        email,
        purpose: 'password_reset',
        enforceCooldown: true,
      });
    } else {
      const nowMs = this.clock();
      dispatch = {
        email,
        maskedEmail: maskEmail(email),
        expiresInSeconds: this.config.otpTtlSeconds,
        resendCooldownSeconds: this.config.otpResendCooldownSeconds,
        expiresAt: new Date(nowMs + this.config.otpTtlSeconds * 1000).toISOString(),
        resendAvailableAt: new Date(
          nowMs + this.config.otpResendCooldownSeconds * 1000,
        ).toISOString(),
      };
    }

    return {
      ...dispatch,
      message:
        'If an account exists for this email address, a 6-digit password reset code has been sent.',
    };
  }

  public verifyPasswordResetOtp(input: {
    email: string;
    otp: string;
  }): { resetToken: string; expiresInSeconds: number } {
    const email = input.email.trim().toLowerCase();
    const challenge = this.consumeAndVerifyOtp({
      email,
      otp: input.otp.trim(),
      purpose: 'password_reset',
    });

    if (!challenge.user_id) {
      throw new AppError(400, 'OTP_INVALID_OR_USED', 'Invalid reset challenge.');
    }

    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();
    const expiresIso = new Date(
      nowMs + this.config.passwordResetTokenTtlSeconds * 1000,
    ).toISOString();

    this.database.db
      .prepare(
        `UPDATE password_reset_tokens
         SET consumed_at = ?
         WHERE user_id = ? AND consumed_at IS NULL`,
      )
      .run(nowIso, challenge.user_id);

    const resetToken = generateOpaqueToken(32);
    const tokenHash = sha256Hex(resetToken);

    this.database.db
      .prepare(
        `INSERT INTO password_reset_tokens (id, user_id, token_hash, created_at, expires_at)
         VALUES (?, ?, ?, ?, ?)`,
      )
      .run(generateId(), challenge.user_id, tokenHash, nowIso, expiresIso);

    return {
      resetToken,
      expiresInSeconds: this.config.passwordResetTokenTtlSeconds,
    };
  }

  public async resetPassword(input: {
    resetToken: string;
    newPassword: string;
  }): Promise<{ message: string }> {
    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();
    const tokenHash = sha256Hex(input.resetToken.trim());

    this.database.db.exec('BEGIN IMMEDIATE');
    let userId: string;
    try {
      const tokenRow = this.database.db
        .prepare(
          `SELECT id, user_id, expires_at, consumed_at
           FROM password_reset_tokens
           WHERE token_hash = ?`,
        )
        .get(tokenHash) as
        | {
            id: string;
            user_id: string;
            expires_at: string;
            consumed_at: string | null;
          }
        | undefined;

      if (
        !tokenRow ||
        tokenRow.consumed_at !== null ||
        new Date(tokenRow.expires_at).getTime() <= nowMs
      ) {
        this.database.db.exec('ROLLBACK');
        throw new AppError(
          400,
          'INVALID_RESET_TOKEN',
          'This password reset session has expired or was already used. Please request a new code.',
        );
      }

      this.database.db
        .prepare('UPDATE password_reset_tokens SET consumed_at = ? WHERE id = ?')
        .run(nowIso, tokenRow.id);

      userId = tokenRow.user_id;
      this.database.db.exec('COMMIT');
    } catch (err) {
      if (err instanceof AppError) throw err;
      this.database.db.exec('ROLLBACK');
      throw err;
    }

    const newHash = await hashPassword(input.newPassword);
    this.database.db
      .prepare('UPDATE users SET password_hash = ?, updated_at = ? WHERE id = ?')
      .run(newHash, nowIso, userId);

    // Revoke all existing sessions after password change
    this.database.db
      .prepare(
        'UPDATE sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL',
      )
      .run(nowIso, userId);

    const user = this.database.db
      .prepare('SELECT * FROM users WHERE id = ?')
      .get(userId) as unknown as UserRow;

    try {
      await this.emailService.send({
        emailType: 'password_changed',
        to: user.email,
        rendered: buildPasswordChangedEmail({
          fullName: user.full_name,
          changedAtIso: new Date(nowMs).toUTCString(),
          supportEmail: this.config.email.supportEmail,
        }),
      });
    } catch {
      // Delivery failure logged without reverting completed password reset.
    }

    return {
      message:
        'Password updated successfully. Please sign in with your new password.',
    };
  }

  // ===========================================================================
  // INTERNAL CRYPTOGRAPHIC OTP LIFECYCLE HELPERS
  // ===========================================================================
  private getRemainingCooldown(
    email: string,
    purpose: OtpPurpose,
  ): { seconds: number; resendAvailableAt: string | null } {
    const latest = this.database.db
      .prepare(
        `SELECT resend_available_at FROM otp_challenges
         WHERE email = ? AND purpose = ?
         ORDER BY created_at DESC LIMIT 1`,
      )
      .get(email, purpose) as { resend_available_at: string } | undefined;

    if (!latest) return { seconds: 0, resendAvailableAt: null };
    const diffMs = new Date(latest.resend_available_at).getTime() - this.clock();
    return {
      seconds: diffMs > 0 ? Math.ceil(diffMs / 1000) : 0,
      resendAvailableAt: latest.resend_available_at,
    };
  }

  private async issueAndEmailOtp(params: {
    userId: string | null;
    fullName: string;
    email: string;
    purpose: OtpPurpose;
    enforceCooldown: boolean;
  }): Promise<OtpDispatchDto> {
    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();

    if (params.enforceCooldown) {
      const cooldown = this.getRemainingCooldown(params.email, params.purpose);
      if (cooldown.seconds > 0) {
        throw new AppError(
          429,
          'RESEND_COOLDOWN',
          `Please wait ${cooldown.seconds} seconds before requesting a new code.`,
          {
            retryAfterSeconds: cooldown.seconds,
            resendAvailableAt: cooldown.resendAvailableAt,
          },
        );
      }
    }

    // Invalidate all previously active challenges for this email + purpose
    this.database.db
      .prepare(
        `UPDATE otp_challenges
         SET invalidated_at = ?
         WHERE email = ? AND purpose = ? AND consumed_at IS NULL AND invalidated_at IS NULL`,
      )
      .run(nowIso, params.email, params.purpose);

    const challengeId = generateId();
    const otp = generateSecureSixDigitOtp();
    const otpHash = hashOtpVerifier(
      otp,
      challengeId,
      params.email,
      params.purpose,
      this.config.otpHmacSecret,
    );

    const expiresIso = new Date(
      nowMs + this.config.otpTtlSeconds * 1000,
    ).toISOString();
    const resendIso = new Date(
      nowMs + this.config.otpResendCooldownSeconds * 1000,
    ).toISOString();

    this.database.db
      .prepare(
        `INSERT INTO otp_challenges
          (id, user_id, email, purpose, otp_hash, attempt_count, max_attempts, created_at, expires_at, resend_available_at)
         VALUES (?, ?, ?, ?, ?, 0, ?, ?, ?, ?)`,
      )
      .run(
        challengeId,
        params.userId,
        params.email,
        params.purpose,
        otpHash,
        this.config.otpMaxAttempts,
        nowIso,
        expiresIso,
        resendIso,
      );

    const expiresMinutes = Math.max(1, Math.round(this.config.otpTtlSeconds / 60));
    const rendered =
      params.purpose === 'registration'
        ? buildRegistrationOtpEmail({
            fullName: params.fullName,
            otp,
            expiresMinutes,
            supportEmail: this.config.email.supportEmail,
          })
        : buildPasswordResetOtpEmail({
            fullName: params.fullName,
            otp,
            expiresMinutes,
            supportEmail: this.config.email.supportEmail,
          });

    try {
      await this.emailService.send({
        emailType:
          params.purpose === 'registration'
            ? 'registration_otp'
            : 'password_reset_otp',
        to: params.email,
        rendered,
      });
    } catch (err) {
      // Remove/invalidate failed challenge so user isn't stuck waiting on cooldown
      this.database.db
        .prepare('DELETE FROM otp_challenges WHERE id = ?')
        .run(challengeId);
      if (err instanceof EmailDeliveryError) {
        throw new AppError(503, err.code, err.message);
      }
      throw new AppError(
        503,
        'EMAIL_DELIVERY_FAILED',
        'Unable to deliver verification email. Please try again shortly.',
      );
    }

    return {
      email: params.email,
      maskedEmail: maskEmail(params.email),
      expiresInSeconds: this.config.otpTtlSeconds,
      resendCooldownSeconds: this.config.otpResendCooldownSeconds,
      expiresAt: expiresIso,
      resendAvailableAt: resendIso,
    };
  }

  private consumeAndVerifyOtp(params: {
    email: string;
    otp: string;
    purpose: OtpPurpose;
  }): OtpChallengeRow {
    const nowMs = this.clock();
    const nowIso = new Date(nowMs).toISOString();

    this.database.db.exec('BEGIN IMMEDIATE');
    try {
      const challenge = this.database.db
        .prepare(
          `SELECT * FROM otp_challenges
           WHERE email = ? AND purpose = ? AND invalidated_at IS NULL
           ORDER BY created_at DESC LIMIT 1`,
        )
        .get(params.email, params.purpose) as unknown as
        | OtpChallengeRow
        | undefined;

      if (!challenge || challenge.consumed_at !== null) {
        this.database.db.exec('ROLLBACK');
        throw new AppError(
          400,
          'OTP_INVALID_OR_USED',
          'No active verification code found. Please request a new code.',
        );
      }

      if (new Date(challenge.expires_at).getTime() <= nowMs) {
        this.database.db
          .prepare('UPDATE otp_challenges SET invalidated_at = ? WHERE id = ?')
          .run(nowIso, challenge.id);
        this.database.db.exec('COMMIT');
        throw new AppError(
          400,
          'OTP_EXPIRED',
          'This verification code has expired. Please request a new code.',
        );
      }

      if (challenge.attempt_count >= challenge.max_attempts) {
        this.database.db
          .prepare('UPDATE otp_challenges SET invalidated_at = ? WHERE id = ?')
          .run(nowIso, challenge.id);
        this.database.db.exec('COMMIT');
        throw new AppError(
          429,
          'OTP_MAX_ATTEMPTS',
          'Too many incorrect verification attempts. Please request a new code.',
        );
      }

      const newAttemptCount = challenge.attempt_count + 1;
      this.database.db
        .prepare('UPDATE otp_challenges SET attempt_count = ? WHERE id = ?')
        .run(newAttemptCount, challenge.id);

      const candidateHash = hashOtpVerifier(
        params.otp,
        challenge.id,
        params.email,
        params.purpose,
        this.config.otpHmacSecret,
      );

      if (!timingSafeEqualHex(candidateHash, challenge.otp_hash)) {
        const remaining = Math.max(0, challenge.max_attempts - newAttemptCount);
        if (remaining === 0) {
          this.database.db
            .prepare('UPDATE otp_challenges SET invalidated_at = ? WHERE id = ?')
            .run(nowIso, challenge.id);
        }
        this.database.db.exec('COMMIT');
        throw new AppError(
          400,
          remaining === 0 ? 'OTP_MAX_ATTEMPTS' : 'OTP_INCORRECT',
          remaining === 0
            ? 'Too many incorrect attempts. Please request a new verification code.'
            : `Incorrect verification code. ${remaining} attempt${remaining === 1 ? '' : 's'} remaining.`,
          { attemptsRemaining: remaining },
        );
      }

      this.database.db
        .prepare(
          `UPDATE otp_challenges
           SET verified_at = ?, consumed_at = ?
           WHERE id = ? AND consumed_at IS NULL`,
        )
        .run(nowIso, nowIso, challenge.id);

      this.database.db.exec('COMMIT');
      return challenge;
    } catch (err) {
      if (err instanceof AppError) throw err;
      this.database.db.exec('ROLLBACK');
      throw err;
    }
  }
}
