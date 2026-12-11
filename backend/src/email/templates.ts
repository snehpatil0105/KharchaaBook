export interface RenderedEmail {
  subject: string;
  html: string;
  text: string;
}

function escapeHtml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function wrapLayout(params: {
  title: string;
  preheader: string;
  bodyHtml: string;
  supportEmail: string;
}): string {
  const supportBlock = params.supportEmail
    ? `<p style="margin:8px 0 0;color:#64748B;font-size:12px;">Need help? Contact us at <a href="mailto:${escapeHtml(params.supportEmail)}" style="color:#0F766E;text-decoration:none;">${escapeHtml(params.supportEmail)}</a></p>`
    : '';

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapeHtml(params.title)}</title>
</head>
<body style="margin:0;padding:0;background-color:#F8FAFC;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Inter,Roboto,Helvetica,Arial,sans-serif;color:#1E293B;">
  <span style="display:none;max-height:0;overflow:hidden;opacity:0;">${escapeHtml(params.preheader)}</span>
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background-color:#F8FAFC;padding:32px 16px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:540px;background-color:#FFFFFF;border:1px solid #E2E8F0;border-radius:16px;overflow:hidden;">
          <tr>
            <td style="padding:24px 32px;background-color:#F0FDFA;border-bottom:1px solid #E2E8F0;">
              <table role="presentation" cellspacing="0" cellpadding="0">
                <tr>
                  <td style="width:36px;height:36px;background-color:#0F766E;border-radius:10px;text-align:center;vertical-align:middle;color:#FFFFFF;font-weight:700;font-size:18px;">K</td>
                  <td style="padding-left:12px;">
                    <div style="font-size:18px;font-weight:700;color:#0F766E;letter-spacing:-0.3px;">KharchaaBook</div>
                    <div style="font-size:12px;color:#64748B;">Smart Expense &amp; Family Finance</div>
                  </td>
                </tr>
              </table>
            </td>
          </tr>
          <tr>
            <td style="padding:32px;">
              ${params.bodyHtml}
            </td>
          </tr>
          <tr>
            <td style="padding:20px 32px;background-color:#F8FAFC;border-top:1px solid #E2E8F0;text-align:center;">
              <p style="margin:0;color:#64748B;font-size:12px;">Sent securely by <strong>KharchaaBook</strong></p>
              ${supportBlock}
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

export function buildRegistrationOtpEmail(params: {
  fullName: string;
  otp: string;
  expiresMinutes: number;
  supportEmail: string;
}): RenderedEmail {
  const safeName = escapeHtml(params.fullName);
  const safeOtp = escapeHtml(params.otp);
  const subject = 'Verify your KharchaaBook account';

  const bodyHtml = `
    <h1 style="margin:0 0 12px;font-size:22px;font-weight:700;color:#1E293B;">Verify your email address</h1>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeName},</p>
    <p style="margin:0 0 20px;font-size:15px;line-height:1.6;color:#334155;">
      Welcome to <strong>KharchaaBook</strong>! Please use the verification code below to complete your registration:
    </p>
    <div style="margin:24px 0;padding:20px;background-color:#F0FDFA;border:1px solid #99F6E4;border-radius:12px;text-align:center;">
      <div style="font-size:12px;text-transform:uppercase;letter-spacing:1.2px;color:#0F766E;font-weight:600;margin-bottom:8px;">Verification Code</div>
      <div style="font-size:34px;font-weight:800;letter-spacing:10px;color:#0F766E;font-family:'Courier New',monospace;">${safeOtp}</div>
    </div>
    <p style="margin:0 0 12px;font-size:14px;line-height:1.6;color:#475569;">
      This verification code is valid for <strong>${params.expiresMinutes} minutes</strong>.
    </p>
    <p style="margin:0 0 12px;font-size:14px;line-height:1.6;color:#475569;">
      For your security, never share this code with anyone. KharchaaBook will never ask for your verification code over phone or chat.
    </p>
    <p style="margin:20px 0 0;font-size:14px;color:#64748B;">
      If you did not request this verification, you can safely ignore this email.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.fullName},`,
    '',
    'Welcome to KharchaaBook!',
    '',
    'Your email verification code is:',
    '',
    params.otp,
    '',
    `This verification code is valid for ${params.expiresMinutes} minutes.`,
    '',
    'For your security, do not share this code with anyone.',
    'If you did not request this verification, you can safely ignore this email.',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `Your KharchaaBook verification code is valid for ${params.expiresMinutes} minutes.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildPasswordResetOtpEmail(params: {
  fullName: string;
  otp: string;
  expiresMinutes: number;
  supportEmail: string;
}): RenderedEmail {
  const safeName = escapeHtml(params.fullName);
  const safeOtp = escapeHtml(params.otp);
  const subject = 'Reset your KharchaaBook password';

  const bodyHtml = `
    <h1 style="margin:0 0 12px;font-size:22px;font-weight:700;color:#1E293B;">Password reset request</h1>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeName},</p>
    <p style="margin:0 0 20px;font-size:15px;line-height:1.6;color:#334155;">
      We received a request to reset the password for your <strong>KharchaaBook</strong> account. Use the one-time code below to proceed:
    </p>
    <div style="margin:24px 0;padding:20px;background-color:#F0FDFA;border:1px solid #99F6E4;border-radius:12px;text-align:center;">
      <div style="font-size:12px;text-transform:uppercase;letter-spacing:1.2px;color:#0F766E;font-weight:600;margin-bottom:8px;">Password Reset Code</div>
      <div style="font-size:34px;font-weight:800;letter-spacing:10px;color:#0F766E;font-family:'Courier New',monospace;">${safeOtp}</div>
    </div>
    <p style="margin:0 0 12px;font-size:14px;line-height:1.6;color:#475569;">
      This code expires in <strong>${params.expiresMinutes} minutes</strong> and can only be used once to reset your password.
    </p>
    <p style="margin:0 0 12px;font-size:14px;line-height:1.6;color:#475569;">
      If you did not request a password reset, please ignore this email — your account remains secure.
    </p>
    <p style="margin:20px 0 0;font-size:14px;color:#64748B;">
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.fullName},`,
    '',
    'We received a request to reset your KharchaaBook password.',
    '',
    'Your password reset code is:',
    '',
    params.otp,
    '',
    `This code is valid for ${params.expiresMinutes} minutes and can only be used once.`,
    'If you did not request this, you can safely ignore this email.',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `Your KharchaaBook password reset code expires in ${params.expiresMinutes} minutes.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildWelcomeEmail(params: {
  fullName: string;
  supportEmail: string;
}): RenderedEmail {
  const safeName = escapeHtml(params.fullName);
  const subject = 'Welcome to KharchaaBook — Your account is verified';

  const bodyHtml = `
    <h1 style="margin:0 0 12px;font-size:22px;font-weight:700;color:#1E293B;">You're all set, ${safeName}!</h1>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">
      Your email address has been verified and your <strong>KharchaaBook</strong> account is now active.
    </p>
    <div style="margin:20px 0;padding:16px 20px;background-color:#F0FDFA;border-left:4px solid #0F766E;border-radius:8px;">
      <p style="margin:0;font-size:14px;color:#0F766E;font-weight:600;">Account Security Tip</p>
      <p style="margin:6px 0 0;font-size:13.5px;color:#334155;">
        Keep your password unique and never share verification codes sent from KharchaaBook.
      </p>
    </div>
    <p style="margin:20px 0 0;font-size:14px;color:#64748B;">
      Thank you for choosing KharchaaBook.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.fullName},`,
    '',
    'Your email address has been verified and your KharchaaBook account is now active.',
    'Thank you for joining KharchaaBook!',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: 'Your KharchaaBook email is verified and your account is ready.',
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildPasswordChangedEmail(params: {
  fullName: string;
  changedAtIso: string;
  supportEmail: string;
}): RenderedEmail {
  const safeName = escapeHtml(params.fullName);
  const subject = 'Your KharchaaBook password was changed';

  const bodyHtml = `
    <h1 style="margin:0 0 12px;font-size:22px;font-weight:700;color:#1E293B;">Password updated successfully</h1>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeName},</p>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">
      This is a confirmation that your <strong>KharchaaBook</strong> account password was changed on <strong>${escapeHtml(params.changedAtIso)}</strong>.
    </p>
    <p style="margin:0 0 16px;font-size:14px;line-height:1.6;color:#475569;">
      For your protection, all previous active sessions have been signed out. Please sign in again with your new password.
    </p>
    <p style="margin:0;font-size:14px;line-height:1.6;color:#DC2626;font-weight:600;">
      If you did not make this change, reset your password immediately and contact KharchaaBook support.
    </p>
    <p style="margin:20px 0 0;font-size:14px;color:#64748B;">
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.fullName},`,
    '',
    `Your KharchaaBook account password was changed on ${params.changedAtIso}.`,
    'All previous sessions have been signed out for your security.',
    'If you did not authorize this change, reset your password immediately.',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: 'Your KharchaaBook password was updated and prior sessions were signed out.',
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildParentalLinkOtpEmail(params: {
  childName: string;
  parentName: string;
  parentEmail: string;
  relationship: string;
  otp: string;
  expiresMinutes: number;
  supportEmail: string;
}): RenderedEmail {
  const safeChild = escapeHtml(params.childName);
  const safeParent = escapeHtml(params.parentName);
  const safeParentEmail = escapeHtml(params.parentEmail);
  const safeRel = escapeHtml(params.relationship);
  const safeOtp = escapeHtml(params.otp);
  const subject = 'KharchaaBook Parental Link Verification Code';

  const bodyHtml = `
    <h1 style="margin:0 0 12px;font-size:22px;font-weight:700;color:#1E293B;">Family &amp; Parental Link Request</h1>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeChild},</p>
    <p style="margin:0 0 20px;font-size:15px;line-height:1.6;color:#334155;">
      <strong>${safeParent}</strong> (${safeParentEmail}) wants to link your KharchaaBook account as a <strong>${safeRel}</strong> under their Family &amp; Parental Supervision plan to help set and track monthly budgets.
    </p>
    <div style="margin:24px 0;padding:20px;background-color:#F0FDFA;border:1px solid #99F6E4;border-radius:12px;text-align:center;">
      <div style="font-size:12px;text-transform:uppercase;letter-spacing:1.2px;color:#0F766E;font-weight:600;margin-bottom:8px;">Parental Link OTP</div>
      <div style="font-size:34px;font-weight:800;letter-spacing:10px;color:#0F766E;font-family:'Courier New',monospace;">${safeOtp}</div>
    </div>
    <p style="margin:0 0 12px;font-size:14px;line-height:1.6;color:#475569;">
      Share this 6-digit code with <strong>${safeParent}</strong> ONLY if you consent to linking your account. This code expires in <strong>${params.expiresMinutes} minutes</strong>.
    </p>
    <p style="margin:20px 0 0;font-size:14px;color:#64748B;">
      If you did not expect this request, you can safely ignore this email.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.childName},`,
    '',
    `${params.parentName} (${params.parentEmail}) wants to link your KharchaaBook account as "${params.relationship}" under Family & Parental Supervision.`,
    '',
    'Your 6-digit Parental Link Verification Code is:',
    '',
    params.otp,
    '',
    `This code expires in ${params.expiresMinutes} minutes. Share it with ${params.parentName} only if you approve this link.`,
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `${params.parentName} requested to link your KharchaaBook account. OTP valid for ${params.expiresMinutes} minutes.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

function formatInr(amount: number): string {
  return `₹${Math.round(amount).toLocaleString('en-IN')}`;
}

export function buildBudgetOverspendEmail(params: {
  parentName: string;
  childName: string;
  childEmail: string;
  relationship: string;
  scopeLabel: string;
  month: string;
  spentAmount: number;
  limitAmount: number;
  overallSpent: number;
  overallLimit: number;
  supportEmail: string;
}): RenderedEmail {
  const safeParent = escapeHtml(params.parentName);
  const safeChild = escapeHtml(params.childName);
  const safeChildEmail = escapeHtml(params.childEmail);
  const safeScope = escapeHtml(params.scopeLabel);
  const exceededBy = Math.max(0, params.spentAmount - params.limitAmount);
  const pct =
    params.limitAmount > 0
      ? Math.round((params.spentAmount / params.limitAmount) * 100)
      : 100;

  const subject = `KharchaaBook Alert: ${params.childName} crossed ${params.scopeLabel} budget`;

  const bodyHtml = `
    <div style="margin:0 0 18px;padding:12px 16px;background-color:#FEF2F2;border:1px solid #FECACA;border-radius:10px;">
      <div style="font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:0.8px;color:#DC2626;">Budget Limit Crossed</div>
      <div style="font-size:17px;font-weight:700;color:#991B1B;margin-top:4px;">${safeChild} exceeded ${safeScope}</div>
    </div>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeParent},</p>
    <p style="margin:0 0 18px;font-size:14.5px;line-height:1.6;color:#334155;">
      Your linked family member <strong>${safeChild}</strong> (${safeChildEmail} • ${escapeHtml(params.relationship)}) has crossed the assigned budget limit for <strong>${safeScope}</strong> in <strong>${escapeHtml(params.month)}</strong>.
    </p>
    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border:1px solid #E2E8F0;border-radius:12px;overflow:hidden;margin:16px 0;font-size:14px;">
      <tr style="background-color:#F8FAFC;">
        <td style="padding:10px 14px;color:#64748B;">Budget Part</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#1E293B;">${safeScope}</td>
      </tr>
      <tr>
        <td style="padding:10px 14px;color:#64748B;border-top:1px solid #E2E8F0;">Amount Spent</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#DC2626;border-top:1px solid #E2E8F0;">${formatInr(params.spentAmount)} (${pct}%)</td>
      </tr>
      <tr style="background-color:#F8FAFC;">
        <td style="padding:10px 14px;color:#64748B;border-top:1px solid #E2E8F0;">Assigned Limit</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#1E293B;border-top:1px solid #E2E8F0;">${formatInr(params.limitAmount)}</td>
      </tr>
      <tr>
        <td style="padding:10px 14px;color:#64748B;border-top:1px solid #E2E8F0;">Exceeded By</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#DC2626;border-top:1px solid #E2E8F0;">+${formatInr(exceededBy)}</td>
      </tr>
      <tr style="background-color:#F0FDFA;">
        <td style="padding:10px 14px;color:#0F766E;font-weight:600;border-top:1px solid #E2E8F0;">Overall Monthly Spend</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#0F766E;border-top:1px solid #E2E8F0;">${formatInr(params.overallSpent)} / ${formatInr(params.overallLimit)}</td>
      </tr>
    </table>
    <p style="margin:18px 0 0;font-size:14px;color:#64748B;">
      Open <strong>KharchaaBook → Profile → Parental &amp; Family</strong> to inspect recent expenses or update divided budgets.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.parentName},`,
    '',
    `Budget Alert: ${params.childName} (${params.relationship}) crossed the ${params.scopeLabel} budget for ${params.month}.`,
    `- Amount Spent: ${formatInr(params.spentAmount)} (${pct}%)`,
    `- Assigned Limit: ${formatInr(params.limitAmount)}`,
    `- Exceeded By: +${formatInr(exceededBy)}`,
    `- Overall Monthly Spend: ${formatInr(params.overallSpent)} / ${formatInr(params.overallLimit)}`,
    '',
    'Open KharchaaBook to review expenses or adjust divided budgets.',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `${params.childName} spent ${formatInr(params.spentAmount)} against ${formatInr(params.limitAmount)} limit in ${params.scopeLabel}.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildChildBudgetOverspendEmail(params: {
  childName: string;
  parentName: string;
  scopeLabel: string;
  month: string;
  spentAmount: number;
  limitAmount: number;
  overallSpent: number;
  overallLimit: number;
  supportEmail: string;
}): RenderedEmail {
  const safeChild = escapeHtml(params.childName);
  const safeParent = escapeHtml(params.parentName);
  const safeScope = escapeHtml(params.scopeLabel);
  const exceededBy = Math.max(0, params.spentAmount - params.limitAmount);
  const pct =
    params.limitAmount > 0
      ? Math.round((params.spentAmount / params.limitAmount) * 100)
      : 100;

  const subject = `KharchaaBook Budget Alert: You crossed your ${params.scopeLabel} limit`;

  const bodyHtml = `
    <div style="margin:0 0 18px;padding:12px 16px;background-color:#FEF2F2;border:1px solid #FECACA;border-radius:10px;">
      <div style="font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:0.8px;color:#DC2626;">Budget Limit Crossed</div>
      <div style="font-size:17px;font-weight:700;color:#991B1B;margin-top:4px;">You exceeded ${safeScope}</div>
    </div>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeChild},</p>
    <p style="margin:0 0 18px;font-size:14.5px;line-height:1.6;color:#334155;">
      Your spending for <strong>${safeScope}</strong> in <strong>${escapeHtml(params.month)}</strong> has crossed the budget assigned by <strong>${safeParent}</strong>. Both you and ${safeParent} have been notified.
    </p>
    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border:1px solid #E2E8F0;border-radius:12px;overflow:hidden;margin:16px 0;font-size:14px;">
      <tr style="background-color:#F8FAFC;">
        <td style="padding:10px 14px;color:#64748B;">Budget Part</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#1E293B;">${safeScope}</td>
      </tr>
      <tr>
        <td style="padding:10px 14px;color:#64748B;border-top:1px solid #E2E8F0;">Amount Spent</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#DC2626;border-top:1px solid #E2E8F0;">${formatInr(params.spentAmount)} (${pct}%)</td>
      </tr>
      <tr style="background-color:#F8FAFC;">
        <td style="padding:10px 14px;color:#64748B;border-top:1px solid #E2E8F0;">Assigned Limit</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#1E293B;border-top:1px solid #E2E8F0;">${formatInr(params.limitAmount)}</td>
      </tr>
      <tr>
        <td style="padding:10px 14px;color:#64748B;border-top:1px solid #E2E8F0;">Exceeded By</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#DC2626;border-top:1px solid #E2E8F0;">+${formatInr(exceededBy)}</td>
      </tr>
      <tr style="background-color:#F0FDFA;">
        <td style="padding:10px 14px;color:#0F766E;font-weight:600;border-top:1px solid #E2E8F0;">Overall Monthly Spend</td>
        <td style="padding:10px 14px;text-align:right;font-weight:700;color:#0F766E;border-top:1px solid #E2E8F0;">${formatInr(params.overallSpent)} / ${formatInr(params.overallLimit)}</td>
      </tr>
    </table>
    <p style="margin:18px 0 0;font-size:14px;color:#64748B;">
      Open <strong>KharchaaBook</strong> to review your category spending and stay within your remaining budget.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.childName},`,
    '',
    `Budget Alert: You crossed your ${params.scopeLabel} limit for ${params.month}.`,
    `- Amount Spent: ${formatInr(params.spentAmount)} (${pct}%)`,
    `- Assigned Limit: ${formatInr(params.limitAmount)}`,
    `- Exceeded By: +${formatInr(exceededBy)}`,
    `- Overall Monthly Spend: ${formatInr(params.overallSpent)} / ${formatInr(params.overallLimit)}`,
    '',
    `${params.parentName} (Family Admin) has also been notified.`,
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `You spent ${formatInr(params.spentAmount)} against ${formatInr(params.limitAmount)} in ${params.scopeLabel}.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildPersonalBudgetOverspendEmail(params: {
  fullName: string;
  month: string;
  spentAmount: number;
  limitAmount: number;
  supportEmail: string;
}): RenderedEmail {
  const safeName = escapeHtml(params.fullName);
  const exceededBy = Math.max(0, params.spentAmount - params.limitAmount);
  const pct =
    params.limitAmount > 0
      ? Math.round((params.spentAmount / params.limitAmount) * 100)
      : 100;

  const subject = `KharchaaBook Alert: Monthly Budget Crossed (${params.month})`;

  const bodyHtml = `
    <div style="margin:0 0 18px;padding:12px 16px;background-color:#FEF2F2;border:1px solid #FECACA;border-radius:10px;">
      <div style="font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:0.8px;color:#DC2626;">Monthly Budget Crossed</div>
      <div style="font-size:17px;font-weight:700;color:#991B1B;margin-top:4px;">You exceeded your ${escapeHtml(params.month)} spending budget</div>
    </div>
    <p style="margin:0 0 16px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeName},</p>
    <p style="margin:0 0 18px;font-size:14.5px;line-height:1.6;color:#334155;">
      Your total spending for <strong>${escapeHtml(params.month)}</strong> has reached <strong>${formatInr(params.spentAmount)}</strong> (${pct}%), exceeding your monthly budget of <strong>${formatInr(params.limitAmount)}</strong> by <strong>+${formatInr(exceededBy)}</strong>.
    </p>
    <p style="margin:18px 0 0;font-size:14px;color:#64748B;">
      Open <strong>KharchaaBook</strong> to review your expense breakdown.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.fullName},`,
    '',
    `Your total spending for ${params.month} reached ${formatInr(params.spentAmount)} (${pct}%), exceeding your monthly budget of ${formatInr(params.limitAmount)} by +${formatInr(exceededBy)}.`,
    '',
    'Open KharchaaBook to review your expenses.',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `Your ${params.month} spending (${formatInr(params.spentAmount)}) crossed your ${formatInr(params.limitAmount)} budget.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildTopUpRequestEmail(params: {
  parentName: string;
  childName: string;
  targetLabel: string;
  requestedAmount: number;
  reason: string;
  supportEmail: string;
}): RenderedEmail {
  const safeParent = escapeHtml(params.parentName);
  const safeChild = escapeHtml(params.childName);
  const safeTarget = escapeHtml(params.targetLabel);
  const safeReason = escapeHtml(params.reason);
  const amt = formatInr(params.requestedAmount);
  const subject = `KharchaaBook Top-Up Request: ${params.childName} requested +${amt}`;

  const bodyHtml = `
    <div style="margin:0 0 18px;padding:12px 16px;background-color:#F0FDFA;border:1px solid #99F6E4;border-radius:10px;">
      <div style="font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:0.8px;color:#0F766E;">Budget Top-Up Request</div>
      <div style="font-size:17px;font-weight:700;color:#1E293B;margin-top:4px;">${safeChild} requested +${amt} for ${safeTarget}</div>
    </div>
    <p style="margin:0 0 14px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeParent},</p>
    <p style="margin:0 0 16px;font-size:14.5px;line-height:1.6;color:#334155;">
      <strong>${safeChild}</strong> has requested an extra budget top-up of <strong>+${amt}</strong> for <strong>${safeTarget}</strong>.
    </p>
    <div style="padding:12px 14px;background-color:#F8FAFC;border:1px solid #E2E8F0;border-radius:10px;margin-bottom:16px;">
      <div style="font-size:12px;color:#64748B;font-weight:600;margin-bottom:4px;">Reason</div>
      <div style="font-size:14px;color:#1E293B;">"${safeReason}"</div>
    </div>
    <p style="margin:0;font-size:14px;color:#64748B;">
      Open <strong>KharchaaBook → Profile → Parental Control</strong> to approve or decline in one tap.<br /><br />
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.parentName},`,
    '',
    `${params.childName} requested a budget top-up of +${amt} for ${params.targetLabel}.`,
    `Reason: "${params.reason}"`,
    '',
    'Open KharchaaBook -> Profile -> Parental Control to Approve or Decline.',
    '',
    'Regards,',
    'Team KharchaaBook',
  ].join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `${params.childName} requested +${amt} for ${params.targetLabel}.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}

export function buildTopUpDecisionEmail(params: {
  childName: string;
  parentName: string;
  targetLabel: string;
  requestedAmount: number;
  approved: boolean;
  responseNote?: string | null;
  supportEmail: string;
}): RenderedEmail {
  const safeChild = escapeHtml(params.childName);
  const safeParent = escapeHtml(params.parentName);
  const safeTarget = escapeHtml(params.targetLabel);
  const amt = formatInr(params.requestedAmount);
  const statusWord = params.approved ? 'Approved' : 'Declined';
  const subject = `KharchaaBook Top-Up ${statusWord}: ${amt} for ${params.targetLabel}`;

  const accentBg = params.approved ? '#ECFDF5' : '#FEF2F2';
  const accentBorder = params.approved ? '#A7F3D0' : '#FECACA';
  const accentColor = params.approved ? '#15803D' : '#DC2626';

  const noteBlock = params.responseNote
    ? `<p style="margin:12px 0;padding:10px 12px;background-color:#F8FAFC;border-radius:8px;border:1px solid #E2E8F0;font-size:13.5px;color:#334155;"><strong>Note from ${safeParent}:</strong> ${escapeHtml(params.responseNote)}</p>`
    : '';

  const bodyHtml = `
    <div style="margin:0 0 18px;padding:12px 16px;background-color:${accentBg};border:1px solid ${accentBorder};border-radius:10px;">
      <div style="font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:0.8px;color:${accentColor};">Top-Up Request ${statusWord}</div>
      <div style="font-size:17px;font-weight:700;color:#1E293B;margin-top:4px;">${params.approved ? `+${amt} added to ${safeTarget}` : `${amt} request for ${safeTarget} was declined`}</div>
    </div>
    <p style="margin:0 0 14px;font-size:15px;line-height:1.6;color:#334155;">Hello ${safeChild},</p>
    <p style="margin:0 0 12px;font-size:14.5px;line-height:1.6;color:#334155;">
      <strong>${safeParent}</strong> has <strong>${statusWord.toLowerCase()}</strong> your top-up request of <strong>${amt}</strong> for <strong>${safeTarget}</strong>.
      ${params.approved ? 'Your updated budget is now live on your KharchaaBook Dashboard.' : ''}
    </p>
    ${noteBlock}
    <p style="margin:18px 0 0;font-size:14px;color:#64748B;">
      Regards,<br />
      <strong>Team KharchaaBook</strong>
    </p>
  `;

  const text = [
    `Hello ${params.childName},`,
    '',
    `${params.parentName} ${statusWord.toLowerCase()} your top-up request of ${amt} for ${params.targetLabel}.`,
    params.responseNote ? `Note: ${params.responseNote}` : '',
    '',
    'Regards,',
    'Team KharchaaBook',
  ]
    .filter(Boolean)
    .join('\n');

  return {
    subject,
    html: wrapLayout({
      title: subject,
      preheader: `${params.parentName} ${statusWord.toLowerCase()} your ${amt} top-up request.`,
      bodyHtml,
      supportEmail: params.supportEmail,
    }),
    text,
  };
}
