// The documentation site (#558), built with Astro like dwm-titus's.
// The pages stay in docs/src (other files and the shell link to them there), in
// the order docs/src/SUMMARY.md lists them; Astro's own files are in docs/site.
import { defineConfig, passthroughImageService } from "astro/config";

export default defineConfig({
  site: "https://lyona.technicks89.com",
  srcDir: "./site",
  output: "static",
  // The preview looks like the published site.
  devToolbar: { enabled: false },
  // install.html, keybinds.html: the addresses the site has always had.
  build: { format: "file" },
  // Images are copied as they are; nothing to optimise, and no native module.
  image: { service: passthroughImageService() },
  markdown: {
    // Code colours come from the palette (palette.css), through Shiki's
    // css-variables theme.
    shikiConfig: { theme: "css-variables", wrap: true },
  },
});
