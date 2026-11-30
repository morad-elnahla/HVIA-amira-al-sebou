import { createFileRoute } from "@tanstack/react-router";
import { Quality } from "@/features/quality";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/quality")({ head: () => pageMeta("جودة البيانات", "نتائج فحوصات مطابقة المبيعات والعملاء والخزنة والتوقعات وحدود الجودة."), component: Quality });
