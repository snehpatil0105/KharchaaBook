import { Router, type NextFunction, type Request, type Response } from 'express';
import { z } from 'zod';
import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import {
  createAuthMiddleware,
  type AuthenticatedRequest,
} from '../middleware/authMiddleware.js';
import { AppError } from '../services/authService.js';
import type { SplitBillService } from '../services/splitBillService.js';

const createSplitSchema = z.object({
  transactionId: z.string().nullable().optional(),
  title: z.string().trim().min(1, 'Bill title is required.').max(120),
  totalAmount: z.number().positive('Total amount must be positive.').max(100000000),
  category: z.string().trim().min(1).max(60).default('Others'),
  participants: z
    .array(
      z.object({
        friendName: z
          .string()
          .trim()
          .min(1, 'Friend or sender name is required.')
          .max(80),
        shareAmount: z
          .number()
          .positive('Share amount must be greater than zero.')
          .max(100000000),
      }),
    )
    .min(1, 'Add at least one friend to split with.')
    .max(20),
});

const settleOnlineSchema = z.object({
  transactionId: z.string().trim().min(1).nullable().optional(),
  senderNote: z.string().trim().max(80).nullable().optional(),
});

export function createSplitBillRouter(params: {
  config: AppConfig;
  database: AuthDatabase;
  splitBillService: SplitBillService;
  clock?: () => number;
}): Router {
  const router = Router();
  const requireAuth = createAuthMiddleware(
    params.config,
    params.database,
    params.clock,
  );

  router.use(requireAuth);

  router.get('/', (req: AuthenticatedRequest, res, next) => {
    try {
      const summary = params.splitBillService.listSplitBills(req.auth!.userId);
      res.status(200).json(summary);
    } catch (err) {
      next(err);
    }
  });

  router.post('/', (req: AuthenticatedRequest, res, next) => {
    try {
      const body = createSplitSchema.parse(req.body);
      const bill = params.splitBillService.createSplitBill(
        req.auth!.userId,
        body,
      );
      res.status(201).json({ bill });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/participants/:participantId/confirm',
    (req: AuthenticatedRequest, res, next) => {
      try {
        const participant =
          params.splitBillService.confirmParticipantSettlement(
            req.auth!.userId,
            String(req.params.participantId),
          );
        res.status(200).json({ participant });
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/participants/:participantId/dismiss-match',
    (req: AuthenticatedRequest, res, next) => {
      try {
        const participant = params.splitBillService.dismissParticipantMatch(
          req.auth!.userId,
          String(req.params.participantId),
        );
        res.status(200).json({ participant });
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/participants/:participantId/settle-cash',
    (req: AuthenticatedRequest, res, next) => {
      try {
        const participant = params.splitBillService.markParticipantSettledCash(
          req.auth!.userId,
          String(req.params.participantId),
        );
        res.status(200).json({ participant });
      } catch (err) {
        next(err);
      }
    },
  );

  router.get(
    '/participants/:participantId/candidate-credits',
    (req: AuthenticatedRequest, res, next) => {
      try {
        const result = params.splitBillService.listCandidateCreditPayments(
          req.auth!.userId,
          String(req.params.participantId),
        );
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/participants/:participantId/settle-online',
    (req: AuthenticatedRequest, res, next) => {
      try {
        const body = settleOnlineSchema.parse(req.body ?? {});
        const participant = params.splitBillService.settleParticipantOnline(
          req.auth!.userId,
          String(req.params.participantId),
          body,
        );
        res.status(200).json({ participant });
      } catch (err) {
        next(err);
      }
    },
  );

  router.delete('/:billId', (req: AuthenticatedRequest, res, next) => {
    try {
      params.splitBillService.deleteSplitBill(
        req.auth!.userId,
        String(req.params.billId),
      );
      res.status(200).json({ deleted: true });
    } catch (err) {
      next(err);
    }
  });

  router.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (err instanceof z.ZodError) {
      res.status(400).json({
        code: 'VALIDATION_ERROR',
        message: err.issues[0]?.message ?? 'Invalid split bill input.',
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
      message: 'Unable to process split bill request right now.',
    });
  });

  return router;
}
