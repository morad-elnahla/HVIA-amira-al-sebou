import { createFileRoute } from "@tanstack/react-router";
import { Executive } from "@/features/executive";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/executive")({ head: () => pageMeta("مركز القيادة", "أداء المبيعات والتحصيلات والمتبقي والفروع والمندوبين مع حدود البيانات."), component: Executive });
