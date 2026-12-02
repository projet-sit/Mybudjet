import { afterEach, expect, it, vi } from 'vitest';
import { adminApi, setAccessToken } from './api';

afterEach(() => {
  setAccessToken(null);
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

it('renews an expired access token once, rotates CSRF in memory and retries the request', async () => {
  const calls: Array<{ url: string; init: RequestInit }> = [];
  const fetchMock = vi.fn(async (input: RequestInfo | URL, init: RequestInit = {}) => {
    const url = String(input);
    calls.push({ url, init });
    if (url.endsWith('/auth/csrf')) {
      return new Response(JSON.stringify({ csrfToken: 'csrf-before' }), { status: 200 });
    }
    if (url.endsWith('/auth/refresh')) {
      return new Response(JSON.stringify({
        admin: { id: 'admin-1', email: 'owner@example.test', role: 'super_admin' },
        accessToken: 'access-fresh',
        expiresIn: 900,
        csrfToken: 'csrf-after',
      }), { status: 200 });
    }
    const authorization = new Headers(init.headers).get('Authorization');
    if (authorization === 'Bearer access-expired') {
      return new Response(JSON.stringify({ error: { code: 'AUTH_INVALID' } }), { status: 401 });
    }
    return new Response(JSON.stringify({ users: 4 }), { status: 200 });
  });
  vi.stubGlobal('fetch', fetchMock);

  await adminApi.csrf();
  setAccessToken('access-expired');
  const result = await adminApi.dashboardSummary();

  expect(result).toEqual({ users: 4 });
  expect(calls).toHaveLength(4);
  expect(calls[2].url).toContain('/auth/refresh');
  expect(new Headers(calls[2].init.headers).get('X-Admin-CSRF')).toBe('csrf-before');
  expect(new Headers(calls[3].init.headers).get('Authorization')).toBe('Bearer access-fresh');
  expect(new Headers(calls[3].init.headers).get('X-Admin-CSRF')).toBeNull();
});

it('renews before logout when the access token expired so the server revokes the session', async () => {
  const calls: Array<{ url: string; init: RequestInit }> = [];
  const fetchMock = vi.fn(async (input: RequestInfo | URL, init: RequestInit = {}) => {
    const url = String(input);
    calls.push({ url, init });
    if (url.endsWith('/auth/csrf')) return new Response(JSON.stringify({ csrfToken: 'csrf-before' }), { status: 200 });
    if (url.endsWith('/auth/refresh')) {
      return new Response(JSON.stringify({
        admin: { id: 'admin-1', email: 'owner@example.test', role: 'super_admin' },
        accessToken: 'access-fresh', expiresIn: 900, csrfToken: 'csrf-after',
      }), { status: 200 });
    }
    if (new Headers(init.headers).get('Authorization') === 'Bearer access-expired') {
      return new Response(JSON.stringify({ error: { code: 'AUTH_INVALID' } }), { status: 401 });
    }
    return new Response(null, { status: 204 });
  });
  vi.stubGlobal('fetch', fetchMock);

  await adminApi.csrf();
  setAccessToken('access-expired');
  await adminApi.logout();

  expect(calls.map(({ url }) => url.split('/').slice(-2).join('/'))).toEqual([
    'auth/csrf', 'auth/logout', 'auth/refresh', 'auth/logout',
  ]);
  expect(new Headers(calls[3].init.headers).get('Authorization')).toBe('Bearer access-fresh');
  expect(new Headers(calls[3].init.headers).get('X-Admin-CSRF')).toBe('csrf-after');
});
