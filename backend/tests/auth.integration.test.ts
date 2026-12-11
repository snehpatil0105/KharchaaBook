import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { afterEach, beforeEach, describe, it } from 'node:test';
import { createApp, type AppInstance } from '../src/app.js';
import { loadConfig } from '../src/config/env.js';

interface CapturedEmail {
  from: string;
  to: string;
  subject: string;
  html: string;
  text: string;
}

function extractSixDigitOtp(text: string): string {
  const match = text.match(/\b(\d{6})\b/);
  assert.ok(match, 'Expected a 6-digit OTP inside delivered email');
  return match[1];
}

describe('KharchaaBook 3-Stage Mandatory Email OTP Registration & Auth Backend Tests', () => {
  let currentNowMs = Date.parse('2026-12-08T14:00:00.000Z');
  let capturedEmails: CapturedEmail[] = [];
  let shouldFailEmail = false;
  let instance: AppInstance;
  let baseUrl: string;
  let server: ReturnType<AppInstance['app']['listen']>;

  async function postJson(path: string, body: unknown, token?: string) {
    const res = await fetch(`${baseUrl}${path}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: JSON.stringify(body),
    });
    return { status: res.status, data: (await res.json()) as Record<string, unknown> };
  }

  async function getJson(path: string, token?: string) {
    const res = await fetch(`${baseUrl}${path}`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    });
    return { status: res.status, data: (await res.json()) as Record<string, unknown> };
  }

  beforeEach(async () => {
    currentNowMs = Date.parse('2026-12-08T14:00:00.000Z');
    capturedEmails = [];
    shouldFailEmail = false;

    const config = loadConfig({
      databasePath: ':memory:',
      jwtAccessSecret: 'test-access-secret-1234567890',
      jwtRefreshSecret: 'test-refresh-secret-1234567890',
      otpHmacSecret: 'test-otp-hmac-secret-1234567890',
      otpTtlSeconds: 300,
      otpResendCooldownSeconds: 60,
      otpMaxAttempts: 5,
      email: {
        fromAddress: 'kharchaabook@gmail.com',
        fromName: 'KharchaaBook',
        provider: 'gmail_smtp',
        smtpHost: 'smtp.gmail.com',
        smtpPort: 587,
        smtpSecure: false,
        smtpRequireTls: true,
        smtpUsername: 'kharchaabook@gmail.com',
        smtpAppPassword: 'test-only-smtp-password',
        supportEmail: 'kharchaabook@gmail.com',
      },
    });

    instance = createApp({
      config,
      clock: () => currentNowMs,
      enableRateLimit: false,
      emailTransport: {
        async sendMail(msg) {
          if (shouldFailEmail) {
            throw new Error('SMTP connection refused');
          }
          capturedEmails.push(msg);
        },
      },
    });

    await new Promise<void>((resolve) => {
      server = instance.app.listen(0, '127.0.0.1', () => resolve());
    });
    const addr = server.address() as AddressInfo;
    baseUrl = `http://127.0.0.1:${addr.port}/api/v1/auth`;
  });

  afterEach(async () => {
    await new Promise<void>((resolve) => server.close(() => resolve()));
    instance.database.close();
  });

  it('enforces full 3-stage registration: Stage 1 OTP -> Stage 2 Verify -> Stage 3 Create Password -> Sign In', async () => {
    // Stage 1: Full Name + Email ONLY (no password yet)
    const stage1 = await postJson('/register/request-otp', {
      fullName: 'Aarav Sharma',
      email: 'aarav@example.com',
    });
    assert.equal(stage1.status, 200);
    assert.equal('otp' in stage1.data, false, 'OTP must never be exposed in API response');
    assert.equal(capturedEmails.length, 1);
    assert.match(capturedEmails[0].from, /KharchaaBook/);

    // Verify NO active user record exists in users table before OTP + password
    const userBeforeStage3 = instance.database.db
      .prepare('SELECT id FROM users WHERE email = ?')
      .get('aarav@example.com');
    assert.equal(userBeforeStage3, undefined);

    // Attempt to bypass Stage 2 with a fake registration token -> MUST fail
    const bypassAttempt = await postJson('/register/complete', {
      registrationToken: 'forged_token_1234567890abcdef',
      email: 'aarav@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    assert.equal(bypassAttempt.status, 401);

    const otp = extractSixDigitOtp(capturedEmails[0].text);

    // Confirm OTP stored as keyed hash, never plaintext
    const storedOtp = instance.database.db
      .prepare('SELECT otp_hash FROM otp_challenges WHERE email = ?')
      .get('aarav@example.com') as { otp_hash: string };
    assert.notEqual(storedOtp.otp_hash, otp);
    assert.equal(storedOtp.otp_hash.length, 64);

    // Stage 2: Verify OTP -> returns single-use email-bound registrationToken
    const stage2 = await postJson('/register/verify-otp', {
      email: 'aarav@example.com',
      otp,
    });
    assert.equal(stage2.status, 200);
    const registrationToken = stage2.data.registrationToken as string;
    assert.ok(registrationToken.length >= 20);

    // OTP cannot be reused
    const reuseOtp = await postJson('/register/verify-otp', {
      email: 'aarav@example.com',
      otp,
    });
    assert.equal(reuseOtp.status, 400);

    // Token bound to email: using it with a different email MUST fail
    const wrongEmailToken = await postJson('/register/complete', {
      registrationToken,
      email: 'attacker@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    assert.equal(wrongEmailToken.status, 403);

    // Stage 3: Complete registration with password + consent
    const stage3 = await postJson('/register/complete', {
      registrationToken,
      email: 'aarav@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    assert.equal(stage3.status, 201);
    assert.equal((stage3.data.user as { emailVerified: boolean }).emailVerified, true);
    assert.equal(capturedEmails.length, 2, 'Welcome email should be sent');

    // Registration token cannot be reused after account creation
    const reuseRegToken = await postJson('/register/complete', {
      registrationToken,
      email: 'aarav@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    assert.equal(reuseRegToken.status, 401);

    // Duplicate registration attempt rejected
    const dup = await postJson('/register/request-otp', {
      fullName: 'Aarav Again',
      email: 'aarav@example.com',
    });
    assert.equal(dup.status, 409);

    // Sign In works & protected /me succeeds
    const login = await postJson('/login', {
      email: 'aarav@example.com',
      password: 'Password@123',
      rememberMe: true,
    });
    assert.equal(login.status, 200);
    const accessToken = login.data.accessToken as string;

    const me = await getJson('/me', accessToken);
    assert.equal(me.status, 200);
    assert.equal((me.data.user as { fullName: string }).fullName, 'Aarav Sharma');

    // Logout revokes session
    await postJson('/logout', {}, accessToken);
    const afterLogout = await getJson('/me', accessToken);
    assert.equal(afterLogout.status, 401);
  });

  it('rejects incorrect OTPs, locks after 5 attempts, enforces 60s cooldown, expires after 5m, and invalidates on email change', async () => {
    await postJson('/register/request-otp', {
      fullName: 'Meera Nair',
      email: 'meera@example.com',
    });
    const firstOtp = extractSixDigitOtp(capturedEmails[0].text);

    // Immediate resend blocked by 60s server cooldown
    const tooSoon = await postJson('/register/resend-otp', {
      email: 'meera@example.com',
    });
    assert.equal(tooSoon.status, 429);
    assert.equal(tooSoon.data.code, 'RESEND_COOLDOWN');

    // Advance 61s -> resend generates new OTP & invalidates old OTP
    currentNowMs += 61_000;
    const resent = await postJson('/register/resend-otp', {
      email: 'meera@example.com',
    });
    assert.equal(resent.status, 200);
    const secondOtp = extractSixDigitOtp(capturedEmails[1].text);

    const oldOtpTry = await postJson('/register/verify-otp', {
      email: 'meera@example.com',
      otp: firstOtp,
    });
    assert.equal(oldOtpTry.status, 400);

    // 4 more wrong attempts -> 5th total attempt locks challenge
    for (let i = 0; i < 4; i++) {
      const bad = await postJson('/register/verify-otp', {
        email: 'meera@example.com',
        otp: '000000',
      });
      assert.equal(bad.status, 400);
    }
    const locked = await postJson('/register/verify-otp', {
      email: 'meera@example.com',
      otp: secondOtp,
    });
    assert.equal(locked.status, 400);

    // Advance 61s -> request fresh OTP then let it expire after 5m 1s
    currentNowMs += 61_000;
    await postJson('/register/resend-otp', { email: 'meera@example.com' });
    const thirdOtp = extractSixDigitOtp(capturedEmails[2].text);
    currentNowMs += 301_000;
    const expired = await postJson('/register/verify-otp', {
      email: 'meera@example.com',
      otp: thirdOtp,
    });
    assert.equal(expired.status, 400);
    assert.equal(expired.data.code, 'OTP_EXPIRED');

    // Changing email invalidates pending verification
    await postJson('/register/request-otp', {
      fullName: 'Meera Nair',
      email: 'meera2@example.com',
    });
    const otpForMeera2 = extractSixDigitOtp(capturedEmails[3].text);
    await postJson('/register/cancel', { email: 'meera2@example.com' });
    const afterCancel = await postJson('/register/verify-otp', {
      email: 'meera2@example.com',
      otp: otpForMeera2,
    });
    assert.equal(afterCancel.status, 400);
  });

  it('executes forgot password & reset password cleanly and handles SMTP failures without faking delivery', async () => {
    // Register user via 3 stages
    await postJson('/register/request-otp', {
      fullName: 'Kavya Iyer',
      email: 'kavya@example.com',
    });
    const regOtp = extractSixDigitOtp(capturedEmails[0].text);
    const v = await postJson('/register/verify-otp', {
      email: 'kavya@example.com',
      otp: regOtp,
    });
    await postJson('/register/complete', {
      registrationToken: v.data.registrationToken,
      email: 'kavya@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });

    const login = await postJson('/login', {
      email: 'kavya@example.com',
      password: 'Password@123',
    });
    const oldToken = login.data.accessToken as string;

    // Forgot password -> Verify reset OTP -> Confirm new password
    const forgot = await postJson('/forgot-password', { email: 'kavya@example.com' });
    assert.equal(forgot.status, 200);
    const resetOtp = extractSixDigitOtp(capturedEmails[2].text);

    const verifiedReset = await postJson('/password-reset/verify', {
      email: 'kavya@example.com',
      otp: resetOtp,
    });
    assert.equal(verifiedReset.status, 200);

    const confirmed = await postJson('/password-reset/confirm', {
      resetToken: verifiedReset.data.resetToken,
      newPassword: 'NewStrong@456',
    });
    assert.equal(confirmed.status, 200);

    // Old session revoked
    const revokedCheck = await getJson('/me', oldToken);
    assert.equal(revokedCheck.status, 401);

    // New password works
    const newLogin = await postJson('/login', {
      email: 'kavya@example.com',
      password: 'NewStrong@456',
    });
    assert.equal(newLogin.status, 200);

    // SMTP failure returns 503 and does not simulate success
    shouldFailEmail = true;
    const failedMail = await postJson('/register/request-otp', {
      fullName: 'Dev Kumar',
      email: 'dev@example.com',
    });
    assert.equal(failedMail.status, 503);
    assert.equal(failedMail.data.code, 'EMAIL_DELIVERY_FAILED');
  });
});
