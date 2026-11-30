import { createFileRoute } from "@tanstack/react-router";
import { Forecast } from "@/features/forecast";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/forecast")({ head: () => pageMeta("التوقعات والتنبيهات", "توقع الطلب لأربعة عشر يومًا مع نطاق عدم اليقين وتنبيهات المراجعة."), component: Forecast });
