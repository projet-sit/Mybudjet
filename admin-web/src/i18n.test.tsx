import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { I18nProvider, useI18n } from './i18n';

function Labels() {
  const { t } = useI18n();
  return <><h1>{t('signInTitle')}</h1><p>{t('securityNote')}</p></>;
}

describe('admin translations', () => {
  it('uses French by default and explains that email reset is unavailable', () => {
    localStorage.clear();
    render(<I18nProvider><Labels /></I18nProvider>);
    expect(screen.getByRole('heading', { name: 'Connexion sécurisée' })).toBeInTheDocument();
    expect(screen.getByText('Aucun lien de réinitialisation par e-mail n’est disponible.')).toBeInTheDocument();
  });
});
