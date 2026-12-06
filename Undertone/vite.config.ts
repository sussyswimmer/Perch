import { defineConfig } from "vite";

// Builds the lyric overlay into ../Resources/Lyrics, which build.sh copies into Perch.app.
// Perch serves those files to a web view under a scheme of its own (DesktopLyrics.swift), so every
// path in the page is relative.
export default defineConfig({
  base: "./",
  clearScreen: false,
  define: { __UNDERTONE_VERSION__: JSON.stringify("0.4.0"), __UNDERTONE_BUILD__: JSON.stringify("perch") },
  server: { port: 1420, strictPort: true },
  build: {
    outDir: "../Resources/Lyrics",
    emptyOutDir: true,
    // Perch runs on macOS 14 and later.
    target: "safari17",
    // Never inline fonts as data: URLs. The page's content security policy refuses them.
    assetsInlineLimit: (file: string) => (/\.(woff2?|ttf|otf)$/i.test(file) ? false : undefined),
  },
});
