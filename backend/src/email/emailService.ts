import nodemailer, { type Transporter } from 'nodemailer';
import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import { generateId, maskEmail, sha256Hex } from '../security/crypto.js';
import type { RenderedEmail } from './templates.js';

export type EmailType =
  | 'registration_otp'
  | 'password_reset_otp'
  | 'welcome'
  | 'password_changed'
  | 'parental_link_otp'
  | 'budget_overspend_alert'
  | 'topup_request'
  | 'topup_decision';

export interface EmailTransportAdapter {
  sendMail(message: {
    from: string;
    to: string;
    subject: string;
    html: string;
    text: string;
  }): Promise<void>;
}

export class EmailDeliveryError extends Error {
  constructor(
    message: string,
    public readonly code: string = 'EMAIL_DELIVERY_FAILED',
  ) {
    super(message);
    this.name = 'EmailDeliveryError';
  }
}

/**
 * Centralized official KharchaaBook email service.
 *
 * Security guarantees:
 * - Sends exclusively from configured official `KHARCHAABOOK_EMAIL`.
 * - Never simulates or fakes email delivery when credentials are missing.
 * - Never logs OTPs or sensitive email bodies to console or database.
 * - Persists sanitized delivery records in `email_delivery_logs`.
 */
export class EmailService {
  private readonly transporter: EmailTransportAdapter | null;
  private readonly fromHeader: string;
  private readonly isConfigured: boolean;

  constructor(
    private readonly config: AppConfig,
    private readonly database: AuthDatabase,
    customTransport?: EmailTransportAdapter,
  ) {
    const emailCfg = config.email;
    this.fromHeader = emailCfg.fromAddress
      ? `"${emailCfg.fromName}" <${emailCfg.fromAddress}>`
      : '';

    if (customTransport) {
      this.transporter = customTransport;
      this.rawNodeMailer = null;
      this.isConfigured = Boolean(emailCfg.fromAddress);
    } else if (emailCfg.fromAddress && emailCfg.brevoApiKey) {
      // Cloud-friendly HTTPS transport (port 443) for hosts like Render Free Tier
      // where outbound SMTP port 587 is blocked. Sends from verified KHARCHAABOOK_EMAIL.
      const apiKey = emailCfg.brevoApiKey;
      const senderName = emailCfg.fromName || 'KharchaaBook';
      const senderEmail = emailCfg.fromAddress;

      this.transporter = {
        async sendMail(msg) {
          const response = await fetch('https://api.brevo.com/v3/smtp/email', {
            method: 'POST',
            headers: {
              Accept: 'application/json',
              'Content-Type': 'application/json',
              'api-key': apiKey,
            },
            body: JSON.stringify({
              sender: { name: senderName, email: senderEmail },
              to: [{ email: msg.to }],
              subject: msg.subject,
              htmlContent: msg.html,
              textContent: msg.text,
            }),
            signal: AbortSignal.timeout(15000),
          });

          if (!response.ok) {
            const errText = await response.text().catch(() => '');
            throw new Error(
              `Brevo HTTPS API status ${response.status}: ${errText.slice(0, 120)}`,
            );
          }
        },
      };
      this.rawNodeMailer = null;
      this.isConfigured = true;
    } else if (
      emailCfg.fromAddress &&
      emailCfg.smtpHost &&
      emailCfg.smtpUsername &&
      emailCfg.smtpAppPassword
    ) {
      const nodeMailerTransport: Transporter = nodemailer.createTransport({
        host: emailCfg.smtpHost,
        port: emailCfg.smtpPort,
        secure: emailCfg.smtpSecure,
        requireTLS: emailCfg.smtpRequireTls,
        auth: {
          user: emailCfg.smtpUsername,
          pass: emailCfg.smtpAppPassword,
        },
        tls: {
          minVersion: 'TLSv1.2',
        },
        connectionTimeout: 12000,
        greetingTimeout: 12000,
        socketTimeout: 15000,
      });

      this.transporter = {
        async sendMail(msg) {
          await nodeMailerTransport.sendMail(msg);
        },
      };
      this.rawNodeMailer = nodeMailerTransport;
      this.isConfigured = true;
    } else {
      this.transporter = null;
      this.rawNodeMailer = null;
      this.isConfigured = false;
    }
  }

  private readonly rawNodeMailer: Transporter | null;

  public async verifyConnection(): Promise<boolean> {
    if (!this.rawNodeMailer) return false;
    await this.rawNodeMailer.verify();
    return true;
  }

  public getConfiguredStatus(): {
    configured: boolean;
    provider: string;
    fromName: string;
    senderMasked: string | null;
  } {
    return {
      configured: this.isConfigured,
      provider: this.config.email.provider,
      fromName: this.config.email.fromName,
      senderMasked: this.config.email.fromAddress
        ? maskEmail(this.config.email.fromAddress)
        : null,
    };
  }

  public async send(params: {
    emailType: EmailType;
    to: string;
    rendered: RenderedEmail;
    maxAttempts?: number;
  }): Promise<void> {
    const logId = generateId();
    const createdAt = new Date().toISOString();
    const recipientHash = sha256Hex(params.to.trim().toLowerCase());
    const recipientMasked = maskEmail(params.to.trim().toLowerCase());

    if (!this.isConfigured || !this.transporter) {
      this.recordDeliveryLog({
        id: logId,
        emailType: params.emailType,
        recipientHash,
        recipientMasked,
        status: 'failed',
        attemptCount: 0,
        createdAt,
        deliveredAt: null,
        failureReason: 'Official KharchaaBook email provider is not configured on the server.',
      });
      throw new EmailDeliveryError(
        'Official KharchaaBook email delivery is not configured yet. Please configure backend/.env.',
        'EMAIL_NOT_CONFIGURED',
      );
    }

    const maxAttempts = params.maxAttempts ?? 2;
    let lastErrorReason = 'Unknown SMTP delivery failure';

    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        await this.transporter.sendMail({
          from: this.fromHeader,
          to: params.to.trim().toLowerCase(),
          subject: params.rendered.subject,
          html: params.rendered.html,
          text: params.rendered.text,
        });

        this.recordDeliveryLog({
          id: logId,
          emailType: params.emailType,
          recipientHash,
          recipientMasked,
          status: 'delivered',
          attemptCount: attempt,
          createdAt,
          deliveredAt: new Date().toISOString(),
          failureReason: null,
        });
        return;
      } catch (err) {
        const rawMsg = err instanceof Error ? err.message : 'SMTP error';
        // Sanitize failure reason so no credentials/OTPs can ever leak into logs.
        lastErrorReason = rawMsg.replace(/[0-9]{6}/g, '******').slice(0, 180);
        if (attempt < maxAttempts) {
          await new Promise((r) => setTimeout(r, 350 * attempt));
        }
      }
    }

    this.recordDeliveryLog({
      id: logId,
      emailType: params.emailType,
      recipientHash,
      recipientMasked,
      status: 'failed',
      attemptCount: maxAttempts,
      createdAt,
      deliveredAt: null,
      failureReason: lastErrorReason,
    });

    throw new EmailDeliveryError(
      'Unable to send verification email right now. Please try again shortly.',
      'EMAIL_DELIVERY_FAILED',
    );
  }

  private recordDeliveryLog(row: {
    id: string;
    emailType: EmailType;
    recipientHash: string;
    recipientMasked: string;
    status: string;
    attemptCount: number;
    createdAt: string;
    deliveredAt: string | null;
    failureReason: string | null;
  }): void {
    this.database.db
      .prepare(
        `INSERT INTO email_delivery_logs
          (id, email_type, recipient_hash, recipient_masked, status, attempt_count, created_at, delivered_at, failure_reason)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        row.id,
        row.emailType,
        row.recipientHash,
        row.recipientMasked,
        row.status,
        row.attemptCount,
        row.createdAt,
        row.deliveredAt,
        row.failureReason,
      );
  }
}
