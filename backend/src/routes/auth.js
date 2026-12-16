const express = require('express');
const rateLimit = require('express-rate-limit');
const authController = require('../controllers/authController');
const { resolveLanguage, translateMessage } = require('../utils/localizedMessages');
const { authenticate } = require('../middlewares/authenticate');

const router = express.Router();

// Limitation renforcée sur les endpoints d'authentification.
const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 30,
  standardHeaders: true,
  legacyHeaders: false,
  message: (req) => ({
    success: false,
    error: {
      code: 'RATE_LIMITED',
      message: translateMessage('Trop de tentatives, réessaie dans 15 minutes', resolveLanguage(req)),
    },
  }),
});

router.post('/register', authLimiter, authController.register);
router.post('/register/request-code', authLimiter, authController.requestRegistrationCode);
router.post('/register/resend-code', authLimiter, authController.resendRegistrationCode);
router.post('/register/cancel-code', authLimiter, authController.cancelRegistrationCode);
router.post('/register/resend-verification', authLimiter, authController.resendVerificationForAccount);
router.post('/register/verify-code', authLimiter, authController.verifyRegistrationCode);
router.post('/login', authLimiter, authController.login);
router.post('/refresh', authLimiter, authController.refresh);
router.post('/logout', authController.logout);
router.post('/logout-all', authenticate, authController.logoutAll);
router.post('/forgot-password', authLimiter, authController.forgotPassword);
router.post('/reset-password', authLimiter, authController.resetPassword);

// Routes protégées
router.get('/me', authenticate, authController.me);
router.patch('/me', authenticate, authController.updateMe);
router.patch('/me/password', authenticate, authController.changePassword);
router.delete('/me', authenticate, authController.deleteMe);
module.exports = router;
