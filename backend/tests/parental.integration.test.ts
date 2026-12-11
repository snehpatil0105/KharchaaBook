import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { afterEach, beforeEach, describe, it } from 'node:test';
import { createApp, type AppInstance } from '../src/app.js';
import { loadConfig } from '../src/config/env.js';

interface SentEmail {
  from: string;
  to: string;
  subject: string;
  text: string;
  html: string;
}

describe('KharchaaBook Phase 3 Multi-Child Parental & Family Supervision Tests', () => {
  let instance: AppInstance;
  let baseUrl: string;
  let server: ReturnType<AppInstance['app']['listen']>;
  let sentEmails: SentEmail[] = [];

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
    return {
      status: res.status,
      data: (await res.json()) as Record<string, unknown>,
    };
  }

  function lastOtpFor(email: string): string {
    const matching = sentEmails.filter(
      (m) => m.to.toLowerCase() === email.toLowerCase(),
    );
    const latest = matching[matching.length - 1];
    assert.ok(latest, `Expected email sent to ${email}`);
    const m = latest.text.match(/\b(\d{6})\b/);
    assert.ok(m, `Expected 6-digit OTP in email to ${email}`);
    return m[1];
  }

  async function registerAndLogin(fullName: string, email: string): Promise<string> {
    await req('POST', '/auth/register/request-otp', { fullName, email });
    const otp = lastOtpFor(email);
    const verified = await req('POST', '/auth/register/verify-otp', { email, otp });
    await req('POST', '/auth/register/complete', {
      registrationToken: verified.data.registrationToken,
      email,
      password: 'Password@123',
      acceptedTerms: true,
      acceptedPrivacy: true,
    });
    const login = await req('POST', '/auth/login', {
      email,
      password: 'Password@123',
    });
    return login.data.accessToken as string;
  }

  beforeEach(async () => {
    sentEmails = [];
    const config = loadConfig({
      databasePath: ':memory:',
      jwtAccessSecret: 'parental-test-access',
      jwtRefreshSecret: 'parental-test-refresh',
      otpHmacSecret: 'parental-test-otp',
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
          sentEmails.push(msg);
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

  it('links multiple child nodes via OTP, enforces 1-admin hierarchy, tracks divided sub-budgets, and sends in-app + Gmail overspend alerts', async () => {
    const parentToken = await registerAndLogin('Sneha Patil', 'parent@example.com');
    const child1Token = await registerAndLogin('Aarav Patil', 'aarav@example.com');
    const child2Token = await registerAndLogin('Ananya Patil', 'ananya@example.com');

    // Enable Parental Control as Parent Admin
    const settingsRes = await req(
      'PUT',
      '/parental/settings',
      { enabled: true, role: 'parent', familyName: 'Patil Family' },
      parentToken,
    );
    assert.equal(settingsRes.status, 200);

    // 1. Link Child 1 via OTP sent to child1 email
    const otpReq1 = await req(
      'POST',
      '/parental/children/request-otp',
      { childEmail: 'aarav@example.com', relationship: 'Son' },
      parentToken,
    );
    assert.equal(otpReq1.status, 200);
    const invite1Id = otpReq1.data.inviteId as string;
    const child1Otp = lastOtpFor('aarav@example.com');

    // Wrong OTP rejected
    const badVerify = await req(
      'POST',
      '/parental/children/verify-otp',
      { inviteId: invite1Id, otp: child1Otp === '111111' ? '222222' : '111111' },
      parentToken,
    );
    assert.equal(badVerify.status, 400);

    // Correct OTP links Child 1
    const goodVerify1 = await req(
      'POST',
      '/parental/children/verify-otp',
      { inviteId: invite1Id, otp: child1Otp },
      parentToken,
    );
    assert.equal(goodVerify1.status, 201);
    const link1Id = goodVerify1.data.linkId as string;

    // 2. Link Child 2 via OTP (multiple children under one admin!)
    const otpReq2 = await req(
      'POST',
      '/parental/children/request-otp',
      { childEmail: 'ananya@example.com', relationship: 'Daughter' },
      parentToken,
    );
    assert.equal(otpReq2.status, 200);
    const invite2Id = otpReq2.data.inviteId as string;
    const child2Otp = lastOtpFor('ananya@example.com');

    const goodVerify2 = await req(
      'POST',
      '/parental/children/verify-otp',
      { inviteId: invite2Id, otp: child2Otp },
      parentToken,
    );
    assert.equal(goodVerify2.status, 201);
    const link2Id = goodVerify2.data.linkId as string;

    // Enforce 1-Admin -> Child Nodes rule: linked child cannot add another child
    const childTriesAdmin = await req(
      'POST',
      '/parental/children/request-otp',
      { childEmail: 'ananya@example.com' },
      child1Token,
    );
    assert.equal(childTriesAdmin.status, 409);

    // Rule 1: Child CANNOT remove/leave, disable parental control, or switch role
    const childTriesLeave = await req(
      'DELETE',
      `/parental/children/${link1Id}`,
      undefined,
      child1Token,
    );
    assert.equal(childTriesLeave.status, 403);

    const childTriesDisable = await req(
      'PUT',
      '/parental/settings',
      { enabled: false },
      child1Token,
    );
    assert.equal(childTriesDisable.status, 403);

    const childTriesParentRole = await req(
      'PUT',
      '/parental/settings',
      { role: 'parent' },
      child1Token,
    );
    assert.equal(childTriesParentRole.status, 403);

    // 3. Divide Child 1's ₹5,000 budget into sub-budgets (reject if split exceeds total)
    const badSplit = await req(
      'PUT',
      `/parental/children/${link1Id}/budget`,
      {
        monthlyBudget: 5000,
        subBudgets: [
          { name: 'Food', category: 'Food & Dining', limitAmount: 3000 },
          { name: 'Shopping', category: 'Shopping', limitAmount: 3000 },
        ],
      },
      parentToken,
    );
    assert.equal(badSplit.status, 400);

    const goodSplit1 = await req(
      'PUT',
      `/parental/children/${link1Id}/budget`,
      {
        monthlyBudget: 5000,
        alertInApp: true,
        alertEmail: true,
        subBudgets: [
          { name: 'Canteen & Food', category: 'Food & Dining', limitAmount: 2000 },
          { name: 'Shopping', category: 'Shopping', limitAmount: 1000 },
          { name: 'College Commute', category: 'Transport', limitAmount: 1000 },
        ],
      },
      parentToken,
    );
    assert.equal(goodSplit1.status, 200);

    // Rule 2: Parent-set budget displays on Child's Dashboard & cannot be changed by Child
    const childDash = await req('GET', '/finance/dashboard', undefined, child1Token);
    assert.equal(childDash.status, 200);
    assert.equal(childDash.data.monthlyBudget, 5000);
    assert.equal(childDash.data.budgetLockedByParent, true);

    const childTriesEditBudget = await req(
      'PUT',
      '/finance/budget',
      { monthlyBudget: 99999 },
      child1Token,
    );
    assert.equal(childTriesEditBudget.status, 403);

    // Rule 2b: Parent saves an expense on Child -> displays on Child's Dashboard & Child cannot edit/delete it
    const parentAddsExpense = await req(
      'POST',
      `/parental/children/${link1Id}/expenses`,
      {
        amount: 300,
        category: 'Transport',
        merchant: 'Bus Pass',
        note: 'Monthly pass',
      },
      parentToken,
    );
    assert.equal(parentAddsExpense.status, 201);

    const childDashWithParentExp = await req(
      'GET',
      '/finance/dashboard',
      undefined,
      child1Token,
    );
    const childRecent = childDashWithParentExp.data.recentTransactions as Array<
      Record<string, unknown>
    >;
    const lockedTx = childRecent.find((t) => t.merchant === 'Bus Pass');
    assert.ok(lockedTx);
    assert.equal(lockedTx.isLockedByParent, true);

    const childTriesEditLocked = await req(
      'PUT',
      `/finance/transactions/${lockedTx.id as string}`,
      { amount: 1 },
      child1Token,
    );
    assert.equal(childTriesEditLocked.status, 403);

    const childTriesDeleteLocked = await req(
      'DELETE',
      `/finance/transactions/${lockedTx.id as string}`,
      undefined,
      child1Token,
    );
    assert.equal(childTriesDeleteLocked.status, 403);

    const goodSplit2 = await req(
      'PUT',
      `/parental/children/${link2Id}/budget`,
      {
        monthlyBudget: 4000,
        alertInApp: true,
        alertEmail: true,
        subBudgets: [
          { name: 'Books & Tuition', category: 'Education', limitAmount: 2500 },
        ],
      },
      parentToken,
    );
    assert.equal(goodSplit2.status, 200);

    // 4. Child 1 spends ₹1,300 on Shopping (crosses Shopping ₹1,000 sub-budget!) via auto SMS sync
    const nowIso = new Date().toISOString();
    sentEmails = []; // reset to track overspend alert emails cleanly
    const tx1 = await req(
      'POST',
      '/finance/transactions/sync-batch',
      {
        transactions: [
          {
            amount: 1300,
            type: 'expense',
            category: 'Shopping',
            merchant: 'Myntra',
            paymentSource: 'SBI UPI',
            captureMethod: 'sms_auto',
            referenceId: 'UTR900001',
            occurredAt: nowIso,
          },
        ],
      },
      child1Token,
    );
    assert.equal(tx1.status, 200);

    // Rule 4 & 5: BOTH Parent AND Child receive official Gmail overspend email for Shopping!
    assert.equal(sentEmails.length, 2);
    assert.ok(sentEmails.some((m) => m.to === 'parent@example.com'));
    assert.ok(sentEmails.some((m) => m.to === 'aarav@example.com'));

    // Second Shopping expense should NOT spam duplicate email for same limit
    await req(
      'POST',
      '/finance/transactions',
      {
        amount: 200,
        type: 'expense',
        category: 'Shopping',
        merchant: 'Amazon',
        paymentSource: 'Manual',
        captureMethod: 'manual',
        occurredAt: nowIso,
      },
      child1Token,
    );
    assert.equal(sentEmails.length, 2);

    // Child 1 spends ₹4,000 more on Food -> crosses BOTH Food sub-budget AND Overall ₹5,000 limit!
    await req(
      'POST',
      '/finance/transactions',
      {
        amount: 4000,
        type: 'expense',
        category: 'Food & Dining',
        merchant: 'Zomato Party',
        paymentSource: 'HDFC UPI',
        captureMethod: 'manual',
        occurredAt: nowIso,
      },
      child1Token,
    );
    // 2 more breaches x 2 recipients (Parent + Child) = 4 more emails -> 6 total
    assert.equal(sentEmails.length, 6);

    // Child 2 spends ₹1,000 on Education (within limit -> no new email)
    await req(
      'POST',
      '/finance/transactions',
      {
        amount: 1000,
        type: 'expense',
        category: 'Education',
        merchant: 'Bookstore',
        paymentSource: 'GPay',
        captureMethod: 'manual',
        occurredAt: nowIso,
      },
      child2Token,
    );
    assert.equal(sentEmails.length, 6);

    // 5. Verify Parent Overview aggregates BOTH children & exposes ONLY category-wise data (Rule 3)
    const overview = await req('GET', '/parental/overview', undefined, parentToken);
    assert.equal(overview.status, 200);
    const fam = overview.data.familySummary as Record<string, number>;
    assert.equal(fam.totalMembers, 2);
    assert.equal(fam.totalAllocatedBudget, 9000);
    assert.equal(fam.totalSpent, 6800); // 300 + 1300 + 200 + 4000 + 1000
    assert.equal(fam.overspentMembersCount, 1);

    const childrenList = overview.data.children as Array<Record<string, unknown>>;
    assert.equal(childrenList[0].recentExpenses, undefined);
    assert.ok(Array.isArray(childrenList[0].categoryBreakdown));
    assert.equal((childrenList[0].categoryBreakdown as unknown[]).length, 3);

    // Verify Parent Alerts & Mark Read
    const alertsRes = await req('GET', '/parental/alerts', undefined, parentToken);
    assert.equal(alertsRes.status, 200);
    const alerts = alertsRes.data.alerts as Array<Record<string, unknown>>;
    assert.ok(alerts.length >= 4); // 2 link_verified + Shopping + Food + Overall

    await req('POST', '/parental/alerts/mark-read', {}, parentToken);
    const overviewAfterRead = await req('GET', '/parental/overview', undefined, parentToken);
    assert.equal(overviewAfterRead.data.unreadAlertsCount, 0);

    // Verify Child 1 sees their supervision & divided budgets
    const childOverview = await req('GET', '/parental/overview', undefined, child1Token);
    assert.equal(childOverview.status, 200);
    const sup = childOverview.data.childSupervision as Record<string, unknown>;
    assert.equal(sup.parentName, 'Sneha Patil');
    assert.equal(sup.monthlyBudget, 5000);
    assert.equal(sup.totalSpent, 5800);
    assert.equal(sup.isOverallCrossed, true);
    assert.equal((sup.subBudgets as unknown[]).length, 3);

    // Rule 1b: Parent CAN remove Child 2
    const parentRemovesChild2 = await req(
      'DELETE',
      `/parental/children/${link2Id}`,
      undefined,
      parentToken,
    );
    assert.equal(parentRemovesChild2.status, 200);

    // Issue 2: Turning OFF Parental Control on Parent releases remaining Child 1
    // immediately so Child 1 can set their own monthly budget freely!
    const parentTurnsOff = await req(
      'PUT',
      '/parental/settings',
      { enabled: false },
      parentToken,
    );
    assert.equal(parentTurnsOff.status, 200);

    const child1OverviewAfterRelease = await req(
      'GET',
      '/parental/overview',
      undefined,
      child1Token,
    );
    assert.equal(child1OverviewAfterRelease.status, 200);
    assert.equal(child1OverviewAfterRelease.data.childSupervision, null);

    const child1SetsOwnBudget = await req(
      'PUT',
      '/finance/budget',
      { monthlyBudget: 12000 },
      child1Token,
    );
    assert.equal(child1SetsOwnBudget.status, 200);
    assert.equal(child1SetsOwnBudget.data.monthlyBudget, 12000);

    // Issue 1: Auto-captured decoded transaction locks Amount/Category/Mode,
    // while unknown 'Others' category & generic Bank SMS mode remain editable.
    const autoDecoded = await req(
      'POST',
      '/finance/transactions',
      {
        amount: 250,
        type: 'expense',
        category: 'Food & Dining',
        merchant: 'Sneha Food Centre',
        paymentSource: 'Google Pay',
        captureMethod: 'notification_auto',
        categoryLocked: true,
        modeLocked: true,
        occurredAt: nowIso,
      },
      child1Token,
    );
    assert.equal(autoDecoded.status, 201);
    const decodedTx = autoDecoded.data.transaction as Record<string, unknown>;
    assert.equal(decodedTx.categoryLocked, true);
    assert.equal(decodedTx.modeLocked, true);

    const tryTamperCategory = await req(
      'PUT',
      `/finance/transactions/${decodedTx.id as string}`,
      { category: 'Others' },
      child1Token,
    );
    assert.equal(tryTamperCategory.status, 403);

    const tryTamperMode = await req(
      'PUT',
      `/finance/transactions/${decodedTx.id as string}`,
      { paymentSource: 'PhonePe' },
      child1Token,
    );
    assert.equal(tryTamperMode.status, 403);

    const autoUnknown = await req(
      'POST',
      '/finance/transactions',
      {
        amount: 10,
        type: 'expense',
        category: 'Others',
        merchant: 'Anita Deshmukh',
        paymentSource: 'SBI',
        captureMethod: 'sms_auto',
        categoryLocked: false,
        modeLocked: false,
        occurredAt: nowIso,
      },
      child1Token,
    );
    assert.equal(autoUnknown.status, 201);
    const unknownTx = autoUnknown.data.transaction as Record<string, unknown>;
    assert.equal(unknownTx.categoryLocked, false);
    assert.equal(unknownTx.modeLocked, false);

    // Unknown category & generic bank SMS mode CAN be updated cleanly!
    const updateUnknown = await req(
      'PUT',
      `/finance/transactions/${unknownTx.id as string}`,
      { category: 'Groceries', paymentSource: 'Google Pay' },
      child1Token,
    );
    assert.equal(updateUnknown.status, 200);

    // Rule 5b: Personal budget overspend sends email + in-app notification
    sentEmails = [];
    await req('PUT', '/finance/budget', { monthlyBudget: 1000 }, parentToken);
    await req(
      'POST',
      '/finance/transactions',
      {
        amount: 1500,
        type: 'expense',
        category: 'Groceries',
        merchant: 'DMart',
        paymentSource: 'Manual',
        captureMethod: 'manual',
        occurredAt: nowIso,
      },
      parentToken,
    );
    assert.equal(sentEmails.length, 1);
    assert.equal(sentEmails[0].to, 'parent@example.com');
  });
});
