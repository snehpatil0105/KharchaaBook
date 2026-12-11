# KharchaaBook

**KharchaaBook** is a modern, light-themed **Flutter + Node.js/TypeScript** personal finance, automatic Indian bank SMS expense-tracking, split-bill settlement, and multi-child parental supervision mobile application.

---

## Key Features

### 1. Secure 3-Stage Mandatory Email OTP Authentication
- **Stage 1:** Full Name & Email Address → dispatches a cryptographically secure 6-digit OTP via Gmail STARTTLS SMTP (`backend/.env` only; never embedded in the app).
- **Stage 2:** 6-digit OTP verification with 5-minute TTL, 5-attempt lockout, 60-second persistent resend cooldown, and email-change invalidation.
- **Stage 3:** Password creation (strength meter + policy enforcement) guarded by a short-lived, single-use, email-bound registration token.
- **Session Security:** Short-lived JWT access tokens + rotating SHA-256 refresh tokens stored in `flutter_secure_storage`, Forgot/Reset Password via OTP, and password-confirmed **Delete Account** with full cascade cleanup.

### 2. Official Indian Bank SMS Auto-Tracking (70+ Banks)
- **Strict Bank-Only Privacy Shield** (native Kotlin `SmsPaymentReceiver`, `KharchaaNotificationListener`, and Dart `PaymentMessageParser`):
  - Recognizes **70+ RBI-licensed Indian banks** (all 12 Public Sector, all 21 Private Sector, all 11 Small Finance, all 6 Payments Banks, major Co-operative/Gramin RRBs, and Foreign banks in India).
  - Focuses strictly on completed **Debit** & **Credit** accounting messages with account/masked A/C markers (`Ac XX...`, `A/C X...`, `Acct`, `*1234`), supporting both named (`trf to ...`) and unnamed transfers.
  - Multi-PDU SMS grouping ensures simultaneous back-to-back bank alerts (e.g., Debit + Credit on a self-transfer) are both read and saved.
  - Drops OTPs, PINs, personal mobile numbers, telecom recharge reminders (Jio/Airtel/Vi), card upgrade promos, and failed payments.
- **Tamper-Proof Auto-Captured Fields:** Verified amount, payee, decoded category, and payment mode cannot be altered on auto-captured bank alerts, while unknown `Others` categories remain editable.
- **7-Day History + Monthly Category Rollups:** Individual transactions are retained for up to 7 days and automatically compacted into `monthly_category_rollups` so monthly budgets and category charts remain accurate without storing unbounded raw SMS history.

### 3. Split Bills, Custom Splits & Repayment Tracking
- **Equal & Custom Split Amounts:** Split any bill across multiple friends (up to 20) equally or with custom per-friend amounts, with live `"Your share"` calculation and one-split-per-payment protection (`409 PAYMENT_ALREADY_SPLIT`).
- **Automatic Credit Tracking:** Any incoming bank credit from a pending friend's name triggers a live notification & popup asking **"Is this the split repayment? (Yes / No)"**.
- **Online Payment Tagging & Cash Settlement:** Settle via **Paid Online** (tag any incoming credit transaction with **Best Match / Name Match / Amount Match / Other Sender** support — even when paid from a different sender name) or **Paid in Cash**.
- **Accurate Net Spend:** Received (`settled`) split shares automatically reduce **Total Spent**, **Remaining Budget**, **Category Breakdown**, **7-Day Trend**, and **Parental Sub-Budgets** — while pending/unconfirmed splits never prematurely reduce spent.
- **7-Day Overdue Cash Reminders:** Automatically notifies after 7 days for pending splits.

### 4. Multi-Child Family Admin & Parental Supervision
- **1-Admin → Many-Child Hierarchy:** Parent Admins link children via Child Email OTP verification.
- **Child Safeguards:** Linked children cannot turn off Parental Control, switch roles, leave, modify Parent-assigned budgets/expenses, or self-delete while supervised. Turning Parental Control OFF (or deleting a Parent Admin account) automatically releases all linked children.
- **Divided Sub-Budgets & Category-Wise Oversight:** Parents allocate category sub-budgets, review category-wise child spending, and approve/decline **Sub-Budget Top-Up Requests** in 1 tap.
- **Live Overspend & Family Notifications:** Android 13+ heads-up popups, in-app dialogs, and official Gmail alerts to both Parent and Child, with automatic **7-day notification retention** and per-alert / Clear All delete options.

---

## System Workflow & Architecture Diagrams

### 1. High-Level Architecture & Data Flow

```mermaid
flowchart TD
    A["Android Phone (Flutter UI + Riverpod + GoRouter)"] -->|"HTTPS / REST + Bearer JWT"| B["Node.js + Express + TypeScript Backend"]
    A1["Official Indian Bank SMS (70+ Banks)"] -->|"SmsPaymentReceiver (Multi-PDU)"| A2["Kotlin Privacy Shield (KharchaaPaymentHub)"]
    A3["Official Bank App Notifications"] -->|"KharchaaNotificationListener"| A2
    A2 -->|"Drops OTPs, Promos, Recharges, Personal Numbers"| A4["Dart PaymentMessageParser (Debit / Credit / Ref ID)"]
    A4 -->|"Batch / Live Sync"| B
    B --> C[("SQLite Database (WAL Mode, Foreign Keys ON)")]
    B -->|"STARTTLS Port 587"| D["Gmail SMTP Service (OTPs, Overspend & Top-Up Emails)"]
    C -->|"Auto-Compact > 7 Days"| C1["monthly_category_rollups (Category-Wise Monthly Totals)"]
    B -->|"12s Live Alert Poll"| A5["In-App Popups + Android Heads-Up Notifications (7-Day Retention)"]
    A5 --> A
```

### 2. Three-Stage Mandatory Email OTP Authentication Flow

```mermaid
sequenceDiagram
    actor User
    participant App as Flutter App
    participant API as Auth Backend (/api/v1/auth)
    participant DB as SQLite DB
    participant Mail as Gmail SMTP

    User->>App: Stage 1 — Enter Full Name & Email
    App->>API: POST /register/request-otp
    API->>DB: Store pending_registration + HMAC-hashed 6-digit OTP (5m TTL, 60s cooldown)
    API->>Mail: Send Verification OTP Email
    API-->>App: 200 OK (maskedEmail, cooldown, expiresAt)

    User->>App: Stage 2 — Enter 6-Digit OTP
    App->>API: POST /register/verify-otp
    API->>DB: Verify OTP (max 5 attempts) & issue single-use registrationToken
    API-->>App: 200 OK (registrationToken)

    User->>App: Stage 3 — Create Strong Password & Accept Terms
    App->>API: POST /register/complete (registrationToken + password)
    API->>DB: Hash password (scrypt), create verified user, consume token
    API->>Mail: Send Welcome Email
    API-->>App: 201 Created -> Redirect to Sign In

    User->>App: Sign In (Email + Password)
    App->>API: POST /login
    API->>DB: Verify password & create rotating refresh session
    API-->>App: Access JWT (15m) + Refresh Token (Stored in Flutter Secure Storage)
```

### 3. Bank SMS Capture, Split Bill Repayment & Parental Supervision Workflow

```mermaid
flowchart LR
    S1["Incoming Bank Credit / Debit SMS"] --> S2{"Official Indian Bank + A/C Marker + Debit/Credit?"}
    S2 -- "No (OTP / Jio Recharge / Promo)" --> S3["Ignored Locally by Privacy Shield"]
    S2 -- "Yes" --> S4["Parse Amount, Type, Bank, Counterparty & UTR Ref"]
    S4 --> S5["Save to SQLite (Dedupe by User + Ref + Type)"]
    S5 --> S6{"Expense or Credit?"}

    S6 -- "Expense (Debit)" --> P1["Update Dashboard Total Spent & Category Breakdown"]
    P1 --> P2{"Budget or Sub-Budget Crossed?"}
    P2 -- "Yes" --> P3["Trigger In-App Popup + Heads-Up Notification + Parent & Child Gmail"]
    P2 -- "No" --> P4["Tracked Normally (Compacted to Monthly Category Totals After 7 Days)"]

    S6 -- "Credit (Income)" --> SP1{"Matches Pending Split Friend Name?"}
    SP1 -- "Yes" --> SP2["Notify User: Is This Split Repayment? (Yes / No)"]
    SP2 -- "Yes, Split Paid" --> SP3["Mark Settled & Automatically Reduce Total Spent"]
    SP2 -- "No, Not Split" --> SP4["Ignore Tx & Keep Watching Future Credits"]
    SP1 -- "Different Sender / Cash" --> SP5["User Tags Online Payment or Marks Paid in Cash -> Reduces Total Spent"]
```

---

## Tech Stack

| Layer | Technology |
| --- | --- |
| **Mobile App** | Flutter (Material 3), Dart, Riverpod, GoRouter, Dio, `flutter_secure_storage`, `fl_chart`, Kotlin Android Native Channels |
| **Backend API** | Node.js (v22+ with native `node:sqlite`), TypeScript, Express, Zod, Helmet, Nodemailer |
| **Database** | SQLite (WAL mode, `PRAGMA foreign_keys = ON`) |
| **Email Delivery** | Gmail SMTP (`smtp.gmail.com:587`, STARTTLS) via App Password in backend `.env` |

---

## Project Structure

```text
KharchaaBook/
├── lib/
│   ├── core/                    # Design system (tokens, colors, typography, widgets), router, API config
│   └── features/
│       ├── auth/                # 3-stage OTP Sign-Up, Sign-In, Forgot/Reset Password, Session & Delete Account
│       ├── dashboard/           # Home, Transactions, Reports, Bank SMS Parser, Native Channel bridge
│       ├── parental/            # Multi-child Family Admin, Sub-Budgets, Top-Up Requests, 7-day Alerts
│       └── splits/              # Split Bills Hub, Custom Splits, Online Payment Tagging
├── android/                     # Kotlin SMS BroadcastReceiver, Bank NotificationListener, Heads-up Notifications
├── backend/
│   ├── src/
│   │   ├── config/              # Environment loader (strictly reads from backend/.env)
│   │   ├── db/                  # SQLite schema & migrations
│   │   ├── email/               # Centralized SMTP service & HTML/plain-text templates
│   │   ├── middleware/          # JWT auth & rate limiting
│   │   ├── routes/              # /auth, /finance, /parental, /splits
│   │   ├── security/            # Scrypt password hashing, HMAC OTPs, JWT signing
│   │   └── services/            # Auth, Finance, Parental, SplitBill business logic
│   ├── tests/                   # End-to-end backend integration tests (Node test runner + tsx)
│   └── .env.example             # Safe environment template (copy to backend/.env)
└── test/                        # Flutter unit & widget tests
```

---

## Security & Privacy Before Uploading

- **No secrets in Git or mobile builds:** `backend/.env`, local SQLite database files (`backend/data/*.db*`), Android keystores (`*.jks`, `*.keystore`, `key.properties`), `android/local.properties`, and build outputs are excluded via `.gitignore` and `backend/.gitignore`.
- **Safe template included:** Only `backend/.env.example` with placeholder values is committed.

---

## Getting Started

### Prerequisites
- **Flutter SDK** (stable, Dart 3.10+)
- **Node.js** v22+ (`node:sqlite` built-in) & npm
- **Android device** (USB debugging enabled) or Android Emulator

### 1. Configure & Start the Backend

```bash
cd backend
npm install
```

Copy the environment template and fill in your local secrets:

```bash
cp .env.example .env
```

Edit `backend/.env` and set:
- Strong 64-char random hex strings for `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, and `OTP_HMAC_SECRET`
- Your Gmail sender email (`SMTP_USER`, `KHARCHAABOOK_EMAIL`) and Gmail App Password (`SMTP_APP_PASSWORD`)

Build and start the backend server (listens on `http://0.0.0.0:4000`):

```bash
npm run build
npm start
```

Verify health:

```bash
curl http://127.0.0.1:4000/api/v1/auth/health
```

### 2. Run the Flutter App on Your Android Phone

Install dependencies:

```bash
flutter pub get
```

If running on a physical Android device over USB, forward port `4000` so the phone reaches your local backend cleanly:

```bash
adb reverse tcp:4000 tcp:4000
flutter run
```

*(For an Android Emulator or LAN Wi-Fi server, pass `--dart-define=API_BASE_URL=http://<YOUR_HOST_IP>:4000/api/v1/auth`.)*

---

## Running Tests

### Backend Integration Tests
```bash
cd backend
npm run build
npx tsx --test tests/auth.integration.test.ts tests/finance.integration.test.ts tests/parental.integration.test.ts tests/phase4.integration.test.ts
```

### Flutter Static Analysis & Tests
```bash
flutter analyze
flutter test
```

---

## License

This project is intended for personal / educational / portfolio use. Configure your own environment secrets before deploying to production.
