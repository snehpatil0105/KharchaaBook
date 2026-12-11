import { Router, type NextFunction, type Request, type Response } from 'express';
import { z } from 'zod';
import type { AppConfig } from '../config/env.js';
import type { AuthDatabase } from '../db/database.js';
import type { EmailService } from '../email/emailService.js';
import {
  createAuthMiddleware,
  type AuthenticatedRequest,
} from '../middleware/authMiddleware.js';
import { createAuthRateLimiter } from '../middleware/rateLimiter.js';
import { AppError, type AuthService } from '../services/authService.js';

const strongPasswordSchema = z
  .string()
  .min(8, 'Password must be at least 8 characters long.')
  .max(128, 'Password is too long.')
  .regex(/[A-Z]/, 'Password must include at least one uppercase letter.')
  .regex(/[a-z]/, 'Password must include at least one lowercase letter.')
  .regex(/[0-9]/, 'Password must include at least one number.')
  .regex(
    /[^A-Za-z0-9]/,
    'Password must include at least one special character.',
  );

// Stage 1: Personal info only (Full Name + Email)
const requestRegistrationOtpSchema = z.object({
  fullName: z.string().trim().min(2, 'Please enter your full name.').max(100),
  email: z.string().trim().email('Please enter a valid email address.').max(160),
});

// Stage 2: Verify 6-digit OTP
const verifyOtpSchema = z.object({
  email: z.string().trim().email('Please enter a valid email address.'),
  otp: z.string().trim().regex(/^\d{6}$/, 'Verification code must be 6 digits.'),
});

const resendOtpSchema = z.object({
  email: z.string().trim().email('Please enter a valid email address.'),
  purpose: z.enum(['registration', 'password_reset']).default('registration'),
});

const cancelRegistrationSchema = z.object({
  email: z.string().trim().email('Please enter a valid email address.'),
});

// Stage 3: Complete Registration (Create Password with single-use registrationToken)
const completeRegistrationSchema = z.object({
  registrationToken: z.string().min(16, 'Email verification token is required.'),
  email: z.string().trim().email('Please enter a valid email address.'),
  password: strongPasswordSchema,
  acceptedTerms: z.literal(true, {
    errorMap: () => ({ message: 'Please accept the Terms and Conditions.' }),
  }),
  acceptedPrivacy: z.literal(true, {
    errorMap: () => ({ message: 'Please accept the Privacy Policy.' }),
  }),
});

const loginSchema = z.object({
  email: z.string().trim().email('Please enter a valid email address.'),
  password: z.string().min(1, 'Password is required.'),
  rememberMe: z.boolean().optional().default(false),
});

const refreshSchema = z.object({
  refreshToken: z.string().min(10, 'Refresh token is required.'),
});

const forgotPasswordSchema = z.object({
  email: z.string().trim().email('Please enter a valid email address.'),
});

const resetPasswordSchema = z.object({
  resetToken: z.string().min(10, 'Invalid reset session.'),
  newPassword: strongPasswordSchema,
});

const deleteAccountSchema = z.object({
  password: z.string().min(1, 'Please enter your current password to confirm.'),
});

export function createAuthRouter(params: {
  config: AppConfig;
  database: AuthDatabase;
  authService: AuthService;
  emailService: EmailService;
  clock?: () => number;
  enableRateLimit?: boolean;
}): Router {
  const router = Router();
  const requireAuth = createAuthMiddleware(
    params.config,
    params.database,
    params.clock,
  );
  const useRateLimit = params.enableRateLimit !== false;

  const generalLimit = useRateLimit
    ? createAuthRateLimiter(30, 15 * 60 * 1000)
    : (_req: Request, _res: Response, next: NextFunction) => next();

  const otpLimit = useRateLimit
    ? createAuthRateLimiter(15, 15 * 60 * 1000)
    : (_req: Request, _res: Response, next: NextFunction) => next();

  router.get('/health', (_req, res) => {
    res.json({
      status: 'ok',
      service: 'kharchaabook-auth-backend',
      email: params.emailService.getConfiguredStatus(),
    });
  });

  // ---------------------------------------------------------------------------
  // 3-STAGE MANDATORY REGISTRATION ENDPOINTS
  // ---------------------------------------------------------------------------
  router.post('/register/request-otp', otpLimit, async (req, res, next) => {
    try {
      const body = requestRegistrationOtpSchema.parse(req.body);
      const result = await params.authService.requestRegistrationOtp(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/register/resend-otp', otpLimit, async (req, res, next) => {
    try {
      const body = resendOtpSchema.parse({ ...req.body, purpose: 'registration' });
      const result = await params.authService.resendOtp(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/register/verify-otp', otpLimit, (req, res, next) => {
    try {
      const body = verifyOtpSchema.parse(req.body);
      const result = params.authService.verifyRegistrationOtp(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/register/cancel', generalLimit, (req, res, next) => {
    try {
      const body = cancelRegistrationSchema.parse(req.body);
      params.authService.cancelPendingRegistration(body.email);
      res.status(200).json({ message: 'Pending verification invalidated.' });
    } catch (err) {
      next(err);
    }
  });

  router.post('/register/complete', generalLimit, async (req, res, next) => {
    try {
      const body = completeRegistrationSchema.parse(req.body);
      const result = await params.authService.completeRegistration(body);
      res.status(201).json(result);
    } catch (err) {
      next(err);
    }
  });

  // Generic resend endpoint supporting both registration & password_reset
  router.post('/resend-otp', otpLimit, async (req, res, next) => {
    try {
      const body = resendOtpSchema.parse(req.body);
      const result = await params.authService.resendOtp(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  // ---------------------------------------------------------------------------
  // SIGN IN, SESSION & PROFILE ENDPOINTS
  // ---------------------------------------------------------------------------
  router.post('/login', generalLimit, async (req, res, next) => {
    try {
      const body = loginSchema.parse(req.body);
      const result = await params.authService.login(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/refresh', generalLimit, (req, res, next) => {
    try {
      const body = refreshSchema.parse(req.body);
      const result = params.authService.refreshSession(body.refreshToken);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.get('/me', requireAuth, (req: AuthenticatedRequest, res, next) => {
    try {
      const user = params.authService.getCurrentUser(req.auth!.userId);
      res.status(200).json({ user });
    } catch (err) {
      next(err);
    }
  });

  router.post('/logout', requireAuth, (req: AuthenticatedRequest, res, next) => {
    try {
      params.authService.logout(req.auth!.sessionId);
      res.status(200).json({ message: 'Signed out successfully.' });
    } catch (err) {
      next(err);
    }
  });

  router.delete(
    '/account',
    requireAuth,
    generalLimit,
    async (req: AuthenticatedRequest, res, next) => {
      try {
        const body = deleteAccountSchema.parse(req.body ?? {});
        const result = await params.authService.deleteAccount(
          req.auth!.userId,
          body.password,
        );
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  // ---------------------------------------------------------------------------
  // FORGOT PASSWORD & RESET PASSWORD ENDPOINTS
  // ---------------------------------------------------------------------------
  router.post('/forgot-password', otpLimit, async (req, res, next) => {
    try {
      const body = forgotPasswordSchema.parse(req.body);
      const result = await params.authService.requestPasswordReset(body.email);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/password-reset/verify', otpLimit, (req, res, next) => {
    try {
      const body = verifyOtpSchema.parse(req.body);
      const result = params.authService.verifyPasswordResetOtp(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  router.post('/password-reset/confirm', generalLimit, async (req, res, next) => {
    try {
      const body = resetPasswordSchema.parse(req.body);
      const result = await params.authService.resetPassword(body);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  });

  // Centralized error sanitizer
  router.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (err instanceof z.ZodError) {
      res.status(400).json({
        code: 'VALIDATION_ERROR',
        message: err.issues[0]?.message ?? 'Please check your input and try again.',
      });
      return;
    }

    if (err instanceof AppError) {
      res.status(err.statusCode).json({
        code: err.code,
        message: err.message,
        ...(err.details ?? {}),
      });
      return;
    }

    res.status(500).json({
      code: 'INTERNAL_SERVER_ERROR',
      message: 'Something went wrong on our server. Please try again later.',
    });
  });

  return router;
}
