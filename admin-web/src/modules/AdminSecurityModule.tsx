import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Activity, AlertTriangle, LockKeyhole, ShieldCheck } from 'lucide-react';
import { adminApi } from '../api';
import { useI18n } from '../i18n';
import { msg } from './messages';

const cleanDate = (value: string) => value ? new Date(value).toLocaleString() : '—';

export function AdminSecurityModule() {
  const { locale } = useI18n();
  const queryClient = useQueryClient();
  const [severity, setSeverity] = useState('');
  const [type, setType] = useState('');
  const [outcome, setOutcome] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');
  const [pendingBlock, setPendingBlock] = useState<string | null>(null);
  const [totp, setTotp] = useState('');
  const [actionError, setActionError] = useState(false);
  const [actionBusy, setActionBusy] = useState(false);
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);
  const text = locale === 'fr';

  const summary = useQuery({ queryKey: ['security-summary'], queryFn: () => adminApi.securitySummary(), retry: false, refetchInterval: 30_000 });
  const health = useQuery({ queryKey: ['security-health'], queryFn: () => adminApi.securityHealth(), retry: false, refetchInterval: 15_000 });
  const events = useQuery({
    queryKey: ['security-events', severity, type, outcome, from, to],
    queryFn: () => adminApi.securityEvents({ page: 1, pageSize: 50, severity: severity || undefined, type: type || undefined, outcome: outcome || undefined, from: from ? new Date(`${from}T00:00:00.000Z`).toISOString() : undefined, to: to ? new Date(`${to}T23:59:59.999Z`).toISOString() : undefined }),
    retry: false,
  });
  const blocks = useQuery({ queryKey: ['security-blocks'], queryFn: () => adminApi.securityBlocks(true), retry: false, refetchInterval: 30_000 });

  async function unblock(event: React.FormEvent) {
    event.preventDefault();
    if (!pendingBlock) return;
    setActionBusy(true); setActionError(false);
    try {
      await adminApi.reauthTotp(totp);
      await adminApi.unblockSecurityBlock(pendingBlock);
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ['security-blocks'] }),
        queryClient.invalidateQueries({ queryKey: ['security-summary'] }),
        queryClient.invalidateQueries({ queryKey: ['security-events'] }),
      ]);
      setPendingBlock(null); setTotp('');
    } catch { setActionError(true); }
    finally { setActionBusy(false); }
  }

  const stats = summary.data;
  const cards = [
    [text ? 'Connexions (24 h)' : 'Connections (24 h)', stats?.connections],
    [text ? 'Connexions inhabituelles' : 'Unusual connections', stats?.unusualConnections],
    [text ? 'Échecs de connexion' : 'Failed logins', stats?.failedLogins],
    [text ? 'Menaces élevées' : 'High threats', stats?.threats],
    [text ? 'Incidents critiques' : 'Critical incidents', stats?.criticalIncidents],
    [text ? 'IP bloquées' : 'Blocked IPs', stats?.blockedIps],
  ] as const;

  return <section className="platform-module security-module">
    <header className="module-heading">
      <div><p className="eyebrow">MES BUDGETS SECURITY MONITOR</p><h2><ShieldCheck size={20} />{text ? 'Surveillance de sécurité' : 'Security monitoring'}</h2></div>
      <span className={`security-health-pill ${health.data?.notifications.worker.status === 'running' ? 'is-healthy' : 'is-degraded'}`}>
        <Activity size={14} />{health.data?.notifications.worker.status ?? (text ? 'chargement' : 'loading')}
      </span>
    </header>

    {summary.isError && <div className="notice error-notice" role="alert">{text ? 'Les données de sécurité sont indisponibles.' : 'Security data is unavailable.'}<button className="module-secondary-button" onClick={() => void summary.refetch()}>{t('retry')}</button></div>}
    <div className="summary-grid">
      {cards.map(([label, value]) => <article className="summary-card" key={label}><span>{label}</span><strong>{summary.isPending ? '—' : Number(value ?? 0).toLocaleString(text ? 'fr-FR' : 'en-US')}</strong></article>)}
    </div>

    <div className="security-service-row" aria-live="polite">
      <span>{text ? 'Base de données' : 'Database'}: <strong>{health.data?.database ?? '—'}</strong></span>
      <span>{text ? 'Alertes en attente' : 'Queued alerts'}: <strong>{health.data?.notifications.pending ?? '—'}</strong></span>
      <span>{text ? 'Échecs Telegram' : 'Telegram failures'}: <strong>{health.data?.notifications.failed ?? '—'}</strong></span>
      <span>{text ? 'Dernier événement' : 'Last event'}: <strong>{cleanDate(health.data?.lastEventAt || '')}</strong></span>
    </div>

    <section className="security-subsection" aria-labelledby="blocked-title">
      <header className="security-subheading"><h3 id="blocked-title"><LockKeyhole size={16} />{text ? 'Blocages temporaires' : 'Temporary blocks'}</h3></header>
      {blocks.isError ? <div className="module-state module-error" role="alert"><p>{text ? 'Liste des blocages indisponible.' : 'Block list unavailable.'}</p><button className="module-secondary-button" onClick={() => void blocks.refetch()}>{t('retry')}</button></div>
        : <div className="table-scroll"><table className="module-table"><thead><tr><th>IP</th><th>{text ? 'Motif' : 'Reason'}</th><th>{text ? 'Tentatives' : 'Attempts'}</th><th>{text ? 'Expiration' : 'Expires'}</th><th>{text ? 'Action' : 'Action'}</th></tr></thead><tbody>
          {blocks.isPending ? <tr><td colSpan={5} className="module-state">{t('loading')}</td></tr>
            : !blocks.data?.rows.length ? <tr><td colSpan={5} className="module-state">{text ? 'Aucune IP bloquée.' : 'No blocked IPs.'}</td></tr>
              : blocks.data.rows.map((block) => (
                <tr key={block.id}>
                  <td><code>{block.ip}</code></td><td>{block.reason}</td><td>{block.attempts}</td><td>{cleanDate(block.expiresAt)}</td>
                  <td><button className="module-secondary-button" type="button" onClick={() => setPendingBlock(block.id)}>{text ? 'Débloquer' : 'Unblock'}</button></td>
                </tr>
              ))}
        </tbody></table></div>}
    </section>

    <section className="security-subsection" aria-labelledby="events-title">
      <header className="security-subheading"><h3 id="events-title"><AlertTriangle size={16} />{text ? 'Historique des événements' : 'Event history'}</h3></header>
      <div className="security-filters">
        <label>{text ? 'Gravité' : 'Severity'}<select value={severity} onChange={(event) => setSeverity(event.target.value)}><option value="">{text ? 'Toutes' : 'All'}</option><option>INFORMATION</option><option>WARNING</option><option>HIGH</option><option>CRITICAL</option></select></label>
        <label>{text ? 'Type' : 'Type'}<input value={type} maxLength={64} onChange={(event) => setType(event.target.value)} placeholder={text ? 'Tous les types' : 'All types'} /></label>
        <label>{text ? 'Résultat' : 'Outcome'}<select value={outcome} onChange={(event) => setOutcome(event.target.value)}><option value="">{text ? 'Tous' : 'All'}</option><option value="success">success</option><option value="failure">failure</option><option value="denied">denied</option><option value="blocked">blocked</option><option value="mitigated">mitigated</option></select></label>
        <label>{text ? 'Depuis' : 'From'}<input type="date" value={from} onChange={(event) => setFrom(event.target.value)} /></label>
        <label>{text ? 'Jusqu’au' : 'To'}<input type="date" value={to} onChange={(event) => setTo(event.target.value)} /></label>
      </div>
      {events.isError ? <div className="module-state module-error" role="alert"><p>{text ? 'Historique indisponible.' : 'Event history unavailable.'}</p><button className="module-secondary-button" onClick={() => void events.refetch()}>{t('retry')}</button></div>
        : <div className="table-scroll"><table className="module-table"><thead><tr><th>{text ? 'Date' : 'Date'}</th><th>{text ? 'Événement' : 'Event'}</th><th>{text ? 'Gravité' : 'Severity'}</th><th>IP</th><th>{text ? 'Utilisateur' : 'User'}</th><th>{text ? 'Route' : 'Route'}</th><th>{text ? 'Résultat' : 'Outcome'}</th></tr></thead><tbody>
          {events.isPending ? <tr><td colSpan={7} className="module-state">{t('loading')}</td></tr>
            : !events.data?.rows.length ? <tr><td colSpan={7} className="module-state">{text ? 'Aucun événement pour ces filtres.' : 'No events match these filters.'}</td></tr>
              : events.data.rows.map((event) => (
                <tr key={event.id}>
                  <td>{cleanDate(event.occurredAt)}</td><td>{event.type}</td>
                  <td><span className={`security-severity severity-${event.severity.toLowerCase()}`}>{event.severity}</span></td>
                  <td><code>{event.ip || '—'}</code></td><td><code>{event.userId || '—'}</code></td>
                  <td><code>{event.method} {event.path}</code></td><td>{event.outcome}</td>
                </tr>
              ))}
        </tbody></table></div>}
    </section>

    {pendingBlock && <div className="modal-scrim"><section className="backup-modal" role="dialog" aria-modal="true" aria-labelledby="unblock-title">
      <div className="section-icon"><LockKeyhole size={18} /></div><h1 id="unblock-title">{text ? 'Confirmer le déblocage' : 'Confirm IP unblock'}</h1>
      <p className="muted">{text ? 'Une nouvelle vérification TOTP est requise.' : 'A fresh TOTP verification is required.'}</p>
      <form className="form-stack" onSubmit={(event) => void unblock(event)}>
        <label htmlFor="security-totp">{text ? 'Code TOTP' : 'TOTP code'}</label><input id="security-totp" value={totp} onChange={(event) => setTotp(event.target.value)} inputMode="numeric" autoComplete="one-time-code" maxLength={6} required />
        {actionError && <div role="alert" className="notice error-notice">{text ? 'Action refusée ou session expirée.' : 'Action rejected or session expired.'}</div>}
        <button className="primary-button" disabled={actionBusy || totp.length !== 6} type="submit">{actionBusy ? t('loading') : text ? 'Confirmer' : 'Confirm'}</button>
        <button className="module-secondary-button" type="button" disabled={actionBusy} onClick={() => setPendingBlock(null)}>{text ? 'Annuler' : 'Cancel'}</button>
      </form>
    </section></div>}
  </section>;
}
