import { loadConfig } from './config/env.js';
import { AuthDatabase } from './db/database.js';
import { EmailService } from './email/emailService.js';

async function main() {
  const config = loadConfig({ databasePath: ':memory:' });
  const db = new AuthDatabase(':memory:');
  const emailService = new EmailService(config, db);
  const status = emailService.getConfiguredStatus();

  console.log(
    `SMTP config: host=${config.email.smtpHost} port=${config.email.smtpPort} starttls=${config.email.smtpRequireTls} fromName=${status.fromName} sender=${status.senderMasked}`,
  );

  try {
    const ok = await emailService.verifyConnection();
    console.log(ok ? 'SMTP_VERIFY_OK: Gmail STARTTLS authentication succeeded!' : 'SMTP_VERIFY_UNCONFIGURED');
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`SMTP_VERIFY_FAILED: ${msg}`);
    process.exitCode = 1;
  } finally {
    db.close();
  }
}

void main();
