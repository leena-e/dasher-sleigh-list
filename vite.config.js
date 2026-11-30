import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  // Relative asset paths, so the app also works behind a path prefix (e.g. an IDE port preview)
  base: "./",
  plugins: [react()],
  server: { allowedHosts: true },
});
