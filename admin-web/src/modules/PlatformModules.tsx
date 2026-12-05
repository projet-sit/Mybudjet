import { useMemo, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import type { ColumnDef } from '@tanstack/react-table';
import { Building2, LogOut, ShieldAlert, Users } from 'lucide-react';
import { adminApi } from '../api';
import { useI18n } from '../i18n';
import { msg } from './messages';
import { ServerTable } from './ServerTable';
import type { AdminCompanyRow, AdminRole, AdminUserRow, CompanyFilters, UserFilters } from './contracts';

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

export function PlansModule() {
  const { locale } = useI18n();
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const query = useQuery({ queryKey: ['admin-plans'], queryFn: () => adminApi.plans(), retry: false, staleTime: 60_000 });
  if (query.isPending) return <section className="module-state" role="status"><span className="module-spinner" />{t('loading')}</section>;
  if (query.isError) return <section className="module-state module-error" role="alert"><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p><button className="module-secondary-button" onClick={() => void query.refetch()}>{t('retry')}</button></section>;
  const plans = query.data ?? [];
  return <section className="platform-module">
    <header className="module-heading"><div><p className="eyebrow">{t('companiesSubtitle')}</p><h2>{locale === 'fr' ? 'Plans et abonnements' : 'Subscription plans'}</h2></div></header>
    <div className="summary-grid">
      {plans.map((plan) => <article className="summary-card" key={plan.id}>
        <span>{plan.name} ({plan.billingPeriod})</span>
        <strong>{Number(plan.priceXof ?? 0).toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')} XOF</strong>
        <small>{plan.isActive ? t('active') : t('suspended')}</small>
      </article>)}
    </div>
  </section>;
}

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
