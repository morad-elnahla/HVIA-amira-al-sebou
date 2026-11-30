import { createFileRoute } from "@tanstack/react-router";
import { Home } from "@/features/home";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/")({
  head: () => pageMeta("نظرة عامة", "ملخص المبيعات والتحصيلات والعملاء لأميرة السبوع من ملفات البيانات الأصلية."),
  component: Home,
});
