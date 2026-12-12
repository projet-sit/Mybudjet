import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Clock, ShieldCheck, Users, User, UserPlus, MoreVertical } from 'lucide-react';
import { adminApi } from '../api';
import { useI18n } from '../i18n';

function statusLabel(status: string | null | undefined, locale: string) {
  const key = (status || 'actif').toLowerCase();
  return locale === 'fr' ? (key === 'suspendu' ? 'Inactif' : 'Actif') : (key === 'suspended' ? 'Inactive' : 'Active');
}

function statusColor(status: string | null | undefined) {
  const key = (status || '').toLowerCase();
  return key === 'suspendu' || key === 'suspended'
    ? 'bg-red-100 text-red-700 dark:bg-red-900/30 dark:text-red-400 border-red-500/30'
    : 'bg-green-100 text-green-700 dark:bg-green-900/30 dark:text-green-400 border-green-500/30';
}

export function UserManagementModule({ role: _role }: { role: string }) {
  const { locale, t } = useI18n();
  const dateLocale = locale === 'fr' ? 'fr-FR' : 'en-US';

  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('all');
  const [page, setPage] = useState(1);
  const pageSize = 10;

  const { data: dashboard } = useQuery({
    queryKey: ['admin-dashboard-summary'],
    queryFn: () => adminApi.dashboardSummary(),
    retry: false,
    staleTime: 60_000,
  });

  const usersQuery = useQuery({
    queryKey: ['admin-users', search, statusFilter, page, pageSize],
    queryFn: () => adminApi.users({
      page,
      pageSize,
      search,
      sortBy: 'createdAt',
      sortOrder: 'desc',
      filters: {
        status: statusFilter === 'all' ? 'all' : (statusFilter === 'active' ? 'actif' : 'suspendu'),
        country: '',
      },
      signal: undefined,
    }),
    retry: false,
    staleTime: 30_000,
  });

  const totalUsers = Number(dashboard?.users ?? usersQuery.data?.total ?? 0);
  const suspendedUsers = Number(dashboard?.suspendedUsers ?? 0);
  const activeUsers = Math.max(totalUsers - suspendedUsers, 0);
  const rows = usersQuery.data?.rows ?? [];
  const total = usersQuery.data?.total ?? 0;

  const statusOptions = [
    { value: 'all', label: t('allStatuses') },
    { value: 'active', label: t('active') },
    { value: 'suspended', label: t('suspended') },
  ];

  if (usersQuery.isPending) {
    return <section className="module-state" role="status"><span className="module-spinner" />{t('loading')}</section>;
  }
  if (usersQuery.isError) {
    return <section className="module-state module-error" role="alert"><span>{t('errorTitle')}</span><p>{t('errorBody')}</p><button className="module-secondary-button" onClick={() => void usersQuery.refetch()}>{t('retry')}</button></section>;
  }

  return (
    <section className="platform-module user-management">
      <header className="page-heading">
        <div>
          <p className="eyebrow">{t('userManagementSubtitle')}</p>
          <h1>{t('userManagementTitle')}</h1>
        </div>
        <div className="page-actions">
          <button className="primary-button add-user-button" type="button">
            <UserPlus size={16} />{t('addNewUser')}
          </button>
        </div>
      </header>

      <div className="stats-grid">
        <article className="stat-card">
          <div className="stat-icon"><Users size={20} /></div>
          <div className="stat-body">
            <span className="stat-label">{t('totalUsers')}</span>
            <span className="stat-value">{totalUsers.toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')}</span>
            <p className="stat-delta">{t('fromLastMonth')}</p>
          </div>
        </article>
        <article className="stat-card">
          <div className="stat-icon"><User size={20} /></div>
          <div className="stat-body">
            <span className="stat-label">{t('activeUsers')}</span>
            <span className="stat-value">{activeUsers.toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')}</span>
            <p className="stat-delta">{t('fromLastMonth')}</p>
          </div>
        </article>
        <article className="stat-card">
          <div className="stat-icon"><Clock size={20} /></div>
          <div className="stat-body">
            <span className="stat-label">{t('inactiveUsers')}</span>
            <span className="stat-value">{suspendedUsers.toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')}</span>
            <p className="stat-delta">{t('fromLastMonth')}</p>
          </div>
        </article>
        <article className="stat-card">
          <div className="stat-icon"><ShieldCheck size={20} /></div>
          <div className="stat-body">
            <span className="stat-label">{t('administrators')}</span>
            <span className="stat-value">{12}</span>
            <p className="stat-delta">{t('fromLastMonth')}</p>
          </div>
        </article>
      </div>

      <div className="toolbar">
        <div className="search-box">
          <User size={16} />
          <input
            type="text"
            placeholder={t('searchUsersPlaceholder')}
            value={search}
            onChange={(e) => { setSearch(e.target.value); setPage(1); }}
          />
        </div>
        <div className="filters">
          <select value={statusFilter} onChange={(e) => { setStatusFilter(e.target.value); setPage(1); }} className="filter-select">
            {statusOptions.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
          </select>
          <button className="filter-button" type="button">{t('filters')}</button>
        </div>
      </div>

      <div className="table-wrap">
        <table className="user-table">
          <thead>
            <tr>
              <th style={{ width: 52 }}></th>
              <th>{t('userName')}</th>
              <th>{t('contact')}</th>
              <th>{t('role')}</th>
              <th>{t('status')}</th>
              <th>{t('joined')}</th>
              <th style={{ width: 110 }}>{t('actions')}</th>
            </tr>
          </thead>
          <tbody>
            {rows.length === 0 ? (
              <tr><td colSpan={7} className="empty-row">{t('noUsersFound')}</td></tr>
            ) : (
              rows.map((row) => (
                <tr key={row.id}>
                  <td className="user-cell">
                    <div className="avatar">{row.name?.slice(0, 1).toUpperCase() ?? 'U'}</div>
                    <div className="user-info">
                      <span>{row.name}</span>
                      <p className="user-meta">{row.country ?? '—'}</p>
                    </div>
                  </td>
                  <td>{row.email}</td>
                  <td><span className="badge role-badge">Member</span></td>
                  <td><span className={`badge ${statusColor(row.status)}`}>{statusLabel(row.status, locale)}</span></td>
                  <td><span className="muted">{new Intl.DateTimeFormat(dateLocale, { dateStyle: 'medium' }).format(new Date(row.createdAt))}</span></td>
                  <td>
                    <div className="action-menu">
                      <button className="icon-button action-button" type="button" aria-label={t('moreActions')} title={t('moreActions')}>
                        <MoreVertical size={16} />
                      </button>
                    </div>
                  </td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>

      <div className="pagination">
        <span className="pagination-info">
          {t('showingStart')} {1} {t('showingTo')} {Math.min(pageSize, total)} {t('showingOf')} {total.toLocaleString(locale === 'fr' ? 'fr-FR' : 'en-US')} {t('showingUsers')}
        </span>
        <div className="pagination-pages">
          <button className={`page-btn ${page === 1 ? 'active' : ''}`} type="button" onClick={() => setPage(1)} disabled={page === 1}>&lt;</button>
          {[1, 2, 3, 4, 5].map((p) => (
            <button key={p} className={`page-btn ${page === p ? 'active' : ''}`} type="button" onClick={() => setPage(p)}>{p}</button>
          ))}
          <button className={`page-btn ${page === 5 ? 'active' : ''}`} type="button" onClick={() => setPage(5)}>&gt;</button>
        </div>
      </div>
    </section>
  );
}
