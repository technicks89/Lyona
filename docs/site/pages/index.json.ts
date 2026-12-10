// The search index: one entry per heading section, so a result opens where the
// words are.
import { markdownPages as pages } from "../lib/pages";

const ENTITIES: Record<string, string> = { "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": '"', "&#39;": "'", "&#x27;": "'" };
const plain = (html: string) =>
  html
    .replace(/<[^>]+>/g, " ")
    .replace(/&(?:amp|lt|gt|quot|#39|#x27);/g, (e) => ENTITIES[e])
    .replace(/\s+/g, " ")
    .trim();

export async function GET() {
  const entries = [];
  for (const page of pages) {
    const html: string = await page.module.compiledContent();
    for (const part of html.split(/(?=<h[1-6][\s>])/)) {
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
