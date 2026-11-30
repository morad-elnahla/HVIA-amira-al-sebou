import { useEffect, useState, type ReactNode } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { Search, Download, ChevronLeft, ChevronRight, ArrowUpDown, AlertTriangle, X, CheckCircle2, LoaderCircle, Info } from 'lucide-react';
import { Button } from '@/components/ui/button';
import * as DialogPrimitive from '@radix-ui/react-dialog';
import { exportCsv, format, money, type Row } from '@/lib/data';

export function Section({ title, subtitle, action, children, className = '' }: { title: string; subtitle?: string; action?: ReactNode; children: ReactNode; className?: string }) {
  return <section className={`section ${className}`}><div className="section-heading"><div><h2>{title}</h2>{subtitle && <p>{subtitle}</p>}</div>{action}</div>{children}</section>;
}
export function Notice({ children, tone = 'warning' }: { children: ReactNode; tone?: 'warning' | 'info' | 'success' }) {
  const Icon = tone === 'success' ? CheckCircle2 : tone === 'info' ? Info : AlertTriangle;
  return <div className={`notice notice-${tone}`}><Icon size={18} aria-hidden /><div>{children}</div></div>;
}
// عداد خفيف؛ القيمة النهائية من الملف وليست رقم أعمال جديدًا.
function Count({ value, decimals }: { value: string | number | undefined; decimals: number }) {
  const reduced = useReducedMotion();
  const [current, setCurrent] = useState(value);
  useEffect(() => {
    const target = Number(value);
    if (reduced || value === '' || value === undefined || !Number.isFinite(target)) { setCurrent(value); return; }
    let frame = 0; const start = performance.now();
    const tick = (time: number) => { const progress = Math.min((time - start) / 600, 1); setCurrent(target * (1 - Math.pow(1 - progress, 3))); if (progress < 1) frame = requestAnimationFrame(tick); };
    frame = requestAnimationFrame(tick); return () => cancelAnimationFrame(frame);
  }, [value, reduced]);
  return <>{format(current, decimals)}</>;
}
export function Kpi({ label, value, unit, note, tone = 'blue', decimals = 2, icon, index = 0 }: { label: string; value: string | number | undefined; unit?: string; note?: ReactNode; tone?: string; decimals?: number; icon?: ReactNode; index?: number }) {
  const reduced = useReducedMotion();
  return <motion.div initial={reduced ? false : { opacity: 0, y: 8 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: .35, delay: index * .04 }} className={`kpi kpi-${tone}`}><svg className="kpi-wave" viewBox="0 0 400 90" preserveAspectRatio="none" aria-hidden="true"><path d="M0 58C72 83 116 22 192 48C264 72 318 82 400 32V90H0Z" fill="currentColor" opacity=".32" /><path d="M0 72C82 37 132 86 211 62C282 40 336 62 400 50V90H0Z" fill="currentColor" opacity=".2" /></svg><div className="kpi-label">{label}<span className="kpi-icon">{icon}</span></div><div className="kpi-number"><bdi><Count value={value} decimals={decimals} /></bdi>{unit && <span>{unit}</span>}</div><div className="kpi-note">{note ?? 'للفترة الكاملة'}</div></motion.div>;
}
export function ScopeToggle({ value, onChange }: { value: boolean; onChange: (v: boolean) => void }) {
  return <label className="scope-toggle"><input type="checkbox" checked={value} onChange={e => onChange(e.target.checked)} /><span className="toggle-track" /><span>استبعاد التجريبيين والأسماء الفارغة</span></label>;
}
export function Select({ label, value, onChange, items }: { label: string; value: string; onChange: (s: string) => void; items: { value: string; label: string }[] }) {
  return <label className="filter-select"><span>{label}</span><select aria-label={label} value={value} onChange={e => onChange(e.target.value)}>{items.map(item => <option key={item.value} value={item.value}>{item.label}</option>)}</select></label>;
}
export function Segments({ label, value, onChange, items }: { label: string; value: string; onChange: (s: string) => void; items: { value: string; label: string }[] }) {
  return <div className="segments" aria-label={label}>{items.map(item => <Button key={item.value} variant="ghost" className={value === item.value ? 'segment-active' : ''} aria-pressed={value === item.value} onClick={() => onChange(item.value)}>{item.label}</Button>)}</div>;
}
export function LoadState({ loading, error, children }: { loading: boolean; error: string | undefined; children: ReactNode }) {
  if (error) return <Notice>{error}</Notice>;
  if (loading) return <div className="loading" role="status"><LoaderCircle className="spin" /><span>جاري قراءة البيانات…</span><div className="skeleton-grid">{[0, 1, 2, 3].map(n => <div key={n} />)}</div></div>;
  return <>{children}</>;
}
export type Column = { key: string; label: string; kind?: 'money' | 'number' | 'percent'; render?: (row: Row) => ReactNode };
export function DataTable({ rows, columns, name, searchKeys = [], onSelect, note }: { rows: Row[]; columns: Column[]; name: string; searchKeys?: string[]; onSelect?: (r: Row) => void; note?: ReactNode }) {
  const [search, setSearch] = useState(''); const [page, setPage] = useState(0); const [sort, setSort] = useState(''); const [asc, setAsc] = useState(true);
  const filtered = rows.filter(r => !search || (searchKeys.length ? searchKeys : columns.map(c => c.key)).some(key => (r[key] ?? '').toLowerCase().includes(search.toLowerCase())));
  const sorted = [...filtered].sort((a, b) => { if (!sort) return 0; const va = a[sort] ?? ''; const vb = b[sort] ?? ''; const numeric = va !== '' && vb !== '' && Number.isFinite(Number(va)) && Number.isFinite(Number(vb)); return (numeric ? Number(va) - Number(vb) : va.localeCompare(vb, 'ar')) * (asc ? 1 : -1); });
  const pages = Math.max(1, Math.ceil(sorted.length / 20)); const current = Math.min(page, pages - 1);
  const missing = rows[0] ? columns.filter(c => !(c.key in (rows[0] ?? {}))) : [];
  return <div className="table-block"><div className="table-toolbar"><label className="search-field"><Search size={16} /><input aria-label={`بحث ${name}`} placeholder="بحث في السجلات…" value={search} onChange={e => { setSearch(e.target.value); setPage(0); }} /></label><span className="record-count">{format(filtered.length)} سجل</span><Button variant="outline" onClick={() => exportCsv(filtered, name)}><Download size={15} />تصدير CSV</Button></div>{note && <div className="table-note">{note}</div>}{missing.length > 0 && <Notice>أعمدة غير متاحة: {missing.map(c => c.label).join('، ')}</Notice>}<div className="table-scroll"><table><thead><tr>{columns.map(c => <th key={c.key}><Button variant="ghost" onClick={() => { setSort(c.key); setAsc(sort === c.key ? !asc : true); }}>{c.label}<ArrowUpDown size={12} /></Button></th>)}{onSelect && <th>التفاصيل</th>}</tr></thead><tbody>{sorted.slice(current * 20, current * 20 + 20).map((r, i) => <tr key={`${current}-${i}`}>{columns.map(c => <td key={c.key}>{c.render ? c.render(r) : c.kind === 'money' ? <bdi>{money(r[c.key])}</bdi> : c.kind === 'number' ? <bdi>{format(r[c.key])}</bdi> : c.kind === 'percent' ? <bdi>{format(r[c.key], 2)}{r[c.key] ? '%' : ''}</bdi> : r[c.key] || 'غير متاح'}</td>)}{onSelect && <td><Button variant="ghost" aria-label={`عرض تفاصيل السجل ${i + 1}`} onClick={() => onSelect(r)}><ChevronLeft size={16} /></Button></td>}</tr>)}</tbody></table>{!filtered.length && <div className="empty-state">لا توجد سجلات مطابقة للفلاتر.</div>}</div><div className="pagination"><span>صفحة {current + 1} من {pages}</span><Button variant="outline" size="icon" aria-label="الصفحة السابقة" disabled={current === 0} onClick={() => setPage(current - 1)}><ChevronRight size={16} /></Button><Button variant="outline" size="icon" aria-label="الصفحة التالية" disabled={current === pages - 1} onClick={() => setPage(current + 1)}><ChevronLeft size={16} /></Button></div></div>;
}
export function Detail({ title, row, onClose, labels = {}, children }: { title: string; row: Row | null; onClose: () => void; labels?: Record<string, string>; children?: ReactNode }) {
  if (!row) return null;
  return <DialogPrimitive.Root open={Boolean(row)} onOpenChange={open => { if (!open) onClose(); }}><DialogPrimitive.Portal><DialogPrimitive.Overlay className="drawer-overlay" /><DialogPrimitive.Content className="drawer" aria-describedby={undefined}><div className="drawer-heading"><DialogPrimitive.Title>{title}</DialogPrimitive.Title><Button variant="ghost" size="icon" aria-label="إغلاق التفاصيل" onClick={onClose}><X /></Button></div>{children}<dl>{Object.entries(row).map(([key, value]) => <div key={key}><dt>{labels[key] ?? key}</dt><dd>{value || 'غير متاح'}</dd></div>)}</dl></DialogPrimitive.Content></DialogPrimitive.Portal></DialogPrimitive.Root>;
}
export const cols = (items: [string, string, ('money' | 'number' | 'percent')?][]): Column[] => items.map(([key, label, kind]) => kind ? { key, label, kind } : { key, label });
