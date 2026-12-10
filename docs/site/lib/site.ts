// The page's behaviour: the drawer and the theme button (from the dwm-titus
// layout's script), and lyona's search and copy buttons. Without it the pages
// still read: the colours follow the system and the page list stays in view.

const root = document.documentElement;
const body = document.body;

// ── The drawer on narrow screens ─────────────────────────────────────────
const menuButton = document.querySelector<HTMLButtonElement>("[data-menu-button]");
const menuClose = document.querySelector<HTMLButtonElement>("[data-menu-close]");
const sidebar = document.querySelector<HTMLElement>(".sidebar");
const mobileMenu = window.matchMedia("(max-width: 820px)");

const setMenu = (open: boolean) => {
  const openOnMobile = mobileMenu.matches && open;
  body.dataset.menuOpen = String(openOnMobile);
  menuButton?.setAttribute("aria-expanded", String(openOnMobile));
  menuButton?.setAttribute("aria-label", openOnMobile ? "Close documentation navigation" : "Open documentation navigation");
  sidebar?.toggleAttribute("inert", mobileMenu.matches && !openOnMobile);
  menuClose?.toggleAttribute("hidden", !openOnMobile);
  if (openOnMobile) (sidebar?.querySelector<HTMLElement>('[aria-current="page"]') ?? sidebar?.querySelector<HTMLElement>("a"))?.focus();
};

if (menuButton) menuButton.hidden = false;
menuButton?.addEventListener("click", () => setMenu(body.dataset.menuOpen !== "true"));
menuClose?.addEventListener("click", () => setMenu(false));
mobileMenu.addEventListener("change", () => setMenu(false));
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && body.dataset.menuOpen === "true") {
    setMenu(false);
    menuButton?.focus();
  }
});
setMenu(false);

// ── Light / dark ─────────────────────────────────────────────────────────
const themeButton = document.querySelector<HTMLButtonElement>("[data-theme-button]");
if (themeButton) themeButton.hidden = false;
themeButton?.addEventListener("click", () => {
  const nextTheme = root.dataset.theme === "dark" ? "light" : "dark";
  root.dataset.theme = nextTheme;
  try {
    localStorage.setItem("lyona-docs-theme", nextTheme);
  } catch (_) {}
});

// ── Copy buttons on code blocks ──────────────────────────────────────────
if (navigator.clipboard) {
  document.querySelectorAll<HTMLPreElement>(".doc-content pre").forEach((pre) => {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "copy-button";
    button.textContent = "Copy";
    button.addEventListener("click", () => {
      const code = pre.querySelector("code") ?? pre;
      // A refused copy (no permission, page not focused) says so; the button
      // stays, to try again or select the code by hand.
      const show = (label: string) => {
        button.textContent = label;
        button.dataset.copied = "";
        setTimeout(() => {
          button.textContent = "Copy";
          delete button.dataset.copied;
        }, 1500);
      };
      navigator.clipboard.writeText((code.textContent ?? "").replace(/\n$/, "")).then(
        () => show("Copied"),
        () => show("Copy failed"),
      );
    });
    pre.appendChild(button);
  });
}

// ── Search ───────────────────────────────────────────────────────────────
interface Entry {
  page: string;
  heading: string;
  url: string;
  text: string;
  hay: string;
}

const search = document.querySelector<HTMLElement>("[data-search]");
const input = document.querySelector<HTMLInputElement>("#search-input");
const results = document.querySelector<HTMLOListElement>("#search-results");

if (search && input && results) {
  let index: Entry[] | null = null;
  let selected = -1;
  // Bumped by every query and dismissal: a result that arrives for an older
  // one (the index was still loading) is dropped.
  let generation = 0;

  const load = (): Promise<Entry[]> => {
    if (index) return Promise.resolve(index);
    return fetch("/index.json")
      .then((r) => r.json())
      .then((data: Omit<Entry, "hay">[]) => {
        index = data.map((e) => ({ ...e, hay: `${e.page} ${e.heading} ${e.text}`.toLowerCase() }));
        return index;
      });
  };

  const escape = (s: string) =>
    s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c] as string);

  const snippet = (text: string, words: string[]) => {
    const lower = text.toLowerCase();
    let at = -1;
    for (let i = 0; i < words.length && at < 0; i++) at = lower.indexOf(words[i]);
    const start = Math.max(0, at - 50);
    const shown = (start > 0 ? "…" : "") + text.slice(start, start + 160) + (text.length > start + 160 ? "…" : "");
    // One pass over the plain text, every word at once, escaping matched and
    // unmatched pieces apart: a later word never matches inside an earlier
    // <mark> or an escaped &amp;.
    const marked = words.filter((w) => w.length >= 2).sort((a, b) => b.length - a.length);
    if (!marked.length) return escape(shown);
    const pattern = new RegExp(marked.map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|"), "gi");
    let html = "";
    let last = 0;
    for (const m of shown.matchAll(pattern)) {
      const at = m.index ?? 0;
      html += escape(shown.slice(last, at)) + `<mark>${escape(m[0])}</mark>`;
      last = at + m[0].length;
    }
    return html + escape(shown.slice(last));
  };

  const hide = () => {
    generation++;
    results.hidden = true;
  };

  const run = (query: string) => {
    const words = query.toLowerCase().split(/\s+/).filter(Boolean);
    selected = -1;
    const mine = ++generation;
    if (!words.length) {
      results.hidden = true;
      results.innerHTML = "";
      return;
    }
    load().then(
      (entries) => {
        if (mine !== generation) return;
        const scored: { e: Entry; score: number }[] = [];
        for (const e of entries) {
          let score = 0;
          if (!words.every((w) => e.hay.includes(w))) continue;
          for (const w of words) {
            if (e.heading.toLowerCase().includes(w)) score += 5;
            if (e.page.toLowerCase().includes(w)) score += 2;
            score += 1;
          }
          scored.push({ e, score });
        }
        scored.sort((a, b) => b.score - a.score);
        results.innerHTML = scored.length
          ? scored
              .slice(0, 12)
              .map(({ e }) => {
                const title = e.heading && e.heading !== e.page ? `${e.page} › ${e.heading}` : e.page;
                return `<li><a href="${escape(e.url)}"><span class="search-result-title">${escape(title)}</span><span class="search-result-text">${snippet(e.text, words)}</span></a></li>`;
              })
              .join("")
          : `<li class="search-empty">Nothing matches “${escape(query)}”.</li>`;
        results.hidden = false;
      },
      () => {
        if (mine !== generation) return;
        results.innerHTML = '<li class="search-empty">Search is unavailable right now. Type again to retry.</li>';
        results.hidden = false;
      },
    );
  };

  const links = () => results.querySelectorAll<HTMLAnchorElement>("a");
  const choose = (n: number) => {
    const all = links();
    if (!all.length) return;
    selected = (n + all.length) % all.length;
    all.forEach((a, i) => a.setAttribute("aria-selected", String(i === selected)));
    all[selected].scrollIntoView({ block: "nearest" });
  };

  search.hidden = false;
  input.addEventListener("focus", () => {
    load().catch(() => {});
    // Back in the box after clicking away: show the results for what it says.
    if (input.value.trim() && results.hidden) run(input.value);
  });
  input.addEventListener("input", () => run(input.value));
  input.addEventListener("keydown", (e) => {
    if (e.key === "ArrowDown") {
      e.preventDefault();
      choose(selected + 1);
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      choose(selected < 0 ? -1 : selected - 1);
    } else if (e.key === "Enter") {
      const all = links();
      if (all.length && !results.hidden) {
        e.preventDefault();
        all[selected >= 0 ? selected : 0].click();
      }
    } else if (e.key === "Escape") {
      input.value = "";
      run("");
      input.blur();
    }
  });
  document.addEventListener("click", (e) => {
    if (!search.contains(e.target as Node)) hide();
  });
  document.addEventListener("keydown", (e) => {
    const typing = /^(INPUT|TEXTAREA|SELECT)$/.test((document.activeElement as HTMLElement | null)?.tagName ?? "");
    if (!typing && e.key === "/" && !e.ctrlKey && !e.metaKey && !e.altKey) {
      e.preventDefault();
      if (mobileMenu.matches) setMenu(true);
      input.focus();
    }
  });
}
