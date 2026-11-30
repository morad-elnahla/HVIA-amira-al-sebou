# نشر الموقع (Vercel أو Netlify)

الموقع static بالكامل (Vite + React) في فولدر `web/`، بيقرا ملفات CSV الموجودة في `web/public/data/`. مفيش سيرفر ولا قاعدة بيانات ولا أسرار.

## قبل النشر (محليًا)
```bash
cd web
npm install      # Node.js 22.12 أو أحدث
npm test         # 99 فحص (سلامة الـ CSV + الأرقام الأساسية)
npm run build    # الناتج في web/dist
npm run preview  # معاينة النسخة المبنية
```

## Vercel (الأسهل)
1. ارفع المشروع على GitHub.
2. في Vercel: Add New ← Project ← اختار الريبو.
3. اختار أحد الحلّين (الاتنين شغّالين):
   - سيب **Root Directory** فاضي (الملف `vercel.json` في الجذر بيظبط البناء)، أو
   - اختار **Root Directory = `web`** و Framework = Vite.
4. Deploy، وبعدها افتح الصفحات الست وجرّب Refresh جوه أي صفحة.

## Netlify
اربط الريبو؛ الملف `netlify.toml` في الجذر بيظبط `base = web` والبناء والنشر تلقائيًا.

## لو الصفحة بتدّي 404 عند Refresh
تأكد إن إعدادات الـ rewrite موجودة (`vercel.json` أو `web/public/_redirects`).

## تنبيه خصوصية
ملفات الـ CSV بتتنزّل من الموقع المنشور وفيها أسماء عملاء مجهّلة. راجع ده قبل النشر العام.
