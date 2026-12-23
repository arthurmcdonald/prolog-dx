import { defineConfig } from "vite";

const api = process.env.DX_API ?? "http://127.0.0.1:8080";

export default defineConfig({
  server: {
    proxy: {
      "/api": { target: api, changeOrigin: false },
    },
  },
  build: {
    target: "es2022",
    sourcemap: false,
  },
});