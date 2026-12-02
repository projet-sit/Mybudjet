import { useDeferredValue, useMemo, useState, type ReactNode } from 'react';
import { useQuery } from '@tanstack/react-query';
import { flexRender, getCoreRowModel, useReactTable, type ColumnDef, type SortingState } from '@tanstack/react-table';
import { Download, Search, ChevronDown, ChevronLeft, ChevronRight, ArrowUpDown } from 'lucide-react';
import type { Locale } from '../i18n';
import { useI18n } from '../i18n';
import { msg } from './messages';
import type { AdminRole, PageResult, ServerExportQuery, ServerTableQuery } from './contracts';
import './modules.css';

type Props<T, F extends object> = {
  role: AdminRole;
  allowedRoles: readonly AdminRole[];
  queryKey: string;
  columns: ColumnDef<T, unknown>[];
  filters: F;
  renderFilters: (locale: Locale, onChange: (filters: F) => void, current: F) => ReactNode;
  loadPage: (query: ServerTableQuery<F>) => Promise<PageResult<T>>;
  exportCsv: (query: ServerExportQuery<F>) => Promise<Blob | string>;
  getRowId: (row: T) => string;
  searchPlaceholder: string;
  onRowClick?: (row: T) => void;
};

function saveCsv(data: Blob | string, filename: string) {
  const blob = typeof data === 'string' ? new Blob([data], { type: 'text/csv;charset=utf-8' }) : data;
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = filename;
  anchor.click();
  URL.revokeObjectURL(url);
}

export function ServerTable<T, F extends object>({ role, allowedRoles, queryKey, columns, filters: initialFilters, renderFilters, loadPage, exportCsv, getRowId, searchPlaceholder, onRowClick }: Props<T, F>) {
  const { locale } = useI18n();
  const [pageIndex, setPageIndex] = useState(0);
  const [pageSize, setPageSize] = useState(10);
  const [search, setSearch] = useState('');
  const deferredSearch = useDeferredValue(search.trim());
  const [sorting, setSorting] = useState<SortingState>([{ id: 'createdAt', desc: true }]);
  const [filters, setFilters] = useState<F>(initialFilters);
  const [exporting, setExporting] = useState(false);
  const [exportFailed, setExportFailed] = useState(false);
  const allowed = role === 'super_admin' || allowedRoles.includes(role);
  const sort = sorting[0] ?? { id: 'createdAt', desc: true };
  const request = useMemo(() => ({
    page: pageIndex + 1,
    pageSize,
    search: deferredSearch,
    sortBy: sort.id,
    sortOrder: sort.desc ? 'desc' as const : 'asc' as const,
    filters,
  }), [pageIndex, pageSize, deferredSearch, sort.id, sort.desc, filters]);
  const query = useQuery({
    queryKey: [queryKey, request],
    queryFn: ({ signal }) => loadPage({ ...request, signal }),
    enabled: allowed,
    placeholderData: (previous) => previous,
  });
  const table = useReactTable({
    data: query.data?.rows ?? [],
    columns,
    getCoreRowModel: getCoreRowModel(),
    getRowId,
    manualPagination: true,
    manualSorting: true,
    pageCount: Math.max(1, Math.ceil((query.data?.total ?? 0) / pageSize)),
    state: { pagination: { pageIndex, pageSize }, sorting },
    onPaginationChange: (updater) => {
      const next = typeof updater === 'function' ? updater({ pageIndex, pageSize }) : updater;
      setPageIndex(next.pageIndex);
      setPageSize(next.pageSize);
    },
    onSortingChange: (updater) => {
      setSorting((previous) => typeof updater === 'function' ? updater(previous) : updater);
      setPageIndex(0);
    },
  });
  const t = (key: Parameters<typeof msg>[1]) => msg(locale, key);

  if (!allowed) return <section className="module-notice" role="alert">{t('noPermission')}</section>;

  async function handleExport() {
    setExportFailed(false);
    setExporting(true);
    try {
      const csv = await exportCsv({ search: deferredSearch, sortBy: sort.id, sortOrder: sort.desc ? 'desc' : 'asc', filters });
      saveCsv(csv, `${queryKey}-${new Date().toISOString().slice(0, 10)}.csv`);
    } catch {
      setExportFailed(true);
    } finally {
      setExporting(false);
    }
  }

  return <section className="module-table-card">
    <div className="table-toolbar">
      <label className="module-search"><Search size={16} /><span className="visually-hidden">{t('search')}</span><input value={search} onChange={(event) => { setSearch(event.target.value); setPageIndex(0); }} placeholder={searchPlaceholder} /></label>
      <div className="table-filters">{renderFilters(locale, (next) => { setFilters(next); setPageIndex(0); }, filters)}</div>
      <button type="button" className="module-secondary-button" onClick={() => void handleExport()} disabled={exporting}><Download size={15} />{exporting ? t('exporting') : t('exportCsv')}</button>
    </div>
    {exportFailed && <p className="module-inline-error" role="alert">{t('exportError')}</p>}
    {query.isPending ? <div className="module-state" role="status"><span className="module-spinner" />{t('loading')}</div> : query.isError ? <div className="module-state module-error" role="alert"><div><strong>{t('errorTitle')}</strong><p>{t('errorBody')}</p></div><button className="module-secondary-button" type="button" onClick={() => void query.refetch()}>{t('retry')}</button></div> : query.data?.rows.length === 0 ? <div className="module-state module-empty"><strong>{t('empty')}</strong><p>{t('emptyBody')}</p></div> : <>
      <div className="table-scroll"><table className="module-table"><thead><tr>{table.getHeaderGroups().map((group) => group.headers.map((header) => <th key={header.id} aria-sort={header.column.getIsSorted() === 'asc' ? 'ascending' : header.column.getIsSorted() === 'desc' ? 'descending' : 'none'}><button type="button" className="sort-button" onClick={header.column.getToggleSortingHandler()} disabled={!header.column.getCanSort()}>{flexRender(header.column.columnDef.header, header.getContext())}{header.column.getCanSort() && (header.column.getIsSorted() ? <ChevronDown size={13} className={header.column.getIsSorted() === 'asc' ? 'sort-asc' : ''} /> : <ArrowUpDown size={12} />)}</button></th>))}</tr></thead>
        <tbody>{table.getRowModel().rows.map((row) => <tr key={row.id} onClick={() => onRowClick?.(row.original)}>{row.getVisibleCells().map((cell) => <td key={cell.id}>{flexRender(cell.column.columnDef.cell, cell.getContext())}</td>)}</tr>)}</tbody>
      </table></div>
      <div className="table-pagination"><span>{t('page')} {pageIndex + 1} {t('of')} {Math.max(1, Math.ceil((query.data?.total ?? 0) / pageSize))} · {query.data?.total ?? 0} {t('rows')}</span><label>{t('pageSize')}<select value={pageSize} onChange={(event) => { setPageSize(Number(event.target.value)); setPageIndex(0); }}><option value={10}>10</option><option value={25}>25</option><option value={50}>50</option><option value={100}>100</option></select></label><div className="page-buttons"><button type="button" aria-label={t('previous')} className="module-secondary-button compact" disabled={!table.getCanPreviousPage()} onClick={() => table.previousPage()}><ChevronLeft size={15} />{t('previous')}</button><button type="button" aria-label={t('next')} className="module-secondary-button compact" disabled={!table.getCanNextPage()} onClick={() => table.nextPage()}>{t('next')}<ChevronRight size={15} /></button></div></div>
    </>}
  </section>;
}
