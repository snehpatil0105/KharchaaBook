# KharchaaBook — Phase 1 Authentication Backend

Production-ready Node.js + TypeScript authentication service with persistent SQLite storage (`node:sqlite`), scrypt password hashing, rotating refresh tokens, cryptographic HMAC-SHA256 6-digit Email OTP challenges, rate limiting, and official SMTP email delivery via Nodemailer.

## Quick Setup (Official KharchaaBook Email)

1. Copy `.env.example` to `.env`:
   ```powershell
   Copy-Item .env.example .env
   ```
2. Open `backend/.env` locally (never commit or paste secrets into chat) and configure:
   - `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `OTP_HMAC_SECRET` (strong random 64-char hex strings)
   - `KHARCHAABOOK_EMAIL` (your official KharchaaBook email address)
   - `EMAIL_FROM_NAME=KharchaaBook`
   - `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`
   - `SMTP_USERNAME` and `SMTP_APP_PASSWORD` (e.g., Gmail App Password with 2-Step Verification enabled)
3. Start the server:
   ```powershell
   npm install
   npm run dev
   ```
4. Verify health:
   ```powershell
   Invoke-RestMethod http://localhost:4000/api/v1/auth/health
   ```

## Running Automated Integration Tests

```powershell
npm run build
npm test
```

## API Endpoints (`/api/v1/auth`)

| Method | Path | Protection | Purpose |
| --- | --- | --- | --- |
| `GET` | `/health` | Public | Server & email provider configuration status |
| `POST` | `/register` | Rate-limited | Creates/updates pending unverified account & emails 6-digit OTP |
| `POST` | `/verify-email` | Rate-limited | Verifies registration OTP, activates profile & sends Welcome email |
| `POST` | `/resend-otp` | Rate-limited | Issues fresh OTP after 60s cooldown & invalidates prior OTPs |
| `POST` | `/login` | Rate-limited | Verifies credentials + email verification, creates session & JWT |
| `POST` | `/refresh` | Rate-limited | Validates & rotates refresh token, issues new access JWT |
| `GET` | `/me` | Bearer JWT | Returns live database user profile (requires verified active session) |
| `POST` | `/logout` | Bearer JWT | Revokes current session in database |
| `POST` | `/forgot-password` | Rate-limited | Generic anti-enumeration response; emails password reset OTP |
| `POST` | `/password-reset/verify` | Rate-limited | Verifies purpose-bound reset OTP & issues single-use `resetToken` |
| `POST` | `/password-reset/confirm` | Rate-limited | Updates password, revokes all active sessions & emails confirmation |
