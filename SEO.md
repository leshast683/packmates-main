# Search and AI visibility

How the public entity layer of packmatesai.com is kept consistent. There was
no README in this repo, so this covers only this area rather than pretending
to document the whole project.

## The canonical description

One sentence describes the product, and it is the same sentence everywhere:

> Packmates AI — free smart packing assistant at packmatesai.com that builds
> a packing list from your destination, exact dates, weather forecast and
> activities, with a live-synced shared list and airline bag rules. Web +
> iPhone, in 7 languages (English, Ukrainian, Spanish, Portuguese, German,
> French, Japanese).

It appears as visible copy on `index.html` (via the `dash.aboutBlurb` i18n
key), `welcome.html` and `packing-assistant.html`, as the `description` in
every JSON-LD block, and in `llms.txt`. Change it in one place and it is
wrong in the others — AI assistants reconcile disagreeing pages by picking
one, usually the stalest.

There is an unrelated product called **PackMate** (packmate.app). Consistent
naming, description and `sameAs` links are what keep models from merging the
two; `llms.txt` says so outright.

## Facts that go stale

- **Item count.** `lib/packing-items.js` is the source of truth. As of
  2026-12-28 it holds **296 entries** (225 unique names — the same item
  appears in several categories), so public copy says "290+". Recount before
  changing the number:
  `node -e "const{ITEM_DB}=require('./lib/packing-items.js');console.log(Object.values(ITEM_DB).flat().length)"`
- **Ratings.** No page carries `aggregateRating`. The old hardcoded
  "5.0 from 7 ratings" was already wrong against the App Store and would go
  wrong again. Do not add one back unless it is generated from a real source.
- **Copyright year.** `welcome.html` sets it from `new Date()`; the literal
  in the markup is only the no-JS fallback.

## robots.txt

`Disallow: /` plus an allowlist of public pages. The AI-crawler group
(GPTBot, OAI-SearchBot, ChatGPT-User, ClaudeBot, anthropic-ai,
PerplexityBot, Google-Extended, Bingbot) repeats that allowlist **verbatim**,
because a crawler obeys only the most specific group that names it. The two
lists must stay identical — change one, change the other.

## IndexNow

The key file `03a7590d11a3887269913eb5a663c72e.txt` has been at the site root
since August and is allow-listed in robots.txt. Submitting is manual, and
must happen **after** a deploy — IndexNow fetches each URL to confirm it
changed:

```
vercel --prod --yes          # deploy first
npm run indexnow             # URLs touched by the last commit
node scripts/ping-indexnow.js --all
node scripts/ping-indexnow.js --dry-run /llms.txt
```

Google does not use IndexNow; for Google, the sitemap plus Search Console is
the path.

## Generated files — never hand-edit

- `packing-assistant-*.html`, `packing-list-generator-*.html` →
  `npm run build:locales` (translations live in `lib/locales/*.json`, keyed by
  the **exact English line**, so editing English copy means re-keying them)
- `sitemap.xml` → `npm run build:sitemap`
- asset `?v=` hashes → `node scripts/stamp-assets.js`

Checks: `npm run check:locales`, `npm run check:sitemap`,
`node scripts/stamp-assets.js --check`.
