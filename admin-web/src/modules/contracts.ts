export type AdminRole = 'super_admin' | 'finance' | 'support' | 'lecture_seule';
export type SortOrder = 'asc' | 'desc';
export type ListQuery = {
  page: number;
  pageSize: number;
  search: string;
  sortBy: string;
  sortOrder: SortOrder;
  signal: AbortSignal;
};
export type ServerTableQuery<F extends object> = Omit<ListQuery, 'signal'> & { filters: F; signal: AbortSignal };
export type ServerExportQuery<F extends object> = Omit<ListQuery, 'signal' | 'page' | 'pageSize'> & { filters: F };
export type PageResult<T> = {
  rows: T[];
  total: number;
  page: number;
  pageSize: number;
};
export type DashboardPeriod = '7d' | '30d' | '90d' | '12m';
export type DashboardData = {
  totals: {
    users: number;
    newUsers: number;
    companies: number;
    suspendedUsers: number;
    suspendedCompanies: number;
  };
};
export type UserStatus = 'active' | 'suspended';
export type AdminUserRow = {
  id: string;
  name: string;
  email?: string | null;
  phone?: string | null;
  country: string | null;
  language: string | null;
  createdAt: string;
  lastActivityAt: string | null;
  status: UserStatus;
  walletCount?: number;
  operationCount?: number;
  activeDays?: number;
  appVersion: string | null;
  device?: string | null;
};
export type CompanyStatus = 'active' | 'suspended';
export type AdminCompanyRow = {
  id: string;
  name: string;
  ownerName: string;
  contact: string;
  sector: string | null;
  country: string | null;
  createdAt: string;
  status: CompanyStatus;
};
export type UserFilters = { status: 'all' | UserStatus; country: string };
export type CompanyFilters = { status: 'all' | CompanyStatus; country: string };

export type AlertRow = {
  id: string;
  action: string;
  targetType: string;
  targetId: string | null;
  beforeData: any;
  afterData: any;
  ipAddress: string;
  userAgent: string;
  createdAt: string;
  adminEmail: string;
};
export type AlertFilters = { action?: string; targetType?: string; since?: string };
