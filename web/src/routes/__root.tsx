import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { HeadContent, Outlet, createRootRouteWithContext, Link } from '@tanstack/react-router';
import { Layout } from '@/components/dashboard/layout';
export const Route = createRootRouteWithContext<{ queryClient: QueryClient }>()({
 component: Root,
 head: () => ({ meta: [{name:'viewport',content:'width=device-width, initial-scale=1'}] }),
 notFoundComponent: () => <div className="content"><h1>الصفحة غير موجودة</h1><Link to="/">العودة للرئيسية</Link></div>,
});
function Root() {
 const { queryClient } = Route.useRouteContext();
 return <QueryClientProvider client={queryClient}><HeadContent /><Layout><Outlet /></Layout></QueryClientProvider>;
}
