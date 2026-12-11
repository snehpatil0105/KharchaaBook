import { Router, type NextFunction, type Request, type Response } from 'express';
import { z } from 'zod';
import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import {
  createAuthMiddleware,
  type AuthenticatedRequest,
} from '../middleware/authMiddleware.js';
import { AppError } from '../services/authService.js';
import type { FinanceService } from '../services/financeService.js';

const txSchema = z.object({
  amount: z.number().positive('Amount must be greater than zero.'),
  type: z.enum(['expense', 'income', 'refund']),
  category: z.string().trim().min(1).max(60),
  merchant: z.string().trim().min(1).max(120),
  paymentSource: z.string().trim().min(1).max(60),
  captureMethod: z
    .enum(['manual', 'sms_auto', 'notification_auto'])
    .default('manual'),
  referenceId: z.string().max(80).nullable().optional(),
  note: z.string().max(240).nullable().optional(),
  occurredAt: z.string().optional(),
  categoryLocked: z.boolean().optional(),
  modeLocked: z.boolean().optional(),
});

const batchSyncSchema = z.object({
  transactions: z.array(txSchema).max(200),
});

const budgetSchema = z.object({
  monthlyBudget: z.number().positive('Monthly budget must be positive.').max(100000000),
});

export function createFinanceRouter(params: {
  config: AppConfig;
  database: AuthDatabase;
  financeService: FinanceService;
  onTransactionsChanged?: (userId: string) => Promise<void>;
  clock?: () => number;
}): Router {
  const router = Router();
  const requireAuth = createAuthMiddleware(
    params.config,
    params.database,
    params.clock,
  );

  router.use(requireAuth);

  router.get('/dashboard', (req: AuthenticatedRequest, res, next) => {
    try {
      const month =
        typeof req.query.month === 'string' ? req.query.month : undefined;
      const summary = params.financeService.getDashboardSummary(
        req.auth!.userId,
        month,
      );
      res.status(200).json(summary);
    } catch (err) {
      next(err);
    }
  });

  router.get('/transactions', (req: AuthenticatedRequest, res, next) => {
    try {
      const items = params.financeService.listTransactions(req.auth!.userId, {
        month: typeof req.query.month === 'string' ? req.query.month : undefined,
        type: typeof req.query.type === 'string' ? req.query.type : undefined,
        category:
          typeof req.query.category === 'string'
            ? req.query.category
            : undefined,
        search:
          typeof req.query.search === 'string' ? req.query.search : undefined,
      });
      res.status(200).json({ transactions: items });
    } catch (err) {
      next(err);
    }
  });

  router.post('/transactions', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = txSchema.parse(req.body);
      const dedupe = body.captureMethod !== 'manual';
      const result = params.financeService.createTransaction(
        req.auth!.userId,
        body,
        dedupe,
      );
      if (result.created && params.onTransactionsChanged) {
        try {
          await params.onTransactionsChanged(req.auth!.userId);
        } catch {
          // Overspend alert dispatch never blocks transaction persistence.
        }
      }
      res.status(result.created ? 201 : 200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/transactions/sync-batch', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = batchSyncSchema.parse(req.body);
      const result = params.financeService.syncBatch(
        req.auth!.userId,
        body.transactions,
      );
      if (result.insertedCount > 0 && params.onTransactionsChanged) {
        try {
          await params.onTransactionsChanged(req.auth!.userId);
        } catch {
          // Overspend alert dispatch never blocks SMS/UPI batch sync.
        }
      }
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.put('/transactions/:id', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = txSchema.partial().parse(req.body);
      const updated = params.financeService.updateTransaction(
        req.auth!.userId,
        String(req.params.id),
        body,
      );
      if (params.onTransactionsChanged) {
        try {
          await params.onTransactionsChanged(req.auth!.userId);
        } catch {
          // Ignore alert dispatch errors on update.
        }
      }
      res.status(200).json({ transaction: updated });
    } catch (err) {
      next(err);
    }
  });

  router.delete('/transactions/:id', (req: AuthenticatedRequest, res, next) => {
    try {
      params.financeService.deleteTransaction(
        req.auth!.userId,
        String(req.params.id),
      );
      res.status(200).json({ deleted: true });
    } catch (err) {
      next(err);
    }
  });

  router.put('/budget', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = budgetSchema.parse(req.body);
      const monthlyBudget = params.financeService.setBudget(
        req.auth!.userId,
        body.monthlyBudget,
      );
      if (params.onTransactionsChanged) {
        try {
          await params.onTransactionsChanged(req.auth!.userId);
        } catch {
          // Ignore alert dispatch errors when updating budget.
        }
      }
      res.status(200).json({ monthlyBudget });
    } catch (err) {
      next(err);
    }
  });

  router.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (err instanceof z.ZodError) {
      res.status(400).json({
        code: 'VALIDATION_ERROR',
        message: err.issues[0]?.message ?? 'Invalid financial data provided.',
      });
      return;
    }
    if (err instanceof AppError) {
      res.status(err.statusCode).json({
        code: err.code,
        message: err.message,
      });
      return;
    }
    res.status(500).json({
      code: 'INTERNAL_SERVER_ERROR',
      message: 'Unable to process financial request right now.',
    });
  });

  return router;
}
