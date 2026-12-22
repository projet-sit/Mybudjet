const apiBase = ((import.meta.env.VITE_ADMIN_API_BASE_URL as string | undefined) ?? '/admin/api/v1').replace(/\/$/, '');
import type { AdminCompanyRow, AdminUserRow, AlertFilters, AlertRow, ListQuery, PageResult } from './modules/contracts';
let accessToken: string | null = null;
let csrfToken: string | null = null;
let refreshInFlight: Promise<AdminSession & { csrfToken: string }> | null = null;

export type AdminAccount = {
  id: string;
  email: string;
  role: 'super_admin' | 'finance' | 'support' | 'lecture_seule';
};

export type AdminSession = {
  admin: AdminAccount;
  accessToken: string;
  expiresIn: number;
  backupCodes?: string[];
};

export type LoginChallenge = {
  nextStep: 'totp' | 'setup';
  challengeToken: string;
};
export type DashboardSummary = Record<string, number | string | null>;
export type SubscriptionPlanRow = {
  id: string;
  name: string;
  description?: string | null;
  priceXof: number;
  billingPeriod: string;
  isActive: boolean;
};
export type PaymentSource = 'mybudjet' | 'enterprise';
export type PaymentRow = {
  id: string;
  source: PaymentSource;
  type: string;
  amount: number;
  currency: string;
  reference: string;
  status: string;
  date: string | null;
  userEmail: string;
  profileId: string;
};
export type PaymentFilters = { period: string; type: string };
export type PaymentStatistics = {
  mybudjet: { transactionCount: number; totalAmount: number };
  enterprise: { transactionCount: number; totalAmount: number };
  successBreakdown: { status: string; count: number; totalAmount: number }[];
  dailyEvolution: { date: string; count: number; totalAmount: number }[];
};
export type TechStatus = {
  database: { status: string; name?: string; activeConnections?: number };
  administration: { status: string; activeAdmins?: number; recentActivity?: number };
  subscriptions: { status: string; activeCount?: number; totalPlans?: number };
  audit: { entries24h?: number };
  timestamp: string;
};
export type SecuritySummary = {
  connections: number;
  unusualConnections: number;
  failedLogins: number;
  threats: number;
  automatedActivity: number;
  criticalIncidents: number;
  blockedIps: number;
  pendingNotifications: number;
};
export type SecurityEvent = {
  id: string;
  type: string;
  severity: 'INFORMATION' | 'WARNING' | 'HIGH' | 'CRITICAL';
  userId: string | null;
  ip: string;
  country: string | null;
  userAgent: string;
  method: string;
  path: string;
  status: number | null;
  outcome: string;
  details: Record<string, string | number | boolean>;
  occurredAt: string;
};
export type SecurityBlock = {
  id: string;
  ip: string;
  reason: string;
  attempts: number;
  expiresAt: string;
  createdAt: string;
  unblockedAt: string | null;
};
export type SecurityHealth = {
  database: string;
  notifications: { pending: number; failed: number; oldest: string | null; worker: { status: string; configured: boolean; webhookConfigured: boolean } };
  lastEventAt: string | null;
};

export function setAccessToken(token: string | null) {
  accessToken = token;
}

export function csrfCookie() {
  const entry = document.cookie
    .split(';')
    .map((part) => part.trim())
    .find((part) => part.startsWith('admin_csrf='));
  return entry ? decodeURIComponent(entry.slice('admin_csrf='.length)) : null;
}

async function request<T>(
  path: string,
  options: RequestInit = {},
  includeAccess = true,
  allowRefresh = true,
): Promise<T> {
  const method = (options.method ?? 'GET').toUpperCase();
  const headers = new Headers(options.headers);
  if (options.body && !(options.body instanceof FormData)) {
    headers.set('Content-Type', 'application/json');
  }
  if (includeAccess && accessToken) {
    headers.set('Authorization', 'Bearer ' + accessToken);
  }
  if (!['GET', 'HEAD', 'OPTIONS'].includes(method)) {
    const csrf = csrfToken ?? csrfCookie();
    if (csrf) headers.set('X-Admin-CSRF', csrf);
  }

  const response = await fetch(apiBase + path, {
    ...options,
    method,
    headers,
    credentials: 'include',
    cache: 'no-store',
  });
  if (response.status === 401 && includeAccess && accessToken && allowRefresh) {
    try {
      const session = await refreshAccessToken();
      setAccessToken(session.accessToken);
      return request<T>(path, options, includeAccess, false);
    } catch {
      window.dispatchEvent(new Event('admin:session-expired'));
      const error = new Error('ADMIN_SESSION_EXPIRED');
      Object.assign(error, { status: 401 });
      throw error;
    }
  }
  if (!response.ok) {
    const body = await response.json().catch(() => null) as { error?: { code?: string } } | null;
    const error = new Error(body?.error?.code ?? 'ADMIN_REQUEST_FAILED');
    Object.assign(error, { status: response.status });
    throw error;
  }
  if (response.status === 204) return undefined as T;
  if (response.headers.get('content-type')?.includes('text/csv')) return response.blob() as Promise<T>;
  return response.json() as Promise<T>;
}

function listParams(query: Omit<ListQuery, 'signal'> & { filters?: { status?: string; country?: string } }) {
  const params = new URLSearchParams({ page: String(query.page), pageSize: String(query.pageSize), search: query.search, sortBy: query.sortBy, sortOrder: query.sortOrder });
  if (query.filters?.status && query.filters.status !== 'all') params.set('status', query.filters.status === 'active' ? 'actif' : 'suspendu');
  if (query.filters?.country) params.set('country', query.filters.country);
  return params.toString();
}

function refreshAccessToken() {
  if (!refreshInFlight) {
    refreshInFlight = adminApi.refresh().finally(() => {
      refreshInFlight = null;
    });
  }
  return refreshInFlight;
}

export const adminApi = {
  csrf() {
    return request<{ csrfToken: string }>('/auth/csrf', {}, false).then(({ csrfToken: token }) => {
      csrfToken = token;
    });
  },
  login(email: string, password: string, rememberMe = false) {
    return request<LoginChallenge>('/auth/login', {
      method: 'POST',
      body: JSON.stringify({ email, password, remember_me: rememberMe }),
    }, false);
  },
  setupTotp(challengeToken: string, regenerate = false) {
    return request<{ qrCodeDataUrl: string }>('/auth/setup-totp', {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + challengeToken },
      ...(regenerate ? { body: JSON.stringify({ regenerate: true }) } : {}),
    }, false);
  },
  verifyTotp(challengeToken: string, value: { code: string } | { backupCode: string }) {
    return request<AdminSession & { csrfToken: string }>('/auth/verify-totp', {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + challengeToken },
      body: JSON.stringify(value),
    }, false).then((session) => {
      csrfToken = session.csrfToken;
      return session;
    });
  },
  me() {
    return request<{ admin: AdminAccount }>('/auth/me');
  },
  refresh() {
    return request<AdminSession & { csrfToken: string }>('/auth/refresh', {
      method: 'POST',
      body: '{}',
    }, false).then((session) => {
      csrfToken = session.csrfToken;
      return session;
    });
  },
  rememberMe() {
    return request<{ admin: AdminAccount; accessToken: string; expiresIn: number; csrfToken: string }>('/auth/remember-me', {
      method: 'POST',
      body: '{}',
    }, false).then((session) => {
      setAccessToken(session.accessToken);
      return session;
    });
  },
  logout() {
    return request<void>('/auth/logout', { method: 'POST', body: '{}' });
  },
  dashboardSummary() {
    return request<DashboardSummary>('/dashboard/summary');
  },
  users(query: Omit<ListQuery, 'signal'> & { filters: { status: string; country: string }; signal?: AbortSignal }) {
    return request<PageResult<AdminUserRow>>(`/users?${listParams(query)}`, { signal: query.signal });
  },
  companies(query: Omit<ListQuery, 'signal'> & { filters: { status: string; country: string }; signal?: AbortSignal }) {
    return request<PageResult<AdminCompanyRow>>(`/companies?${listParams(query)}`, { signal: query.signal });
  },
  exportUsers(query: { search: string; sortBy: string; sortOrder: 'asc' | 'desc'; filters: { status: string; country: string } }) {
    return request<Blob>(`/users/export.csv?${listParams({ page: 1, pageSize: 100, ...query })}`);
  },
  exportCompanies(query: { search: string; sortBy: string; sortOrder: 'asc' | 'desc'; filters: { status: string; country: string } }) {
    return request<Blob>(`/companies/export.csv?${listParams({ page: 1, pageSize: 100, ...query })}`);
  },
  reauthTotp(code: string) {
    return request<{ accessToken: string }>('/auth/reauth-totp', { method: 'POST', body: JSON.stringify({ code }) }).then(({ accessToken: token }) => { setAccessToken(token); });
  },
  setUserStatus(id: string, status: 'actif' | 'suspendu') {
    return request<{ user: { id: string; status: string } }>(`/users/${encodeURIComponent(id)}/status`, { method: 'PATCH', body: JSON.stringify({ status }) });
  },
  revokeUserSessions(id: string) {
    return request<{ id: string; revokedRefreshTokens: number }>(`/users/${encodeURIComponent(id)}/revoke-sessions`, { method: 'POST', body: '{}' });
  },
  setCompanyStatus(id: string, status: 'actif' | 'suspendu') {
    return request<{ company: { id: string; status: string } }>(`/companies/${encodeURIComponent(id)}/status`, { method: 'PATCH', body: JSON.stringify({ status }) });
  },
  plans() {
    return request<{ success: boolean; data: SubscriptionPlanRow[] }>('/plans').then((res) => res.data ?? []);
  },
  createPlan(input: { name: string; description: string; price_xof: number; billing_period: 'monthly' | 'yearly' }) {
    return request<{ success: boolean; data: SubscriptionPlanRow }>('/plans', { method: 'POST', body: JSON.stringify(input) }).then((res) => res.data);
  },
  updatePlan(id: string, input: Partial<{ name: string; description: string; price_xof: number; billing_period: 'monthly' | 'yearly'; features: string[]; is_active: boolean }>) {
    return request<{ success: boolean; data: SubscriptionPlanRow }>(`/plans/${encodeURIComponent(id)}`, { method: 'PUT', body: JSON.stringify(input) }).then((res) => res.data);
  },
  deletePlan(id: string) {
    return request<{ success: boolean; data: { deleted: boolean } }>(`/plans/${encodeURIComponent(id)}`, { method: 'DELETE' }).then((res) => res.data);
  },
  payments(query: { page: number; pageSize: number; search: string; filters: PaymentFilters; signal?: AbortSignal }): Promise<PageResult<PaymentRow>> {
    const params = new URLSearchParams({
      page: String(query.page),
      pageSize: String(query.pageSize),
      search: query.search,
      period: query.filters.period,
      type: query.filters.type,
    });
    return request<{ transactions: PaymentRow[]; total: number; page: number; pageSize: number }>(`/payments?${params.toString()}`, { signal: query.signal })
      .then((res) => ({
        rows: res.transactions ?? [],
        total: res.total ?? 0,
        page: res.page ?? query.page,
        pageSize: res.pageSize ?? query.pageSize,
      }));
  },
  paymentStatistics(period: string) {
    const params = new URLSearchParams({ period });
    return request<PaymentStatistics>(`/payments/statistics?${params.toString()}`);
  },
  techStatus() {
    return request<TechStatus>('/tech/status');
  },
  securitySummary() {
    return request<SecuritySummary>('/security/summary');
  },
  securityHealth() {
    return request<SecurityHealth>('/security/health');
  },
  securityEvents(filters: { page?: number; pageSize?: number; type?: string; severity?: string; outcome?: string; from?: string; to?: string }) {
    const params = new URLSearchParams();
    for (const [key, value] of Object.entries(filters)) if (value !== undefined && value !== '') params.set(key, String(value));
    return request<PageResult<SecurityEvent>>(`/security/events?${params.toString()}`);
  },
  securityBlocks(active = true) {
    return request<{ rows: SecurityBlock[] }>(`/security/blocks?active=${active}`);
  },
  unblockSecurityBlock(id: string) {
    return request<{ ip: string; status: string }>(`/security/blocks/${encodeURIComponent(id)}/unblock`, { method: 'POST', body: '{}' });
  },
  alerts(query: Omit<ListQuery, 'signal'> & { filters?: AlertFilters; signal?: AbortSignal }) {
    const params = new URLSearchParams({ page: String(query.page), pageSize: String(query.pageSize), search: query.search, sortBy: query.sortBy, sortOrder: query.sortOrder });
    if (query.filters?.action) params.set('action', query.filters.action);
    if (query.filters?.targetType) params.set('targetType', query.filters.targetType);
    if (query.filters?.since) params.set('since', query.filters.since);
    return request<PageResult<AlertRow>>(`/alerts?${params.toString()}`, { signal: query.signal });
  },
  suspendAlert(targetType: 'user' | 'company', targetId: string, reason?: string) {
    return request<{ ok: boolean; sent: boolean }>('/alerts/suspend', {
      method: 'POST',
      body: JSON.stringify({ targetType, targetId, reason }),
    });
  },
};

export function isUnauthorized(error: unknown) {
  return typeof error === 'object' && error !== null && 'status' in error && (error as { status: number }).status === 401;
}
