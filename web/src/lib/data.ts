import Papa from 'papaparse';
import { useQueries } from '@tanstack/react-query';
import { useHydrated } from '@tanstack/react-router';

export type Row = Record<string, string>;
export type Dataset = Record<string, Row[]>;
export const money = (value: string | number | undefined) => format(value, 2);
export const format = (value: string | number | undefined, decimals = 0): string => {
  if (value === undefined || value === '') return 'غير متاح';
  const n = Number(value);
  return Number.isFinite(n) ? n.toLocaleString('en-US', { minimumFractionDigits: decimals, maximumFractionDigits: decimals }) : String(value);
};
export const num = (row: Row, field: string) => row[field] === '' || row[field] === undefined ? null : Number(row[field]);
export function scopeRows(rows: Row[] = [], exclude = false) {
  return rows.filter(r => r['customer_scope'] ? r['customer_scope'] === (exclude ? 'excl_test' : 'all') : !exclude || (r['is_test_customer'] !== 'true' && r['is_test_or_blank'] !== 'true'));
}
// تحميل الملف مع فحص العناوين، بدون تغيير القيم الأصلية.
export async function loadCsv(name: string): Promise<Row[]> {
  const base = import.meta.env.BASE_URL;
  const response = await fetch(new URL(`${base}data/${name}.csv`, window.location.origin));
  if (!response.ok) throw new Error(`ملف البيانات غير متاح: ${name}.csv`);
  const text = await response.text();
  if (text.trimStart().startsWith('<')) throw new Error(`ملف البيانات غير موجود: ${name}.csv`);
  const result = Papa.parse<Row>(text, { header: true, skipEmptyLines: 'greedy' });
  if (result.errors.length) throw new Error(`تعذر قراءة ${name}.csv: راجع تنسيق الملف`);
  if (!result.meta.fields?.length) throw new Error(`لا توجد أعمدة في ${name}.csv`);
  const expected = csvColumns[name];
  if (expected) {
    const missing = expected.filter(column => !result.meta.fields?.includes(column));
    if (missing.length) throw new Error(`أعمدة غير متاحة في ${name}.csv: ${missing.join('، ')}`);
  }
  return result.data;
}
const csvColumns: Record<string, string[]> = {
 a1_kpi_summary: ['customer_scope','sales_net','collections','outstanding','orders'],
 a2_kpi_summary: ['customer_scope','cost_coverage_pct','profit_known','margin_known_pct'],
 repeat_purchase_summary: ['customer_scope','customers_analyzed','one_time_customers'],
 treasury_position_scenarios: ['scenario_code','cash_position','receipts_total'],
 forecast_summary: ['series_name','selected_wape_pct','forecast_total','history_end'],
 forecast_daily_sales: ['series_date','point_type','value','lower_95','upper_95'],
 forecast_daily_orders: ['series_date','point_type','value','lower_95','upper_95'],
 app12_reconciliation_checks: ['check_name','status','actual','expected'],
 app34_reconciliation_checks: ['check_name','status','actual','expected'],
 app5_reconciliation_checks: ['check_name','status','actual','expected'],
};
// التخزين المؤقت للملفات في المتصفح فقط.
export function useData(names: string[]) {
  const hydrated = useHydrated();
  const results = useQueries({ queries: names.map(name => ({ queryKey: ['csv', name], queryFn: () => loadCsv(name), enabled: hydrated, staleTime: Infinity, retry: false })) });
  const data: Dataset = {};
  names.forEach((name, index) => { data[name] = results[index]?.data ?? []; });
  return { data, loading: !hydrated || results.some(r => r.isPending), error: results.find(r => r.error)?.error?.message };
}
export function requireColumns(rows: Row[], columns: string[], file: string) {
  const first = rows[0];
  if (!first) return;
  const missing = columns.filter(c => !(c in first));
  if (missing.length) throw new Error(`أعمدة غير متاحة في ${file}: ${missing.join('، ')}`);
}
export function exportCsv(rows: Row[], name: string) {
  const blob = new Blob(['\ufeff', Papa.unparse(rows, { escapeFormulae: true })], { type: 'text/csv;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a'); anchor.href = url; anchor.download = `${name}.csv`; anchor.click();
  URL.revokeObjectURL(url);
}
export function options(rows: Row[], key: string) { return [...new Set(rows.map(r => r[key]).filter((v): v is string => Boolean(v)))]; }
export function sum(rows: Row[], key: string) { return rows.reduce((total, row) => total + Number(row[key] || 0), 0); }
export const pageMeta = (title: string, description: string) => ({ meta: [
  { title: `${title} | أميرة السبوع` }, { name: 'description', content: description },
  { property: 'og:title', content: `${title} | أميرة السبوع` }, { property: 'og:description', content: description },
  { property: 'og:type', content: 'website' }, { name: 'twitter:card', content: 'summary_large_image' },
] });
