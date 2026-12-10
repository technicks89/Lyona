// The search index: one entry per heading section, so a result opens where the
// words are. A Markdown page gives its compiled HTML; an Astro page
// (Development Progress) gives its component's markup, read as text: it is
// static HTML apart from link addresses, which are dropped with the tags.
import { pages, type DocPage } from "../lib/pages";
import developmentProgress from "../components/DevelopmentProgress.astro?raw";

const ENTITIES: Record<string, string> = { "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": '"', "&#39;": "'", "&#x27;": "'" };
const plain = (html: string) =>
  html
    .replace(/<[^>]+>/g, " ")
    .replace(/&(?:amp|lt|gt|quot|#39|#x27);/g, (e) => ENTITIES[e])
    .replace(/\s+/g, " ")
    .trim();

/** An Astro component's markup: after its front matter, before its styles. */
const markup = (source: string) => source.replace(/^---\n[\s\S]*?\n---\n/, "").replace(/<style[\s\S]*$/, "");

const astroSources: Record<string, string> = { "development-progress": markup(developmentProgress) };

async function html(page: DocPage): Promise<string> {
  if (page.module) return page.module.compiledContent();
  const source = astroSources[page.slug];
  if (source === undefined) throw new Error(`index.json.ts has no text for ${page.slug}.html`);
  return source;
}

export async function GET() {
  const entries = [];
  for (const page of pages) {
    for (const part of (await html(page)).split(/(?=<h[1-6][\s>])/)) {
      const m = /^<h([1-6])([^>]*)>([\s\S]*?)<\/h[1-6]>/.exec(part);
      const id = m ? /\bid="([^"]+)"/.exec(m[2])?.[1] : undefined;
      const heading = m ? plain(m[3]) : "";
      const text = plain(part);
      if (!text) continue;
      // The whole section, so every word in it can be found; the page shows
      // only a snippet around the match.
      const url = id && m?.[1] !== "1" ? `${page.href}#${id}` : page.href;
      entries.push({ page: page.title, heading, url, text });
    }
  }
  return new Response(JSON.stringify(entries), { headers: { "Content-Type": "application/json" } });
}
