#!/usr/bin/env python3
"""The documentation site (#558): generated palette, contrast, page order and links.

Runs without Node: the Astro build itself is checked by docs.yaml, and fails on a
link to a page that is not in docs/src (docs/site/lib/html.ts).
"""

import importlib.machinery
import importlib.util
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

import lyona_tmp  # noqa: F401  (workspaces under the test root, not /tmp)

REPO = Path(__file__).resolve().parents[1]
DOCS = REPO / "docs"
SRC = DOCS / "src"
GENERATOR = REPO / "scripts/docs-palette"
PALETTE = DOCS / "site/styles/palette.css"
SITE = DOCS / "site"


def load_generator():
    loader = importlib.machinery.SourceFileLoader("docs_palette", str(GENERATOR))
    spec = importlib.util.spec_from_loader("docs_palette", loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


gen = load_generator()


def variables(css, selector):
    """The --name: value pairs in the block that opens with selector."""
    start = css.index(selector + " {")
    body = css[start : css.index("}", start)]
    return dict(re.findall(r"--([a-z0-9-]+):\s*(#[0-9A-F]{6});", body))


def slugify(heading):
    """GitHub-style heading anchors, as Astro gives headings."""
    text = re.sub(r"<[^>]+>", "", heading)
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = text.replace("`", "").strip().lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors(markdown):
    seen = {}
    out = set()
    in_fence = False
    for line in markdown.splitlines():
        if line.lstrip().startswith(("```", "~~~")):
            in_fence = not in_fence
            continue
        m = None if in_fence else re.match(r"^#{1,6}\s+(.*?)\s*#*\s*$", line)
        if m:
            slug = slugify(m.group(1))
            n = seen.get(slug, 0)
            seen[slug] = n + 1
            out.add(slug if n == 0 else f"{slug}-{n}")
    return out


def summary_pages():
    text = (SRC / "SUMMARY.md").read_text()
    return re.findall(r"\[([^\]]+)\]\(\./([A-Za-z0-9_-]+)\.md\)", text)


class PaletteTests(unittest.TestCase):
    def test_generated_css_is_current(self):
        result = subprocess.run([str(GENERATOR), "--check"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr + " (run make docs-palette)")

    def test_check_notices_a_stale_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "palette.css"
            out.write_text(PALETTE.read_text().replace("--paper:", "--paper-old:", 1))
            result = subprocess.run(
                [str(GENERATOR), "--check", str(REPO / "config/themes.toml"), str(out)],
                capture_output=True, text=True,
            )
            self.assertEqual(result.returncode, 1)
            self.assertIn("out of date", result.stderr)

    def test_modes_are_tokyonight_whatever_the_active_theme(self):
        css = PALETTE.read_text()
        self.assertIn("tokyonight (dark)", css)
        self.assertIn("tokyonight-day (light)", css)
        dark = variables(css, ":root")
        light = variables(css, ':root[data-theme="light"]')
        # Dark mode is near-black, as the dwm-titus site: tokyonight's
        # term_bg (#1A1B26) halfway to black.
        self.assertEqual(dark["paper"], "#0D0E13")
        self.assertEqual(light["paper"], "#E1E2E7")  # tokyonight-day term_bg
        self.assertEqual(dark["accent"], "#7AA2F7")  # selbordercolor
        self.assertEqual(dark["link"], "#7DCFFF")  # term_color6
        self.assertEqual(dark["ink"], "#C0CAF5")  # term_fg
        # Without the script, the light preference gets the light colours.
        self.assertEqual(variables(css, ":root:not([data-theme])"), light)

    def test_text_links_code_and_callouts_meet_wcag_aa(self):
        css = PALETTE.read_text()
        for name, selector in (("dark", ":root"), ("light", ':root[data-theme="light"]')):
            v = variables(css, selector)
            texts = ["ink", "muted", "dim", "accent", "link", "warm"] + [
                k for k in v if k.startswith("astro-code-token") or k == "astro-code-foreground"
            ]
            for bg in ("paper", "panel", "panel-2", "code"):
                for fg in texts:
                    with self.subTest(mode=name, fg=fg, bg=bg):
                        self.assertGreaterEqual(gen.contrast(v[fg], v[bg]), gen.AA)
            with self.subTest(mode=name, pair="accent-fg on accent"):
                self.assertGreaterEqual(gen.contrast(v["accent-fg"], v["accent"]), gen.AA)

    def test_another_active_theme_changes_nothing(self):
        import tomllib

        text = (REPO / "config/themes.toml").read_text()
        data = tomllib.loads(text)
        # Any theme but the active one and the site's own.
        fixture = next(n for n in sorted(data["theme"]) if n not in (data["active"]["theme"], *gen.SITE_THEMES))
        other, count = re.subn(r'(?m)^(\[active\]\s*\ntheme\s*=\s*)"[^"]*"', rf'\1"{fixture}"', text, count=1)
        self.assertEqual(count, 1, "themes.toml has no [active] theme line to change")
        self.assertEqual(tomllib.loads(other)["active"]["theme"], fixture)
        with tempfile.TemporaryDirectory() as tmp:
            themes = Path(tmp) / "themes.toml"
            themes.write_text(other)
            result = subprocess.run([str(GENERATOR), "--check", str(themes), str(PALETTE)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_site_themes_exist_and_pass(self):
        import tomllib

        themes = tomllib.loads((REPO / "config/themes.toml").read_text())["theme"]
        for dark, light in (gen.SITE_THEMES,):
            with self.subTest(dark=dark):
                self.assertIn(dark, themes)
                self.assertIn(light, themes)
                for theme in (dark, light):
                    roles = gen.roles(themes[theme])
                    for key in ("ink", "muted", "dim", "accent", "link", "astro-code-token-comment"):
                        for bg in ("paper", "panel", "panel-2", "code"):
                            self.assertGreaterEqual(gen.contrast(roles[key], roles[bg]), gen.AA, f"{theme} {key} on {bg}")


class PageTests(unittest.TestCase):
    def test_summary_lists_every_page_once(self):
        listed = [slug for _, slug in summary_pages()]
        self.assertEqual(len(listed), len(set(listed)), "a page is listed twice")
        on_disk = sorted(p.stem for p in SRC.glob("*.md") if p.name != "SUMMARY.md")
        self.assertEqual(sorted(listed), on_disk)

    def test_internal_links_and_anchors_resolve(self):
        pages = {p.stem: anchors(p.read_text()) for p in SRC.glob("*.md") if p.name != "SUMMARY.md"}
        link = re.compile(r"\]\(((?:\./)?([A-Za-z0-9_-]+)\.md)?(#[^)\s]+)?\)")
        for path in sorted(SRC.glob("*.md")):
            if path.name == "SUMMARY.md":
                continue
            text = path.read_text()
            for m in link.finditer(text):
                target, slug, anchor = m.group(1), m.group(2), m.group(3)
                if not target and not anchor:
                    continue
                page = slug if target else path.stem
                with self.subTest(file=path.name, link=m.group(0)):
                    self.assertIn(page, pages, "a link to a page that is not in docs/src")
                    if anchor:
                        self.assertIn(anchor[1:], pages[page], "a link to a heading that is not there")

    def test_astro_pages_in_summary_exist(self):
        # An .html entry is a page built by Astro (Development Progress), not
        # a Markdown page: it must be in site/pages, and never also in src.
        text = (SRC / "SUMMARY.md").read_text()
        entries = re.findall(r"\]\(\./([A-Za-z0-9_-]+)\.html\)", text)
        self.assertIn("development-progress", entries)
        for slug in entries:
            with self.subTest(page=slug):
                self.assertTrue((SITE / "pages" / f"{slug}.astro").is_file())
                self.assertFalse((SRC / f"{slug}.md").exists())
        every = re.findall(r"^- \[[^\]]+\]\(\./[A-Za-z0-9_-]+\.(md|html)\)$", text, re.M)
        self.assertEqual(len(every), len([l for l in text.splitlines() if l.startswith("- ")]),
                         "every SUMMARY.md entry is a .md or .html page")

    def test_every_page_has_front_matter(self):
        # As on the dwm-titus site: title, description, the sidebar label and
        # the small label above the page. The label matches SUMMARY.md's link
        # text, which is what the sidebar shows.
        labels = {slug: title for title, slug in summary_pages()}
        for path in sorted(SRC.glob("*.md")):
            if path.name == "SUMMARY.md":
                continue
            with self.subTest(page=path.name):
                text = path.read_text()
                m = re.match(r"---\n(.*?)\n---\n\n# ([^\n]+)\n", text, re.S)
                self.assertIsNotNone(m, "front matter, a blank line, then the # title")
                fields = dict(re.findall(r'^(\w+): "(.*)"$', m.group(1), re.M))
                self.assertEqual(sorted(fields), ["description", "eyebrow", "navLabel", "title"])
                self.assertEqual(fields["title"], m.group(2))
                self.assertEqual(fields["navLabel"], labels[path.stem])
                self.assertTrue(20 <= len(fields["description"]) <= 160, "a description for search results")
        self.assertIn('eyebrow: "Start here"', (SRC / "install.md").read_text())

    def test_images_exist(self):
        for path in SRC.glob("*.md"):
            for src in re.findall(r"!\[[^\]]*\]\(([^)\s]+)", path.read_text()):
                if not src.startswith("http"):
                    with self.subTest(file=path.name, image=src):
                        self.assertTrue((SRC / src).is_file())


class BuildTests(unittest.TestCase):
    def test_no_mdbook_or_hugo_left(self):
        for gone in ("book.toml", "theme", "hugo.toml", "layouts", "assets", "static"):
            with self.subTest(path=gone):
                self.assertFalse((DOCS / gone).exists())
        workflow = (REPO / ".github/workflows/docs.yaml").read_text()
        self.assertNotIn("mdbook", workflow.lower())
        self.assertNotIn("hugo", workflow.lower())
        self.assertIn("make check-docs", workflow)
        self.assertIn("npm --prefix docs ci --ignore-scripts", workflow)
        self.assertIn("npm --prefix docs run build", workflow)
        self.assertIn("path: ./docs/dist", workflow)
        # Only the deploy job gets the Pages and OIDC tokens, and pull
        # requests do not share the deploys' concurrency group.
        top, jobs = workflow.split("\njobs:\n", 1)
        self.assertNotIn("pages: write", top)
        self.assertNotIn("id-token", top)
        build, deploy = jobs.split("\n  deploy:\n", 1)
        self.assertNotIn("id-token", build)
        self.assertIn("pages: write", deploy)
        self.assertIn("id-token: write", deploy)
        self.assertNotIn('group: "pages"', top)
        # Every action pinned to a commit.
        for uses in re.findall(r"uses: (\S+)", workflow):
            with self.subTest(uses=uses):
                self.assertRegex(uses, r"@[0-9a-f]{40}$")

    def test_astro_is_pinned_and_locked(self):
        import json

        package = json.loads((DOCS / "package.json").read_text())
        self.assertEqual(list(package["dependencies"]), ["astro"])
        self.assertRegex(package["dependencies"]["astro"], r"^\d+\.\d+\.\d+$")
        lock = json.loads((DOCS / "package-lock.json").read_text())
        self.assertEqual(lock["packages"]["node_modules/astro"]["version"], package["dependencies"]["astro"])
        for script in package["scripts"].values():
            self.assertIn("ASTRO_TELEMETRY_DISABLED=1", script)

    def test_build_output_stays_out_of_git_and_releases(self):
        ignore = (REPO / ".gitignore").read_text()
        for path in ("/docs/node_modules/", "/docs/dist/", "/docs/.astro/"):
            with self.subTest(path=path):
                self.assertIn(path, ignore.splitlines())

    def test_public_holds_only_what_the_site_publishes(self):
        # Astro publishes everything in docs/public, and a release takes files
        # git does not ignore: output another tool wrote there would ship.
        allowed = re.compile(r"^(CNAME|\.nojekyll|favicon\.(svg|png)|images/[\w.-]+\.(png|jpg|svg|webp))$")
        for path in (DOCS / "public").rglob("*"):
            if path.is_file():
                rel = path.relative_to(DOCS / "public").as_posix()
                with self.subTest(file=rel):
                    self.assertRegex(rel, allowed)

    def test_published_files_and_old_addresses(self):
        config = (DOCS / "astro.config.mjs").read_text()
        self.assertIn('format: "file"', config)  # install.html as before
        self.assertIn('srcDir: "./site"', config)
        self.assertIn('site: "https://lyona.technicks89.com"', config)
        self.assertEqual((DOCS / "public/CNAME").read_text().strip(), "lyona.technicks89.com")
        self.assertTrue((DOCS / "public/.nojekyll").is_file())

    def test_layout_has_the_required_parts(self):
        text = "".join(p.read_text() for p in SITE.rglob("*") if p.is_file())
        for part in ("Skip to content", "Get the latest release", "data-theme-button", "Report an issue",
                     "License", 'rel="prev"', 'rel="next"', "Updated with the current release",
                     "search-input", "print-page", "index.json"):
            with self.subTest(part=part):
                self.assertIn(part, text)

    def test_adapted_files_credit_dwm_titus(self):
        for path in ("styles/global.css", "layouts/DocsLayout.astro", "pages/development-progress.astro",
                     "components/DevelopmentProgress.astro"):
            with self.subTest(path=path):
                self.assertIn("dwm-titus", (SITE / path).read_text())
                self.assertIn("MIT License", (SITE / path).read_text())


if __name__ == "__main__":
    unittest.main()
