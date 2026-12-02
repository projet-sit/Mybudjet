const { readAdminConfig } = require('./config');

function isAdminApiPath(path) {
  return path === '/admin/api/v1' || path.startsWith('/admin/api/v1/');
}

function normalizeIp(value) {
  return String(value || '').replace(/^::ffff:/i, '');
}

function applyAdminHttpPolicy(req, res, next) {
  if (!isAdminApiPath(req.path)) return next();

  const config = readAdminConfig();
  res.set({
    'Cache-Control': 'no-store',
    'X-Robots-Tag': 'noindex, nofollow, noarchive',
    'X-Frame-Options': 'DENY',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
    'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  });
  if (config.secureCookies) {
    res.set('Strict-Transport-Security', 'max-age=63072000; includeSubDomains; preload');
  }

  if (!config.enabled) {
    return res.status(503).json({ success: false, error: { code: 'ADMIN_NOT_CONFIGURED', message: 'Service indisponible' } });
  }

  if (config.ipAllowlist.length && !config.ipAllowlist.includes(normalizeIp(req.ip))) {
    return res.status(403).json({ success: false, error: { code: 'ADMIN_NETWORK_DENIED', message: 'Accès refusé' } });
  }
  return next();
}

module.exports = { isAdminApiPath, applyAdminHttpPolicy };
