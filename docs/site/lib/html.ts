// A page's HTML for the site. The pages link to each other as files
// (./updating.md#rolling-back), which works on GitHub; here those become page
// addresses (/updating.html#rolling-back). A link to a page that is not in
// docs/src fails the build.
import { markdownPages as pages, type DocPage } from "./pages";

const known = new Set(pages.map((p) => p.slug));

export async function pageHtml(page: DocPage): Promise<string> {
  const html: string = await page.module.compiledContent();
  return html.replace(/href="(?:\.\/)?([A-Za-z0-9_-]+)\.md(#[^"]*)?"/g, (_, slug: string, anchor = "") => {
    if (!known.has(slug)) throw new Error(`docs/src/${page.slug}.md: a link to ${slug}.md, which is not in docs/src`);
    return `href="/${slug}.html${anchor}"`;
  });
}
