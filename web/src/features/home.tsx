import { Link } from '@tanstack/react-router';
import {
  ShoppingBag,
  Banknote,
  Wallet,
  Users,
  ArrowLeft,
  Info,
  CalendarDays,
  ChartNoAxesCombined,
} from 'lucide-react';
import { useData, scopeRows, money } from '@/lib/data';
import { Kpi, Section, Notice, LoadState } from '@/components/dashboard/controls';
import { Chart, Donut } from '@/components/dashboard/charts';
import { Heading, nav, Validated } from '@/components/dashboard/layout';

export function Home() {
  const { data, loading, error } = useData([
    'a1_kpi_summary',
    'a1_trend',
    'a1_payment_methods',
    'app12_reconciliation_checks',
    'app34_reconciliation_checks',
    'app5_reconciliation_checks',
  ]);
  const k = scopeRows(data['a1_kpi_summary'])[0] ?? {};
  const checks = [
    ...data['app12_reconciliation_checks'] ?? [],
    ...data['app34_reconciliation_checks'] ?? [],
    ...data['app5_reconciliation_checks'] ?? [],
  ];
  const passed = checks.filter(row => row['status'] === 'PASS').length;

  return (
    <>
      <Heading
        hero
        title="أميرة السبوع، نظرة أوضح"
        subtitle="المبيعات، العملاء، والخزنة.. كل أرقامك في مكان واحد."
        tag="نظرة عامة"
      >
        <Validated count={`${passed} من ${checks.length} فحص ناجح`} />
      </Heading>
      <LoadState loading={loading} error={error}>
        <div className="insight-band period-summary">
          <span className="period-icon"><CalendarDays size={20} /></span>
          <div>
            <strong>لقطة أداء الفترة</strong>
            <span> · 9 أكتوبر إلى 21 نوفمبر 2026 · 44 يومًا من البيانات</span>
          </div>
          <span className="status-badge neutral">الفترة الكاملة</span>
        </div>
        <div className="kpi-grid">
          <Kpi
            label="المبيعات الصافية"
            value={k['sales_net']}
            unit="ج.م"
            icon={<ShoppingBag size={18} />}
            note={<>بعد الخصم · {money(k['discounts'])} ج.م خصومات</>}
          />
          <Kpi
            label="التحصيلات الفعلية"
            value={k['collections']}
            unit="ج.م"
            tone="green"
            icon={<Banknote size={18} />}
            index={1}
            note={<span className="positive">تم تحصيل {k['collection_rate_pct']}% من المبيعات</span>}
          />
          <Kpi
            label="المتبقي للتحصيل"
            value={k['outstanding']}
            unit="ج.م"
            tone="rose"
            icon={<Wallet size={18} />}
            index={2}
            note="على الفواتير غير الملغاة فقط"
          />
          <Kpi
            label="العملاء النشطون"
            value={k['active_customers']}
            decimals={0}
            unit="عميل"
            tone="peach"
            icon={<Users size={18} />}
            index={3}
            note={`${k['orders']} أوردر خلال الفترة · الهوية برقم العميل`}
          />
        </div>
        <Notice>
          البيانات تغطي 6 أسابيع فقط؛ المرتجعات غير مسجّلة. الربح المعروف لا يمثّل المحل كله، ورصيد الخزنة تقديري بعدة صيغ.
        </Notice>
        <section className="section home-charts">
          <div className="chart-grid">
            <div className="chart-panel">
              <div className="panel-heading">
                <h3><ChartNoAxesCombined size={19} />المبيعات مقابل التحصيلات</h3>
              </div>
              <Chart
                rows={scopeRows(data['a1_trend']).filter(row => row['period_type'] === 'week')}
                x="period_start"
                lines={['sales_net', 'collections']}
                labels={{ sales_net: 'المبيعات الصافية', collections: 'التحصيلات' }}
              />
              <p className="chart-note">المبيعات بتاريخ الفاتورة، والتحصيلات بتاريخ الدفع. الأسبوع الأخير جزئي.</p>
            </div>
            <div className="chart-panel">
              <div className="panel-heading">
                <h3>كيف تم التحصيل؟</h3>
                <Link to="/executive" className="panel-link">التفاصيل<ArrowLeft size={14} /></Link>
              </div>
              <Donut rows={scopeRows(data['a1_payment_methods'])} name="method_ar" value="amount" />
              <p className="chart-note">وسائل الدفع، وليست قنوات البيع.</p>
            </div>
          </div>
        </section>
        <Section title="مساحات التحليل" subtitle="من الصورة الكبيرة إلى التفاصيل التي تحتاج مراجعة">
          <div className="module-grid">
            {nav.slice(1).map(item => (
              <Link to={item.to} className="module-card" key={item.to}>
                <div className="module-icon"><item.icon size={22} /></div>
                <div><h3>{item.label}</h3><p>{item.caption}</p></div>
                <ArrowLeft className="module-arrow" size={17} />
              </Link>
            ))}
          </div>
        </Section>
        <div className="insight-band">
          <Info size={18} />
          <span>الأرقام من ملفات البيانات الأصلية. أي قيمة غير متاحة تظهر كما هي، دون افتراضات أو أرقام بديلة.</span>
        </div>
      </LoadState>
    </>
  );
}
