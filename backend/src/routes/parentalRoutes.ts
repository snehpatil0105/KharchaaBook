import { Router, type NextFunction, type Request, type Response } from 'express';
import { z } from 'zod';
import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import { EmailDeliveryError } from '../email/emailService.js';
import {
  createAuthMiddleware,
  type AuthenticatedRequest,
} from '../middleware/authMiddleware.js';
import { AppError } from '../services/authService.js';
import type { ParentalService } from '../services/parentalService.js';

const updateSettingsSchema = z.object({
  enabled: z.boolean().optional(),
  role: z.enum(['none', 'parent', 'child']).optional(),
  familyName: z.string().trim().min(1).max(60).optional(),
  inAppAlertsEnabled: z.boolean().optional(),
  emailAlertsEnabled: z.boolean().optional(),
});

const requestOtpSchema = z.object({
  childEmail: z.string().trim().email('Please enter a valid child email address.'),
  relationship: z.string().trim().min(1).max(32).optional(),
});

const verifyOtpSchema = z.object({
  inviteId: z.string().trim().min(1),
  otp: z
    .string()
    .trim()
    .regex(/^\d{6}$/, 'Verification code must be 6 digits.'),
});

const subBudgetItemSchema = z.object({
  name: z.string().trim().min(1, 'Sub-budget name is required.').max(50),
  category: z.string().trim().min(1, 'Category is required.').max(50),
  limitAmount: z
    .number()
    .positive('Sub-budget limit must be greater than zero.')
    .max(100000000),
});

const updateChildBudgetSchema = z.object({
  monthlyBudget: z
    .number()
    .positive('Monthly budget must be greater than zero.')
    .max(100000000),
  relationship: z.string().trim().min(1).max(32).optional(),
  alertInApp: z.boolean().optional(),
  alertEmail: z.boolean().optional(),
  subBudgets: z.array(subBudgetItemSchema).max(20),
});

const parentAddExpenseSchema = z.object({
  amount: z.number().positive('Amount must be greater than zero.').max(100000000),
  category: z.string().trim().min(1).max(60),
  merchant: z.string().trim().min(1).max(120),
  note: z.string().max(240).nullable().optional(),
  occurredAt: z.string().optional(),
});

const createTopUpSchema = z.object({
  subBudgetId: z.string().nullable().optional(),
  requestedAmount: z
    .number()
    .positive('Requested amount must be greater than zero.')
    .max(10000000),
  reason: z.string().trim().min(2, 'Please provide a brief reason.').max(240),
});

const decideTopUpSchema = z.object({
  decision: z.enum(['approved', 'declined']),
  responseNote: z.string().trim().max(200).optional(),
});

export function createParentalRouter(params: {
  config: AppConfig;
  database: AuthDatabase;
  parentalService: ParentalService;
  onAlertsPoll?: (userId: string) => void;
  clock?: () => number;
}): Router {
  const router = Router();
  const requireAuth = createAuthMiddleware(
    params.config,
    params.database,
    params.clock,
  );

  router.use(requireAuth);

  router.get('/overview', (req: AuthenticatedRequest, res, next) => {
    try {
      const month =
        typeof req.query.month === 'string' ? req.query.month : undefined;
      const overview = params.parentalService.getOverview(
        req.auth!.userId,
        month,
      );
      res.status(200).json(overview);
    } catch (err) {
      next(err);
    }
  });

  router.put('/settings', (req: AuthenticatedRequest, res, next) => {
    try {
      const body = updateSettingsSchema.parse(req.body);
      const profile = params.parentalService.updateSettings(
        req.auth!.userId,
        body,
      );
      res.status(200).json({ profile });
    } catch (err) {
      next(err);
    }
  });

  router.post('/children/request-otp', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = requestOtpSchema.parse(req.body);
      const result = await params.parentalService.requestChildLinkOtp(
        req.auth!.userId,
        body,
      );
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/children/verify-otp', (req: AuthenticatedRequest, res, next) => {
    try {
      const body = verifyOtpSchema.parse(req.body);
      const result = params.parentalService.verifyChildLinkOtp(
        req.auth!.userId,
        body,
      );
      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.delete('/invites/:inviteId', (req: AuthenticatedRequest, res, next) => {
    try {
      params.parentalService.cancelInvite(
        req.auth!.userId,
        String(req.params.inviteId),
      );
      res.status(200).json({ cancelled: true });
    } catch (err) {
      next(err);
    }
  });

  router.put('/children/:linkId/budget', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = updateChildBudgetSchema.parse(req.body);
      const child = await params.parentalService.updateChildBudgetAndSplits(
        req.auth!.userId,
        String(req.params.linkId),
        body,
      );
      res.status(200).json({ child });
    } catch (err) {
      next(err);
    }
  });

  router.post('/children/:linkId/expenses', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = parentAddExpenseSchema.parse(req.body);
      const child = await params.parentalService.addLockedExpenseForChild(
        req.auth!.userId,
        String(req.params.linkId),
        body,
      );
      res.status(201).json({ child });
    } catch (err) {
      next(err);
    }
  });

  router.delete('/children/:linkId', (req: AuthenticatedRequest, res, next) => {
    try {
      params.parentalService.unlinkMember(
        req.auth!.userId,
        String(req.params.linkId),
      );
      res.status(200).json({ unlinked: true });
    } catch (err) {
      next(err);
    }
  });

  router.post('/topup-requests', async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = createTopUpSchema.parse(req.body);
      const request = await params.parentalService.createTopUpRequest(
        req.auth!.userId,
        body,
      );
      res.status(201).json({ request });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/topup-requests/:requestId/decide',
    async (req: AuthenticatedRequest, res, next) => {
      try {
        const body = decideTopUpSchema.parse(req.body);
        const request = await params.parentalService.decideTopUpRequest(
          req.auth!.userId,
          String(req.params.requestId),
          body,
        );
        res.status(200).json({ request });
      } catch (err) {
        next(err);
      }
    },
  );

  router.get('/alerts', (req: AuthenticatedRequest, res, next) => {
    try {
      params.onAlertsPoll?.(req.auth!.userId);
      const alerts = params.parentalService.listAlerts(req.auth!.userId);
      res.status(200).json({ alerts });
    } catch (err) {
      next(err);
    }
  });

  router.post('/alerts/mark-read', (req: AuthenticatedRequest, res, next) => {
    try {
      const alertId =
        typeof req.body?.alertId === 'string' ? req.body.alertId : undefined;
      params.parentalService.markAlertsRead(req.auth!.userId, alertId);
      res.status(200).json({ ok: true });
    } catch (err) {
      next(err);
    }
  });

  router.delete('/alerts/:alertId', (req: AuthenticatedRequest, res, next) => {
    try {
      params.parentalService.deleteAlert(
        req.auth!.userId,
        String(req.params.alertId),
      );
      res.status(200).json({ deleted: true });
    } catch (err) {
      next(err);
    }
  });

  router.delete('/alerts', (req: AuthenticatedRequest, res, next) => {
    try {
      const deletedCount = params.parentalService.deleteAllAlerts(
        req.auth!.userId,
      );
      res.status(200).json({ deletedCount });
    } catch (err) {
      next(err);
    }
  });

  router.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (err instanceof z.ZodError) {
      res.status(400).json({
        code: 'VALIDATION_ERROR',
        message: err.issues[0]?.message ?? 'Invalid parental control input.',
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
    if (err instanceof EmailDeliveryError) {
      res.status(502).json({
        code: err.code,
        message: err.message,
      });
      return;
    }
    res.status(500).json({
      code: 'INTERNAL_SERVER_ERROR',
      message: 'Unable to process parental supervision request right now.',
    });
  });

  return router;
}
