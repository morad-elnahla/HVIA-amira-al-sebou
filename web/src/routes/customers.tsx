import { createFileRoute } from "@tanstack/react-router";
import { Customers } from "@/features/customers";
import { pageMeta } from "@/lib/data";
export const Route = createFileRoute("/customers")({ head: () => pageMeta("العملاء والاحتفاظ", "شرائح العملاء وسلوك تكرار الشراء والاحتفاظ الوصفي والإجراءات المقترحة."), component: Customers });
