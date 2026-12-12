import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { adminApi, setAccessToken, type AdminAccount, type AdminSession, type LoginChallenge } from './api';

type AuthContextValue = {
  admin: AdminAccount | null;
  ready: boolean;
  challenge: LoginChallenge | null;
  qrCodeDataUrl: string | null;
  backupCodes: string[];
  busy: boolean;
  error: 'login' | 'code' | 'setup' | 'network' | null;
  errorCode: string | null;
  login: (email: string, password: string, rememberMe?: boolean) => Promise<void>;
  refreshSetupQr: (regenerate?: boolean) => Promise<void>;
  restartSetup: () => void;
  verify: (code: string, backupCode?: boolean) => Promise<void>;
  logout: () => Promise<void>;
  clearError: () => void;
  finishShowingBackupCodes: () => void;
};

const AuthContext = createContext<AuthContextValue | null>(null);
const idleMs = 15 * 60 * 1000;
let bootstrapSessionPromise: Promise<AdminSession> | null = null;

function getBootstrapSession() {
  if (!bootstrapSessionPromise) {
    bootstrapSessionPromise = adminApi.csrf().then(() => adminApi.refresh()).catch((error) => {
      // Si la session est expirée, essayer la reconnexion via "Remember me"
      return adminApi.csrf().then(() => adminApi.rememberMe()).catch((rememberError) => {
        bootstrapSessionPromise = null;
        throw rememberError ?? error;
      });
    }).catch((error) => {
      bootstrapSessionPromise = null;
      throw error;
    });
  }
  return bootstrapSessionPromise;
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const [admin, setAdmin] = useState<AdminAccount | null>(null);
  const [ready, setReady] = useState(false);
  const [challenge, setChallenge] = useState<LoginChallenge | null>(null);
  const [qrCodeDataUrl, setQrCodeDataUrl] = useState<string | null>(null);
  const [backupCodes, setBackupCodes] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<AuthContextValue['error']>(null);
  const [errorCode, setErrorCode] = useState<string | null>(null);
  const idleTimer = useRef<number | null>(null);

  const clearSession = useCallback(() => {
    setAccessToken(null);
    setAdmin(null);
    setChallenge(null);
    setQrCodeDataUrl(null);
    setBackupCodes([]);
  }, []);

  const endSession = useCallback(async () => {
    try {
      await adminApi.logout();
    } catch {
      // Clear in-memory credentials even if the API is temporarily unavailable.
    }
    clearSession();
  }, [clearSession]);

  useEffect(() => {
    let active = true;
    getBootstrapSession()
      .then((session) => {
        if (!active) return;
        setAccessToken(session.accessToken);
        return adminApi.me().then(({ admin: account }) => {
          if (active) setAdmin(account);
        });
      })
      .catch(() => {
        if (active) clearSession();
      })
      .finally(() => {
        if (active) setReady(true);
      });
    return () => { active = false; };
  }, [clearSession]);

  useEffect(() => {
    const expireSession = () => clearSession();
    window.addEventListener('admin:session-expired', expireSession);
    return () => window.removeEventListener('admin:session-expired', expireSession);
  }, [clearSession]);

  useEffect(() => {
    if (!admin) return;
    const touch = () => {
      if (idleTimer.current !== null) window.clearTimeout(idleTimer.current);
      idleTimer.current = window.setTimeout(() => {
        void endSession();
      }, idleMs);
    };
    const events: (keyof WindowEventMap)[] = ['pointerdown', 'keydown', 'touchstart', 'wheel'];
    events.forEach((event) => window.addEventListener(event, touch, { passive: true }));
    touch();
    return () => {
      events.forEach((event) => window.removeEventListener(event, touch));
      if (idleTimer.current !== null) window.clearTimeout(idleTimer.current);
    };
  }, [admin, endSession]);

  const login = useCallback(async (email: string, password: string, rememberMe = false) => {
    setBusy(true);
    setError(null);
    setErrorCode(null);
    try {
      await adminApi.csrf();
      const next = await adminApi.login(email, password, rememberMe);
      setChallenge(next);
      if (next.nextStep === 'setup') {
        const setup = await adminApi.setupTotp(next.challengeToken);
        setQrCodeDataUrl(setup.qrCodeDataUrl);
      }
    } catch (err) {
      setError('login');
      setErrorCode(err instanceof Error ? err.message : null);
      throw new Error('ADMIN_LOGIN_FAILED');
    } finally {
      setBusy(false);
    }
  }, []);

  const refreshSetupQr = useCallback(async (regenerate = false) => {
    if (!challenge) return;
    setBusy(true);
    setError(null);
    setErrorCode(null);
    try {
      const setup = await adminApi.setupTotp(challenge.challengeToken, regenerate);
      setQrCodeDataUrl(setup.qrCodeDataUrl);
    } catch (err) {
      setError('setup');
      setErrorCode(err instanceof Error ? err.message : null);
    } finally {
      setBusy(false);
    }
  }, [challenge]);

  const restartSetup = useCallback(() => {
    setChallenge(null);
    setQrCodeDataUrl(null);
    setError(null);
    setErrorCode(null);
  }, []);

  const verify = useCallback(async (value: string, backup = false) => {
    if (!challenge) return;
    setBusy(true);
    setError(null);
    setErrorCode(null);
    try {
      const result = await adminApi.verifyTotp(
        challenge.challengeToken,
        backup ? { backupCode: value } : { code: value },
      );
      setAccessToken(result.accessToken);
      setAdmin(result.admin);
      setBackupCodes(result.backupCodes ?? []);
      setChallenge(null);
      setQrCodeDataUrl(null);
    } catch (err) {
      setError('code');
      setErrorCode(err instanceof Error ? err.message : null);
      throw new Error('ADMIN_CODE_FAILED');
    } finally {
      setBusy(false);
    }
  }, [challenge]);

  const logout = useCallback(async () => {
    await endSession();
  }, [endSession]);

  const value = useMemo<AuthContextValue>(() => ({
    admin,
    ready,
    challenge,
    qrCodeDataUrl,
    backupCodes,
    busy,
    error,
    errorCode,
    login,
    refreshSetupQr,
    restartSetup,
    verify,
    logout,
    clearError: () => { setError(null); setErrorCode(null); },
    finishShowingBackupCodes: () => setBackupCodes([]),
  }), [admin, ready, challenge, qrCodeDataUrl, backupCodes, busy, error, errorCode, login, refreshSetupQr, restartSetup, verify, logout]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const value = useContext(AuthContext);
  if (!value) throw new Error('AuthProvider is missing');
  return value;
}
