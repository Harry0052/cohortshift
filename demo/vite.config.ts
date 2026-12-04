import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

// DEMO_PORT keeps parallel local runs apart; the default suits a normal checkout.
const port = Number(process.env.DEMO_PORT ?? 4173);

export default defineConfig({
  base: './', // relative asset paths: the same build works at /cohortshift/ on GitHub Pages and on localhost
  plugins: [react()],
  build: { outDir: 'dist', emptyOutDir: true, sourcemap: true },
  server: { host: '127.0.0.1', port, strictPort: true },
  preview: { host: '127.0.0.1', port, strictPort: true },
  test: { environment: 'jsdom', include: ['src/**/*.test.{ts,tsx}'], setupFiles: ['src/test-setup.ts'] },
});
