import { useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { ColumnDef } from '@tanstack/react-table';
import { Building2, LogOut, Receipt, ShieldAlert, Users } from 'lucide-react';
import { adminApi, type PaymentFilters, type PaymentRow, type SubscriptionPlanRow } from '../api';
import { useI18n } from '../i18n';
import { msg } from './messages';
import { ServerTable } from './ServerTable';
import type { AdminCompanyRow, AdminRole, AdminUserRow, AlertRow, CompanyFilters, UserFilters } from './contracts';

const userRoles: readonly AdminRole[] = ['support'];
const companyRoles: readonly AdminRole[] = ['support', 'finance'];
const dateText = (value: string | null | undefined, locale: string) => value ? new Intl.DateTimeFormat(locale, { dateStyle: 'medium' }).format(new Date(value)) : '—';

export function DashboardModule() {
  const { locale } = useI18n();
  const query = useQuery({ queryKey: ['admin-dashboard-summary'], queryFn: () => adminApi.dashboardSummary(), retry: false, staleTime: 60_000 });
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  if (query.isPending) return <section className="module-state" role="status"><span className="module-spinner" />{t('loading')}</section>;
  if (query.isError) return <section className="module-state module-error" role="alert"><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p><button className="module-secondary-button" onClick={() => void query.refetch()}>{t('retry')}</button></section>;
  const data = query.data ?? {};
  const cards = [
    ['usersTotal', data.users], ['newUsers', data.newUsers], ['companiesTotal', data.companies], ['suspendedUsers', data.suspendedUsers], ['suspendedCompanies', data.suspendedCompanies],
  ] as const;
  return <section className="platform-module">
    <header className="module-heading"><div><p className="eyebrow">{t('dashboardSubtitle')}</p><h2>{t('dashboardTitle')}</h2></div></header>
    <div className="summary-grid">{cards.map(([key, value]) => <article className="summary-card" key={key}><span>{t(key as Parameters<typeof msg>[1])}</span><strong>{Number(value ?? 0).toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')}</strong></article>)}</div>
    <p className="module-privacy">{t('noPrivateData')}</p>
  </section>;
}

export function UsersModule({ role }: { role: AdminRole }) {
  const { locale } = useI18n();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState<{ row: AdminUserRow; kind: 'suspend' | 'reactivate' | 'revoke' } | null>(null);
  const [code, setCode] = useState('');
  const [actionBusy, setActionBusy] = useState(false);
  const [actionError, setActionError] = useState(false);
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const columns = useMemo<ColumnDef<AdminUserRow, unknown>[]>(() => [
    { accessorKey: 'name', header: t('userName') },
    { accessorKey: 'email', header: t('contact'), enableSorting: false, cell: ({ row }) => <span>{row.original.email || row.original.phone || '—'}</span> },
    { accessorKey: 'country', header: t('country'), cell: ({ getValue }) => String(getValue() || '—') },
    { accessorKey: 'language', header: t('language'), cell: ({ getValue }) => String(getValue() || '—').toUpperCase() },
    { accessorKey: 'status', header: t('status'), cell: ({ getValue }) => <span className={`status-pill ${getValue() === 'suspended' ? 'status-danger' : ''}`}>{t(getValue() === 'suspended' ? 'suspended' : 'active')}</span> },
    { accessorKey: 'createdAt', header: t('registered'), cell: ({ getValue }) => dateText(getValue<string>(), locale === 'fr' ? 'fr-FR' : 'en-US') },
    { accessorKey: 'lastActivityAt', header: t('lastActivity'), cell: ({ getValue }) => dateText(getValue<string | null>(), locale === 'fr' ? 'fr-FR' : 'en-US') },
    { id: 'actions', header: t('actions'), enableSorting: false, cell: ({ row }) => <div className="row-actions" onClick={(event) => event.stopPropagation()}>
      <button type="button" onClick={() => { setCode(''); setActionError(false); setPending({ row: row.original, kind: row.original.status === 'suspended' ? 'reactivate' : 'suspend' }); }}><ShieldAlert size={13} />{row.original.status === 'suspended' ? t('reactivate') : t('suspend')}</button>
      <button type="button" onClick={() => { setCode(''); setActionError(false); setPending({ row: row.original, kind: 'revoke' }); }}><LogOut size={13} />{t('forceLogout')}</button>
    </div> },
  ], [locale]);
  async function submitAction(event: React.FormEvent) {
    event.preventDefault(); if (!pending) return;
    setActionBusy(true); setActionError(false);
    try {
      await adminApi.reauthTotp(code);
      if (pending.kind === 'revoke') await adminApi.revokeUserSessions(pending.row.id);
      else await adminApi.setUserStatus(pending.row.id, pending.kind === 'suspend' ? 'suspendu' : 'actif');
      await queryClient.invalidateQueries({ queryKey: ['admin-users'] });
      setPending(null); setCode('');
    } catch { setActionError(true); }
    finally { setActionBusy(false); }
  }
  return <section className="platform-module"><header className="module-heading"><div><p className="eyebrow">{t('usersSubtitle')}</p><h2><Users size={20} />{t('usersTitle')}</h2></div></header>
    <ServerTable<AdminUserRow, UserFilters> role={role} allowedRoles={userRoles} queryKey="admin-users" columns={columns} filters={{ status: 'all', country: '' }} searchPlaceholder={t('userSearchPlaceholder')} getRowId={(row) => row.id}
      loadPage={(query) => adminApi.users(query)} exportCsv={(query) => adminApi.exportUsers(query)} renderFilters={(locale, onChange, filters) => <>
        <label>{msg(locale, 'status')}<select value={filters.status} onChange={(event) => onChange({ ...filters, status: event.target.value as UserFilters['status'] })}><option value="all">{msg(locale, 'allStatuses')}</option><option value="active">{msg(locale, 'active')}</option><option value="suspended">{msg(locale, 'suspended')}</option></select></label>
        <label>{msg(locale, 'country')}<input maxLength={2} value={filters.country} placeholder={msg(locale, 'countryFilter')} onChange={(event) => onChange({ ...filters, country: event.target.value.toUpperCase() })} /></label>
      </>} />
    {pending && <ActionDialog name={pending.row.name} code={code} setCode={setCode} busy={actionBusy} failed={actionError} onClose={() => setPending(null)} onSubmit={submitAction} />}
  </section>;
}

export function CompaniesModule({ role }: { role: AdminRole }) {
  const { locale } = useI18n();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState<{ row: AdminCompanyRow; status: 'actif' | 'suspendu' } | null>(null);
  const [code, setCode] = useState('');
  const [actionBusy, setActionBusy] = useState(false);
  const [actionError, setActionError] = useState(false);
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const columns = useMemo<ColumnDef<AdminCompanyRow, unknown>[]>(() => {
    const base: ColumnDef<AdminCompanyRow, unknown>[] = [
    { accessorKey: 'name', header: t('company') },
    { id: 'owner', accessorKey: 'ownerName', header: t('owner') },
    { accessorKey: 'contact', header: t('contact') },
    { accessorKey: 'sector', header: t('sector'), cell: ({ getValue }) => String(getValue() || '—') },
    { accessorKey: 'country', header: t('country'), cell: ({ getValue }) => String(getValue() || '—') },
    { accessorKey: 'status', header: t('status'), cell: ({ getValue }) => <span className={`status-pill ${getValue() === 'suspended' ? 'status-danger' : ''}`}>{t(getValue() === 'suspended' ? 'suspended' : 'active')}</span> },
    { accessorKey: 'createdAt', header: t('registered'), cell: ({ getValue }) => dateText(getValue<string>(), locale === 'fr' ? 'fr-FR' : 'en-US') },
    ];
    if (role === 'support' || role === 'super_admin') base.push({ id: 'actions', header: t('actions'), enableSorting: false, cell: ({ row }) => <button type="button" className="row-action" onClick={(event) => { event.stopPropagation(); setCode(''); setActionError(false); setPending({ row: row.original, status: row.original.status === 'suspended' ? 'actif' : 'suspendu' }); }}><ShieldAlert size={13} />{row.original.status === 'suspended' ? t('reactivate') : t('suspend')}</button> });
    return base;
  }, [locale, role]);
  async function submitAction(event: React.FormEvent) {
    event.preventDefault(); if (!pending) return;
    setActionBusy(true); setActionError(false);
    try {
      await adminApi.reauthTotp(code);
      await adminApi.setCompanyStatus(pending.row.id, pending.status);
      await queryClient.invalidateQueries({ queryKey: ['admin-companies'] });
      setPending(null); setCode('');
    } catch { setActionError(true); }
    finally { setActionBusy(false); }
  }
  return <section className="platform-module"><header className="module-heading"><div><p className="eyebrow">{t('companiesSubtitle')}</p><h2><Building2 size={20} />{t('companiesTitle')}</h2></div></header>
    <ServerTable<AdminCompanyRow, CompanyFilters> role={role} allowedRoles={companyRoles} queryKey="admin-companies" columns={columns} filters={{ status: 'all', country: '' }} searchPlaceholder={t('companySearchPlaceholder')} getRowId={(row) => row.id}
      loadPage={(query) => adminApi.companies(query)} exportCsv={(query) => adminApi.exportCompanies(query)} renderFilters={(locale, onChange, filters) => <>
        <label>{msg(locale, 'status')}<select value={filters.status} onChange={(event) => onChange({ ...filters, status: event.target.value as CompanyFilters['status'] })}><option value="all">{msg(locale, 'allStatuses')}</option><option value="active">{msg(locale, 'active')}</option><option value="suspended">{msg(locale, 'suspended')}</option></select></label>
        <label>{msg(locale, 'country')}<input maxLength={2} value={filters.country} placeholder={msg(locale, 'countryFilter')} onChange={(event) => onChange({ ...filters, country: event.target.value.toUpperCase() })} /></label>
      </>} />
    {pending && <ActionDialog name={pending.row.name} code={code} setCode={setCode} busy={actionBusy} failed={actionError} onClose={() => setPending(null)} onSubmit={submitAction} />}
  </section>;
}

function ActionDialog({ name, code, setCode, busy, failed, onClose, onSubmit }: { name: string; code: string; setCode: (value: string) => void; busy: boolean; failed: boolean; onClose: () => void; onSubmit: (event: React.FormEvent) => void }) {
  const { locale } = useI18n();
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  return <div className="action-scrim"><section className="action-dialog" role="dialog" aria-modal="true" aria-labelledby="action-title">
    <div className="section-icon"><ShieldAlert size={18} /></div>
    <h3 id="action-title">{t('confirmActionTitle')}</h3>
    <p>{name}</p><p className="muted">{t('totpConfirmBody')}</p>
    <form onSubmit={onSubmit} className="action-form">
      <label htmlFor="reauth-code">{t('totpLabel')}</label>
      <input id="reauth-code" inputMode="numeric" autoComplete="one-time-code" maxLength={6} pattern="[0-9]{6}" value={code} onChange={(event) => setCode(event.target.value.replace(/\D/g, '').slice(0, 6))} required />
      {failed && <p className="action-error" role="alert">{t('actionFailed')}</p>}
      <div className="action-dialog-buttons"><button type="button" className="module-secondary-button" onClick={onClose} disabled={busy}>{t('cancel')}</button><button type="submit" className="primary-button" disabled={busy || code.length !== 6}>{busy ? <span className="spinner small" /> : t('confirm')}</button></div>
    </form>
  </section></div>;
}

export function PaymentsModule() {
  const { locale } = useI18n();
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const dateLocale = locale === 'fr' ? 'fr-FR' : 'en-US';
  const [statsPeriod, setStatsPeriod] = useState<'all' | 'today' | 'this_week' | 'this_month' | 'this_year'>('this_month');
  const stats = useQuery({ queryKey: ['admin-payment-stats', statsPeriod], queryFn: () => adminApi.paymentStatistics(statsPeriod), retry: false, staleTime: 60_000 });
  const sourceLabel: Record<string, string> = { mybudjet: t('mybudjetSource'), enterprise: t('enterpriseSource') };
  const statusLabel: Record<string, string> = { success: t('successful'), failed: t('failed'), cancelled: t('failed'), expired: t('failed'), pending: t('pending') };
  const amountText = (value: number, currency: string) => `${Number(value ?? 0).toLocaleString(dateLocale)} ${currency || 'XOF'}`;
  const columns = useMemo<ColumnDef<PaymentRow, unknown>[]>(() => [
    { accessorKey: 'date', header: t('date'), cell: ({ getValue }) => { const value = getValue<string | null>(); return value ? new Intl.DateTimeFormat(dateLocale, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(value)) : t('noDate'); } },
    { accessorKey: 'source', header: t('source'), cell: ({ getValue }) => sourceLabel[String(getValue())] ?? String(getValue()) },
    { accessorKey: 'type', header: t('type'), cell: ({ getValue }) => String(getValue() || '—') },
    { accessorKey: 'reference', header: t('reference'), enableSorting: false, cell: ({ getValue }) => String(getValue() || '—') },
    { accessorKey: 'status', header: t('status'), cell: ({ getValue }) => <span className={`status-pill ${['failed', 'cancelled', 'expired'].includes(String(getValue())) ? 'status-danger' : ''}`}>{statusLabel[String(getValue())] ?? String(getValue() || '—')}</span> },
    { accessorKey: 'amount', header: t('amount'), cell: ({ row }) => amountText(row.original.amount, row.original.currency) },
    { accessorKey: 'userEmail', header: t('contact'), enableSorting: false },
  ], [locale]);
  const cards = [
    { key: 'mybudjetSource' as Parameters<typeof msg>[1], data: stats.data?.mybudjet },
    { key: 'enterpriseSource' as Parameters<typeof msg>[1], data: stats.data?.enterprise },
  ];
  return <section className="platform-module">
    <header className="module-heading"><div><p className="eyebrow">{t('paymentsSubtitle')}</p><h2><Receipt size={20} />{t('paymentsTitle')}</h2></div>
      <label className="module-inline-select">{t('period')}
        <select value={statsPeriod} onChange={(event) => setStatsPeriod(event.target.value as typeof statsPeriod)}>
          <option value="all">{t('periodAll')}</option><option value="today">{t('periodToday')}</option><option value="this_week">{t('periodThisWeek')}</option><option value="this_month">{t('periodThisMonth')}</option><option value="this_year">{t('periodThisYear')}</option>
        </select>
      </label>
    </header>
    {stats.isError
      ? <section className="module-state module-error" role="alert"><div><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p></div><button className="module-secondary-button" onClick={() => void stats.refetch()}>{t('retry')}</button></section>
      : <div className="summary-grid payments-stats">{cards.map(({ key, data }) => <article className="summary-card" key={key}>
          <span>{t(key)}</span>
          <strong>{Number(data?.totalAmount ?? 0).toLocaleString(dateLocale)} XOF</strong>
          <small>{Number(data?.transactionCount ?? 0).toLocaleString(dateLocale)} {t('transactionsCount').toLowerCase()}</small>
        </article>)}</div>}
    <ServerTable<PaymentRow, PaymentFilters> role="super_admin" allowedRoles={['super_admin']} queryKey="admin-payments" columns={columns}
      filters={{ period: 'this_month', type: 'all' }} searchPlaceholder={t('reference')} getRowId={(row) => `${row.source}-${row.id}`}
      loadPage={(query) => adminApi.payments({ page: query.page, pageSize: query.pageSize, search: query.search, filters: query.filters, signal: query.signal })}
      exportCsv={async (query) => {
        const result = await adminApi.payments({ page: 1, pageSize: 100, search: query.search, filters: query.filters });
        const header = [t('date'), t('source'), t('type'), t('reference'), t('status'), t('amount'), t('contact')];
        const cell = (value: unknown) => { const text = String(value ?? ''); return /[",\n;]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text; };
        return [header, ...result.rows.map((row) => [row.date ?? '', row.source, row.type, row.reference, row.status, row.amount, row.userEmail])].map((line) => line.map(cell).join(',')).join('\n');
      }}
      renderFilters={(filterLocale, onChange, current) => <>
        <label>{msg(filterLocale, 'period')}<select value={current.period} onChange={(event) => onChange({ ...current, period: event.target.value })}>
          <option value="all">{msg(filterLocale, 'periodAll')}</option><option value="today">{msg(filterLocale, 'periodToday')}</option><option value="this_week">{msg(filterLocale, 'periodThisWeek')}</option><option value="this_month">{msg(filterLocale, 'periodThisMonth')}</option><option value="this_year">{msg(filterLocale, 'periodThisYear')}</option>
        </select></label>
        <label>{msg(filterLocale, 'type')}<select value={current.type} onChange={(event) => onChange({ ...current, type: event.target.value })}>
          <option value="all">{msg(filterLocale, 'allTypes')}</option><option value="mybudjet">{msg(filterLocale, 'mybudjetSource')}</option><option value="enterprise">{msg(filterLocale, 'enterpriseSource')}</option><option value="successful">{msg(filterLocale, 'successful')}</option><option value="failed">{msg(filterLocale, 'failed')}</option><option value="pending">{msg(filterLocale, 'pending')}</option>
        </select></label>
      </>} />
  </section>;
}

export function PlansModule() {
  const { locale } = useI18n();
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const queryClient = useQueryClient();
  const [creating, setCreating] = useState(false);
  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [priceXof, setPriceXof] = useState('');
  const [billingPeriod, setBillingPeriod] = useState<'monthly' | 'yearly'>('monthly');
  const [formError, setFormError] = useState(false);
  const query = useQuery({ queryKey: ['admin-plans'], queryFn: () => adminApi.plans(), retry: false, staleTime: 60_000 });
  const createMutation = useMutation({
    mutationFn: () => adminApi.createPlan({ name: name.trim(), description: description.trim(), price_xof: Number(priceXof), billing_period: billingPeriod }),
    onSuccess: async () => {
      setName(''); setDescription(''); setPriceXof(''); setCreating(false); setFormError(false);
      await queryClient.invalidateQueries({ queryKey: ['admin-plans'] });
    },
    onError: () => setFormError(true),
  });
  const toggleMutation = useMutation({
    mutationFn: (plan: SubscriptionPlanRow) => adminApi.updatePlan(plan.id, { is_active: !plan.isActive }),
    onSuccess: async () => {
      setFormError(false);
      await queryClient.invalidateQueries({ queryKey: ['admin-plans'] });
    },
    onError: () => setFormError(true),
  });
  if (query.isPending) return <section className="module-state" role="status"><span className="module-spinner" />{t('loading')}</section>;
  if (query.isError) return <section className="module-state module-error" role="alert"><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p><button className="module-secondary-button" onClick={() => void query.refetch()}>{t('retry')}</button></section>;
  const plans = query.data ?? [];
  return <section className="platform-module">
    <header className="module-heading">
      <div><p className="eyebrow">{t('companiesSubtitle')}</p><h2>{locale === 'fr' ? 'Plans et abonnements' : 'Subscription plans'}</h2></div>
      <button className="module-secondary-button" type="button" onClick={() => { setCreating((v) => !v); setFormError(false); }}>
        {creating ? t('cancel') : (locale === 'fr' ? 'Nouveau plan' : 'New plan')}
      </button>
    </header>
    {creating && <form className="toolbar" onSubmit={(e) => { e.preventDefault(); setFormError(false); createMutation.mutate(); }}>
      <input type="text" required maxLength={80} placeholder={locale === 'fr' ? 'Nom du plan (ex. Pro)' : 'Plan name'} value={name} onChange={(e) => setName(e.target.value)} />
      <input type="text" maxLength={200} placeholder={locale === 'fr' ? 'Description' : 'Description'} value={description} onChange={(e) => setDescription(e.target.value)} />
      <input type="number" required min={0} step={1} placeholder={locale === 'fr' ? 'Prix (XOF)' : 'Price (XOF)'} value={priceXof} onChange={(e) => setPriceXof(e.target.value)} />
      <select value={billingPeriod} onChange={(e) => setBillingPeriod(e.target.value as 'monthly' | 'yearly')}>
        <option value="monthly">{locale === 'fr' ? 'Mensuel' : 'Monthly'}</option>
        <option value="yearly">{locale === 'fr' ? 'Annuel' : 'Yearly'}</option>
      </select>
      <button className="module-primary-button" type="submit" disabled={createMutation.isPending}>{t('confirm')}</button>
      {formError && <small className="field-error">{t('errorTitle')}</small>}
    </form>}
    {plans.length === 0 ? <div className="module-state"><strong>{locale === 'fr' ? 'Aucun plan configuré' : 'No plans configured'}</strong><p>{locale === 'fr' ? 'Créez un plan réel ci-dessus pour le proposer dans l’application.' : 'Create a real plan above to make it available in the app.'}</p></div> : <div className="summary-grid">
      {plans.map((plan) => <article className="summary-card" key={plan.id}>
        <span>{plan.name} ({plan.billingPeriod})</span>
        <strong>{Number(plan.priceXof ?? 0).toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')} XOF</strong>
        <small>{plan.isActive ? t('active') : t('suspended')}</small>
        <button type="button" className="module-secondary-button compact" disabled={toggleMutation.isPending} onClick={() => toggleMutation.mutate(plan)}>{plan.isActive ? t('suspend') : t('reactivate')}</button>
      </article>)}
    </div>}
  </section>;
}

export { UserManagementModule } from './UserManagementModule';
export function SystemModule() {
  const { locale } = useI18n();
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const query = useQuery({ queryKey: ['admin-tech-status'], queryFn: () => adminApi.techStatus(), retry: false, staleTime: 30_000 });
  if (query.isPending) return <section className="module-state" role="status"><span className="module-spinner" />{t('loading')}</section>;
  if (query.isError) return <section className="module-state module-error" role="alert"><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p><button className="module-secondary-button" onClick={() => void query.refetch()}>{t('retry')}</button></section>;
  const status = query.data;
  return <section className="platform-module">
    <header className="module-heading"><div><p className="eyebrow">{t('dashboardSubtitle')}</p><h2>{locale === 'fr' ? 'Santé du système' : 'System health'}</h2></div></header>
    <div className="summary-grid">
      <article className="summary-card"><span>PostgreSQL</span><strong>{status?.database?.status ?? '—'}</strong></article>
      <article className="summary-card"><span>{locale === 'fr' ? 'Admins actifs' : 'Active admins'}</span><strong>{status?.administration?.activeAdmins ?? 0}</strong></article>
      <article className="summary-card"><span>{locale === 'fr' ? 'Abonnements actifs' : 'Active subscriptions'}</span><strong>{status?.subscriptions?.activeCount ?? 0}</strong></article>
      <article className="summary-card"><span>{locale === 'fr' ? 'Entrées audit (24h)' : 'Audit entries (24h)'}</span><strong>{status?.audit?.entries24h ?? 0}</strong></article>
    </div>
  </section>;
}

export function AlertsModule({ role: _role }: { role: AdminRole }) {
  const { locale } = useI18n();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState<{ row: AlertRow; kind: 'suspend' | 'reactivate' } | null>(null);
  const [code, setCode] = useState('');
  const [actionBusy, setActionBusy] = useState(false);
  const [actionError, setActionError] = useState(false);
  const t = (key: string) => msg(locale, key as Parameters<typeof msg>[1]);
  const dateLocale = locale === 'fr' ? 'fr-FR' : 'en-US';

  const query = useQuery({
    queryKey: ['admin-alerts'],
    queryFn: () => adminApi.alerts({ page: 1, pageSize: 50, search: '', sortBy: 'createdAt', sortOrder: 'desc', filters: {}, signal: undefined }),
    retry: false,
    staleTime: 30_000,
  });

  if (query.isPending) return <section className="module-state" role="status"><span className="module-spinner" />{t('loading')}</section>;
  if (query.isError) return <section className="module-state module-error" role="alert"><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p><button className="module-secondary-button" onClick={() => void query.refetch()}>{t('retry')}</button></section>;

  const rows = query.data?.rows ?? [];

  async function submitAction(event: React.FormEvent) {
    event.preventDefault(); if (!pending) return;
    setActionBusy(true); setActionError(false);
    try {
      await adminApi.reauthTotp(code);
      if (pending.kind === 'suspend') {
        await adminApi.suspendAlert(pending.row.targetType as 'user' | 'company', pending.row.targetId ?? '', undefined);
      } else {
        await adminApi.setUserStatus(pending.row.targetId ?? '', 'actif');
      }
      await queryClient.invalidateQueries({ queryKey: ['admin-alerts'] });
      setPending(null); setCode('');
    } catch { setActionError(true); }
    finally { setActionBusy(false); }
  }

  return <section className="platform-module">
    <header className="module-heading"><div><p className="eyebrow">{t('alertsSubtitle')}</p><h2><ShieldAlert size={20} />{t('alertsTitle')}</h2></div></header>
    <div className="table-scroll">
      <table className="module-table">
        <thead>
          <tr>
            <th>{t('alertDate')}</th><th>{t('alertAction')}</th><th>{t('alertTarget')}</th><th>{t('alertTargetId')}</th><th>{t('alertAdmin')}</th><th>{t('alertIP')}</th><th style={{ width: 120 }}>{t('actions')}</th>
          </tr>
        </thead>
        <tbody>
          {rows.length === 0 ? <tr><td colSpan={7} className="module-state" style={{ textAlign: 'center', padding: 40 }}>{t('noDataBody')}</td></tr> : rows.map((row) => (
            <tr key={row.id}>
              <td>{new Intl.DateTimeFormat(dateLocale, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(row.createdAt))}</td>
              <td>{row.action}</td>
              <td>{row.targetType}</td>
              <td>{row.targetId ?? '—'}</td>
              <td>{row.adminEmail ?? '—'}</td>
              <td>{row.ipAddress}</td>
              <td className="row-actions-container">
                {(row.targetType === 'user' || row.targetType === 'company') && (
                  <button type="button" onClick={() => { setCode(''); setActionError(false); setPending({ row, kind: (row.afterData as any)?.status === 'suspended' ? 'reactivate' : 'suspend' }); }}><ShieldAlert size={13} /></button>
                )}
                <button type="button" onClick={() => alert(JSON.stringify(row.afterData ?? row.beforeData, null, 2))} title={t('alertDetails')}>ℹ</button>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
    <p className="module-privacy">{t('modulePrivacy')}</p>
    {pending && <ActionDialog name={pending.row.targetId ?? ''} code={code} setCode={setCode} busy={actionBusy} failed={actionError} onClose={() => setPending(null)} onSubmit={submitAction} />}
  </section>;
}
