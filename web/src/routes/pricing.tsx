import { createFileRoute } from "@tanstack/react-router";
import { Pricing } from "@/features/pricing";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/pricing")({ head: () => pageMeta("التسعير والربحية", "تحليل الأسعار والتكلفة والهوامش والسيناريوهات الجاهزة لأميرة السبوع."), component: Pricing });
