import 'dotenv/config';

export interface AppConfig {
  nodeEnv: string;
  port: number;
  host: string;
  databasePath: string;
  jwtAccessSecret: string;
  jwtRefreshSecret: string;
  otpHmacSecret: string;
  accessTokenTtlSeconds: number;
  refreshTokenTtlSeconds: number;
  rememberMeRefreshTtlSeconds: number;
  otpTtlSeconds: number;
  otpResendCooldownSeconds: number;
  otpMaxAttempts: number;
  passwordResetTokenTtlSeconds: number;
  email: {
    fromAddress: string;
    fromName: string;
    provider: string;
    smtpHost: string;
    smtpPort: number;
    smtpSecure: boolean;
    smtpRequireTls: boolean;
    smtpUsername: string;
    smtpAppPassword: string;
    brevoApiKey?: string;
    supportEmail: string;
  };
}

function intEnv(key: string, fallback: number): number {
  const raw = process.env[key];
  if (!raw) return fallback;
  const parsed = Number.parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

export function loadConfig(overrides: Partial<AppConfig> = {}): AppConfig {
  const smtpPort = intEnv('SMTP_PORT', 587);
  const smtpUser = (
    process.env.SMTP_USER ??
    process.env.SMTP_USERNAME ??
    ''
  ).trim();
  const fromAddress = (
    process.env.KHARCHAABOOK_EMAIL ??
    smtpUser
  ).trim();
  const fromName = (
    process.env.SMTP_FROM_NAME ??
    process.env.EMAIL_FROM_NAME ??
    'KharchaaBook'
  ).trim();

  // Port 465 uses implicit TLS (secure=true); Port 587 uses STARTTLS (secure=false, requireTLS=true).
  const smtpSecureEnv = process.env.SMTP_SECURE?.trim().toLowerCase();
  const smtpSecure =
    smtpSecureEnv !== undefined && smtpSecureEnv !== ''
      ? smtpSecureEnv === 'true'
      : smtpPort === 465;

  const brevoApiKey = (
    process.env.BREVO_API_KEY ??
    process.env.EMAIL_API_KEY ??
    ''
  ).trim();
  const defaultProvider = brevoApiKey ? 'brevo_api' : 'gmail_smtp';

  const base: AppConfig = {
    nodeEnv: process.env.NODE_ENV ?? 'development',
    port: intEnv('PORT', 4000),
    host: process.env.HOST ?? '0.0.0.0',
    databasePath: process.env.DATABASE_PATH ?? './data/kharchaabook_auth.db',
    jwtAccessSecret:
      process.env.JWT_ACCESS_SECRET ?? 'dev-only-access-secret-replace-in-env',
    jwtRefreshSecret:
      process.env.JWT_REFRESH_SECRET ?? 'dev-only-refresh-secret-replace-in-env',
    otpHmacSecret:
      process.env.OTP_HMAC_SECRET ?? 'dev-only-otp-hmac-secret-replace-in-env',
    accessTokenTtlSeconds: intEnv('ACCESS_TOKEN_TTL_SECONDS', 900),
    refreshTokenTtlSeconds: intEnv('REFRESH_TOKEN_TTL_SECONDS', 86400),
    rememberMeRefreshTtlSeconds: intEnv('REMEMBER_ME_REFRESH_TTL_SECONDS', 2592000),
    otpTtlSeconds: intEnv('OTP_TTL_SECONDS', 300),
    otpResendCooldownSeconds: intEnv('OTP_RESEND_COOLDOWN_SECONDS', 60),
    otpMaxAttempts: intEnv('OTP_MAX_ATTEMPTS', 5),
    passwordResetTokenTtlSeconds: intEnv('PASSWORD_RESET_TOKEN_TTL_SECONDS', 600),
    email: {
      fromAddress,
      fromName,
      provider: (process.env.EMAIL_PROVIDER ?? defaultProvider).trim(),
      smtpHost: (process.env.SMTP_HOST ?? 'smtp.gmail.com').trim(),
      smtpPort,
      smtpSecure,
      smtpRequireTls: !smtpSecure,
      smtpUsername: smtpUser,
      smtpAppPassword: (process.env.SMTP_APP_PASSWORD ?? '').trim(),
      brevoApiKey,
      supportEmail: (process.env.SUPPORT_EMAIL ?? fromAddress).trim(),
    },
  };

  return {
    ...base,
    ...overrides,
    email: {
      ...base.email,
      ...(overrides.email ?? {}),
    },
  };
}
