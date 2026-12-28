#!/usr/bin/env node
/**
 * Tells IndexNow (Bing, Yandex, Seznam, Naver) which URLs just changed, so
 * they re-crawl in minutes instead of whenever they next get round to it.
 *
 * The key half of this was already done and had been sitting unused: the
 * key file 03a7590d11a3887269913eb5a663c72e.txt has been at the site root
 * since August, and robots.txt already allows it. Nothing ever submitted
 * anything to it.
 *
 * Usage:
 *   node scripts/ping-indexnow.js                 # URLs touched by the last commit
 *   node scripts/ping-indexnow.js --all           # every URL in sitemap.xml
 *   node scripts/ping-indexnow.js /llms.txt /welcome.html
 *   node scripts/ping-indexnow.js --dry-run       # print the payload, send nothing
 *
 * Run it AFTER a deploy — IndexNow fetches each URL to confirm it changed,
 * so submitting before the new content is live just wastes the ping.
 */
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

const ROOT = path.join(__dirname, '..');
const HOST = 'packmatesai.com';
const KEY = '03a7590d11a3887269913eb5a663c72e';
const KEY_FILE = `${KEY}.txt`;
const ENDPOINT = 'https://api.indexnow.org/indexnow';

function sitemapURLs() {
  const xml = fs.readFileSync(path.join(ROOT, 'sitemap.xml'), 'utf8');
  return [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
}

/* Only pages that are actually in the sitemap get submitted. A changed
   file that isn't a public page (a script, a locale map, the native app)
   has no URL to submit, and submitting one that 404s is how a host gets
   its key rate-limited. */
function changedURLs() {
  const known = new Set(sitemapURLs());
  const files = execSync('git diff --name-only HEAD~1 HEAD', { cwd: ROOT, encoding: 'utf8' })
    .split('\n')
    .map((f) => f.trim())
    .filter(Boolean);
  const urls = new Set();
  for (const f of files) {
    if (!f.endsWith('.html') && !f.endsWith('.txt')) continue;
    /* No path filter. There used to be a `f.includes('/')` skip here —
       "root-level public pages only" — which was true of every public page
       until the blog got its own directory, and then quietly dropped all
       73 posts from the first submission that should have carried them.
       The sitemap membership check below is the real guard anyway: a file
       that isn't a public page isn't in the sitemap, so it can't be
       submitted whatever directory it lives in. */
    for (const candidate of [`https://${HOST}/${f}`, f === 'index.html' ? `https://${HOST}/` : null]) {
      if (candidate && known.has(candidate)) urls.add(candidate);
    }
    if (f === 'llms.txt') urls.add(`https://${HOST}/llms.txt`);
  }
  return [...urls];
}

async function main() {
  const args = process.argv.slice(2);
  const dryRun = args.includes('--dry-run');
  const explicit = args.filter((a) => !a.startsWith('--'));

  let urlList;
  if (explicit.length) {
    urlList = explicit.map((u) => (u.startsWith('http') ? u : `https://${HOST}${u.startsWith('/') ? '' : '/'}${u}`));
  } else if (args.includes('--all')) {
    urlList = sitemapURLs();
  } else {
    urlList = changedURLs();
  }

  if (!fs.existsSync(path.join(ROOT, KEY_FILE))) {
    console.error(`Missing ${KEY_FILE} at the site root — IndexNow can't verify ownership without it.`);
    process.exit(1);
  }
  if (!urlList.length) {
    console.log('Nothing to submit (no public pages changed in the last commit).');
    return;
  }

  const body = { host: HOST, key: KEY, keyLocation: `https://${HOST}/${KEY_FILE}`, urlList };
  console.log(`IndexNow: ${urlList.length} URL(s)`);
  urlList.forEach((u) => console.log('  ', u));
  if (dryRun) {
    console.log('\n--dry-run: nothing sent.');
    return;
  }

  const res = await fetch(ENDPOINT, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
    body: JSON.stringify(body),
  });
  // 200 and 202 both mean accepted; 422 usually means a URL isn't live yet.
  console.log(`\n${res.status} ${res.statusText}`);
  if (!res.ok) {
    console.error(await res.text());
    process.exit(1);
  }
}

main().catch((e) => {
  console.error(e.message || e);
  process.exit(1);
});
