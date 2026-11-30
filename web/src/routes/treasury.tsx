import { createFileRoute } from "@tanstack/react-router";
import { Treasury } from "@/features/treasury";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/treasury")({ head: () => pageMeta("مطابقة الخزنة", "ثلاث صيغ تقديرية للخزنة وتقارير التحصيلات والاشتباهات للمراجعة."), component: Treasury });
