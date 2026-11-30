import { useState, type ReactNode } from 'react';
import { Link, useLocation } from '@tanstack/react-router';
import {
  Gift,
  LayoutDashboard,
  ChartNoAxesCombined,
  Tags,
  Users,
  Wallet,
  TrendingUp,
  ShieldCheck,
  CalendarDays,
  ChevronLeft,
  Menu,
  CheckCircle2,
  X,
  RefreshCw,
  Info,
} from 'lucide-react';
import { Button } from '@/components/ui/button';

export const nav = [
  { to: '/', label: 'نظرة عامة', caption: 'ملخص أداء أميرة السبوع', icon: LayoutDashboard },
  { to: '/executive', label: 'مركز القيادة', caption: 'المبيعات والتحصيلات', icon: ChartNoAxesCombined },
  { to: '/pricing', label: 'التسعير والربحية', caption: 'الأسعار والتكلفة والهوامش', icon: Tags },
  { to: '/customers', label: 'العملاء والاحتفاظ', caption: 'شرائح العملاء وسلوك الشراء', icon: Users },
  { to: '/treasury', label: 'مطابقة الخزنة', caption: 'التحصيلات ومراجعة الفروقات', icon: Wallet },
  { to: '/forecast', label: 'التوقعات والتنبيهات', caption: 'الطلب المتوقع وقائمة المراجعة', icon: TrendingUp },
  { to: '/quality', label: 'جودة البيانات', caption: 'نتائج الفحوصات والمطابقة', icon: ShieldCheck },
] as const;

export function Layout({ children }: { children: ReactNode }) {
  const [open, setOpen] = useState(false);
  const path = useLocation({ select: state => state.pathname });
  const current = nav.find(item => item.to === path);

  return (
    <div className="app-shell">
      {open && <div className="mobile-scrim" onClick={() => setOpen(false)} />}
      <aside className={`sidebar ${open ? 'is-open' : ''}`}>
        <Link to="/" className="brand" onClick={() => setOpen(false)}>
          <div className="brand-mark"><Gift /></div>
          <div>
            <h2>أميرة السبوع</h2>
            <p>كل فرحة.. لها حكاية</p>
          </div>
        </Link>
        <div className="nav-caption">مساحة العمل</div>
        <nav className="nav-list" aria-label="القائمة الرئيسية">
          {nav.map(item => (
            <Link key={item.to} to={item.to} className="nav-link" onClick={() => setOpen(false)}>
              <item.icon />
              <span>{item.label}</span>
              {path === item.to && <span className="nav-dot" />}
            </Link>
          ))}
        </nav>
        <div className="sidebar-bottom">
          <div className="data-status">
            <strong><ShieldCheck size={16} />بيانات موثّقة وقابلة للتتبع</strong>
            <span>الفترة: 9 أكتوبر – 21 نوفمبر 2026</span>
          </div>
          <div className="sidebar-footer">
            <div className="profile-mark"><Info size={17} /></div>
            <div>
              <strong>أميرة السبوع</strong>
              <small>مساحة التحليل · HVIA Task 04</small>
            </div>
          </div>
        </div>
      </aside>
      <div className="workspace">
        <header className="topbar">
          <div className="breadcrumb">
            <Button
              variant="ghost"
              size="icon"
              className="menu-button"
              aria-label={open ? 'إغلاق القائمة' : 'فتح القائمة'}
              onClick={() => setOpen(!open)}
            >
              {open ? <X size={19} /> : <Menu size={19} />}
            </Button>
            <span>مساحة العمل</span>
            <ChevronLeft size={13} />
            <span>{current?.label ?? 'أميرة السبوع'}</span>
          </div>
          <div className="top-actions">
            <span className="update-label"><RefreshCw size={14} />تحديثات أخيرة الأسبوع</span>
            <div className="period-pill">
              <CalendarDays size={15} />
              <bdi>09 أكتوبر — 21 نوفمبر 2026</bdi>
            </div>
          </div>
        </header>
        <main className="content">
          {children}
          <footer className="footer">
            <span>أميرة السبوع · هدايا وسبوع وأطفال</span>
            <span>HVIA Task 04 · آخر تاريخ في البيانات: 21 نوفمبر 2026</span>
          </footer>
        </main>
      </div>
    </div>
  );
}

export function Heading({
  title,
  subtitle,
  tag,
  children,
  hero = false,
}: {
  title: string;
  subtitle: string;
  tag?: string;
  children?: ReactNode;
  hero?: boolean;
}) {
  return (
    <div className={`page-heading ${hero ? 'page-heading-hero' : ''}`}>
      {hero && (
        <div className="heading-decoration" aria-hidden="true">
          <svg viewBox="0 0 230 160" fill="none">
            <path d="M22 158C40 117 62 81 103 35" stroke="currentColor" strokeWidth="2" />
            <path d="M55 110C28 106 20 88 20 70C43 73 58 85 55 110Z" fill="currentColor" />
            <path d="M70 88C64 59 76 42 92 31C99 54 92 76 70 88Z" fill="currentColor" />
            <path d="M42 132C19 135 7 124 1 109C22 103 39 111 42 132Z" fill="currentColor" />
            <path d="M87 65C91 38 108 23 126 18C126 43 111 61 87 65Z" fill="currentColor" />
            <path d="M61 101C82 90 101 94 114 105C96 119 76 116 61 101Z" fill="currentColor" />
            <path d="M34 143C55 132 74 136 86 148C67 159 49 157 34 143Z" fill="currentColor" />
          </svg>
        </div>
      )}
      <div className="heading-copy">
        {tag && (
          <div className="page-eyebrow">
            {hero && <ChartNoAxesCombined size={16} />}
            <span>{tag}</span>
          </div>
        )}
        <h1>{title}</h1>
        <p>{subtitle}</p>
      </div>
      <div className="page-tools">{children}</div>
    </div>
  );
}

export function Validated({ count }: { count: string }) {
  return <span className="status-badge"><CheckCircle2 size={13} />{count}</span>;
}
