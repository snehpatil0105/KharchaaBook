import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { afterEach, beforeEach, describe, it } from 'node:test';
import { createApp, type AppInstance } from '../src/app.js';
import { loadConfig } from '../src/config/env.js';

describe('KharchaaBook Phase 2 Finance & Auto-Sync Backend Tests', () => {
  let instance: AppInstance;
  let baseUrl: string;
  let server: ReturnType<AppInstance['app']['listen']>;
  let capturedOtp = '';

  async function req(
    method: string,
    path: string,
    body?: unknown,
    token?: string,
  ) {
    const res = await fetch(`${baseUrl}${path}`, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    return { status: res.status, data: (await res.json()) as Record<string, unknown> };
  }

  beforeEach(async () => {
    const config = loadConfig({
      databasePath: ':memory:',
      jwtAccessSecret: 'finance-test-access-secret',
      jwtRefreshSecret: 'finance-test-refresh-secret',
      otpHmacSecret: 'finance-test-otp-secret',
      email: {
        fromAddress: 'kharchaabook@gmail.com',
        fromName: 'KharchaaBook',
        provider: 'gmail_smtp',
        smtpHost: 'smtp.gmail.com',
        smtpPort: 587,
        smtpSecure: false,
        smtpRequireTls: true,
        smtpUsername: 'kharchaabook@gmail.com',
        smtpAppPassword: 'test',
        supportEmail: 'kharchaabook@gmail.com',
      },
    });

    instance = createApp({
      config,
      enableRateLimit: false,
      emailTransport: {
        async sendMail(msg) {
          const m = msg.text.match(/\b(\d{6})\b/);
          if (m) capturedOtp = m[1];
        },
      },
    });

    await new Promise<void>((resolve) => {
      server = instance.app.listen(0, '127.0.0.1', () => resolve());
    });
    const addr = server.address() as AddressInfo;
    baseUrl = `http://127.0.0.1:${addr.port}/api/v1`;
  });

  afterEach(async () => {
    await new Promise<void>((resolve) => server.close(() => resolve()));
    instance.database.close();
  });

  it('protects finance endpoints, syncs SMS/UPI batches with deduplication, updates budget, and aggregates dashboard', async () => {
    // Unauthenticated access rejected
    const unauth = await req('GET', '/finance/dashboard');
    assert.equal(unauth.status, 401);

    // Register & sign in via unchanged Phase 1 3-stage auth
    await req('POST', '/auth/register/request-otp', {
      fullName: 'Sneha Patil',
      email: 'sneha@example.com',
    });
    const verified = await req('POST', '/auth/register/verify-otp', {
      email: 'sneha@example.com',
      otp: capturedOtp,
    });
    await req('POST', '/auth/register/complete', {
      registrationToken: verified.data.registrationToken,
      email: 'sneha@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    const login = await req('POST', '/auth/login', {
      email: 'sneha@example.com',
      password: 'Password@123',
    });
    const token = login.data.accessToken as string;

    // Set monthly budget to 25000
    const budget = await req('PUT', '/finance/budget', { monthlyBudget: 25000 }, token);
    assert.equal(budget.status, 200);
    assert.equal(budget.data.monthlyBudget, 25000);

    // Sync batch of auto-detected SMS/UPI payments (including duplicate UTR)
    const nowIso = new Date().toISOString();
    const sync = await req(
      'POST',
      '/finance/transactions/sync-batch',
      {
        transactions: [
          {
            amount: 450,
            type: 'expense',
            category: 'Food & Dining',
            merchant: 'Swiggy',
            paymentSource: 'HDFC Bank',
            captureMethod: 'sms_auto',
            referenceId: 'UTR10000001',
            occurredAt: nowIso,
          },
          {
            amount: 450,
            type: 'expense',
            category: 'Food & Dining',
            merchant: 'Swiggy',
            paymentSource: 'Google Pay',
            captureMethod: 'notification_auto',
            referenceId: 'UTR10000001',
            occurredAt: nowIso,
          },
          {
            amount: 1200,
            type: 'expense',
            category: 'Shopping',
            merchant: 'Myntra',
            paymentSource: 'ICICI Bank',
            captureMethod: 'sms_auto',
            referenceId: 'UTR10000002',
            occurredAt: nowIso,
          },
          {
            amount: 35000,
            type: 'income',
            category: 'Salary & Income',
            merchant: 'Monthly Salary',
            paymentSource: 'HDFC Bank',
            captureMethod: 'sms_auto',
            referenceId: 'NEFT99999999',
            occurredAt: nowIso,
          },
        ],
      },
      token,
    );

    assert.equal(sync.status, 200);
    assert.equal(sync.data.insertedCount, 3);
    assert.equal(sync.data.skippedDuplicatesCount, 1);

    // Dashboard summary accurately aggregates real SQLite data
    const dash = await req('GET', '/finance/dashboard', undefined, token);
    assert.equal(dash.status, 200);
    assert.equal(dash.data.monthlyBudget, 25000);
    assert.equal(dash.data.totalSpent, 1650);
    assert.equal(dash.data.totalIncome, 35000);
    assert.equal(dash.data.autoCapturedCount, 3);
    assert.equal((dash.data.sevenDayTrend as unknown[]).length, 7);
    assert.equal((dash.data.categoryBreakdown as unknown[]).length, 2);
  });

  it('preserves multiple simultaneous bank messages and compacts >7-day history into monthly category totals', async () => {
    await req('POST', '/auth/register/request-otp', {
      fullName: 'Sneha Patil',
      email: 'rollup@example.com',
    });
    const verified = await req('POST', '/auth/register/verify-otp', {
      email: 'rollup@example.com',
      otp: capturedOtp,
    });
    await req('POST', '/auth/register/complete', {
      registrationToken: verified.data.registrationToken,
      email: 'rollup@example.com',
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    const login = await req('POST', '/auth/login', {
      email: 'rollup@example.com',
      password: 'Password@123',
    });
    const token = login.data.accessToken as string;

    const now = new Date();
    const todayIso = now.toISOString();
    // Same month, 8 days ago (or if early in month, use 10 days ago in previous month)
    const tenDaysAgo = new Date(now.getTime() - 10 * 24 * 60 * 60 * 1000);
    const oldMonth = `${tenDaysAgo.getUTCFullYear()}-${String(tenDaysAgo.getUTCMonth() + 1).padStart(2, '0')}`;

    // 1. Multi-message test: Two bank messages with SAME UTR (SBI Debit + BOI Credit) BOTH saved!
    const multiSync = await req(
      'POST',
      '/finance/transactions/sync-batch',
      {
        transactions: [
          {
            amount: 150,
            type: 'expense',
            category: 'Food & Dining',
            merchant: 'Sneha Food Centre',
            paymentSource: 'SBI',
            captureMethod: 'sms_auto',
            referenceId: 'UTR55555555',
            occurredAt: todayIso,
          },
          {
            amount: 150,
            type: 'income',
            category: 'Transfer Received',
            merchant: 'Bank of India Credit',
            paymentSource: 'Bank of India',
            captureMethod: 'sms_auto',
            referenceId: 'UTR55555555',
            occurredAt: todayIso,
          },
          // Older than 7 days -> should roll up into category totals, NOT individual history
          {
            amount: 850,
            type: 'expense',
            category: 'Food & Dining',
            merchant: 'Old Food Expense',
            paymentSource: 'HDFC Bank',
            captureMethod: 'sms_auto',
            referenceId: 'UTR_OLD_1',
            occurredAt: tenDaysAgo.toISOString(),
          },
        ],
      },
      token,
    );
    assert.equal(multiSync.status, 200);
    assert.equal(multiSync.data.insertedCount, 3);

    // Individual history keeps ONLY last 7 days (the 2 today messages, NOT the 10-day-old one!)
    const txList = await req('GET', '/finance/transactions', undefined, token);
    assert.equal(txList.status, 200);
    assert.equal((txList.data.transactions as unknown[]).length, 2);

    // Old month's dashboard still reflects the ₹850 Food & Dining category rollup accurately!
    const oldMonthDash = await req(
      'GET',
      `/finance/dashboard?month=${oldMonth}`,
      undefined,
      token,
    );
    assert.equal(oldMonthDash.status, 200);
    const archived = oldMonthDash.data.archivedCategoryTotals as Array<{
      category: string;
      amount: number;
      transactionCount: number;
    }>;
    assert.ok(archived.some((a) => a.category === 'Food & Dining' && a.amount === 850));
  });
});
