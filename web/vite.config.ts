import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { tanstackRouter } from '@tanstack/router-plugin/vite';
import { fileURLToPath, URL } from 'node:url';
export default defineConfig({
 base: './',
 plugins: [tanstackRouter({ target: 'react', autoCodeSplitting: true }), react(), tailwindcss()],
 resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
 build: { rollupOptions: { output: { manualChunks(id) { if (id.includes('/d3-') || id.includes('/victory-vendor/')) return 'chart-math'; if (id.includes('/recharts/')) return 'charts'; if (id.includes('/framer-motion/') || id.includes('/motion-')) return 'motion'; if (id.includes('/@tanstack/')) return 'routing'; return undefined; } } } },
});
