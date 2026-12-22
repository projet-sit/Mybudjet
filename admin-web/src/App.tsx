import { useState } from 'react';
import { zodResolver } from '@hookform/resolvers/zod';
import { useForm } from 'react-hook-form';
import { z } from 'zod';
import {
  Activity, ArrowRight, Building2, ChartNoAxesCombined, CreditCard as CreditCardIcon,
  Fingerprint, LayoutDashboard, LogOut, Moon, Receipt, ShieldAlert, ShieldCheck, Sun, Users,
  Bell,
} from 'lucide-react';
import { type AdminAccount } from './api';
import { useAuth } from './auth';
import { useI18n } from './i18n';
import {
  AlertsModule, CompaniesModule, DashboardModule, PaymentsModule, PlansModule,
  SystemModule, UserManagementModule,
} from './modules/PlatformModules';
import { AdminSecurityModule } from './modules/AdminSecurityModule';

const loginSchema = z.object({
  email: z.email(),
  password: z.string().min(1),
  remember_me: z.boolean().optional(),
});
const backupSchema = z.object({ code: z.string().min(1) });
type LoginFields = z.infer<typeof loginSchema>;
type CodeFields = z.infer<typeof backupSchema>;
const roleKey: Record<AdminAccount['role'], 'roleSuperAdmin' | 'roleFinance' | 'roleSupport' | 'roleReadOnly'> = {
  super_admin: 'roleSuperAdmin', finance: 'roleFinance', support: 'roleSupport', lecture_seule: 'roleReadOnly',
};
const menu = [
  { key: 'dashboard', icon: LayoutDashboard, label: 'dashboard' },
  { key: 'users', icon: Users, label: 'userManagementTitle' },
  { key: 'companies', icon: Building2, label: 'companies' },
  { key: 'plans', icon: CreditCardIcon, label: 'plans' },
  { key: 'payments', icon: Receipt, label: 'payments' },
  { key: 'system', icon: Activity, label: 'system' },
  { key: 'alerts', icon: ShieldAlert, label: 'alerts' },
  { key: 'security', icon: ShieldCheck, label: 'security' },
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
      <option value="fr">{t('french')}</option>
      <option value="en">{t('english')}</option>
    </select>
    <button className="icon-button" type="button" onClick={changeTheme} aria-label={theme === 'dark' ? t('lightTheme') : t('darkTheme')} title={t('theme')}>
      {theme === 'dark' ? <Sun size={17} /> : <Moon size={17} />}
    </button>
  </div>;
}

function Brand() {
  const { t } = useI18n();
  return <div className="brand"><span className="brand-icon"><ChartNoAxesCombined size={20} /></span><span><strong>{t('brand')}</strong><small>{t('brandCaption')}</small></span></div>;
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
  const errorText = rawErrorText && errorCode ? rawErrorText + ' (' + errorCode + ')' : rawErrorText;
  return (
    <main className="auth-page">
      <div className="auth-top"><Brand /><LanguageTheme theme={theme} changeTheme={changeTheme} /></div>
      <section className="auth-card" aria-labelledby="auth-title">
        <div className="card-mark"><Fingerprint size={22} /></div>
        {!challenge ? (
          <>
            <p className="eyebrow">{t('brandCaption')}</p>
            <h1 id="auth-title">{t('signInTitle')}</h1>
            <p className="muted lead">{t('signInBody')}</p>
            <form className="form-stack" onSubmit={form.handleSubmit(async (values) => { clearError(); try { await login(values.email, values.password, Boolean(values.remember_me)); } catch { } })}>
              <label htmlFor="email">{t('email')}</label>
              <input id="email" autoComplete="username" type="email" placeholder={t('emailPlaceholder')} {...form.register('email')} aria-invalid={!!form.formState.errors.email} />
              {form.formState.errors.email && <small className="field-error">{t('emailInvalid')}</small>}
              <label htmlFor="password">{t('password')}</label>
              <input id="password" autoComplete="current-password" type="password" placeholder={t('passwordPlaceholder')} {...form.register('password')} aria-invalid={!!form.formState.errors.password} />
              {form.formState.errors.password && <small className="field-error">{t('passwordRequired')}</small>}
              <label className="remember-me" style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 10, fontSize: 13, cursor: 'pointer' }}>
                <input type="checkbox" {...form.register('remember_me')} style={{ margin: 0, width: 18, height: 18 }} />
                <span>{t('rememberMe')}</span>
              </label>
              {errorText && <div role="alert" className="notice error-notice">{errorText}</div>}
              <button className="primary-button" disabled={busy} type="submit">{busy ? <><span className="spinner small" />{t('authenticating')}</> : <>{t('continue')}<ArrowRight size={17} /></>}</button>
            </form>
            <p className="security-note"><Fingerprint size={15} />{t('secureSession')}</p>
            <p className="fine-print">{t('securityNote')}</p>
          </>
        ) : (
          <>
            <p className="eyebrow">{t('brandCaption')}</p>
            <h1 id="auth-title">{challenge.nextStep === 'setup' ? t('setupTitle') : t('totpTitle')}</h1>
            <p className="muted lead">{challenge.nextStep === 'setup' ? t('setupBody') : backupMode ? t('backupCode') : t('totpBody')}</p>
            {challenge.nextStep === 'setup' && (qrCodeDataUrl ? <div className="qr-frame"><img src={qrCodeDataUrl} alt={t('setupTitle')} /></div> : <button className="text-button" type="button" onClick={() => void refreshSetupQr()} disabled={busy}>{t('qrLoading')}</button>)}
            {!qrCodeDataUrl && challenge.nextStep === 'setup' && error === 'setup' && <div className="notice error-notice" role="alert">{t('qrUnavailable')}</div>}
            <form className="form-stack" onSubmit={codeForm.handleSubmit(async ({ code }) => { clearError(); const cleaned = backupMode ? code.trim() : code.replace(/\D/g, ''); try { await verify(cleaned, backupMode); } catch { } })}>
              <label htmlFor="totp-code">{backupMode ? t('backupCode') : t('totpCode')}</label>
              <input id="totp-code" autoComplete="one-time-code" inputMode={backupMode ? 'text' : 'numeric'} type="text" maxLength={backupMode ? 32 : 12} placeholder={backupMode ? '••••-••••' : '000000'} {...codeForm.register('code')} aria-invalid={!!codeForm.formState.errors.code} />
              {codeForm.formState.errors.code && <small className="field-error">{backupMode ? t('backupCodeRequired') : t('codeInvalid')}</small>}
              {errorText && <div role="alert" className="notice error-notice">{errorText}</div>}
              <button className="primary-button" disabled={busy || (challenge.nextStep === 'setup' && !qrCodeDataUrl)} type="submit">{busy ? <><span className="spinner small" />{t('verifying')}</> : <>{t('verify')}<ArrowRight size={17} /></>}</button>
            </form>
            {challenge.nextStep === 'totp' && <button className="text-button" type="button" onClick={() => { clearError(); setBackupMode((value) => !value); codeForm.reset(); }}>{backupMode ? t('useAuthenticator') : t('useBackupCode')}</button>}
            {challenge.nextStep === 'setup' && (
              <>
                <button className="text-button" type="button" disabled={busy} onClick={() => { clearError(); codeForm.reset(); void refreshSetupQr(true); }}>{t('regenerateQr')}</button>
                <button className="text-button" type="button" disabled={busy} onClick={() => { codeForm.reset(); restartSetup(); }}>{t('restartSetup')}</button>
              </>
            )}
          </>
        )}
      </section>
      <p className="page-foot">{t('secureSession')}</p>
    </main>
  );
}

function AdminShell({ admin, theme, changeTheme }: { admin: AdminAccount; theme: 'dark' | 'light'; changeTheme: () => void }) {
  const { t } = useI18n();
  const { logout, busy, backupCodes, finishShowingBackupCodes } = useAuth();
  const [active, setActive] = useState('dashboard');
  const visibleMenu = menu.filter(({ key }) => menuByRole[admin.role].includes(key));
  const activeKey = menuByRole[admin.role].includes(active) ? active : 'dashboard';

  return (
    <div className="shell">
      <aside className="sidebar">
        <div className="sidebar-header">
          <div className="sidebar-brand">
            <span className="brand-icon"><ChartNoAxesCombined size={20} /></span>
            <span><strong>{t('brand')}</strong></span>
          </div>
        </div>
        <nav aria-label={t('overview')}>
          {visibleMenu.map(({ key, icon: Icon }) => {
            const labelKey = key === 'users' ? 'userManagementTitle' : key;
            return (
              <button key={key} className={`nav-item ${activeKey === key ? 'active' : ''}`} onClick={() => setActive(key)} type="button">
                <Icon size={18} />{t(labelKey)}
              </button>
            );
          })}
        </nav>
        <div className="sidebar-spacer" />
        <div className="sidebar-footer">
          <button className="nav-item signout" type="button" disabled={busy} onClick={() => void logout()}>
            <LogOut size={18} />{busy ? t('logoutPending') : t('logout')}
          </button>
        </div>
      </aside>
      <main className="workspace">
        <header className="topbar">
          <div className="topbar-left"><span className="topbar-title">{t('brand')}</span></div>
          <div className="topbar-right">
            <LanguageTheme theme={theme} changeTheme={changeTheme} />
            <button className="icon-button notif-button" type="button" aria-label={t('notifications')} title={t('notifications')}>
              <Bell size={18} />
            </button>
            <div className="user-profile">
              <span className="avatar top-avatar">{admin.email.slice(0, 1).toUpperCase()}</span>
              <div className="user-info">
                <strong>{admin.email}</strong>
                <small>{t(roleKey[admin.role])}</small>
              </div>
            </div>
          </div>
        </header>
        <div className="content-area">
          {activeKey === 'dashboard' ? <DashboardModule />
            : activeKey === 'users' ? <UserManagementModule role={admin.role} />
            : activeKey === 'companies' ? <CompaniesModule role={admin.role} />
            : activeKey === 'plans' ? <PlansModule />
            : activeKey === 'payments' ? <PaymentsModule />
            : activeKey === 'alerts' ? <AlertsModule role={admin.role} />
            : activeKey === 'security' ? <AdminSecurityModule />
            : <SystemModule />}
        </div>
        <footer className="workspace-footer"><span>{t('signedInAs')} {admin.email}</span><span>{t('brand')}</span></footer>
      </main>
      {backupCodes.length > 0 && (
        <div className="modal-scrim">
          <section className="backup-modal" role="dialog" aria-modal="true" aria-labelledby="backup-title">
            <div className="section-icon"><Fingerprint size={18} /></div>
            <h1 id="backup-title">{t('backupCodesTitle')}</h1>
            <p className="muted">{t('backupCodesBody')}</p>
            <ul className="backup-code-list">{backupCodes.map((code) => <li key={code}>{code}</li>)}</ul>
            <button className="primary-button" type="button" onClick={finishShowingBackupCodes}>{t('backupCodesSaved')}</button>
          </section>
        </div>
      )}
    </div>
  );
}
