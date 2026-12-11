import { createApp } from './app.js';

const { app, config, emailService } = createApp();

app.listen(config.port, config.host, () => {
  const emailStatus = emailService.getConfiguredStatus();
  console.log(
    `[KharchaaBook Auth Backend] Listening on http://${config.host}:${config.port}`,
  );
  console.log(
    `[KharchaaBook Auth Backend] Email configured: ${emailStatus.configured} (provider=${emailStatus.provider})`,
  );
  if (!emailStatus.configured) {
    console.warn(
      '[KharchaaBook Auth Backend] WARNING: Configure KHARCHAABOOK_EMAIL and SMTP credentials in backend/.env to enable real OTP email delivery.',
    );
  }
});
