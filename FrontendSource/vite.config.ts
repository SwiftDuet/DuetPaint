import react from "@vitejs/plugin-react"
import { fileURLToPath } from "node:url"
import { defineConfig } from "vite"

const page = (name: string) => fileURLToPath(new URL(`${name}.html`, import.meta.url))

// One page for each window. They share React, so Vite puts it in a chunk of its own.
// The output goes to the folder that the Swift package copies into its resources. Vite doesn't empty it, because
// that would remove its .gitignore: Scripts/BuildFrontend.py does, keeping the .gitignore.
export default defineConfig({
  plugins: [react()],
  base: "./",
  build: {
    outDir: "../Sources/DuetPaint/Frontend",
    emptyOutDir: false,
    rollupOptions: {
      input: {
        document: page("document"),
        tools: page("tools"),
        colors: page("colors"),
        stroke: page("stroke"),
      },
    },
  },
})
