#!/usr/bin/env node
/**
 * Mirrors every blog post out of Soro into blog/posts/<slug>.json.
 *
 * blog.html used to be a single empty div plus Soro's embed script, so the
 * served HTML contained no post text, no titles and no links. Google saw
 * one thin page and indexed zero articles. Everything downstream — the
 * static pages, the index, the sitemap — is generated from the files this
 * writes, which makes the repo the source of truth: the blog keeps working,
 * and keeps being indexable, whether or not Soro is up.
 *
 * Two endpoints, both found by reading the embed script:
 *   /api/embed/<token>/articles?page=N  — paginated metadata, no bodies
 *   /api/embed/<token>/articles/<slug>  — one article WITH its content
 *
 * Re-runnable. Writes only when something actually changed, so a sync that
 * finds nothing new leaves the tree clean.
 *
 * Usage: node scripts/fetch-blog.js [--dry-run]
 */

const fs = require('fs');
const path = require('path');

const TOKEN = '9143e79c-3785-4225-8c02-03126ad95f18';
const API = 'https://app.trysoro.com/api/embed/' + TOKEN;
const OUT_DIR = path.join(__dirname, '..', 'blog', 'posts');
const DRY = process.argv.includes('--dry-run');

/** Soro is someone else's server; be unhurried and give up loudly. */
async function getJSON(url, attempt = 1) {
  const res = await fetch(url, { headers: { accept: 'application/json' } });
  if (res.status === 429 || res.status >= 500) {
    if (attempt >= 4) throw new Error(`${url} -> HTTP ${res.status} after ${attempt} attempts`);
    await new Promise(r => setTimeout(r, 1000 * attempt));
    return getJSON(url, attempt + 1);
  }
  if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
  return res.json();
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

async function listAll() {
  const first = await getJSON(`${API}/articles?page=1`);
  const total = first.totalPages || 1;
  const all = [...(first.articles || [])];
  for (let p = 2; p <= total; p++) {
    await sleep(250);
    const page = await getJSON(`${API}/articles?page=${p}`);
    all.push(...(page.articles || []));
  }
  return { all, totalPages: total };
}

(async () => {
  const { all, totalPages } = await listAll();
  console.log(`Soro reports ${totalPages} page(s); ${all.length} articles listed.`);

  const seen = new Set();
  const dupes = [];
  for (const a of all) {
    if (seen.has(a.slug)) dupes.push(a.slug);
    seen.add(a.slug);
  }
  if (dupes.length) console.warn(`  ! duplicate slugs from the API: ${dupes.join(', ')}`);

  if (!DRY) fs.mkdirSync(OUT_DIR, { recursive: true });

  let written = 0, unchanged = 0;
  const missingBody = [];

  for (const stub of all) {
    await sleep(200);
    const res = await getJSON(`${API}/articles/${encodeURIComponent(stub.slug)}`);
    const a = res.article || res;

    /* The whole point of the mirror is the body. A post without one would
       generate a page that ranks for its title and then says nothing, which
       is worse than not generating it — so record it and keep going, and
       the build refuses to run while any remain. */
    if (!a.content || !String(a.content).trim()) {
      missingBody.push(stub.slug);
      continue;
    }

    const post = {
      slug: a.slug,
      title: a.title,
      excerpt: a.excerpt || '',
      date: a.date || '',
      isoDate: a.isoDate || '',
      image: a.image || '',
      content: a.content,
    };
    const file = path.join(OUT_DIR, `${a.slug}.json`);
    const next = JSON.stringify(post, null, 2) + '\n';
    const prev = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null;
    if (prev === next) { unchanged++; continue; }
    if (!DRY) fs.writeFileSync(file, next);
    written++;
  }

  console.log(`${written} written, ${unchanged} unchanged.`);
  if (missingBody.length) {
    console.error(`\n${missingBody.length} article(s) came back with no content:`);
    missingBody.forEach(s => console.error('  ' + s));
    process.exitCode = 1;
  }

  const onDisk = fs.existsSync(OUT_DIR)
    ? fs.readdirSync(OUT_DIR).filter(f => f.endsWith('.json')) : [];
  console.log(`\nSoro total ${all.length} | mirrored on disk ${onDisk.length}`);
  if (onDisk.length !== all.length && !DRY) {
    const extra = onDisk.map(f => f.replace(/\.json$/, '')).filter(s => !seen.has(s));
    if (extra.length) console.warn(`  ! on disk but no longer in Soro: ${extra.join(', ')}`);
  }
})().catch(err => { console.error(err.message); process.exit(1); });
