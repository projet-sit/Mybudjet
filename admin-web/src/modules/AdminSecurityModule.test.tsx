import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { adminApi } from '../api';
import { I18nProvider } from '../i18n';
import { AdminSecurityModule } from './AdminSecurityModule';

vi.mock('../api', () => ({
  adminApi: {
    securitySummary: vi.fn(), securityHealth: vi.fn(), securityEvents: vi.fn(),
    securityBlocks: vi.fn(), reauthTotp: vi.fn(), unblockSecurityBlock: vi.fn(),
  },
}));

const mockedApi = vi.mocked(adminApi);
const wrap = (ui: ReactNode) => {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(<I18nProvider><QueryClientProvider client={client}>{ui}</QueryClientProvider></I18nProvider>);
};

describe('AdminSecurityModule', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    localStorage.clear();
    mockedApi.securitySummary.mockResolvedValue({ connections: 4, unusualConnections: 1, failedLogins: 2, threats: 1, automatedActivity: 0, criticalIncidents: 0, blockedIps: 1, pendingNotifications: 0 });
    mockedApi.securityHealth.mockResolvedValue({ database: 'available', notifications: { pending: 0, failed: 0, oldest: null, worker: { status: 'running', configured: true, webhookConfigured: true } }, lastEventAt: null });
    mockedApi.securityEvents.mockResolvedValue({ rows: [{ id: 'event-1', type: 'brute_force', severity: 'HIGH', userId: null, ip: '203.0.113.8', country: null, userAgent: 'curl', method: 'POST', path: '/api/v1/auth/login', status: 429, outcome: 'blocked', details: {}, occurredAt: '2026-12-12T10:00:00.000Z' }], total: 1, page: 1, pageSize: 50 });
    mockedApi.securityBlocks.mockResolvedValue({ rows: [{ id: 'block-1', ip: '203.0.113.8', reason: 'brute_force', attempts: 12, expiresAt: '2026-12-12T10:15:00.000Z', createdAt: '2026-12-12T10:00:00.000Z', unblockedAt: null }] });
    mockedApi.reauthTotp.mockResolvedValue(undefined);
    mockedApi.unblockSecurityBlock.mockResolvedValue({ ip: '203.0.113.8', status: 'unblocked' });
  });

  it('shows metrics, service status, blocked IPs, and filtered security events', async () => {
    wrap(<AdminSecurityModule />);
    expect(await screen.findByText('Surveillance de sécurité')).toBeInTheDocument();
    expect((await screen.findAllByText('203.0.113.8')).length).toBe(2);
    expect((screen.getAllByText('brute_force')).length).toBe(2);
    expect(screen.getAllByText('blocked')).toHaveLength(2);
  });

  it('requires a fresh TOTP check before asking the backend to unblock an IP', async () => {
    wrap(<AdminSecurityModule />);
    fireEvent.click(await screen.findByRole('button', { name: 'Débloquer' }));
    fireEvent.change(screen.getByLabelText('Code TOTP'), { target: { value: '123456' } });
    fireEvent.click(screen.getByRole('button', { name: 'Confirmer' }));
    await waitFor(() => expect(mockedApi.reauthTotp).toHaveBeenCalledWith('123456'));
    await waitFor(() => expect(mockedApi.unblockSecurityBlock).toHaveBeenCalledWith('block-1'));
  });
});
