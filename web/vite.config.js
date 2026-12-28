import preact from "@preact/preset-vite"
import { createHash } from "node:crypto"
import { readdirSync, readFileSync, writeFileSync } from "node:fs"
import { defineConfig } from "vite"

// Writes the service worker last, with the list of every file, so the whole app works offline
const offline = {
  name: "offline",
  apply: "build",
  closeBundle() {
    const files = readdirSync("dist", { recursive: true, withFileTypes: true }).filter((f) => f.isFile())
      .map((f) => `${f.parentPath}/${f.name}`.replace("dist", "")).filter((f) => !["/_headers", "/sw.js"].includes(f)).sort()
    const hash = createHash("sha256")
    for (const f of files) hash.update(f).update(readFileSync(`dist${f}`))
    const list = files.map((f) => (f === "/index.html" ? "/" : f))
    const code = readFileSync("src/sw.js", "utf8")
    hash.update(code)
    writeFileSync("dist/sw.js", code.replace("__VERSION__", hash.digest("hex").slice(0, 12)).replace("__FILES__", JSON.stringify(list)))
  },
}

export default defineConfig({
  plugins: [preact(), offline],
  build: { target: "es2022", assetsInlineLimit: 0, modulePreload: { polyfill: false } },
  // The assistant server on this Mac. Start it with npm run dev in the server folder
  server: { proxy: { "/ask": { target: "http://localhost:8787", changeOrigin: true, headers: { origin: "http://localhost:8787" } } } },
})
