# X Language Official Website (`xlang.loc.cc`)

Static website for the **X Programming Language**, deployed via Cloudflare Workers Static Assets (`wrangler.jsonc`) to the custom domain `https://xlang.loc.cc`.

## Structure

- `wrangler.jsonc` — Cloudflare Workers Static Assets & custom domain configuration (`xlang-loc-cc` -> `xlang.loc.cc`)
- `scripts/generate_api_docs.py` — Pure-stdlib Python generator extracting builtins + all 455 `stdlib/**/*.x` modules into `public/api/data/`
- `scripts/upstream_docs.py` — Automatically enriches X API docs with authentic upstream doc comments from local Go 1.27, Zig 0.17, Rust 1.99, and C23 toolchains via `doc/api-coverage/*.md` (without modifying `stdlib/**/*.x`)
- `scripts/zh_translations.py` — Hand-authored Simplified Chinese module summaries and built-in reference docs emitted as `summary_zh` / `doc_zh` fields
- `scripts/translate_zh_docs.py` — Fetches machine translations for module/symbol docstrings and caches them in `scripts/zh_docs.json` (code spans are protected and restored)
- `scripts/zh_docs.json` — Cached Simplified Chinese translations keyed by source-text hash, applied offline by the generator
- `public/index.html` — Official homepage
- `public/tour/index.html` — Language Tour & 45-Keyword Reference
- `public/docs/index.html` — Documentation Hub (Compiler, CLI, Stdlib, Bootstrap, Formal Verification)
- `public/api/index.html` — Interactive searchable API Reference portal (builtins + 455 stdlib modules)
- `public/api/data/` — Generated `modules.json`, `search.json`, and `m/<module>.json`
- `public/404.html` — Custom 404 page
- `public/assets/style.css` — Shared design system (dark/light themes, responsive grid, API portal styles, X syntax highlighting)
- `public/assets/app.js` — System-language auto-detection (ZH/EN, with explicit toggle override remembered in `localStorage`), theme toggle, code tabs, copy buttons, stdlib filter
- `public/assets/api.js` — Interactive bilingual API browser (localized UI, category labels, module summaries and built-in docs), global symbol search, signature highlighting, deep links
- `public/favicon.svg` — Geometric X logo mark
- `public/_headers` — Security and cache-control headers
- `public/robots.txt`, `public/sitemap.xml` — Search engine metadata

## Regenerate API Docs

Whenever `stdlib/**/*.x` or compiler builtins change, run from the repository root:

```bash
python website/scripts/generate_api_docs.py
```

## Local Preview

```bash
cd website
npx wrangler dev
```

## Dry-Run & Deploy

```bash
cd website
npx wrangler deploy --dry-run
npx wrangler deploy
```

Zero external CDN dependencies or JS build step required.

## Language Behavior

On first visit the site follows the browser / operating-system language: any `zh*` locale selects Chinese, otherwise English. The header toggle overrides the choice and is remembered in `xlang-lang-pref`; clearing that key restores automatic system-language tracking. Navigation, filters, module summaries, categories, module descriptions, and all documented symbols are bilingual; the Chinese symbol/module descriptions are cached machine translations (`zh_docs.json`) while inline code spans are preserved verbatim. English mode keeps the authoritative upstream Go/Rust/Zig/C23 docstrings.

To refresh Chinese doc translations after changing stdlib or upstream docs:

```bash
python website/scripts/translate_zh_docs.py
python website/scripts/generate_api_docs.py
```
