import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';

export type Locale = 'fr' | 'en';

const messages = {
  fr: {
    brand: 'MyBudget Admin',
    brandCaption: 'Administration de la plateforme',
    signInTitle: 'Connexion sécurisée',
    signInBody: 'Accès réservé à l’administrateur de la plateforme.',
    email: 'Adresse e-mail',
    emailPlaceholder: 'admin@exemple.com',
    password: 'Mot de passe',
    passwordPlaceholder: 'Saisissez votre mot de passe',
    continue: 'Continuer',
    authenticating: 'Vérification…',
    totpTitle: 'Vérification en deux étapes',
    totpBody: 'Saisissez le code à 6 chiffres de votre application d’authentification.',
    totpCode: 'Code de sécurité',
    backupCode: 'Code de secours',
    backupCodesTitle: 'Conservez vos codes de secours',
    backupCodesBody: 'Ces codes ne seront affichés qu’une fois. Gardez-les hors ligne; chacun ne peut être utilisé qu’une seule fois.',
    backupCodesSaved: 'J’ai enregistré les codes',
    useBackupCode: 'Utiliser un code de secours',
    useAuthenticator: 'Utiliser l’application d’authentification',
    verify: 'Vérifier et ouvrir la session',
    verifying: 'Vérification…',
    setupTitle: 'Activer la double authentification',
    setupBody: 'Scannez ce QR code avec votre application d’authentification, puis saisissez le code généré.',
    qrLoading: 'Préparation du QR code…',
    qrUnavailable: 'Le QR code est indisponible. Réessayez.',
    secureSession: 'Session protégée par authentification à deux facteurs',
    loginError: 'Connexion impossible. Vérifiez vos identifiants ou réessayez plus tard.',
    codeError: 'Code invalide ou expiré. Vérifiez le code et réessayez.',
    setupError: 'Activation impossible. Recommencez la configuration.',
    setupInvalidCode: 'Code à 6 chiffres invalide. Vérifiez le code dans votre application et réessayez.',
    challengeExpired: 'La session de configuration a expiré. Recommencez la configuration.',
    challengeMaxAttempts: 'Trop de tentatives invalides. Recommencez la configuration.',
    accountLocked: 'Compte temporairement verrouillé suite à trop d’échecs. Réessayez plus tard.',
    rateLimited: 'Trop de tentatives. Patientez une minute avant de réessayer.',
    csrfInvalid: 'Session de sécurité expirée. Rechargez la page ou reconnectez-vous.',
    regenerateQr: 'Générer un nouveau QR code',
    restartSetup: 'Recommencer la configuration',
    networkError: 'Le service est momentanément indisponible.',
    dashboard: 'Tableau de bord',
    users: 'Utilisateurs',
    companies: 'Entreprises',
    plans: 'Plans et abonnements',
    payments: 'Paiements',
    webhooks: 'Webhooks',
    support: 'Support',
    settings: 'Paramètres',
    audit: 'Journal d’audit',
    system: 'Santé du système',
    logout: 'Déconnexion',
    logoutPending: 'Déconnexion…',
    overview: 'Vue d’ensemble',
    menu: 'Menu',
    menuClose: 'Fermer le menu',
    welcome: 'Espace administrateur',
    welcomeBody: 'Choisissez un module dans le menu. Les accès et les données sont contrôlés par le serveur.',
    modulesTitle: 'Modules de la plateforme',
    modulesBody: 'Les écrans de gestion apparaîtront ici selon votre rôle.',
    noDataTitle: 'Aucune donnée à afficher',
    noDataBody: 'Les statistiques agrégées seront disponibles lorsque l’API d’administration sera activée.',
    loading: 'Chargement…',
    loadingSession: 'Vérification de la session…',
    errorTitle: 'Une erreur est survenue',
    retry: 'Réessayer',
    backToSignIn: 'Retour à la connexion',
    language: 'Langue',
    theme: 'Thème',
    darkTheme: 'Sombre',
    lightTheme: 'Clair',
    french: 'Français',
    english: 'Anglais',
    totpRequired: 'Code requis',
    emailInvalid: 'Saisissez une adresse e-mail valide.',
    passwordRequired: 'Saisissez votre mot de passe.',
    codeInvalid: 'Saisissez le code reçu dans votre application.',
    backupCodeRequired: 'Saisissez un code de secours.',
    securityNote: 'Aucun lien de réinitialisation par e-mail n’est disponible.',
    adminRole: 'Rôle',
    signedInAs: 'Connecté en tant que',
    roleSuperAdmin: 'Super administrateur',
    roleFinance: 'Finance',
    roleSupport: 'Support',
    roleReadOnly: 'Lecture seule',
  },
  en: {
    brand: 'MyBudget Admin',
    brandCaption: 'Platform administration',
    signInTitle: 'Secure sign in',
    signInBody: 'Access is reserved for the platform administrator.',
    email: 'Email address',
    emailPlaceholder: 'admin@example.com',
    password: 'Password',
    passwordPlaceholder: 'Enter your password',
    continue: 'Continue',
    authenticating: 'Checking…',
    totpTitle: 'Two-step verification',
    totpBody: 'Enter the 6-digit code from your authenticator app.',
    totpCode: 'Security code',
    backupCode: 'Backup code',
    backupCodesTitle: 'Save your backup codes',
    backupCodesBody: 'These codes are shown only once. Keep them offline; each code can be used one time.',
    backupCodesSaved: 'I saved the codes',
    useBackupCode: 'Use a backup code',
    useAuthenticator: 'Use authenticator app',
    verify: 'Verify and sign in',
    verifying: 'Checking…',
    setupTitle: 'Enable two-factor authentication',
    setupBody: 'Scan this QR code with your authenticator app, then enter the generated code.',
    qrLoading: 'Preparing QR code…',
    qrUnavailable: 'The QR code is unavailable. Try again.',
    secureSession: 'Session protected with two-factor authentication',
    loginError: 'Unable to sign in. Check your details or try again later.',
    codeError: 'The code is invalid or expired. Check it and try again.',
    setupError: 'Setup failed. Start the configuration again.',
    setupInvalidCode: 'Invalid 6-digit code. Check the code in your authenticator app and try again.',
    challengeExpired: 'The setup session has expired. Please restart setup.',
    challengeMaxAttempts: 'Too many invalid attempts. Please restart setup.',
    accountLocked: 'Account temporarily locked after too many failed attempts. Try again later.',
    rateLimited: 'Too many attempts. Wait a minute before trying again.',
    csrfInvalid: 'Security session expired. Reload the page or sign in again.',
    regenerateQr: 'Generate a new QR code',
    restartSetup: 'Restart setup',
    networkError: 'The service is temporarily unavailable.',
    dashboard: 'Dashboard',
    users: 'Users',
    companies: 'Companies',
    plans: 'Plans and subscriptions',
    payments: 'Payments',
    webhooks: 'Webhooks',
    support: 'Support',
    settings: 'Settings',
    audit: 'Audit log',
    system: 'System health',
    logout: 'Sign out',
    logoutPending: 'Signing out…',
    overview: 'Overview',
    menu: 'Menu',
    menuClose: 'Close menu',
    welcome: 'Admin workspace',
    welcomeBody: 'Choose a module from the menu. Access and data are enforced by the server.',
    modulesTitle: 'Platform modules',
    modulesBody: 'Management screens will appear here based on your role.',
    noDataTitle: 'No data to show',
    noDataBody: 'Aggregated metrics will be available when the admin API is enabled.',
    loading: 'Loading…',
    loadingSession: 'Checking session…',
    errorTitle: 'Something went wrong',
    retry: 'Try again',
    backToSignIn: 'Back to sign in',
    language: 'Language',
    theme: 'Theme',
    darkTheme: 'Dark',
    lightTheme: 'Light',
    french: 'French',
    english: 'English',
    totpRequired: 'Code required',
    emailInvalid: 'Enter a valid email address.',
    passwordRequired: 'Enter your password.',
    codeInvalid: 'Enter the code from your authenticator app.',
    backupCodeRequired: 'Enter a backup code.',
    securityNote: 'Email password-reset links are not available.',
    adminRole: 'Role',
    signedInAs: 'Signed in as',
    roleSuperAdmin: 'Super administrator',
    roleFinance: 'Finance',
    roleSupport: 'Support',
    roleReadOnly: 'Read only',
  },
} as const;

export type TranslationKey = keyof typeof messages.fr;
type ContextValue = {
  locale: Locale;
  setLocale: (locale: Locale) => void;
  t: (key: TranslationKey) => string;
};
const Context = createContext<ContextValue | null>(null);
const localeKey = 'mybudget_admin_locale';

function initialLocale(): Locale {
  const saved = localStorage.getItem(localeKey);
  return saved === 'en' || saved === 'fr' ? saved : 'fr';
}

export function I18nProvider({ children }: { children: ReactNode }) {
  const [locale, setLocaleState] = useState<Locale>(initialLocale);
  useEffect(() => {
    document.documentElement.lang = locale;
  }, [locale]);
  const value = useMemo<ContextValue>(() => ({
    locale,
    setLocale(next) {
      localStorage.setItem(localeKey, next);
      setLocaleState(next);
      document.documentElement.lang = next;
    },
    t(key) {
      return messages[locale][key] ?? messages.fr[key];
    },
  }), [locale]);
  return <Context.Provider value={value}>{children}</Context.Provider>;
}

export function useI18n() {
  const value = useContext(Context);
  if (!value) throw new Error('I18nProvider is missing');
  return value;
}
