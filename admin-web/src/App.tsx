import { useState, useEffect } from 'react';
import { zodResolver } from '@hookform/resolvers/zod';
import { useForm } from 'react-hook-form';
import { z } from 'zod';
import { Activity, ArrowRight, Building2, ChartNoAxesCombined, CreditCard, Fingerprint, LayoutDashboard, LogOut, Menu, Moon, Receipt, ShieldAlert, Sun, Users, X } from 'lucide-react';
import { type AdminAccount } from './api';
import { useAuth } from './auth';
import { useI18n } from './i18n';
import { AlertsModule, CompaniesModule, DashboardModule, PaymentsModule, PlansModule, SystemModule, UsersModule } from './modules/PlatformModules';

const loginSchema = z.object({
  email: z.email(),
  password: z.string().min(1),
});
const backupSchema = z.object({ code: z.string().min(1) });
type LoginFields = z.infer<typeof loginSchema>;
type CodeFields = z.infer<typeof backupSchema>;
const roleKey: Record<AdminAccount['role'], 'roleSuperAdmin' | 'roleFinance' | 'roleSupport' | 'roleReadOnly'> = {
  super_admin: 'roleSuperAdmin', finance: 'roleFinance', support: 'roleSupport', lecture_seule: 'roleReadOnly',
};
const menu = [
  { key: 'dashboard', icon: LayoutDashboard }, { key: 'users', icon: Users },
  { key: 'companies', icon: Building2 }, { key: 'plans', icon: CreditCard },
  { key: 'payments', icon: Receipt }, { key: 'system', icon: Activity }, { key: 'alerts', icon: ShieldAlert },
] as const;
const menuByRole: Record<AdminAccount['role'], readonly string[]> = {
  super_admin: menu.map((item) => item.key),
  finance: ['dashboard', 'companies', 'plans'],
  support: ['dashboard', 'users', 'companies', 'alerts'],
  lecture_seule: ['dashboard'],
};

export default function App() {
  const { admin, ready } = useAuth();
  const { t } = useI18n();
  const [theme, setTheme] = useState<'dark' | 'light'>(() => localStorage.getItem('mybudget_admin_theme') === 'light' ? 'light' : 'dark');
  const changeTheme = () => setTheme((current) => {
    const next = current === 'dark' ? 'light' : 'dark';
    localStorage.setItem('mybudget_admin_theme', next);
    return next;
  });
  if (!ready) return <main className="center-page"><div className="loading-card"><span className="spinner" />{t('loadingSession')}</div></main>;
  return <div className="app-root" data-theme={theme}>
    {admin ? <AdminShell admin={admin} theme={theme} changeTheme={changeTheme} /> : <LoginScreen theme={theme} changeTheme={changeTheme} />}
  </div>;
}

function LanguageTheme({ theme, changeTheme }: { theme: 'dark' | 'light'; changeTheme: () => void }) {
  const { locale, setLocale, t } = useI18n();
  return <div className="quick-controls">
    <label className="sr-only" htmlFor="language">{t('language')}</label>
    <select id="language" value={locale} onChange={(event) => setLocale(event.target.value as 'fr' | 'en')} aria-label={t('language')}>
      <option value="fr">{t('french')}</option><option value="en">{t('english')}</option>
    </select>
    <button className="icon-button" type="button" onClick={changeTheme} aria-label={theme === 'dark' ? t('lightTheme') : t('darkTheme')} title={t('theme')}>
      {theme === 'dark' ? <Sun size={17} /> : <Moon size={17} />}
    </button>
  </div>;
}

function LoginScreen({ theme, changeTheme }: { theme: 'dark' | 'light'; changeTheme: () => void }) {
  const { t } = useI18n();
  const { challenge, qrCodeDataUrl, busy, error, errorCode, login, verify, refreshSetupQr, restartSetup, clearError } = useAuth();
  const [backupMode, setBackupMode] = useState(false);
  const form = useForm<LoginFields>({ resolver: zodResolver(loginSchema), mode: 'onTouched' });
  const codeForm = useForm<CodeFields>({ resolver: zodResolver(backupSchema), mode: 'onTouched' });
  const codeKey = challenge?.nextStep === 'setup' ? 'setupError' : 'codeError';
  const mappedCodeError = errorCode === 'CHALLENGE_EXPIRED' ? t('challengeExpired')
    : errorCode === 'CHALLENGE_MAX_ATTEMPTS' ? t('challengeMaxAttempts')
    : errorCode === 'ACCOUNT_LOCKED' ? t('accountLocked')
    : errorCode === 'RATE_LIMITED' ? t('rateLimited')
    : errorCode === 'CSRF_INVALID' ? t('csrfInvalid')
    : errorCode === 'INVALID_CODE' && challenge?.nextStep === 'setup' ? t('setupInvalidCode')
    : t(codeKey);
  const rawErrorText = error === 'login' ? (errorCode === 'RATE_LIMITED' ? t('rateLimited') : t('loginError'))
    : error === 'setup' ? (errorCode === 'CHALLENGE_EXPIRED' ? t('challengeExpired') : t('setupError'))
    : error === 'network' ? t('networkError')
    : error === 'code' ? mappedCodeError
    : null;
  const errorText = rawErrorText && errorCode ? `${rawErrorText} (${errorCode})` : rawErrorText;
  return <main className="auth-page">
    <div className="auth-top"><Brand /><LanguageTheme theme={theme} changeTheme={changeTheme} /></div>
    <section className="auth-card" aria-labelledby="auth-title">
      <div className="card-mark"><Fingerprint size={22} /></div>
      {!challenge ? <>
        <p className="eyebrow">{t('brandCaption')}</p><h1 id="auth-title">{t('signInTitle')}</h1><p className="muted lead">{t('signInBody')}</p>
        <form className="form-stack" onSubmit={form.handleSubmit(async (values) => { clearError(); try { await login(values.email, values.password); } catch { /* translated error is shown below */ } })}>
          <label htmlFor="email">{t('email')}</label>
          <input id="email" autoComplete="username" type="email" placeholder={t('emailPlaceholder')} {...form.register('email')} aria-invalid={!!form.formState.errors.email} />
          {form.formState.errors.email && <small className="field-error">{t('emailInvalid')}</small>}
          <label htmlFor="password">{t('password')}</label>
          <input id="password" autoComplete="current-password" type="password" placeholder={t('passwordPlaceholder')} {...form.register('password')} aria-invalid={!!form.formState.errors.password} />
          {form.formState.errors.password && <small className="field-error">{t('passwordRequired')}</small>}
          {errorText && <div role="alert" className="notice error-notice">{errorText}</div>}
          <button className="primary-button" disabled={busy} type="submit">{busy ? <><span className="spinner small" />{t('authenticating')}</> : <>{t('continue')}<ArrowRight size={17} /></>}</button>
        </form>
        <p className="security-note"><Fingerprint size={15} />{t('secureSession')}</p>
        <p className="fine-print">{t('securityNote')}</p>
      </> : <>
        <p className="eyebrow">{t('brandCaption')}</p>
        <h1 id="auth-title">{challenge.nextStep === 'setup' ? t('setupTitle') : t('totpTitle')}</h1>
        <p className="muted lead">{challenge.nextStep === 'setup' ? t('setupBody') : backupMode ? t('backupCode') : t('totpBody')}</p>
        {challenge.nextStep === 'setup' && (qrCodeDataUrl ? <div className="qr-frame"><img src={qrCodeDataUrl} alt={t('setupTitle')} /></div> : <button className="text-button" type="button" onClick={() => void refreshSetupQr()} disabled={busy}>{t('qrLoading')}</button>)}
        {!qrCodeDataUrl && challenge.nextStep === 'setup' && error === 'setup' && <div className="notice error-notice" role="alert">{t('qrUnavailable')}</div>}
        <form className="form-stack" onSubmit={codeForm.handleSubmit(async ({ code }) => { clearError(); const cleaned = backupMode ? code.trim() : code.replace(/\D/g, ''); try { await verify(cleaned, backupMode); } catch { /* translated error is shown below */ } })}>
          <label htmlFor="totp-code">{backupMode ? t('backupCode') : t('totpCode')}</label>
          <input id="totp-code" autoComplete="one-time-code" inputMode={backupMode ? 'text' : 'numeric'} type="text" maxLength={backupMode ? 32 : 12} placeholder={backupMode ? '••••-••••' : '000000'} {...codeForm.register('code')} aria-invalid={!!codeForm.formState.errors.code} />
          {codeForm.formState.errors.code && <small className="field-error">{backupMode ? t('backupCodeRequired') : t('codeInvalid')}</small>}
          {errorText && <div role="alert" className="notice error-notice">{errorText}</div>}
          <button className="primary-button" disabled={busy || (challenge.nextStep === 'setup' && !qrCodeDataUrl)} type="submit">{busy ? <><span className="spinner small" />{t('verifying')}</> : <>{t('verify')}<ArrowRight size={17} /></>}</button>
        </form>
        {challenge.nextStep === 'totp' && <button className="text-button" type="button" onClick={() => { clearError(); setBackupMode((value) => !value); codeForm.reset(); }}>{backupMode ? t('useAuthenticator') : t('useBackupCode')}</button>}
        {challenge.nextStep === 'setup' && <>
          <button className="text-button" type="button" disabled={busy} onClick={() => { clearError(); codeForm.reset(); void refreshSetupQr(true); }}>{t('regenerateQr')}</button>
          <button className="text-button" type="button" disabled={busy} onClick={() => { codeForm.reset(); restartSetup(); }}>{t('restartSetup')}</button>
        </>}
      </>}
    </section>
    <p className="page-foot">{t('secureSession')}</p>
  </main>;
}

function Brand() {
  const { t } = useI18n();
  return <div className="brand"><span className="brand-icon"><ChartNoAxesCombined size={20} /></span><span><strong>{t('brand')}</strong><small>{t('brandCaption')}</small></span></div>;
}

function AdminShell({ admin, theme, changeTheme }: { admin: AdminAccount; theme: 'dark' | 'light'; changeTheme: () => void }) {
  const { t } = useI18n();
  const { logout, busy, backupCodes, finishShowingBackupCodes } = useAuth();
  const [active, setActive] = useState('dashboard');
  const visibleMenu = menu.filter(({ key }) => menuByRole[admin.role].includes(key));
  const activeKey = menuByRole[admin.role].includes(active) ? active : 'dashboard';
  const titleKey = visibleMenu.find((item) => item.key === activeKey)?.key ?? 'dashboard';
  const [open, setOpen] = useState(false);
  const toggle = () => setOpen((current) => !current);
  const close = () => setOpen(false);
  const select = (key: string) => { setActive(key); close(); };
  useEffect(() => {
    if (!open) return;
    const onKey = (event: KeyboardEvent) => { if (event.key === 'Escape') close(); };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open]);
  return (
    <div className="shell" data-drawer={open ? 'open' : 'closed'}>
      <div className="scrim" onClick={close} />
      <aside className="sidebar" aria-label={t('overview')} aria-modal={open} data-state={open ? 'open' : 'closed'}>
        <Brand />
        <div className="side-caption">{t('overview')}</div>
        <nav aria-label={t('overview')}>
          {visibleMenu.map(({ key, icon: Icon }) => <button key={key} className={`nav-item ${activeKey === key ? 'active' : ''}`} onClick={() => select(key)} type="button"><Icon size={17} />{t(key)}</button>)}
        </nav>
        <button className="sidebar-close" type="button" onClick={close} aria-label={t('menuClose')}>
          <X size={17} /> {t('menuClose')}
        </button>
        <div className="sidebar-bottom"><div className="user-mini"><span className="avatar">{admin.email.slice(0, 1).toUpperCase()}</span><span className="user-label"><strong>{admin.email}</strong><small>{t(roleKey[admin.role])}</small></span></div><button className="nav-item signout" type="button" disabled={busy} onClick={() => void logout()}><LogOut size={17} />{busy ? t('logoutPending') : t('logout')}</button></div>
      </aside>
      <main className="workspace" aria-hidden={open}>
        <header className="topbar">
          <button className="menu-button" aria-label={open ? t('menuClose') : t('menu')} aria-expanded={open} onClick={toggle} type="button">{open ? <X size={17} /> : <Menu size={17} />}</button>
          <div className="crumb"><span>{t('brand')}</span><b>/</b><strong>{t(titleKey)}</strong></div>
          <div className="top-actions"><LanguageTheme theme={theme} changeTheme={changeTheme} /><span className="avatar top-avatar">{admin.email.slice(0, 1).toUpperCase()}</span></div>
        </header>
        <div className="content-area">
          {activeKey === 'dashboard' ? <DashboardModule /> : activeKey === 'users' ? <UsersModule role={admin.role} /> : activeKey === 'companies' ? <CompaniesModule role={admin.role} /> : activeKey === 'plans' ? <PlansModule /> : activeKey === 'payments' ? <PaymentsModule /> : activeKey === 'alerts' ? <AlertsModule role={admin.role} /> : <SystemModule />}
        </div>
        <footer className="workspace-footer"><span>{t('signedInAs')} {admin.email}</span><span>{t('brand')}</span></footer>
      </main>
      {backupCodes.length > 0 && <div className="modal-scrim"><section className="backup-modal" role="dialog" aria-modal="true" aria-labelledby="backup-title">
        <div className="section-icon"><Fingerprint size={18} /></div>
        <h1 id="backup-title">{t('backupCodesTitle')}</h1>
        <p className="muted">{t('backupCodesBody')}</p>
        <ul className="backup-code-list">{backupCodes.map((code) => <li key={code}>{code}</li>)}</ul>
        <button className="primary-button" type="button" onClick={finishShowingBackupCodes}>{t('backupCodesSaved')}</button>
      </section></div>}
    </div>
  );
}

