#!/usr/bin/env node
// build.mjs - assemble the single-file doc page from the template and the source folder.
//
//   node build.mjs --source <docs/<short-name>/source> --out <docs/<short-name>/<short-name>.html> [--no-highlight]
//
// The source folder is the only thing to edit. The build is the only writer of the HTML file.
// Exit code 1 on errors. Warnings go to stderr and do not stop the build.

import { readFileSync, writeFileSync, existsSync, mkdirSync, readdirSync, statSync } from 'node:fs';
import { join, dirname, basename, resolve, extname } from 'node:path';
import { homedir } from 'node:os';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

// Node's fetch ignores HTTPS_PROXY unless NODE_USE_ENV_PROXY=1 is set at start. Run again with it when a proxy is set.
if ((process.env.HTTPS_PROXY || process.env.https_proxy) && !process.env.NODE_USE_ENV_PROXY && !process.argv.includes('--no-highlight')) {
  const r = spawnSync(process.execPath, process.argv.slice(1), { stdio: 'inherit', env: { ...process.env, NODE_USE_ENV_PROXY: '1' } });
  process.exit(r.status == null ? 1 : r.status);
}

const here = dirname(fileURLToPath(import.meta.url));
const assets = join(here, '..', 'assets');
function arg(name) { const i = process.argv.indexOf(name); return i !== -1 ? process.argv[i + 1] : undefined; }
const errors = [], warnings = [];
function fail(msg) { process.stderr.write(`build: ${msg}\n`); process.exit(1); }
const srcDir = arg('--source'), outPath = arg('--out');
if (!srcDir || !outPath) fail('usage: build.mjs --source <source folder> --out <file.html> [--no-highlight]');
// Sources made before the rename to gen-doc-page have site.json. Do not read it, so the source has one format.
if (!existsSync(join(srcDir, 'doc-page.json')) && existsSync(join(srcDir, 'site.json'))) fail(`${srcDir} has the old site.json. Rename site.json to doc-page.json: mv "${join(srcDir, 'site.json')}" "${join(srcDir, 'doc-page.json')}"`);
if (!existsSync(join(srcDir, 'doc-page.json'))) fail(`missing ${join(srcDir, 'doc-page.json')}`);
const readJson = (p) => { try { return JSON.parse(readFileSync(p, 'utf8')); } catch (e) { fail(`cannot parse ${p}: ${e.message}`); } };
const page = readJson(join(srcDir, 'doc-page.json'));

// ---------- Languages ----------
const LANG_DEFAULTS = {
  en: ['EN', 'English'], ko: ['한', '한국어'], ja: ['日', '日本語'], zh: ['中', '中文'], 'zh-Hans': ['简', '简体中文'], 'zh-Hant': ['繁', '繁體中文'], fr: ['FR', 'Français'], de: ['DE', 'Deutsch'],
  es: ['ES', 'Español'], pt: ['PT', 'Português'], it: ['IT', 'Italiano'], vi: ['VI', 'Tiếng Việt'], ru: ['RU', 'Русский']
};
const languages = (page.languages || ['en']).map((l) => {
  const o = typeof l === 'string' ? { code: l } : { ...l };
  const d = LANG_DEFAULTS[o.code] || [o.code.toUpperCase(), o.code];
  return { code: o.code, label: o.label || d[0], name: o.name || d[1] };
});
const codes = languages.map((l) => l.code);
for (const c of codes) if (!/^[a-z]{2,3}(-[A-Za-z0-9]+)?$/.test(c)) errors.push(`doc-page.json languages: "${c}" is not a language code`);
const langButton = page.langButton === 'param' ? 'param' : 'show';
if (!/^[a-z0-9][a-z0-9-]*$/.test(page.id || '')) errors.push('doc-page.json "id" must be the short name (lowercase letters, digits and -)');
if (!page.title) errors.push('doc-page.json needs "title"');

const escHtml = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
// A localized value is a string or an object keyed by language code.
function checkLocalized(v, where, required = true) {
  if (v == null) { if (required) errors.push(`${where} is missing`); return; }
  if (typeof v === 'string') return;
  if (typeof v !== 'object') { errors.push(`${where} must be a string or an object keyed by language code`); return; }
  for (const k of Object.keys(v)) if (!codes.includes(k)) warnings.push(`${where} has "${k}", which is not in doc-page.json languages`);
  for (const c of codes) if (v[c] == null || v[c] === '') warnings.push(`${where} has no "${c}" text`);
}
const pick = (v, c) => (v == null ? '' : typeof v === 'string' ? v : (v[c] ?? v[codes[0]] ?? ''));
// HTML with one span per language. The page shows the active one.
function langSpans(v, raw = false) {
  if (v == null) return '';
  const e = raw ? (s) => s : escHtml;
  if (typeof v === 'string' || codes.length < 2) return e(pick(v, codes[0]));
  return codes.filter((c) => v[c] != null).map((c) => `<span lang="${c}">${e(v[c])}</span>`).join('');
}
// A stacked label: all languages in one grid cell, so the widest sets the width and nothing moves on a language change.
function stack(v) {
  if (typeof v === 'string' || codes.length < 2) return `<span>${escHtml(pick(v, codes[0]))}</span>`;
  return `<span class="lstack">${codes.map((c, i) => `<span data-l="${c}"${i ? ' data-off' : ''}>${escHtml(pick(v, c))}</span>`).join('')}</span>`;
}
checkLocalized(page.title, 'doc-page.json title');
if (page.subtitle) checkLocalized(page.subtitle, 'doc-page.json subtitle');

// ---------- Sections ----------
const secDir = join(srcDir, 'sections');
if (!existsSync(secDir)) fail(`missing ${secDir}`);
const files = (page.sections || readdirSync(secDir).filter((f) => f.endsWith('.html')).sort());
if (!files.length) errors.push('sections/ has no .html file');
const used = new Set(['top', 'content', 'glossary', 'glossary-list']);
const sectionIds = [];
const langsUsed = new Set();
let figureCount = 0, codeCount = 0, diffCount = 0;

function attrs(s) { const o = {}; for (const m of s.matchAll(/([\w-]+)\s*=\s*"([^"]*)"/g)) o[m[1]] = m[2]; return o; }
function dedent(text) {
  text = text.replace(/^\n+/, '').replace(/\s+$/, '');
  const ind = Math.min(...text.split('\n').filter((l) => l.trim()).map((l) => l.match(/^[ \t]*/)[0].length));
  return isFinite(ind) && ind > 0 ? text.split('\n').map((l) => l.slice(ind)).join('\n') : text;
}
function sliceLines(text, range) {
  if (!range) return text;
  const m = /^(\d+)-(\d+)$/.exec(range);
  if (!m) { errors.push(`lines="${range}" must be like 10-40`); return text; }
  return text.split('\n').slice(+m[1] - 1, +m[2]).join('\n');
}
function readCode(rel, where) {
  const p = resolve(srcDir, rel);
  if (!existsSync(p)) { errors.push(`${where}: missing file ${rel}`); return ''; }
  return readFileSync(p, 'utf8').replace(/\r\n/g, '\n');
}
const jsonInHtml = (v) => JSON.stringify(v).replace(/</g, '\\u003c').replace(/>/g, '\\u003e').replace(/&/g, '\\u0026');
const VIZ_TYPES = {
  bar: (s) => Array.isArray(s.categories) && Array.isArray(s.series) && s.series.every((x) => Array.isArray(x.values) && x.values.length === s.categories.length) || 'needs "categories" and "series" with one value per category',
  line: (s) => Array.isArray(s.x) && Array.isArray(s.series) && s.series.every((x) => Array.isArray(x.values) && x.values.length === s.x.length) || 'needs "x" and "series" with one value per x',
  donut: (s) => Array.isArray(s.items) && s.items.every((x) => typeof x.value === 'number') || 'needs "items" with numeric "value"',
  flow: (s) => {
    if (!Array.isArray(s.nodes) || !Array.isArray(s.edges)) return 'needs "nodes" and "edges"';
    const ids = new Set(s.nodes.map((n) => n.id));
    const bad = s.edges.filter((e) => !ids.has(e.from) || !ids.has(e.to)).map((e) => `${e.from}>${e.to}`);
    return bad.length ? `edges with unknown nodes: ${bad.join(', ')}` : true;
  },
  sequence: (s) => {
    if (!Array.isArray(s.actors) || !Array.isArray(s.messages)) return 'needs "actors" and "messages"';
    const ids = new Set(s.actors.map((a) => a.id));
    const bad = s.messages.filter((m) => !ids.has(m.from) || !ids.has(m.to)).map((m) => `${m.from}>${m.to}`);
    return bad.length ? `messages with unknown actors: ${bad.join(', ')}` : true;
  },
  timeline: (s) => Array.isArray(s.events) || 'needs "events"',
  tree: (s) => (s.root || s.items) ? true : 'needs "root" or "items"'
};
const codeLangs = new Set();

function processSection(file) {
  const where = `sections/${file}`;
  let html = readFileSync(join(secDir, file), 'utf8').replace(/\r\n/g, '\n');
  const stash = [];
  const keep = (s) => { stash.push(s); return `\u0000${stash.length - 1}\u0000`; };
  // <code-block lang title src lines>raw code</code-block>
  html = html.replace(/<code-block\b([^>]*)>([\s\S]*?)<\/code-block>/g, (m, a, body) => {
    const o = attrs(a); codeCount++;
    let text = o.src ? sliceLines(readCode(o.src, where), o.lines) : dedent(body);
    text = text.replace(/\s+$/, '');
    const lang = (o.lang || (o.src ? langForFile(o.src) : '') || '').toLowerCase();
    if (lang) codeLangs.add(lang);
    const title = o.title || (o.src ? basename(o.src) : '');
    return keep(`<div class="code" data-lang="${escHtml(lang)}"${o.id ? ` id="${escHtml(o.id)}"` : ''}><div class="code-head">${title ? `<span class="title">${escHtml(title)}</span>` : ''}<span class="lang">${escHtml(lang)}</span><div class="acts"></div></div><pre><code>${escHtml(text)}</code></pre></div>`);
  });
  // <diff-block lang title before after>  or  <diff-block><before>..</before><after>..</after></diff-block>
  html = html.replace(/<diff-block\b([^>]*)>([\s\S]*?)<\/diff-block>/g, (m, a, body) => {
    const o = attrs(a); diffCount++;
    const inner = (tag) => { const r = new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`).exec(body); return r ? dedent(r[1]) : null; };
    const before = o.before ? readCode(o.before, where) : inner('before');
    const after = o.after ? readCode(o.after, where) : inner('after');
    if (before == null || after == null) { errors.push(`${where}: <diff-block> needs before and after (attributes or child tags)`); return ''; }
    const lang = (o.lang || langForFile(o.after || o.before || '') || '').toLowerCase();
    if (lang) codeLangs.add(lang);
    const title = o.title || (o.before && o.after ? (o.before === o.after ? basename(o.after) : `${basename(o.before)} \u2192 ${basename(o.after)}`) : '');
    return keep(`<div class="diff" data-lang="${escHtml(lang)}"${o.id ? ` id="${escHtml(o.id)}"` : ''}><div class="code-head">${title ? `<span class="title">${escHtml(title)}</span>` : ''}<span class="stat-add"></span><span class="stat-del"></span><div class="acts"></div></div><div class="diff-body"></div><script type="application/json">${jsonInHtml({ before, after })}</script></div>`);
  });
  // <viz type="bar" id="...">{ JSON }</viz>
  html = html.replace(/<viz\b([^>]*)>([\s\S]*?)<\/viz>/g, (m, a, body) => {
    const o = attrs(a); figureCount++;
    let spec;
    try { spec = JSON.parse(body); } catch (e) { errors.push(`${where}: <viz type="${o.type}"> has invalid JSON: ${e.message}`); return ''; }
    const check = VIZ_TYPES[o.type];
    if (!check) { errors.push(`${where}: <viz type="${o.type}"> is not one of ${Object.keys(VIZ_TYPES).join(', ')}`); return ''; }
    const ok = check(spec);
    if (ok !== true) errors.push(`${where}: <viz type="${o.type}"${o.id ? ` id="${o.id}"` : ''}> ${ok}`);
    if (!spec.title) warnings.push(`${where}: <viz type="${o.type}"> has no "title"`);
    return keep(`<figure class="viz" data-viz="${o.type}"${o.id ? ` id="${escHtml(o.id)}"` : ''}><script type="application/json">${jsonInHtml(spec)}</script></figure>`);
  });
  // Local images are embedded, so the page stays one file.
  const MIME = { svg: 'image/svg+xml', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp' };
  html = html.replace(/(<img\b[^>]*\bsrc=")([^"]+)"/g, (m, pre, src) => {
    if (/^(https?:|data:)/.test(src)) { if (/^https?:/.test(src)) warnings.push(`${where}: image ${src} needs the network`); return m; }
    const p = resolve(srcDir, src), type = MIME[extname(p).slice(1).toLowerCase()];
    if (!existsSync(p)) { errors.push(`${where}: missing image ${src}`); return m; }
    if (!type) { errors.push(`${where}: image ${src} must be svg, png, jpg, gif or webp`); return m; }
    return `${pre}data:${type};base64,${readFileSync(p).toString('base64')}"`;
  });
  // Checks on the author's HTML (code is stashed, so it is not checked).
  if (!/<h2[\s>]/.test(html)) warnings.push(`${where}: no <h2>. Each section file should start with one <h2> heading`);
  for (const m of html.matchAll(/\bid="([^"]+)"/g)) { if (used.has(m[1])) errors.push(`${where}: duplicate id "${m[1]}"`); used.add(m[1]); }
  for (const m of html.matchAll(/\blang="([^"]+)"/g)) langsUsed.add(m[1]);
  if (codes.length > 1) {
    const counts = codes.map((c) => (html.match(new RegExp(`\\blang="${c}"`, 'g')) || []).length);
    if (new Set(counts).size > 1) warnings.push(`${where}: lang counts differ (${codes.map((c, i) => `${c}=${counts[i]}`).join(', ')}). An element may be missing its translation`);
  }
  if (/<script\b(?![^>]*type="application\/json")/i.test(html)) warnings.push(`${where}: has a <script>. Prefer a <viz> figure. Custom scripts must not break the page`);
  html = html.replace(/\u0000(\d+)\u0000/g, (m, i) => stash[+i]);
  const id = file.replace(/\.html$/, '').replace(/^\d+[-_.]?/, '') || 'section';
  return { id, html };
}

// ---------- Glossary ----------
let glossary = [];
const gPath = join(srcDir, 'glossary.json');
if (existsSync(gPath)) {
  glossary = readJson(gPath);
  if (!Array.isArray(glossary)) { errors.push('glossary.json must be an array'); glossary = []; }
  const gids = new Set();
  glossary.forEach((g, i) => {
    const w = `glossary.json[${i}]${g && g.id ? ` (${g.id})` : ''}`;
    if (!/^[a-z0-9][a-z0-9-]*$/.test(g.id || '')) errors.push(`${w}: "id" must be lowercase letters, digits and -`);
    if (gids.has(g.id)) errors.push(`${w}: duplicate id`);
    gids.add(g.id);
    checkLocalized(g.term, `${w}.term`);
    checkLocalized(g.def, `${w}.def`);
    if (g.full) checkLocalized(g.full, `${w}.full`);
    for (const r of g.refs || []) if (!r.url) errors.push(`${w}: every ref needs "url"`);
  });
}

const sections = files.map((f) => {
  if (!existsSync(join(secDir, f))) { errors.push(`doc-page.json sections: missing sections/${f}`); return null; }
  const s = processSection(f);
  let id = s.id; let n = 2;
  while (used.has(id)) id = `${s.id}-${n++}`;
  used.add(id); sectionIds.push(id);
  return `<section class="doc-section" id="${escHtml(id)}">\n${s.html.trim()}\n</section>`;
}).filter(Boolean);
const content = sections.join('\n');

// Links to anchors that do not exist. Term ids (t-...) and glossary ids (g-...) are made in the page.
for (const g of glossary) used.add(`g-${g.id}`);
for (const m of content.matchAll(/href="#([^"]+)"/g)) {
  const id = decodeURIComponent(m[1]);
  if (!used.has(id) && !/^t-/.test(id)) errors.push(`link to #${id}, but no element has that id`);
}
// Glossary terms that never appear in the text (rough check on the text without tags and code).
if (glossary.length) {
  const plain = content.replace(/<script[\s\S]*?<\/script>/g, ' ').replace(/<(pre|code|h[1-6])\b[\s\S]*?<\/\1>/g, ' ').replace(/<[^>]+>/g, ' ');
  for (const g of glossary) {
    const forms = [];
    const add = (v) => { if (typeof v === 'string') forms.push(v); else if (v && typeof v === 'object') for (const x of Object.values(v)) forms.push(...[].concat(x)); };
    add(g.term); [].concat(g.match || []).forEach(add);
    const hit = forms.some((f) => f && plain.toLowerCase().includes(String(f).toLowerCase()));
    if (!hit) warnings.push(`glossary "${g.id}": the term does not appear in the text (outside headings and code)`);
  }
}
if (codes.length > 1) for (const c of codes) if (!langsUsed.has(c)) warnings.push(`no element has lang="${c}". The ${c} page shows only the text without a lang attribute`);

// ---------- Syntax highlighting: highlight.js, downloaded once into the cache and inlined ----------
const HLJS_VERSION = '11.12.0';
const HLJS_PATH = `npm/@highlightjs/cdn-assets@${HLJS_VERSION}/`;
const HLJS = {
  core: '67a339aa68880a40c9803def9c8cebb2225dec76230382db86e349370dee70e9', scala: '2d70612619556e1d39566e9d23bc0e890a75ec027911eca0d6ab7987430b201a',
  kotlin: 'c5bc30654dd14ba54197e71025ce5e5202dc7e23e98549b28068bc48e9677648', java: '0760f3462e2ef2a9d117303654d153003ad1d3cb916c7d42bd9a1c8b81d805f5',
  groovy: '55b81d783372ed6c8c99d5c3568113845dceb93ea454c54f61582ef8d2970a17', gradle: '03977cf861c7daafe75bbf9aa5bcb39f428fb5ea113ba282dde61f85fde6fe9e',
  javascript: '94778400b0703aa4a67ddc9a263cce6abac02bb30cd71e733c865684bfa0b6fa', typescript: 'fb2773436976b3d6b3f3de2933790445e5112e9060dfabe743e4d2c82603300c',
  bash: 'fdd88a4d38bc32bde836a5149f04ff88a09f74ae818a3dfa756e3f6e8931f4e3', sql: 'bae9e447435e7820fcbc8ffde82715e526a35e50137da3d469f8c258291f4463',
  json: 'a98beb4d49349f91cc6af39ef0f358d6707454b97380f367b31cf034e031fffa', yaml: '99dd6bd8c1745c9ffc2c157687f2ef0218b4537b2a99d630baf7b40cb72b50a0',
  ini: 'b1c1c938f41e95eddffed1d5774ddce880133b8709f31224132cf07e7c563e68', properties: '8a987022cc566fa5bfcd79058ec4ba010920d576fff809b92317295827402590',
  markdown: 'a38ceaa84d1d4ff46a3a69bb992beed808dbc9a2f384d1e63c13ec85147a3597', xml: 'f1dc53af47f2ca9b47045aedaa591b21817306a241dcd97d499d946f35181aa9',
  css: '0af9d9ac8eadbe6dd75754fa919f1701796c40e235d30c342280473951b4d5f3', scss: 'c5ca13f254d53dd9efe7807dbce5b4b1af96f6848d2561daca1bfecf1525c1cc',
  python: '37f9c9e600b797a156dbba2914dea3a5ff7b04678e973080ee0fe2b093b11061', go: '9fc6a200a8e1c03d232c1af89a55da4511400573c3bcb087eda2e280adb01ebe',
  rust: 'a37e2cc8794bbc0851b5c39c2803b0fe1d1526d9230afb6acbfd5f5bc0a7c27a', ruby: 'd942714cfc549c0ebbe91a101abcb7188f0b17f679f5c0f53436535c6893d90f',
  swift: '1c9b7035f5f36c01c8d70c5d9fb354dfe290f4b925ffb3c4ebe18e501ea2b4d4', lua: '09ca892826c095af066879cc3048da3347ee4fdf698f1c94337f28f759c03b2a',
  makefile: 'ff50c8d0e2e1c53a2c430ad9e83888a2c24c1e24e48d893045d2698aeb8deb66', dockerfile: 'd96f73b077d654d776795097cf49afae5dce3ce453106af022eae013ad2ec8b1',
  diff: '98d963277df34538bbd65672890b43a1d94f7f903e21b8bd3f5de47fd3460acc', graphql: '5f7aaa66d88c0b439b594dbfbe46f114115836ab7dc3889ba56007a0dd80d287',
  protobuf: '67f3f53b99c3c6e9b393cf95d164632ccebaf0ec8a7f1f1f896edf259496b784', c: '1003414c4e1b40beb8ed5c384e043bc3258792778138d7b487c39eb49c96aa4f',
  cpp: 'cea97c1be97cb8a68ed499075ab7dd39bfa3ccee43130267eada6696b7334da8', csharp: 'dae11de841c15b9dc06d05306216754ed89a51f0885b234fb9bd478f465d0c9c'
};
const ALIAS = {
  sbt: 'scala', sc: 'scala', kt: 'kotlin', kts: 'kotlin', js: 'javascript', mjs: 'javascript', cjs: 'javascript', jsx: 'javascript',
  ts: 'typescript', tsx: 'typescript', sh: 'bash', shell: 'bash', zsh: 'bash', console: 'bash', yml: 'yaml', toml: 'ini', cfg: 'ini',
  md: 'markdown', html: 'xml', htm: 'xml', svg: 'xml', xhtml: 'xml', py: 'python', golang: 'go', rs: 'rust', rb: 'ruby', mk: 'makefile',
  docker: 'dockerfile', patch: 'diff', gql: 'graphql', proto: 'protobuf', h: 'c', cc: 'cpp', cxx: 'cpp', hpp: 'cpp', 'c++': 'cpp', cs: 'csharp', webmanifest: 'json'
};
const SUBLANG = { javascript: ['xml'], typescript: ['xml'], markdown: ['xml'] };
function langForFile(p) {
  const name = basename(p);
  if (/^Dockerfile(\.|$)/.test(name)) return 'dockerfile';
  if (name === 'Makefile' || name === 'GNUmakefile') return 'makefile';
  const e = extname(name).slice(1).toLowerCase();
  return e ? (HLJS[e] ? e : ALIAS[e] || e) : '';
}
const wanted = new Set();
const unknownLangs = [];
for (const l of codeLangs) {
  const id = HLJS[l] && l !== 'core' ? l : ALIAS[l];
  if (id) { wanted.add(id); (SUBLANG[id] || []).forEach((x) => wanted.add(x)); }
  else if (!['text', 'plain', 'plaintext', 'txt', 'none', 'output'].includes(l)) unknownLangs.push(l);
}
if (unknownLangs.length) warnings.push(`no grammar for ${unknownLangs.join(', ')}. Those blocks have no syntax colors`);
const CACHE_DIR = process.env.GEN_DOC_PAGE_CACHE || join(homedir(), '.cache', 'gen-doc-page');
const vendorDir = join(CACHE_DIR, 'vendor', `highlightjs@${HLJS_VERSION}`);
// pr-analysis keeps the same pinned files. Reuse them when they are there.
const otherCaches = [join(homedir(), '.cache', 'pr-analysis', 'vendor', `highlightjs@${HLJS_VERSION}`)];
const sha256 = (text) => createHash('sha256').update(text).digest('hex');
const pathOf = (id) => id === 'core' ? `${HLJS_PATH}es/core.min.js` : `${HLJS_PATH}languages/${id}.min.js`;
function vendorUrls(path) {
  if (process.env.GEN_DOC_PAGE_VENDOR_BASE) return [process.env.GEN_DOC_PAGE_VENDOR_BASE.replace(/\/?$/, '/') + path];
  return ['https://cdn.jsdelivr.net/' + path, `https://unpkg.com/@highlightjs/cdn-assets@${HLJS_VERSION}/` + path.slice(HLJS_PATH.length)];
}
let cacheWarned = false;
async function loadVendor(id) {
  const file = basename(pathOf(id));
  for (const dir of [vendorDir, ...otherCaches]) {
    const p = join(dir, file);
    if (existsSync(p)) { const text = readFileSync(p, 'utf8'); if (sha256(text) === HLJS[id]) return { text, source: 'cached' }; }
  }
  const reasons = [];
  for (const url of vendorUrls(pathOf(id))) {
    try {
      const res = await fetch(url, { signal: AbortSignal.timeout(20000) });
      if (!res.ok) { reasons.push(`${url}: HTTP ${res.status}`); continue; }
      const text = await res.text();
      if (sha256(text) !== HLJS[id]) { reasons.push(`${url}: hash mismatch`); continue; }
      try { mkdirSync(vendorDir, { recursive: true }); writeFileSync(join(vendorDir, file), text); }
      catch (e) { if (!cacheWarned) { cacheWarned = true; warnings.push(`cannot write the cache ${vendorDir} (${e.code || e.message}). The next build downloads again. GEN_DOC_PAGE_CACHE sets another folder`); } }
      return { text, source: 'downloaded' };
    } catch (e) { reasons.push(`${url}: ${e.name === 'TimeoutError' ? 'timeout' : ((e.cause && e.cause.message) || e.message)}`); }
  }
  throw new Error(`${id}: ${reasons.join(', ')}`);
}
const stripBanner = (text) => text.replace(/^\s*\/\*[\s\S]*?\*\/\s*/, '');
function vendorScript(id, text) {
  if (id !== 'core') return text + '\n;';
  const m = text.match(/export\s*\{\s*([\w$]+)\s+as\s+default\s*\}\s*;?\s*$/);
  if (!m) throw new Error('core: no default export to rewrite');
  return `(function () {\n'use strict';\n${stripBanner(text.slice(0, m.index))}\nglobalThis.hljs = ${m[1]};\n})();`;
}
let vendorJs = '/* no code blocks */';
let hlNote = '';
if (process.argv.includes('--no-highlight')) { if (wanted.size) hlNote = 'syntax colors off (--no-highlight)'; }
else if (wanted.size) {
  try {
    const parts = [`/* highlight.js ${HLJS_VERSION} (BSD-3-Clause) https://highlightjs.org  Copyright (c) 2006, Ivan Sagalaev. Languages: ${[...wanted].join(',')} */`];
    let dl = 0;
    for (const id of ['core', ...wanted]) { const r = await loadVendor(id); parts.push(vendorScript(id, r.text)); if (r.source === 'downloaded') dl++; }
    vendorJs = parts.join('\n');
    if (/<\/script/i.test(vendorJs)) throw new Error('vendor code contains </script');
    hlNote = `syntax colors: highlight.js ${HLJS_VERSION} (${[...wanted].join(', ')}), ${dl} downloaded`;
  } catch (e) {
    vendorJs = '/* syntax colors off */';
    warnings.push(`syntax highlighting skipped: ${e.message}. The page builds without syntax colors`);
  }
}

// ---------- Assemble ----------
if (errors.length) fail(`${errors.length} error(s):\n  ${errors.join('\n  ')}${warnings.length ? `\nwarnings:\n  ${warnings.join('\n  ')}` : ''}`);
const header = [
  `<h1>${langSpans(page.title)}</h1>`,
  page.subtitle ? `<p class="subtitle">${langSpans(page.subtitle, true)}</p>` : '',
  page.meta && page.meta.length ? `<div class="meta">${page.meta.map((m) => `<span>${langSpans(m, true)}</span>`).join('')}</div>` : ''
].filter(Boolean).join('\n');
const pageData = {
  id: page.id, title: page.title, languages, defaultLang: page.defaultLang || codes[0], langButton,
  glossary: glossary.map((g) => ({ id: g.id, term: g.term, full: g.full, def: g.def, match: g.match, caseSensitive: g.caseSensitive, refs: g.refs }))
};
const read = (f) => readFileSync(join(assets, f), 'utf8');
const js = ['doc-page.js', 'code.js', 'viz.js'].map(read).join('\n');
const fill = {
  '@@HTML_LANG@@': codes[0], '@@TITLE@@': escHtml(pick(page.title, page.defaultLang || codes[0])), '@@BRAND@@': stack(page.title),
  '@@HEADER@@': header, '@@CONTENT@@': content, '@@PAGE_JSON@@': jsonInHtml(pageData)
};
let out = read('template.html');
// Replace the code placeholders with functions, so "$" in the inserted text is not a pattern.
out = out.replace('/*@@CSS@@*/', () => read('doc-page.css')).replace('/*@@VENDOR@@*/', () => vendorJs).replace('/*@@JS@@*/', () => js);
for (const [k, v] of Object.entries(fill)) out = out.split(k).join(v);
mkdirSync(dirname(resolve(outPath)), { recursive: true });
writeFileSync(outPath, out);
const kb = (statSync(outPath).size / 1024).toFixed(0);
process.stdout.write(`build: wrote ${resolve(outPath)} (${kb} KB): ${sections.length} sections, ${figureCount} figures, ${codeCount} code blocks, ${diffCount} diffs, ${glossary.length} glossary terms, languages ${codes.join(',')}${codes.length > 1 ? ` (button: ${langButton})` : ''}\n`);
if (hlNote) process.stdout.write(`build: ${hlNote}\n`);
if (warnings.length) process.stderr.write(`build: ${warnings.length} warning(s):\n  ${warnings.join('\n  ')}\n`);
