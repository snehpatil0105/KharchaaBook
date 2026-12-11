import rateLimit from 'express-rate-limit';

export function createAuthRateLimiter(maxRequests: number, windowMs = 15 * 60 * 1000) {
  return rateLimit({
    windowMs,
    max: maxRequests,
    standardHeaders: true,
    legacyHeaders: false,
    message: {
      code: 'RATE_LIMITED',
      message: 'Too many requests. Please wait a moment before trying again.',
    },
  });
}
