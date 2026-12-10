// The documentation pages, in the order docs/src/SUMMARY.md lists them, which
// stays the one place the order is written. The sidebar label is the link text
// there; each page's front matter (as on the dwm-titus site) gives its
// description and the small label above it. An entry that names an .html page
// (./development-progress.html) is an Astro page in site/pages instead of a
// Markdown page; it has no module, and builds its own body.
import summary from "../../src/SUMMARY.md?raw";

const modules: Record<string, any> = import.meta.glob(["../../src/*.md", "!../../src/SUMMARY.md"], { eager: true });

export interface DocPage {
  slug: string;
  title: string;
  number: string;
  href: string;
  eyebrow: string;
  description: string;
  /** The Markdown module; undefined for an Astro page. */
  module: any;
}

const astroPages = import.meta.glob("../pages/*.astro");

export const pages: DocPage[] = [...summary.matchAll(/\[([^\]]+)\]\(\.\/([A-Za-z0-9_-]+)\.(md|html)\)/g)].map((m, i) => {
  const [, title, slug, kind] = m;
  const module = kind === "md" ? modules[`../../src/${slug}.md`] : undefined;
  if (kind === "md" && !module) throw new Error(`SUMMARY.md lists ${slug}.md, which is not in docs/src`);
  if (kind === "html" && !astroPages[`../pages/${slug}.astro`]) {
    throw new Error(`SUMMARY.md lists ${slug}.html, which is not in docs/site/pages`);
  }
  return {
    slug,
    title,
    number: String(i + 1).padStart(2, "0"),
    href: `/${slug}.html`,
    eyebrow: module?.frontmatter?.eyebrow ?? "Documentation",
    description: module?.frontmatter?.description ?? "",
    module,
  };
});

/** The Markdown pages, which [slug].astro builds. print.astro and index.json.ts
 *  take every page: the Astro ones (Development Progress) give their body
 *  through their component there. */
export const markdownPages = pages.filter((page) => page.module);

export const projectLinks = [
  { href: "https://github.com/technicks89/Lyona", label: "GitHub" },
  { href: "https://github.com/technicks89/Lyona/releases/latest", label: "Latest release" },
  { href: "/print.html", label: "Every page, to print" },
];
