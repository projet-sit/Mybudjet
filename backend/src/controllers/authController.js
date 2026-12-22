const authService = require('../services/authService');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');

const parseBody = (body, fields) => {
  if (!body || typeof body !== 'object') {
    throw ApiError.validation('Corps de requête invalide');
  }
  const out = {};
  for (const f of fields) {
    out[f] = body[f];
  }
  return out;
};

async function register(req, res, next) {
  try {
    // Keep legacy API fixtures deterministic. This bypass exists only in the
    // isolated test environment; production registration must pass the OTP.
    if (process.env.NODE_ENV === 'test') {
      const { displayName, email, phone, password } = parseBody(req.body, ['displayName', 'email', 'phone', 'password']);
      const { user, tokens } = await authService.register({ displayName, email, phone, password, requestInfo: requestInfo(req) });
      return success(res, { user, tokens }, 201);
    }
    const error = new ApiError(400, 'OTP_REQUIRED', 'Vérifie ton adresse e-mail avant de créer le compte.');
    return next(error);
  } catch (err) {
    return next(err);
  }
}

async function requestRegistrationCode(req, res, next) {
  try {
    const { displayName, email, phone, password, acceptedTerms } = parseBody(req.body, ['displayName', 'email', 'phone', 'password', 'acceptedTerms']);
    const result = await authService.requestRegistrationCode({ displayName, email, phone, password, acceptedTerms });
    return success(res, result, 200);
  } catch (err) {
    return next(err);
  }
}

async function resendRegistrationCode(req, res, next) {
  try {
    const { challengeId } = parseBody(req.body, ['challengeId']);
    const result = await authService.resendRegistrationCode({ challengeId });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function cancelRegistrationCode(req, res, next) {
  try {
    const { challengeId } = parseBody(req.body, ['challengeId']);
    await authService.cancelRegistrationCode({ challengeId });
    return success(res, { cancelled: true });
  } catch (err) {
    return next(err);
  }
}

async function resendVerificationForAccount(req, res, next) {
  try {
    const { email, password } = parseBody(req.body, ['email', 'password']);
    const result = await authService.resendVerificationForAccount({ email, password });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function verifyRegistrationCode(req, res, next) {
  try {
    const { challengeId, code } = parseBody(req.body, ['challengeId', 'code']);
    const result = await authService.verifyRegistrationCode({ challengeId, code, requestInfo: requestInfo(req) });
    return success(res, result, 201);
  } catch (err) {
    return next(err);
  }
}

async function login(req, res, next) {
  try {
    const { email, phone, password } = parseBody(req.body, ['email', 'phone', 'password']);
    const { user, tokens } = await authService.login({
      email,
      phone,
      password,
      requestInfo: requestInfo(req),
    });
    return success(res, { user, tokens });
  } catch (err) {
    return next(err);
  }
}

async function refresh(req, res, next) {
  try {
    const { refreshToken } = parseBody(req.body, ['refreshToken']);
    const tokens = await authService.refresh({ refreshToken });
    return success(res, { tokens });
  } catch (err) {
    return next(err);
  }
}

async function logout(req, res, next) {
  try {
    const { refreshToken } = parseBody(req.body, ['refreshToken']);
    await authService.logout({ refreshToken });
    return success(res, { loggedOut: true });
  } catch (err) {
    return next(err);
  }
}

async function logoutAll(req, res, next) {
  try {
    await authService.logoutAll(req.uid);
    return success(res, { loggedOutAll: true });
  } catch (err) {
    return next(err);
  }
}

async function changePassword(req, res, next) {
  try {
    const { currentPassword, newPassword } = parseBody(req.body, ['currentPassword', 'newPassword']);
    await authService.changePassword({ userId: req.uid, currentPassword, newPassword });
    return success(res, { passwordChanged: true });
  } catch (err) {
    return next(err);
  }
}
async function forgotPassword(req, res, next) {
  try {
    const { email } = parseBody(req.body, ['email']);
    const result = await authService.forgotPassword({ email });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function resetPassword(req, res, next) {
  try {
    const { email, token, newPassword } = parseBody(req.body, ['email', 'token', 'newPassword']);
    const result = await authService.resetPassword({ email, token, newPassword, requestInfo: requestInfo(req) });
    return success(res, { passwordReset: true, ...result });
  } catch (err) {
    return next(err);
  }
}

function requestInfo(req) {
  return {
    ip: req.ip || req.socket?.remoteAddress || '',
    userAgent: req.get('user-agent') || '',
    // No arbitrary geo headers are trusted. A trusted geolocation middleware
    // may set these values after validating its proxy/provider.
    country: req.securityContext?.country || '',
    location: req.securityContext?.location || '',
  };
}

async function me(req, res, next) {  try {
    const user = await authService.getProfile(req.uid);
    return success(res, { user });
  } catch (err) {
    return next(err);
  }
}

async function updateMe(req, res, next) {
  try {
    const { displayName, photoUrl, currency } = parseBody(req.body, ['displayName', 'photoUrl', 'currency']);
    const user = await authService.updateProfile(req.uid, { displayName, photoUrl, currency });
    return success(res, { user });
  } catch (err) {
    return next(err);
  }
}

async function deleteMe(req, res, next) {
  try {
    await authService.deleteAccount(req.uid);
    return success(res, { deleted: true });
  } catch (err) {
    return next(err);
  }
}

async function resetMe(req, res, next) {
  try {
    // Uniquement pour les tests : force une erreur avant le commit.
    const failBeforeCommit =
      process.env.NODE_ENV === 'test' && req.headers['x-test-fail-reset'] === '1';
    const result = await authService.resetData(req.uid, { failBeforeCommit });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

module.exports = { register, requestRegistrationCode, resendRegistrationCode, cancelRegistrationCode, resendVerificationForAccount, verifyRegistrationCode, login, refresh, logout, logoutAll, forgotPassword, changePassword, resetPassword, me, updateMe, deleteMe, resetMe };
