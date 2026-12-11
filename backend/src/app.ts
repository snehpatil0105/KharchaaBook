import cors from 'cors';
import express, { type Express } from 'express';
import helmet from 'helmet';
import { loadConfig, type AppConfig } from './config/env.js';
import { AuthDatabase } from './db/database.js';
import { EmailService, type EmailTransportAdapter } from './email/emailService.js';
import { createAuthRouter } from './routes/authRoutes.js';
import { createFinanceRouter } from './routes/financeRoutes.js';
import { createParentalRouter } from './routes/parentalRoutes.js';
import { createSplitBillRouter } from './routes/splitBillRoutes.js';
import { AuthService } from './services/authService.js';
import { FinanceService } from './services/financeService.js';
import { ParentalService } from './services/parentalService.js';
import { SplitBillService } from './services/splitBillService.js';

export interface AppInstance {
  app: Express;
  database: AuthDatabase;
  emailService: EmailService;
  authService: AuthService;
  financeService: FinanceService;
  parentalService: ParentalService;
  splitBillService: SplitBillService;
  config: AppConfig;
}

export function createApp(options?: {
  config?: AppConfig;
  emailTransport?: EmailTransportAdapter;
  clock?: () => number;
  enableRateLimit?: boolean;
}): AppInstance {
  const config = options?.config ?? loadConfig();
  const database = new AuthDatabase(config.databasePath);
  const emailService = new EmailService(config, database, options?.emailTransport);
  const authService = new AuthService(config, database, emailService, options?.clock);
  const financeService = new FinanceService(database, options?.clock);
  const parentalService = new ParentalService(
    config,
    database,
    emailService,
    financeService,
    options?.clock,
  );
  const splitBillService = new SplitBillService(database, options?.clock);

  const app = express();
  app.set('trust proxy', 1);
  app.use(helmet());
  app.use(cors());
  app.use(express.json({ limit: '512kb' }));

  app.use(
    '/api/v1/auth',
    createAuthRouter({
      config,
      database,
      authService,
      emailService,
      clock: options?.clock,
      enableRateLimit: options?.enableRateLimit,
    }),
  );

  app.use(
    '/api/v1/finance',
    createFinanceRouter({
      config,
      database,
      financeService,
      onTransactionsChanged: async (userId) => {
        await parentalService.evaluateAllOverspendsForUser(userId);
        splitBillService.matchIncomingCredits(userId);
        splitBillService.evaluateSevenDayReminders(userId);
      },
      clock: options?.clock,
    }),
  );

  app.use(
    '/api/v1/parental',
    createParentalRouter({
      config,
      database,
      parentalService,
      onAlertsPoll: (userId) => {
        splitBillService.evaluateSevenDayReminders(userId);
      },
      clock: options?.clock,
    }),
  );

  app.use(
    '/api/v1/splits',
    createSplitBillRouter({
      config,
      database,
      splitBillService,
      clock: options?.clock,
    }),
  );

  return {
    app,
    database,
    emailService,
    authService,
    financeService,
    parentalService,
    splitBillService,
    config,
  };
}
