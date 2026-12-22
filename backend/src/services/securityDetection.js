const LEGITIMATE_CLIENTS = ['mybudget/', 'okhttp/', 'dart/', 'flutter/'];
const RECOGNIZED_CRAWLERS = ['googlebot', 'bingbot', 'duckduckbot', 'yandexbot', 'facebookexternalhit'];
const AUTOMATION = ['scrapy', 'python-requests', 'curl/', 'wget/', 'headlesschrome', 'phantomjs', 'selenium', 'puppeteer', 'playwright', 'httpclient', 'go-http-client'];

function classifyUserAgent(userAgent) {
  const value = String(userAgent || '').toLowerCase();
  if (!value) return { automated: true, classification: 'missing' };
  if (LEGITIMATE_CLIENTS.some((signature) => value.includes(signature))) {
    return { automated: false, classification: 'known_client' };
  }
  if (RECOGNIZED_CRAWLERS.some((signature) => value.includes(signature))) {
    return { automated: true, classification: 'recognized_crawler' };
  }
  if (AUTOMATION.some((signature) => value.includes(signature))) {
    return { automated: true, classification: 'unverified_automation' };
  }
  return { automated: false, classification: 'browser' };
}

function collectStrings(value, output = [], depth = 0) {
  if (depth > 4 || output.length >= 100) return output;
  if (typeof value === 'string') output.push(value.slice(0, 2048));
  else if (Array.isArray(value)) value.slice(0, 50).forEach((item) => collectStrings(item, output, depth + 1));
  else if (value && typeof value === 'object') {
    Object.entries(value).slice(0, 50).forEach(([key, item]) => {
      // Credential fields are never inspected or copied into event records.
      if (!/(password|token|secret|cookie|authorization|api.?key|otp|code)/i.test(key)) {
        collectStrings(item, output, depth + 1);
      }
    });
  }
  return output;
}

function detectRequestSignals({ method = 'GET', path = '', query, body } = {}) {
  const route = String(path).slice(0, 512);
  const inspected = collectStrings(query).concat(
    ['POST', 'PUT', 'PATCH'].includes(String(method).toUpperCase()) ? collectStrings(body) : []
  ).join('\n').toLowerCase();
  const signals = [];
  if (/(?:\.\.[/\\]|%2e%2e(?:%2f|%5c)|%252e%252e)/i.test(route)) {
    signals.push({ type: 'path_traversal', severity: 'HIGH' });
  }
  if (/(?:\bunion\s+(?:all\s+)?select\b|\bselect\b.{0,80}\bfrom\b|<script\b|javascript:|onerror\s*=|onload\s*=|\b(?:sleep|benchmark)\s*\()/i.test(inspected)) {
    signals.push({ type: 'injection_probe', severity: 'HIGH' });
  }
  return signals;
}

function classifyResponse({ method = 'GET', path = '', status = 200 } = {}) {
  const verb = String(method).toUpperCase();
  const route = String(path).split('?')[0];
  const code = Number(status);
  if (code === 403) return { type: 'access_denied', severity: 'HIGH', outcome: 'denied' };
  if (code === 429) return { type: 'rate_limited', severity: 'WARNING', outcome: 'limited' };
  if (code >= 500) return { type: 'backend_error', severity: 'HIGH', outcome: 'error' };
  if (code >= 200 && code < 400 && verb !== 'GET' && /\/me(?:\/|$)/i.test(route)) {
    return { type: 'account_sensitive_change', severity: 'INFORMATION', outcome: 'success' };
  }
  if (code >= 200 && code < 400 && verb === 'POST' && /\/auth\/(?:refresh|logout|change-password|reset-password)(?:\/|$)/i.test(route)) {
    return { type: 'session_changed', severity: 'INFORMATION', outcome: 'success' };
  }
  if (code >= 200 && code < 400 && ['GET', 'HEAD'].includes(verb) &&
      /\/(transactions|budgets|wallets|goals|periods|transfers|savings)(?:\/|$)/i.test(route)) {
    return { type: 'financial_read', severity: 'INFORMATION', outcome: 'success' };
  }
  if (code >= 200 && code < 400 && !['GET', 'HEAD', 'OPTIONS'].includes(verb) &&
      /\/(transactions|budgets|wallets|goals|periods|transfers|savings)(?:\/|$)/i.test(route)) {
    return { type: verb === 'DELETE' ? 'financial_delete' : 'financial_write', severity: 'INFORMATION', outcome: 'success' };
  }
  return null;
}

module.exports = { classifyUserAgent, detectRequestSignals, classifyResponse };
