import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { I18nProvider } from '../i18n';
import { CompaniesModule, DashboardModule, UsersModule } from './PlatformModules';

const api = vi.hoisted(() => ({
  dashboardSummary: vi.fn(),
  users: vi.fn(),
  companies: vi.fn(),
  exportUsers: vi.fn(),
  exportCompanies: vi.fn(),
  reauthTotp: vi.fn(),
  setUserStatus: vi.fn(),
  revokeUserSessions: vi.fn(),
  setCompanyStatus: vi.fn(),
}));
vi.mock('../api', () => ({ adminApi: api }));

function renderModule(element: ReactNode) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(<QueryClientProvider client={client}><I18nProvider>{element}</I18nProvider></QueryClientProvider>);
}

describe('admin platform modules', () => {
  afterEach(() => cleanup());
  beforeEach(() => { vi.clearAllMocks(); localStorage.clear(); });

  it('renders aggregate dashboard counts', async () => {
    api.dashboardSummary.mockResolvedValue({ users: 12, newUsers: 3, companies: 4, suspendedUsers: 1, suspendedCompanies: 0 });
    renderModule(<DashboardModule />);
    expect(await screen.findByText('12')).toBeInTheDocument();
    expect(screen.getByText('3')).toBeInTheDocument();
    expect(screen.getByText('Aucun montant ni détail de transaction n’est affiché.')).toBeInTheDocument();
  });

  it('shows only the privacy-safe user columns returned by the admin API', async () => {
    api.users.mockResolvedValue({ rows: [{ id: 'user-1', name: 'Aïcha Test', email: 'aicha@example.test', phone: null, country: 'BJ', language: 'fr', createdAt: '2026-01-01T00:00:00Z', lastActivityAt: null, status: 'active', appVersion: null, device: null }], total: 1, page: 1, pageSize: 10 });
    api.exportUsers.mockResolvedValue(new Blob());
    renderModule(<UsersModule role="super_admin" />);
    expect(await screen.findByText('Aïcha Test')).toBeInTheDocument();
    expect(screen.getByText('aicha@example.test')).toBeInTheDocument();
    expect(screen.queryByRole('columnheader', { name: /montant|transaction/i })).not.toBeInTheDocument();
  });

  it('requires a confirmation and a fresh TOTP before suspending a user', async () => {
    api.users.mockResolvedValue({ rows: [{ id: 'user-2', name: 'Aïcha Test', email: 'aicha@example.test', phone: null, country: 'BJ', language: 'fr', createdAt: '2026-01-01T00:00:00Z', lastActivityAt: null, status: 'active', appVersion: null, device: null }], total: 1, page: 1, pageSize: 10 });
    api.exportUsers.mockResolvedValue(new Blob());
    api.reauthTotp.mockResolvedValue(undefined);
    api.setUserStatus.mockResolvedValue({ user: { id: 'user-2', status: 'suspended' } });
    renderModule(<UsersModule role="support" />);
    fireEvent.click(await screen.findByRole('button', { name: 'Suspendre' }));
    expect(screen.getByRole('dialog')).toBeInTheDocument();
    fireEvent.change(screen.getByLabelText('Code à 6 chiffres'), { target: { value: '123456' } });
    fireEvent.click(screen.getByRole('button', { name: 'Confirmer' }));
    await waitFor(() => expect(api.reauthTotp).toHaveBeenCalledWith('123456'));
    expect(api.setUserStatus).toHaveBeenCalledWith('user-2', 'suspendu');
  });

  it('keeps company tables available to finance while hiding support-only controls', async () => {
    api.companies.mockResolvedValue({ rows: [{ id: 'company-1', name: 'Atelier Test', ownerName: 'Aïcha', contact: 'aicha@example.test', sector: 'Commerce', country: 'BJ', createdAt: '2026-01-01T00:00:00Z', status: 'active' }], total: 1, page: 1, pageSize: 10 });
    api.exportCompanies.mockResolvedValue(new Blob());
    renderModule(<CompaniesModule role="finance" />);
    expect(await screen.findByText('Atelier Test')).toBeInTheDocument();
    expect(screen.queryByRole('columnheader', { name: 'Actions' })).not.toBeInTheDocument();
    expect(screen.getByRole('row', { name: /Atelier Test/ })).not.toHaveTextContent('Suspendre');
  });
});
