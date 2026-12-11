import type { NextFunction, Request, Response } from 'express';
import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import { verifyAccessToken } from '../security/jwt.js';

export interface AuthenticatedRequest extends Request {
  auth?: {
    userId: string;
    sessionId: string;
    email: string;
  };
}

export function createAuthMiddleware(
  config: AppConfig,
  database: AuthDatabase,
  clock: () => number = () => Date.now(),
) {
  return (req: AuthenticatedRequest, res: Response, next: NextFunction): void => {
    const authHeader = req.header('authorization');
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      res.status(401).json({
        code: 'UNAUTHORIZED',
        message: 'Authentication required. Please sign in.',
      });
      return;
    }

    const token = authHeader.slice('Bearer '.length).trim();
    const nowMs = clock();
    const payload = verifyAccessToken(token, config.jwtAccessSecret, nowMs);
    if (!payload) {
      res.status(401).json({
        code: 'SESSION_EXPIRED',
        message: 'Your session has expired. Please sign in again.',
      });
      return;
    }

    // Verify session is active and not revoked in the database
    const session = database.db
      .prepare(
        `SELECT id, revoked_at, expires_at FROM sessions WHERE id = ? AND user_id = ?`,
      )
      .get(payload.sid, payload.sub) as
      | { id: string; revoked_at: string | null; expires_at: string }
      | undefined;

    if (
      !session ||
      session.revoked_at !== null ||
      new Date(session.expires_at).getTime() <= nowMs
    ) {
      res.status(401).json({
        code: 'SESSION_EXPIRED',
        message: 'Your session is no longer valid. Please sign in again.',
      });
      return;
    }

    // Verify user exists and email is verified
    const user = database.db
      .prepare(`SELECT id, email_verified, account_status FROM users WHERE id = ?`)
      .get(payload.sub) as
      | { id: string; email_verified: number; account_status: string }
      | undefined;

    if (!user || user.email_verified !== 1 || user.account_status !== 'active') {
      res.status(403).json({
        code: 'EMAIL_NOT_VERIFIED',
        message: 'Please verify your email address before accessing this resource.',
      });
      return;
    }

    req.auth = {
      userId: payload.sub,
      sessionId: payload.sid,
      email: payload.email,
    };
    next();
  };
}
