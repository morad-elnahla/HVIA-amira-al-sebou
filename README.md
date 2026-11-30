<div align="center">

<img src="https://capsule-render.vercel.app/api?type=waving&height=230&color=0:F472B6,50:60A5FA,100:1E3A8A&text=Amira%20Al%20Sebou&fontColor=FFFFFF&fontSize=54&fontAlignY=38&animation=fadeIn&desc=HVIA%20Task%2004%20%C2%B7%20From%20messy%20data%20to%20trusted%20decisions&descAlignY=60&descSize=17" alt="Amira Al Sebou" width="100%">

<a href="#-run-it"><img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=22&duration=3200&pause=800&color=60A5FA&center=true&vCenter=true&width=720&lines=%F0%9F%A7%B8+Amira+Al+Sebou+%C2%B7+one-command+data+pipeline;Raw+SQL+%E2%86%92+Profile+%E2%86%92+Clean+%E2%86%92+Marts+%E2%86%92+Dashboard;Zero+rows+deleted+%C2%B7+Every+fix+logged;English+%2B+%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9" alt="Typing animation"></a>

**Clean · Connect · Explain · Prove**

A reproducible data-quality and analytics pipeline for a baby-gifts retailer. One command turns a dirty PostgreSQL dump into audited, analysis-ready tables, and feeds a warm Arabic (RTL) dashboard.

<p>
  <img src="https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white" alt="PostgreSQL 16">
  <img src="https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white" alt="Python 3">
  <img src="https://img.shields.io/badge/React-19-61DAFB?logo=react&logoColor=black" alt="React 19">
  <img src="https://img.shields.io/badge/Vite-8-646CFF?logo=vite&logoColor=white" alt="Vite 8">
  <img src="https://img.shields.io/badge/Pipeline%20checks-PASS-2EA44F" alt="Pipeline checks">
  <img src="https://img.shields.io/badge/Web%20tests-99%2F99-2EA44F" alt="Web tests 99/99">
  <img src="https://img.shields.io/badge/UI-AR%20(RTL)-F472B6" alt="Arabic RTL">
  <img src="https://img.shields.io/badge/Data-training%20%26%20anonymized-orange" alt="Training data">
</p>

<table>
  <tr>
    <td align="center"><h3>1</h3>command</td>
    <td align="center"><h3>42</h3>source tables</td>
    <td align="center"><h3>94</h3>issues found</td>
    <td align="center"><h3>0</h3>rows deleted</td>
    <td align="center"><h3>214</h3>cleaning checks</td>
    <td align="center"><h3>142</h3>mart checks</td>
  </tr>
</table>

[🚀 Run it](#-run-it) · [🔁 Pipeline](#-the-pipeline) · [🧼 Data quality](#-data-quality) · [📊 Dashboard](#-dashboard) · [🔢 Key numbers](#-key-numbers) · [🔮 Forecasting](#-forecasting-and-anomalies) · [🌐 Deploy](#-deploy) · [⚠️ Limits](#️-verification--limits)

> [!WARNING]
> **Training dataset.** Customers are anonymized, and prices, costs and treasury amounts are modified. Findings describe this dataset, not the real business.

</div>

---

## 🚀 Run it

```bash
git clone <this-repo> && cd amira-al-sebou
bash run_pipeline.sh          # raw SQL → profile → clean → marts → checks → CSV
bash run_pipeline.sh --web    # same, then installs, tests and builds the dashboard
```

The script installs PostgreSQL and `psycopg2` on Ubuntu/Debian if missing, starts a local server, rebuilds the `amira` database from scratch, and **stops at the first failing check**. If you already have PostgreSQL running, set `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, `PGDATABASE`.

> **Windows:** the dashboard (`cd web && npm install && npm run dev`) runs natively. The full pipeline (`run_pipeline.sh`) needs Git Bash or WSL plus a running PostgreSQL 14+ (set `PGUSER`/`PGPASSWORD` if needed).

Only the dashboard (needs Node.js 22.12+; the CSVs are already committed):

```bash
cd web && npm install && npm run dev     # http://localhost:5173
```

---

## 🔁 The pipeline

```mermaid
flowchart LR
    RAW[(data/raw<br/>original SQL)] --> L[1 · load<br/>schema public]
    L --> P[2 · profile<br/>read-only]
    L --> C[3 · clean<br/>schemas clean + audit]
    C --> M3[4 · marts<br/>App 1 + 2]
    C --> M4[5 · marts<br/>App 3 + 4]
    C --> M5[6 · marts<br/>App 5: SQL + Python]
    M3 --> K{7 · checks<br/>all PASS}
    M4 --> K
    M5 --> K
    K --> E[8 · export<br/>48 CSV files]
    E --> W[🖥️ web dashboard]
    P -.-> RP[reports/profiling]
    C -.-> RC[reports/cleaning]
```

| Step | Folder | Output |
|---|---|---|
| 1-2 · load + profile | `pipeline/01_profile` | 94 issues cataloged → `reports/profiling/` |
| 3 · clean | `pipeline/02_clean` | `clean` + `audit` schemas, Repair Log, lineage → `reports/cleaning/` |
| 4 · App 1 + 2 | `pipeline/03_marts_sales_pricing` | `mart` schema: sales, collections, pricing, profit |
| 5 · App 3 + 4 | `pipeline/04_marts_customers_treasury` | `mart_s4`: RFM, retention, treasury reconciliation |
| 6 · App 5 | `pipeline/05_forecast_anomalies` | `mart_s5`: forecasts, backtest, anomaly alerts |
| 7-8 · checks + export | `pipeline/export_csv.py` | `web/public/data/*.csv` |

Every SQL file starts with a short Arabic comment: what it computes and why.

---

## 🧼 Data quality

**Profile → Diagnose → Repair → Validate → Document.** The original data stays untouched in `public`. All repairs happen in `clean`, flagged with new columns and logged in `audit`.

| Problem found | What was done | Why it matters |
|---|---|---|
| Customers: 335 rows but only **37 unique names**, no valid phone numbers | Not merged by name. Identity is `customers.id`; added `name_normalized`, `phone_is_valid` | Names are anonymized; merging would invent customers |
| Placeholder prices (`-10` in 11 products, `999999.99` in 6) | Set to `NULL`, flagged `price_is_placeholder` | Prevents fake margins |
| **324 invoice items** with no product and zero cost | Flagged `cost_known = false`; no cost invented | Profit is known for only 46.05% of revenue |
| 3 duplicate payments (2,300 EGP) on cancelled invoices | Flagged, excluded via `payments_effective` | Avoids double-counted collections |
| Treasury: three amounts of exactly 1,000,000, four of -250, seven zeros, 66 possible double counts | Flagged only; no amount changed | Cash balance is shown, not asserted |
| Arabic text variants (hamza, ya/alef-maqsura, tatweel, diacritics, spacing) | Normalized into `*_clean`, original kept | Reliable grouping |

Result: **94 issues** (14 High · 33 Medium · 47 Low), **37 repairs logged**, **214 validation checks PASS, 0 FAIL**, 24 issues deliberately left open for a business decision. Details: [`reports/`](reports) · [`docs/DATA_QUALITY_SUMMARY.md`](docs/DATA_QUALITY_SUMMARY.md).

---

## 📊 Dashboard

React app in [`web/`](web). It **does no business calculations**: it only filters and displays what the SQL and Python layers computed.

| Page | Question it answers |
|---|---|
| 🏠 Home | Where do I start? |
| 📈 Executive Command Center | What does the business really earn? |
| 💰 Pricing & Profit Lab | Are prices and costs sensible? |
| 👥 Customer 360 | Who returns, who leaves? |
| 🏦 Treasury Reconciliation | Can we trust the cash balance? |
| 🔮 Forecasting & Anomalies | What is next, and what looks wrong? |
| ✅ Data Quality | Did every check pass? |

Stack: React 19 · Vite 8 · TanStack Router · Tailwind 4 · Recharts · Framer Motion · PapaParse.

---

## 🔢 Key numbers

| Metric | Value | Caveat |
|---|---:|---|
| Net sales | **1,045,974.22 EGP** (396 orders) | Cancelled invoices excluded |
| Collections | **923,747.50 EGP** (88.31%) | Duplicate payments on cancelled invoices excluded |
| Outstanding | **122,226.72 EGP** on 49 invoices | |
| Cost coverage | **46.05%** of revenue | Overall margin is **unknown** |
| Known margin | 35.39% | Only on lines with known cost |
| Customers analysed | 327 (296 bought once, 31 repeat) | 44 days of data |
| Cash position | 3 versions: 3,424,079.92 · 425,079.92 · 310,584.33 | No single trusted balance |
| Refunds | not recorded | The `refunds` table is empty |

More: [`docs/KEY_NUMBERS.md`](docs/KEY_NUMBERS.md) · [`docs/LIMITATIONS_AND_OPEN_QUESTIONS.md`](docs/LIMITATIONS_AND_OPEN_QUESTIONS.md)

---

## 🔮 Forecasting and anomalies

The data spans **44 days** (2026-10-09 to 2026-11-21), so the models are deliberately simple and validated by backtest.

| | Daily sales | Daily orders |
|---|---:|---:|
| Chosen model (lowest MAE) | Weekday mean | Weekday mean |
| WAPE | 60.40% | 41.27% |
| 95% interval coverage in backtest | 14 / 14 | 12 / 14 |

**Accuracy is weak**: use it for direction, not daily planning. **140 anomaly alerts** (10 high · 33 medium · 97 low), each traceable to a source row. They are review flags, not verdicts. Details: [`docs/analysis/`](docs/analysis).

---

## 🧪 Verification & limits

| Check | Where | Result |
|---|---|---|
| Original data fully loaded | `run_pipeline.sh` step 1 | 42 tables, 9,492 rows match the SQL file |
| Cleaning checks | `audit.validation_results` | 214 PASS · 0 FAIL |
| Reconciliation checks | `mart`, `mart_s4`, `mart_s5` | 52 + 53 + 37, all PASS |
| `public`, `clean`, `audit` untouched by marts | row counts + md5 | 91 tables, 0 changes |
| Dashboard data integrity | `cd web && npm test` | 99 / 99 PASS (SHA-256 of all 48 CSVs + key numbers) |
| Pipeline reproducibility | rerun from an empty database | CSVs identical to the committed ones |

Verified on Ubuntu with PostgreSQL 16, Python 3.12 and Node.js 22.

**Not verified:** a live deployment, browser rendering across devices, and the business meaning of open questions (zero-activity days, customer 284 with 28 invoices in 10 days, the 40,000 order, a 750 EGP plastic toy).

> [!IMPORTANT]
> The dashboard CSVs are downloadable by any visitor of the deployed site and contain anonymized customer names. Review privacy before public deployment.

---

## 🌐 Deploy

The dashboard is a static site. Push the repo to GitHub and import it in **Vercel** or **Netlify**; `vercel.json` and `netlify.toml` at the root already point to `web/`. Steps: [`docs/DEPLOY.md`](docs/DEPLOY.md).

## 🗂️ Structure

```text
.
├── run_pipeline.sh         # the whole pipeline, one command
├── requirements.txt        # psycopg2-binary
├── data/raw/               # original SQL dump (pipeline input)
├── pipeline/               # 01_profile · 02_clean · 03/04/05 marts · export_csv.py · lib/
├── reports/                # profiling + cleaning reports (generated by the pipeline)
├── web/                    # React dashboard (+ public/data CSVs, tests/)
├── docs/                   # architecture, numbers, limits, demo script, analysis/
├── vercel.json  netlify.toml
└── README.md
```

---

## 🇸🇦 ملخص بالعربية

<div dir="rtl">

**أميرة السبوع** مشروع هندسة وجودة بيانات وتحليل لمحل هدايا وسبوع وأطفال، ومبني كـ **pipeline واحد بأمر واحد**: `bash run_pipeline.sh`.

- 🔁 الداتا الأصلية (PostgreSQL غير نظيفة) ← فحص ← تنضيف بدون حذف أي صف ← جداول تحليل جاهزة ← فحوصات ← ملفات CSV ← لوحة ويب عربية.
- 🧼 **94 مشكلة** تم اكتشافها وتصليحها في طبقة `clean` منفصلة، وكل تغيير مسجّل في Repair Log، و**214 فحصًا** تعدّت بنجاح.
- 📊 خمسة تطبيقات تحليل: الإدارة، التسعير والأرباح، العملاء (RFM)، مطابقة الخزنة، والتنبؤ وكشف الشذوذ.
- 🤝 صراحة في الأرقام: الربح معروف على 46.05% فقط من الإيراد، والمرتجعات غير مسجلة، ورصيد الخزنة بثلاث صيغ، ودقة التوقع ضعيفة لأن الداتا 44 يومًا فقط.
- 🧪 الـ pipeline بيقف عند أول فحص فاشل، والموقع بيتأكد من سلامة الـ 48 ملف CSV بـ `npm test` (99 فحصًا).

> ⚠️ البيانات تدريبية ومُجهّلة، ولا تمثل المحل الحقيقي.

</div>

---

<div align="center">

**Clean. Connect. Explain. Prove.** · HVIA Task 04 · Amira Al Sebou

<img src="https://capsule-render.vercel.app/api?type=waving&height=120&section=footer&color=0:1E3A8A,50:60A5FA,100:F472B6" width="100%">

</div>
