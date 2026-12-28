#!/usr/bin/env node
/**
 * Generate sitemap.xml from what's actually on disk.
 *
 *   node scripts/build-sitemap.js            # rewrite
 *   node scripts/build-sitemap.js --check    # verify it's current
 *
 * WHY
 * The sitemap was hand-maintained and had fallen 15 pages behind: nine
 * destination guides (Amsterdam, Greece, Italy, Mexico, Portugal,
 * Singapore, South Korea, Spain, Vietnam) and the six new de/fr/ja pages
 * were missing entirely, so nothing pointed search engines at them. Every
 * `lastmod` was stale too, which tells a crawler not to bother re-reading
 * a page that has in fact changed.
 *
 * `lastmod` now comes from git — the date of the last commit that touched
 * the file — so it is correct by construction and cannot drift again.
 *
 * WHAT'S IN
 * Public marketing pages, plus privacy/terms/support. The app itself
 * (login, profile, newTrip, tripPreview, packing-list, discover, …) is
 * deliberately excluded: those are behind auth or meaningless without a
 * trip, and robots.txt disallows them.
 *
 * This file and robots.txt have to agree — listing a URL that robots
 * blocks is a contradictory signal that shows up in Search Console as an
 * error. The check below asserts that, so the two can't drift apart.
 */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const REPO = path.resolve(__dirname, '..');
const ORIGIN = 'https://packmatesai.com';
const OUT = path.join(REPO, 'sitemap.xml');
const check = process.argv.includes('--check');

/* Locale groups: every page in a group is an alternate of the others, and
   each entry gets the full xhtml:link set so a crawler can reach any
   translation from any one of them. Mirrors the hreflang block that
   scripts/build-locale-pages.js writes into the pages themselves — the
   two must agree, so the locale list is deliberately the same shape. */
const LOCALES = { es: 'es', uk: 'uk', pt: 'pt-BR', de: 'de', fr: 'fr', ja: 'ja' };
const TRANSLATED = ['packing-assistant', 'packing-list-generator'];

/* changefreq / priority, carried over from the hand-written sitemap so
   this doesn't quietly re-rank the site while fixing its coverage. */
function policy(file) {
  if (file === '') return ['weekly', '1.0'];
  if (file === 'welcome.html') return ['weekly', '0.9'];
  if (file === 'blog.html') return ['weekly', '0.8'];
  if (file === 'travel-app-i-use-before-every-trip.html') return ['monthly', '0.7'];
  /* Legal and support: they need to be crawlable and findable, but they
     are not what anyone should land on from search. */
  if (['privacy.html', 'terms.html', 'support.html'].includes(file)) return ['yearly', '0.3'];
  if (['packing-guide.html', 'packing-assistant.html', 'shared-packing-list-app.html',
       'packing-list-app.html', 'packing-list-generator.html',
       'adaptive-ai-packing-list.html'].includes(file)) return ['monthly', '0.9'];
  return ['monthly', '0.8'];
}

/* Date of the last commit that touched the file. A file that git doesn't
   know about yet (just created, not staged) falls back to its mtime so a
   first run still produces something sane rather than an empty tag. */
function lastmod(file) {
  try {
    const out = execFileSync('git', ['log', '-1', '--format=%cs', '--', file],
                             { cwd: REPO, encoding: 'utf8' }).trim();
    if (out) return out;
  } catch { /* not a repo, or git unavailable */ }
  return fs.statSync(path.join(REPO, file)).mtime.toISOString().slice(0, 10);
}

const all = fs.readdirSync(REPO).filter(f => /\.html$/.test(f));

/* Explicit allow-list rather than a deny-list: a new app page added later
   should NOT silently appear in the sitemap just because nobody thought
   to exclude it. */
const pages = all.filter(f =>
  /-packing-list\.html$/.test(f) ||
  /^packing-(assistant|list-generator)(-[a-z]{2})?\.html$/.test(f) ||
  ['welcome.html', 'signup.html', 'packing-guide.html', 'packing-list-app.html',
   'shared-packing-list-app.html', 'blog.html',
   'travel-app-i-use-before-every-trip.html',
   'privacy.html', 'terms.html', 'support.html'].includes(f)
).sort();

/* Every mirrored post gets its own URL. Read from blog/posts/ rather than
   by globbing blog/*.html so the sitemap and the pages can't disagree:
   both come from the same data, and a post removed upstream drops out of
   both at once. `lastmod` is the real publish date — git's date would be
   the day the mirror was synced, which tells a crawler the whole blog
   changed every time any post did. */
const BLOG_DIR = path.join(REPO, 'blog', 'posts');
const blogPosts = fs.existsSync(BLOG_DIR)
  ? fs.readdirSync(BLOG_DIR).filter(f => f.endsWith('.json'))
      .map(f => JSON.parse(fs.readFileSync(path.join(BLOG_DIR, f), 'utf8')))
      .sort((a, b) => a.slug.localeCompare(b.slug))
  : [];

const entries = [['', ...[]], ...pages.map(p => [p])].map(([f]) => f);

function alternates(file) {
  const base = TRANSLATED.find(b =>
    file === `${b}.html` || new RegExp(`^${b}-[a-z]{2}\\.html$`).test(file));
  if (!base) return [];
  const rows = [`<xhtml:link rel="alternate" hreflang="en" href="${ORIGIN}/${base}.html"/>`];
  for (const [loc, tag] of Object.entries(LOCALES)) {
    rows.push(`<xhtml:link rel="alternate" hreflang="${tag}" href="${ORIGIN}/${base}-${loc}.html"/>`);
  }
  rows.push(`<xhtml:link rel="alternate" hreflang="x-default" href="${ORIGIN}/${base}.html"/>`);
  return rows;
}

const urls = entries.map(file => {
  const [cf, pr] = policy(file);
  const loc = `${ORIGIN}/${file}`;
  const mod = lastmod(file || 'index.html');
  const alts = alternates(file).map(a => `    ${a}`).join('\n');
  return [
    '  <url>',
    `    <loc>${loc}</loc>`,
    alts,
    `    <lastmod>${mod}</lastmod>`,
    `    <changefreq>${cf}</changefreq>`,
    `    <priority>${pr}</priority>`,
    '  </url>',
  ].filter(Boolean).join('\n');
});

/* robots.txt is Disallow-all plus an allow-list, so it is easy to add a
   page here and leave it uncrawlable. Google reports that as an error
   rather than ignoring it, and a sitemap full of blocked URLs devalues
   the ones that aren't, so this refuses to write rather than warn. */
function robotsAllows(urlPath) {
  const rules = fs.readFileSync(path.join(REPO, 'robots.txt'), 'utf8')
    .split('\n').filter(l => /^Allow:/i.test(l)).map(l => l.slice(6).trim());
  return rules.some(rule => {
    const anchored = rule.endsWith('$');
    const body = anchored ? rule.slice(0, -1) : rule;
    const re = new RegExp('^' + body.split('*').map(p =>
      p.replace(/[.+^${}()|[\]\\]/g, '\\$&')).join('.*') + (anchored ? '$' : ''));
    return re.test(urlPath);
  });
}
const blogUrls = blogPosts.map(post => [
  '  <url>',
  `    <loc>${ORIGIN}/blog/${post.slug}.html</loc>`,
  `    <lastmod>${(post.isoDate || '').slice(0, 10)}</lastmod>`,
  '    <changefreq>monthly</changefreq>',
  '    <priority>0.7</priority>',
  '  </url>',
].join('\n'));
urls.push(...blogUrls);

const blocked = [...entries.map(f => '/' + f), ...blogPosts.map(p => `/blog/${p.slug}.html`)]
  .filter(p => !robotsAllows(p));
if (blocked.length) {
  console.error('\nThese would be listed in the sitemap but robots.txt blocks them:');
  blocked.forEach(b => console.error('  ' + b));
  console.error('\nAdd an Allow: line to robots.txt, or drop them from this script.\n');
  process.exit(1);
}

const xml = [
  '<?xml version="1.0" encoding="UTF-8"?>',
  '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"',
  '        xmlns:xhtml="http://www.w3.org/1999/xhtml">',
  ...urls,
  '</urlset>',
  '',
].join('\n');

const current = fs.existsSync(OUT) ? fs.readFileSync(OUT, 'utf8') : null;
const total = entries.length + blogPosts.length;
if (current === xml) { console.log(`sitemap.xml is current (${total} URLs).`); process.exit(0); }
if (check) {
  console.error('\nsitemap.xml is out of date.\nRun: node scripts/build-sitemap.js\n');
  process.exit(1);
}
fs.writeFileSync(OUT, xml);
console.log(`Wrote sitemap.xml — ${total} URLs incl. ${blogPosts.length} blog posts (was ${(current||'').split('<loc>').length - 1}).`);
