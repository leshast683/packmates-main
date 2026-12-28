#!/usr/bin/env node
/**
 * Builds the blog's served HTML from the mirror in blog/posts/.
 *
 * blog.html was a single empty <div> plus Soro's embed script. Every post
 * rendered client-side at blog.html?post=<slug>, so the HTML a crawler is
 * served contained no article text, no titles and no links: one thin page,
 * zero posts indexed. This writes a real page per post and a real index,
 * both as static HTML.
 *
 * Re-run it after `node scripts/fetch-blog.js` adds or changes a post.
 * `--check` reports drift without writing, for the same reason
 * build-sitemap and build-locale-pages have one.
 *
 * Asset version stamps are copied from blog.html rather than computed
 * here: stamp-assets.js deliberately ignores absolute paths ("someone
 * else's cache policy"), and these pages sit a directory down so their
 * references have to be absolute. So blog.html stays the one stamped file
 * and these inherit from it — which means stamp-assets runs BEFORE this.
 */

const fs = require('fs');
const path = require('path');

const REPO = path.resolve(__dirname, '..');
const POSTS_DIR = path.join(REPO, 'blog', 'posts');
const OUT_DIR = path.join(REPO, 'blog');
const ORIGIN = 'https://packmatesai.com';
const check = process.argv.includes('--check');

const esc = s => String(s ?? '')
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;');

// ── posts ───────────────────────────────────────────────────────────────

if (!fs.existsSync(POSTS_DIR)) {
  console.error('No blog/posts/ — run `node scripts/fetch-blog.js` first.');
  process.exit(1);
}

const posts = fs.readdirSync(POSTS_DIR)
  .filter(f => f.endsWith('.json'))
  .map(f => JSON.parse(fs.readFileSync(path.join(POSTS_DIR, f), 'utf8')))
  .sort((a, b) => (b.isoDate || '').localeCompare(a.isoDate || ''));

/* A page that ranks for its title and then says nothing is worse than no
   page, so refuse rather than emit a shell. */
const empty = posts.filter(p => !p.content || !String(p.content).trim());
if (empty.length) {
  console.error(`${empty.length} post(s) have no content: ${empty.map(p => p.slug).join(', ')}`);
  process.exit(1);
}

// ── repo-side images dropped into a post body ──────────────────────────

/* blog/posts/*.json is a mirror and fetch-blog.js rewrites it wholesale,
   so an image edited into a body there would disappear on the next sync.
   These are applied at build time instead. */
const INLINE_FILE = path.join(REPO, 'blog', 'inline-images.json');
const inlineImages = fs.existsSync(INLINE_FILE)
  ? JSON.parse(fs.readFileSync(INLINE_FILE, 'utf8')) : {};

/* Two layouts. The default is a block figure, bounded by height so a tall
   photo doesn't eat a screen mid-article. `float-right`/`float-left` sets
   it beside the text at `floatWidth`, which suits a tall image better
   than a wide gap would: the column keeps reading straight down and the
   picture fills space that was going to be margin anyway.
   `maxHeight` overrides the block cap for one image. */
function figure(img) {
  const float = /^float-(left|right)$/.exec(img.layout || '');
  const cls = float ? `pg-inline-figure pg-inline-figure--${float[0]}` : 'pg-inline-figure';
  const style = float
    ? ` style="width:${Number(img.floatWidth) || 300}px"`
    : (img.maxHeight ? ` style="max-height:${Number(img.maxHeight)}px"` : '');
  const attrs = `${img.width ? ` width="${img.width}"` : ''}${img.height ? ` height="${img.height}"` : ''}`;
  // On a float the width belongs to the figure, not the image inside it.
  return float
    ? `<figure class="${cls}"${style}>
  <img src="${esc(img.src)}" alt="${esc(img.alt)}"${attrs} loading="lazy">
</figure>`
    : `<figure class="${cls}">
  <img src="${esc(img.src)}" alt="${esc(img.alt)}"${attrs}${style} loading="lazy">
</figure>`;
}

/** Inserts before an <h2> rather than at a raw character offset, so the
    picture lands between sections instead of splitting a sentence.
    A float goes before a <p> instead — put one before a heading and the
    heading wraps around it, which looks like a mistake. */
function withInlineImage(post) {
  const img = inlineImages[post.slug];
  if (!img) return post.content;

  const isFloat = /^float-(left|right)$/.test(img.layout || '');
  const tag = isFloat ? /<p[ >]/gi : /<h2[ >]/gi;
  const heads = [...post.content.matchAll(tag)].map(m => m.index);
  if (!heads.length) return figure(img) + '\n' + post.content;

  let at;
  const explicit = /^after-h2:(\d+)$/.exec(img.position || '');
  if (explicit) {
    const n = Number(explicit[1]);
    if (n < 1 || n > heads.length) {
      console.error(`${post.slug}: position "${img.position}" but the body has ${heads.length} <h2>.`);
      process.exit(1);
    }
    at = n === heads.length ? post.content.length : heads[n];
  } else {
    // Nearest heading to the half-way point of the body.
    const mid = post.content.length / 2;
    at = heads.reduce((best, i) => Math.abs(i - mid) < Math.abs(best - mid) ? i : best, heads[0]);
  }
  return post.content.slice(0, at) + figure(img) + '\n' + post.content.slice(at);
}

/* A missing slug or a missing file means someone meant to publish an
   image and it silently won't appear — louder than a blank space. */
for (const [slug, img] of Object.entries(inlineImages)) {
  if (slug.startsWith('_')) continue;
  if (!posts.some(p => p.slug === slug)) {
    console.error(`inline-images.json names "${slug}", which is not a post.`);
    process.exit(1);
  }
  const file = path.join(REPO, img.src.replace(/^\//, ''));
  if (!fs.existsSync(file)) {
    console.error(`inline-images.json points at ${img.src}, which does not exist.`);
    process.exit(1);
  }
  /* Alt text is not optional here. These are illustrations carrying real
     content — comparisons, shared lists, who-packs-what — so an empty alt
     would be a lie (it means "decorative, skip me") and a missing one
     leaves a screen reader announcing the filename. The 20-character
     floor is there because "image" and "photo" pass a non-empty check and
     help nobody. */
  const alt = String(img.alt || '').trim();
  if (alt.length < 20) {
    console.error(`inline-images.json: "${slug}" needs alt text describing the image `
      + `(got ${alt ? JSON.stringify(alt) : 'none'}).`);
    process.exit(1);
  }
}

// ── shared chrome, lifted from blog.html so the two can't drift ─────────

const indexSrc = fs.readFileSync(path.join(REPO, 'blog.html'), 'utf8');
function stampedHref(file) {
  const m = indexSrc.match(new RegExp(`${file.replace('.', '\\.')}(\\?v=[0-9a-f]+)?`));
  return '/' + file + (m && m[1] ? m[1] : '');
}
const FONTS_CSS = stampedHref('fonts.css');
const STANDALONE_CSS = stampedHref('standalone.css');
const CONSENT_JS = stampedHref('lib/cookie-consent.js');

const headCommon = `  <meta charset="UTF-8">
  <script src="https://analytics.ahrefs.com/analytics.js" data-key="ZwbceU4znFxojIMuQlrb0Q" async></script>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">
  <script>
    if (window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()) {
      document.querySelector('meta[name="viewport"]').setAttribute('content', 'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover');
    }
  </script>
  <script>
    (function () {
      var on = true;
      try { on = (JSON.parse(localStorage.getItem('pm_profile') || '{}').privacy || {}).analytics ?? true; } catch (e) {}
      if (!on) return;
      window.dataLayer = window.dataLayer || [];
      window.gtag = function () { dataLayer.push(arguments); };
      gtag("js", new Date());
      gtag("consent", "default", {
        analytics_storage: "denied", ad_storage: "denied",
        ad_user_data: "denied", ad_personalization: "denied",
        wait_for_update: 500
      });
      gtag("config", "G-5QYXT3Q3HW");
      var s = document.createElement('script');
      s.async = true;
      s.src = 'https://www.googletagmanager.com/gtag/js?id=G-5QYXT3Q3HW';
      document.head.appendChild(s);
    })();
  </script>
  <script src="${CONSENT_JS}"></script>`;

const headAssets = `  <link rel="icon" type="image/png" href="/img/appIcon.png">
  <link rel="manifest" href="/manifest.json">
  <meta name="theme-color" content="#0d3347">
  <link rel="apple-touch-icon" href="/img/icon-192.png">
  <link rel="stylesheet" href="${FONTS_CSS}">
  <link rel="stylesheet" href="${STANDALONE_CSS}">`;

/* blog.html's own variables and chrome, plus the article typography it
   never needed. Same palette, same header treatment, same footer. */
const POST_CSS = `    :root {
      --teal-1: #082233; --teal-2: #0d3347; --teal-3: #113a58;
      --green: #5f9d30; --green2: #7cc63e;
      --ink: #16222c; --paper: #f6f8f9; --line: #e2e8ec;
    }
    body { font-family: 'Montserrat', sans-serif; background: var(--paper); color: var(--ink); }

    .pg-header {
      background:
        linear-gradient(90deg, rgba(8,34,51,0.90) 0%, rgba(8,34,51,0.66) 46%, rgba(8,34,51,0.20) 80%),
        linear-gradient(180deg, rgba(8,34,51,0.28) 0%, rgba(8,34,51,0.14) 42%, rgba(8,34,51,0.54) 100%),
        url('/img/hero-blog.jpg') center 46%/cover no-repeat;
      color: #fff; padding: 28px 24px 76px; overflow: hidden;
    }
    .pg-header-inner { max-width: 760px; margin: 0 auto; }
    .pg-logo-row { display: flex; align-items: center; gap: 10px; margin-bottom: 40px; }
    .pg-logo-row img { width: 30px; height: 30px; border-radius: 8px; }
    .pg-logo-row a { display: flex; align-items: center; gap: 10px; color: inherit; text-decoration: none; }
    .pg-logo-row span { font-family: 'Blauer Nue', sans-serif; font-weight: 700; font-size: 0.82rem; letter-spacing: 0.1em; text-transform: uppercase; }
    .pg-eyebrow { font-size: 0.62rem; font-weight: 800; letter-spacing: 0.2em; text-transform: uppercase; color: var(--green2); margin-bottom: 14px; }
    .pg-h1 { font-family: 'Blauer Nue', sans-serif; font-weight: 700; font-size: clamp(1.7rem, 3.4vw, 2.4rem); line-height: 1.15; letter-spacing: -0.02em; margin-bottom: 16px; text-wrap: balance; }
    .pg-meta { font-size: 0.78rem; color: rgba(255,255,255,0.72); }
    .pg-meta a { color: rgba(255,255,255,0.72); }

    .pg-body { max-width: 800px; margin: -32px auto 0; padding: 0 24px 80px; }
    .pg-card { background: #fff; border: 1px solid var(--line); border-radius: 16px; padding: 28px 30px 34px; box-shadow: 0 12px 32px rgba(13,51,71,0.08); }

    .pg-figure { margin: 0 0 24px; }
    .pg-figure img { width: 100%; height: auto; border-radius: 12px; display: block; }
    /* Breathes a little more than the hero: it interrupts the text, so it
       needs air above and below rather than sitting flush against a
       paragraph and the heading that follows it.

       Bounded by height, not width. The column is ~690px, so a landscape
       photo fills it and stops; a SQUARE one would be 690px tall and eat
       most of a screen mid-article. Capping the height and centring lets
       either shape sit in the same slot without cropping the picture to
       fit a ratio it wasn't composed for. */
    .pg-inline-figure { margin: 30px 0; }
    .pg-inline-figure img {
      display: block; margin: 0 auto; border-radius: 12px;
      width: auto; height: auto; max-width: 100%; max-height: 560px;
    }
    /* Beside the text instead of interrupting it. The next h2 clears the
       float so a section can never start halfway up the picture, and
       below 620px the column is too narrow to wrap around anything, so it
       goes back to being a normal block. */
    .pg-inline-figure--float-right,
    .pg-inline-figure--float-left { max-width: 46%; margin: 4px 0 16px; }
    .pg-inline-figure--float-right { float: right; margin-left: 24px; }
    .pg-inline-figure--float-left { float: left; margin-right: 24px; }
    .pg-inline-figure--float-right img,
    .pg-inline-figure--float-left img { width: 100%; max-height: none; }
    .pg-article h2 { clear: both; }
    @media (max-width: 620px) {
      .pg-inline-figure--float-right,
      .pg-inline-figure--float-left {
        float: none; width: 100% !important; max-width: 100%; margin: 24px 0;
      }
    }

    .pg-article { font-size: 0.97rem; line-height: 1.75; color: #2a3b47; }
    .pg-article h2 { font-family: 'Blauer Nue', sans-serif; font-weight: 700; font-size: 1.35rem; line-height: 1.25; color: var(--ink); margin: 34px 0 12px; }
    .pg-article h3 { font-family: 'Blauer Nue', sans-serif; font-weight: 700; font-size: 1.08rem; color: var(--ink); margin: 26px 0 10px; }
    .pg-article p { margin: 0 0 16px; }
    .pg-article ul, .pg-article ol { margin: 0 0 16px; padding-left: 22px; }
    .pg-article li { margin-bottom: 8px; }
    .pg-article a { color: var(--green); }
    .pg-article strong { color: var(--ink); }
    .pg-article table { width: 100%; border-collapse: collapse; margin: 0 0 20px; font-size: 0.88rem; }
    .pg-article th, .pg-article td { border: 1px solid var(--line); padding: 9px 11px; text-align: left; vertical-align: top; }
    .pg-article th { background: var(--paper); font-weight: 700; }
    .pg-article table { display: block; overflow-x: auto; }

    .pg-related { margin-top: 36px; padding-top: 26px; border-top: 1px solid var(--line); }
    .pg-related h2 { font-family: 'Blauer Nue', sans-serif; font-weight: 700; font-size: 1.1rem; margin: 0 0 14px; }
    .pg-related ul { list-style: none; margin: 0; padding: 0; }
    .pg-related li { margin-bottom: 10px; }
    .pg-related a { color: var(--teal-3); text-decoration: none; font-weight: 600; font-size: 0.92rem; }
    .pg-related a:hover { text-decoration: underline; }

    .pg-footer { text-align: center; font-size: 0.76rem; color: #8a99a4; margin-top: 40px; }
    .pg-footer a { color: #8a99a4; margin: 0 8px; }`;

const FOOTER = `    <div class="pg-footer">
      <a href="/blog.html">← All posts</a>
      <a href="/welcome.html">Packmates AI</a>
      <a href="/packing-guide.html">Packing Guide</a>
      <a href="/packing-assistant.html">Packing Assistant</a>
    </div>`;

// ── related posts and the one product link ─────────────────────────────

const STOP = new Set(('a an and are as at be best by can do does for from how in is it its of on or '
  + 'the to travel trip tips vs what when why with without your you').split(' '));
const tokens = p => new Set(p.slug.split('-').filter(w => w.length > 2 && !STOP.has(w)));

/** Most shared slug words wins; newest breaks a tie, then slug, so the
    output is the same on every machine and every run. */
function relatedFor(post) {
  const mine = tokens(post);
  return posts
    .filter(p => p.slug !== post.slug)
    .map(p => {
      let score = 0;
      for (const t of tokens(p)) if (mine.has(t)) score++;
      return { p, score };
    })
    .sort((a, b) =>
      b.score - a.score ||
      (b.p.isoDate || '').localeCompare(a.p.isoDate || '') ||
      a.p.slug.localeCompare(b.p.slug))
    .slice(0, 3)
    .map(x => x.p);
}

const DESTINATIONS = fs.readdirSync(REPO)
  .filter(f => /-packing-list\.html$/.test(f))
  .map(f => f.replace(/-packing-list\.html$/, ''))
  /* Longest first: "south-korea" must win over "korea" would-be prefixes,
     and "new-york" over "york". */
  .sort((a, b) => b.length - a.length);

const PRODUCT_LABEL = {
  'shared-packing-list-app.html': 'Shared packing lists for group trips',
  'packing-guide.html': 'The complete packing guide',
  'packing-assistant.html': 'Try the AI packing assistant',
};

/** One contextual product link per post, chosen from the post's own words
    so it is relevant rather than boilerplate. */
function productLinkFor(post) {
  const hay = `${post.slug} ${post.title}`.toLowerCase();
  const dest = DESTINATIONS.find(d => hay.includes(d.replace(/-/g, ' ')) || hay.includes(d));
  if (dest) {
    const file = `${dest}-packing-list.html`;
    const name = dest.replace(/-/g, ' ').replace(/\b\w/g, c => c.toUpperCase());
    return { href: `/${file}`, label: `${name} packing list` };
  }
  if (/\b(group|friends?|couples?|family|share[ds]?|sharing|together|roommate)\b/.test(hay)) {
    const f = 'shared-packing-list-app.html';
    return { href: `/${f}`, label: PRODUCT_LABEL[f] };
  }
  if (/\b(guide|checklist|how-to|essentials|what-to-pack)\b/.test(hay)) {
    const f = 'packing-guide.html';
    return { href: `/${f}`, label: PRODUCT_LABEL[f] };
  }
  const f = 'packing-assistant.html';
  return { href: `/${f}`, label: PRODUCT_LABEL[f] };
}

// ── page template ───────────────────────────────────────────────────────

/* Google truncates around 60 characters. The suffix earns its place by
   making every title unique and branded, but not at the cost of cutting
   the headline itself — so it degrades instead of overflowing. */
function pageTitle(title) {
  for (const suffix of [' | Packmates AI Blog', ' | Packmates AI']) {
    if ((title + suffix).length <= 60) return title + suffix;
  }
  return title;
}

const fmtDate = iso => new Date(iso).toLocaleDateString('en-US',
  { year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' });

function postPage(post) {
  const url = `${ORIGIN}/blog/${post.slug}.html`;
  const related = relatedFor(post);
  const product = productLinkFor(post);
  const day = (post.isoDate || '').slice(0, 10);

  const jsonLd = {
    '@context': 'https://schema.org',
    '@type': 'BlogPosting',
    headline: post.title,
    description: post.excerpt,
    datePublished: post.isoDate,
    dateModified: post.isoDate,
    image: post.image || `${ORIGIN}/img/og-share.png`,
    author: { '@type': 'Organization', name: 'Packmates AI', url: `${ORIGIN}/` },
    publisher: {
      '@type': 'Organization', name: 'Packmates AI',
      logo: { '@type': 'ImageObject', url: `${ORIGIN}/img/appIcon.png` },
    },
    mainEntityOfPage: { '@type': 'WebPage', '@id': url },
    isPartOf: { '@type': 'Blog', name: 'Packmates AI Blog', '@id': `${ORIGIN}/blog.html` },
  };

  return `<!DOCTYPE html>
<html lang="en">
<head>
${headCommon}
  <title>${esc(pageTitle(post.title))}</title>
  <meta name="description" content="${esc(post.excerpt)}">
  <meta property="og:type" content="article">
  <meta property="og:title" content="${esc(post.title)}">
  <meta property="og:description" content="${esc(post.excerpt)}">
  <meta property="og:url" content="${url}">
  <meta property="og:image" content="${esc(post.image || `${ORIGIN}/img/og-share.png`)}">
  <meta property="article:published_time" content="${esc(post.isoDate)}">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="canonical" href="${url}">
${headAssets}
  <style>
${POST_CSS}
  </style>
  <script type="application/ld+json">
${JSON.stringify(jsonLd, null, 2)}
  </script>
</head>
<body>

  <header class="pg-header">
    <div class="pg-header-inner">
      <div class="pg-logo-row">
        <a href="/welcome.html">
          <img src="/img/appIcon.png" alt="Packmates AI">
          <span>Packmates AI</span>
        </a>
      </div>
      <div class="pg-eyebrow"><a href="/blog.html" style="color:inherit;text-decoration:none">Blog</a></div>
      <h1 class="pg-h1">${esc(post.title)}</h1>
      <p class="pg-meta">By Packmates AI · <time datetime="${esc(day)}">${esc(fmtDate(post.isoDate))}</time></p>
    </div>
  </header>

  <main class="pg-body">
    <article class="pg-card">
${post.image ? `      <figure class="pg-figure">
        <img src="${esc(post.image)}" alt="${esc(post.title)}" width="1200" height="630" loading="eager">
      </figure>
` : ''}      <div class="pg-article">
${withInlineImage(post)}
      </div>

      <div class="pg-related">
        <h2>Keep reading</h2>
        <ul>
${related.map(r => `          <li><a href="/blog/${r.slug}.html">${esc(r.title)}</a></li>`).join('\n')}
          <li><a href="${product.href}">${esc(product.label)}</a></li>
        </ul>
      </div>
    </article>

${FOOTER}
  </main>
</body>
</html>
`;
}

// ── index cards, written between markers inside blog.html ───────────────

function indexCards() {
  return posts.map(p => {
    const day = (p.isoDate || '').slice(0, 10);
    return `        <article class="blog-card">
          <a class="blog-card-media" href="/blog/${p.slug}.html" tabindex="-1" aria-hidden="true">
            <img src="${esc(p.image)}" alt="" width="1200" height="630" loading="lazy">
          </a>
          <div class="blog-card-body">
            <time datetime="${esc(day)}">${esc(fmtDate(p.isoDate))}</time>
            <h2><a href="/blog/${p.slug}.html">${esc(p.title)}</a></h2>
            <p>${esc(p.excerpt)}</p>
            <a class="blog-card-more" href="/blog/${p.slug}.html">Read more →</a>
          </div>
        </article>`;
  }).join('\n');
}

const MARKERS = {
  'BLOG-INDEX': () => '\n' + indexCards() + '\n      ',
  // Feeds the ?post=<slug> redirect at the top of blog.html.
  'BLOG-SLUGS': () => '\n' + posts.map(p => `        '${p.slug}'`).join(',\n') + '\n      ',
};

function fillMarkers(src) {
  let out = src;
  for (const [name, render] of Object.entries(MARKERS)) {
    const start = `<!-- ${name}:START (generated by scripts/build-blog.js — do not edit by hand) -->`;
    const end = `<!-- ${name}:END -->`;
    const a = out.indexOf(start);
    const b = out.indexOf(end);
    if (a === -1 || b === -1) {
      console.error(`blog.html is missing the ${name}:START/${name}:END markers.`);
      process.exit(1);
    }
    out = out.slice(0, a + start.length) + render() + out.slice(b);
  }
  return out;
}

// ── write ───────────────────────────────────────────────────────────────

const planned = new Map();
for (const p of posts) planned.set(path.join(OUT_DIR, `${p.slug}.html`), postPage(p));
planned.set(path.join(REPO, 'blog.html'), fillMarkers(indexSrc));

const drift = [];
for (const [file, next] of planned) {
  const prev = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null;
  if (prev !== next) drift.push(path.relative(REPO, file));
}

/* A post deleted from Soro should stop being served, not linger as an
   orphan the sitemap no longer lists. */
const expected = new Set([...posts.map(p => `${p.slug}.html`), 'posts']);
const orphans = fs.existsSync(OUT_DIR)
  ? fs.readdirSync(OUT_DIR).filter(f => f.endsWith('.html') && !expected.has(f))
  : [];

if (check) {
  if (drift.length || orphans.length) {
    console.error('Blog pages are out of date.');
    drift.slice(0, 10).forEach(f => console.error('  stale: ' + f));
    orphans.forEach(f => console.error('  orphan: blog/' + f));
    console.error('Run: node scripts/build-blog.js');
    process.exit(1);
  }
  console.log(`Blog pages are current (${posts.length} posts).`);
  process.exit(0);
}

fs.mkdirSync(OUT_DIR, { recursive: true });
for (const [file, next] of planned) fs.writeFileSync(file, next);
for (const f of orphans) fs.unlinkSync(path.join(OUT_DIR, f));

console.log(`Wrote ${posts.length} post pages + blog.html index.`);
if (orphans.length) console.log(`Removed ${orphans.length} orphan page(s): ${orphans.join(', ')}`);
