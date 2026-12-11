import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { afterEach, beforeEach, describe, it } from 'node:test';
import { createApp, type AppInstance } from '../src/app.js';
import { loadConfig } from '../src/config/env.js';

interface SentEmail {
  to: string;
  subject: string;
  text: string;
}

describe('KharchaaBook Phase 4 Split Bills & Sub-Budget Top-Up Tests', () => {
  let instance: AppInstance;
  let baseUrl: string;
  let server: ReturnType<AppInstance['app']['listen']>;
  let sentEmails: SentEmail[] = [];
  let nowMs = Date.now();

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
    nowMs = Date.now();
    const config = loadConfig({
      databasePath: ':memory:',
      jwtAccessSecret: 'p4-access-secret',
      jwtRefreshSecret: 'p4-refresh-secret',
      otpHmacSecret: 'p4-otp-secret',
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
      clock: () => nowMs,
      enableRateLimit: false,
      emailTransport: {
        async sendMail(msg) {
          sentEmails.push({ to: msg.to, subject: msg.subject, text: msg.text });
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

  it('auto-matches incoming UPI credit (>= share), requires confirm once, sends 7-day cash reminder, and supports cash settlement', async () => {
    const token = await registerAndLogin('Sneha Patil', 'sneha@example.com');

    // Create an expense first, then split it across multiple friends (only allowed ONCE per payment!)
    const expenseRes = await req(
      'POST',
      '/finance/transactions',
      {
        amount: 900,
        type: 'expense',
        category: 'Food & Dining',
        merchant: 'Pizza Dinner',
        paymentSource: 'HDFC Bank',
        captureMethod: 'manual',
        occurredAt: new Date(nowMs).toISOString(),
      },
      token,
    );
    const expenseTxId = (expenseRes.data.transaction as { id: string }).id;
    const billDate = new Date(nowMs);
    const billMonth = `${billDate.getUTCFullYear()}-${String(billDate.getUTCMonth() + 1).padStart(2, '0')}`;

    // Create an UNEQUAL ₹900 split bill: Riya (₹400) and Rohan (₹200), User's share = ₹300
    const created = await req(
      'POST',
      '/splits',
      {
        transactionId: expenseTxId,
        title: 'Pizza Dinner',
        totalAmount: 900,
        category: 'Food & Dining',
        participants: [
          { friendName: 'Riya', shareAmount: 400 },
          { friendName: 'Rohan', shareAmount: 200 },
        ],
      },
      token,
    );
    assert.equal(created.status, 201);

    // While splits are still pending, totalSpent MUST remain ₹900
    const dashWhilePending = await req(
      'GET',
      `/finance/dashboard?month=${billMonth}`,
      undefined,
      token,
    );
    assert.equal(dashWhilePending.data.totalSpent, 900);

    // Attempting to split the SAME payment a second time MUST be rejected (409)!
    const duplicateSplit = await req(
      'POST',
      '/splits',
      {
        transactionId: expenseTxId,
        title: 'Pizza Dinner Again',
        totalAmount: 900,
        category: 'Food & Dining',
        participants: [{ friendName: 'Amit', shareAmount: 450 }],
      },
      token,
    );
    assert.equal(duplicateSplit.status, 409);
    const bill = created.data.bill as {
      id: string;
      participants: Array<{ id: string; friendName: string; status: string }>;
    };
    const riya = bill.participants.find((p) => p.friendName === 'Riya')!;
    const rohan = bill.participants.find((p) => p.friendName === 'Rohan')!;
    assert.equal(riya.status, 'pending');
    assert.equal(rohan.status, 'pending');

    // Incoming credit from RIYA SHARMA of ₹450 -> awaiting_confirmation (asks: is this split repayment?)
    await req(
      'POST',
      '/finance/transactions',
      {
        amount: 450,
        type: 'income',
        category: 'Transfer Received',
        merchant: 'RIYA SHARMA',
        paymentSource: 'SBI',
        captureMethod: 'sms_auto',
        occurredAt: new Date(nowMs + 60_000).toISOString(),
      },
      token,
    );

    // Even a lower/different credit from Rohan (₹150 < ₹200) MUST trigger a notification asking if it's a split repayment!
    await req(
      'POST',
      '/finance/transactions',
      {
        amount: 150,
        type: 'income',
        category: 'Transfer Received',
        merchant: 'Rohan Kulkarni',
        paymentSource: 'HDFC Bank',
        captureMethod: 'sms_auto',
        occurredAt: new Date(nowMs + 120_000).toISOString(),
      },
      token,
    );

    const listAfterCredit = await req('GET', '/splits', undefined, token);
    assert.equal(listAfterCredit.status, 200);
    assert.equal(listAfterCredit.data.awaitingConfirmationCount, 2);

    // Even when awaiting confirmation (not yet confirmed), totalSpent MUST still remain ₹900
    const dashAwaitingConfirm = await req(
      'GET',
      `/finance/dashboard?month=${billMonth}`,
      undefined,
      token,
    );
    assert.equal(dashAwaitingConfirm.data.totalSpent, 900);

    const bills1 = listAfterCredit.data.bills as Array<{
      participants: Array<{ id: string; status: string; matchedAmount: number | null }>;
    }>;
    const riyaState = bills1[0].participants.find((p) => p.id === riya.id)!;
    const rohanState = bills1[0].participants.find((p) => p.id === rohan.id)!;
    assert.equal(riyaState.status, 'awaiting_confirmation');
    assert.equal(riyaState.matchedAmount, 450);
    assert.equal(rohanState.status, 'awaiting_confirmation');
    assert.equal(rohanState.matchedAmount, 150);

    // User says "No, Not Split" on Rohan's ₹150 credit -> returns to pending
    const dismissedRohan = await req(
      'POST',
      `/splits/participants/${rohan.id}/dismiss-match`,
      {},
      token,
    );
    assert.equal(dismissedRohan.status, 200);
    assert.equal(
      (dismissedRohan.data.participant as Record<string, unknown>).status,
      'pending',
    );

    // User confirms Riya's settlement once -> marked settled (✓) -> totalSpent drops ₹900 -> ₹500!
    const confirmed = await req(
      'POST',
      `/splits/participants/${riya.id}/confirm`,
      {},
      token,
    );
    assert.equal(confirmed.status, 200);
    assert.equal(
      (confirmed.data.participant as Record<string, unknown>).status,
      'settled',
    );

    const dashAfterRiyaSettled = await req(
      'GET',
      `/finance/dashboard?month=${billMonth}`,
      undefined,
      token,
    );
    assert.equal(dashAfterRiyaSettled.data.totalSpent, 500);

    // Advance time by 7 days + 5 minutes (and sign in with fresh token since JWT TTL is 15m)
    nowMs += 7 * 24 * 60 * 60 * 1000 + 300_000;
    const freshLogin = await req('POST', '/auth/login', {
      email: 'sneha@example.com',
      password: 'Password@123',
    });
    const freshToken = freshLogin.data.accessToken as string;
    const listAfterWeek = await req('GET', '/splits', undefined, freshToken);
    assert.equal(listAfterWeek.status, 200);
    assert.equal(listAfterWeek.data.overdueWeekCount, 1);

    // Only notifications from the last 7 days are kept (old split_match_detected pruned; new split_reminder kept!)
    const alertsRes = await req('GET', '/parental/alerts', undefined, freshToken);
    const alerts = alertsRes.data.alerts as Array<Record<string, unknown>>;
    assert.ok(alerts.some((a) => a.alertType === 'split_reminder'));
    assert.equal(
      alerts.some((a) => a.alertType === 'split_match_detected'),
      false,
    );

    // User can delete a notification
    const reminderAlertId = alerts.find((a) => a.alertType === 'split_reminder')!
      .id as string;
    const delAlertRes = await req(
      'DELETE',
      `/parental/alerts/${reminderAlertId}`,
      undefined,
      freshToken,
    );
    assert.equal(delAlertRes.status, 200);
    const alertsAfterDel = await req('GET', '/parental/alerts', undefined, freshToken);
    assert.equal((alertsAfterDel.data.alerts as unknown[]).length, 0);

    // Rohan pays online from a DIFFERENT sender name ("Meera Kulkarni") -> user tags that online payment!
    const diffSenderTxRes = await req(
      'POST',
      '/finance/transactions',
      {
        amount: 200,
        type: 'income',
        category: 'Transfer Received',
        merchant: 'Meera Kulkarni',
        paymentSource: 'ICICI Bank',
        captureMethod: 'sms_auto',
        occurredAt: new Date(nowMs + 60_000).toISOString(),
      },
      freshToken,
    );
    const diffSenderTxId = (diffSenderTxRes.data.transaction as { id: string }).id;

    const candidatesRes = await req(
      'GET',
      `/splits/participants/${rohan.id}/candidate-credits`,
      undefined,
      freshToken,
    );
    assert.equal(candidatesRes.status, 200);
    const candidates = candidatesRes.data.candidates as Array<{
      id: string;
      matchLabel: string;
    }>;
    assert.ok(candidates.some((c) => c.id === diffSenderTxId));

    const onlineSettled = await req(
      'POST',
      `/splits/participants/${rohan.id}/settle-online`,
      { transactionId: diffSenderTxId },
      freshToken,
    );
    assert.equal(onlineSettled.status, 200);
    assert.equal(
      (onlineSettled.data.participant as Record<string, unknown>).settledVia,
      'online_tagged',
    );
    assert.equal(
      (onlineSettled.data.participant as Record<string, unknown>).matchedSender,
      'Meera Kulkarni',
    );

    // Entire bill settled -> totalSpent drops ₹500 -> ₹300 (User's own ₹300 share!)
    const dashAfterAllSettled = await req(
      'GET',
      `/finance/dashboard?month=${billMonth}`,
      undefined,
      freshToken,
    );
    assert.equal(dashAfterAllSettled.data.totalSpent, 300);

    const finalList = await req('GET', '/splits', undefined, freshToken);
    assert.equal(finalList.data.totalPendingAmount, 0);
  });

  it('allows linked child to request sub-budget top-up, emails parent, and auto-increases sub-budget & monthly budget on approval', async () => {
    const parentToken = await registerAndLogin('Sneha Patil', 'parent@example.com');
    const childToken = await registerAndLogin('Aarav Patil', 'aarav@example.com');

    // Link child via OTP
    const otpReq = await req(
      'POST',
      '/parental/children/request-otp',
      { childEmail: 'aarav@example.com', relationship: 'Son' },
      parentToken,
    );
    const verify = await req(
      'POST',
      '/parental/children/verify-otp',
      { inviteId: otpReq.data.inviteId, otp: lastOtpFor('aarav@example.com') },
      parentToken,
    );
    const linkId = verify.data.linkId as string;

    // Parent sets ₹5,000 budget with Books & Study ₹1,500
    const splitRes = await req(
      'PUT',
      `/parental/children/${linkId}/budget`,
      {
        monthlyBudget: 5000,
        subBudgets: [
          { name: 'Books & Study', category: 'Education', limitAmount: 1500 },
        ],
      },
      parentToken,
    );
    const subId = (
      (splitRes.data.child as Record<string, unknown>).subBudgets as Array<{
        id: string;
      }>
    )[0].id;

    // Child requests +₹500 top-up for Books & Study
    sentEmails = [];
    const topupReq = await req(
      'POST',
      '/parental/topup-requests',
      {
        subBudgetId: subId,
        requestedAmount: 500,
        reason: 'Need extra textbook for exams',
      },
      childToken,
    );
    assert.equal(topupReq.status, 201);
    const requestId = (topupReq.data.request as Record<string, unknown>)
      .id as string;

    // Parent received email notification
    assert.equal(sentEmails.length, 1);
    assert.equal(sentEmails[0].to, 'parent@example.com');
    assert.match(sentEmails[0].subject, /Top-Up Request/i);

    // Parent approves in 1 tap
    sentEmails = [];
    const decideRes = await req(
      'POST',
      `/parental/topup-requests/${requestId}/decide`,
      { decision: 'approved', responseNote: 'Study well!' },
      parentToken,
    );
    assert.equal(decideRes.status, 200);
    assert.equal(
      (decideRes.data.request as Record<string, unknown>).status,
      'approved',
    );

    // Child received approval email
    assert.equal(sentEmails.length, 1);
    assert.equal(sentEmails[0].to, 'aarav@example.com');
    assert.match(sentEmails[0].subject, /Approved/i);

    // Child's Dashboard monthly budget bumped to ₹5,500 & Books sub-budget bumped to ₹2,000!
    const childDash = await req('GET', '/finance/dashboard', undefined, childToken);
    assert.equal(childDash.data.monthlyBudget, 5500);

    const childOverview = await req(
      'GET',
      '/parental/overview',
      undefined,
      childToken,
    );
    const sup = childOverview.data.childSupervision as {
      monthlyBudget: number;
      subBudgets: Array<{ limitAmount: number }>;
    };
    assert.equal(sup.monthlyBudget, 5500);
    assert.equal(sup.subBudgets[0].limitAmount, 2000);
  });

  it('deletes account permanently with password verification, blocks supervised child, and releases children when parent deletes', async () => {
    const parentToken = await registerAndLogin('Parent Admin', 'delparent@example.com');
    const childToken = await registerAndLogin('Child User', 'delchild@example.com');

    // Link child via OTP
    const otpReq = await req(
      'POST',
      '/parental/children/request-otp',
      { childEmail: 'delchild@example.com', relationship: 'Son' },
      parentToken,
    );
    await req(
      'POST',
      '/parental/children/verify-otp',
      { inviteId: otpReq.data.inviteId, otp: lastOtpFor('delchild@example.com') },
      parentToken,
    );

    // 1. Supervised child CANNOT delete account while under active Parental Control
    const childBlocked = await req(
      'DELETE',
      '/auth/account',
      { password: 'Password@123' },
      childToken,
    );
    assert.equal(childBlocked.status, 403);

    // 2. Wrong password rejected (401)
    const wrongPass = await req(
      'DELETE',
      '/auth/account',
      { password: 'WrongPassword@1' },
      parentToken,
    );
    assert.equal(wrongPass.status, 401);

    // 3. Parent deletes account with valid password -> succeeds & releases child
    const parentDel = await req(
      'DELETE',
      '/auth/account',
      { password: 'Password@123' },
      parentToken,
    );
    assert.equal(parentDel.status, 200);
    assert.equal(parentDel.data.deleted, true);

    // Parent's token & login are now permanently invalid
    const parentMe = await req('GET', '/auth/me', undefined, parentToken);
    assert.equal(parentMe.status, 401);
    const parentLogin = await req('POST', '/auth/login', {
      email: 'delparent@example.com',
      password: 'Password@123',
    });
    assert.equal(parentLogin.status, 401);

    // 4. Child is now released and CAN delete their own account cleanly!
    const childOverview = await req('GET', '/parental/overview', undefined, childToken);
    assert.equal(childOverview.data.childSupervision, null);

    const childDel = await req(
      'DELETE',
      '/auth/account',
      { password: 'Password@123' },
      childToken,
    );
    assert.equal(childDel.status, 200);
    assert.equal(childDel.data.deleted, true);
  });
});
