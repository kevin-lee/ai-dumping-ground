#!/usr/bin/env node
// init.mjs - create a new source folder for a doc page. It never overwrites a file.
//
//   node init.mjs --source <docs/<short-name>/source> --id <short-name> --title "<title>" [--langs en,ko] [--lang-button show|param]

import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

function arg(name) { const i = process.argv.indexOf(name); return i !== -1 ? process.argv[i + 1] : undefined; }
function fail(msg) { process.stderr.write(`init: ${msg}\n`); process.exit(1); }
const src = arg('--source'), id = arg('--id'), title = arg('--title');
if (!src || !id || !title) fail('usage: init.mjs --source <folder> --id <short-name> --title "<title>" [--langs en,ko] [--lang-button show|param]');
if (!/^[a-z0-9][a-z0-9-]*$/.test(id)) fail('--id must be lowercase letters, digits and -');
const langs = (arg('--langs') || 'en').split(',').map((s) => s.trim()).filter(Boolean);
const button = arg('--lang-button') === 'param' ? 'param' : 'show';
if (existsSync(join(src, 'site.json'))) fail(`${join(src, 'site.json')} exists already. Rename site.json to doc-page.json and edit the existing source.`);
if (existsSync(join(src, 'doc-page.json'))) fail(`${join(src, 'doc-page.json')} exists already. Edit the existing source.`);
const loc = (v) => langs.length > 1 ? Object.fromEntries(langs.map((l) => [l, l === langs[0] ? v : `TODO(${l}): ${v}`])) : v;
const page = { id, title: loc(title), subtitle: loc('TODO: one sentence that says what this document explains'), languages: langs };
if (langs.length > 1) page.langButton = button;
mkdirSync(join(src, 'sections'), { recursive: true });
writeFileSync(join(src, 'doc-page.json'), JSON.stringify(page, null, 2) + '\n');
writeFileSync(join(src, 'glossary.json'), '[]\n');
const span = (en) => langs.length > 1 ? langs.map((l) => `<span lang="${l}">${l === langs[0] ? en : `TODO(${l})`}</span>`).join('') : en;
const para = (en) => langs.length > 1 ? langs.map((l) => `<p lang="${l}">${l === langs[0] ? en : `TODO(${l})`}</p>`).join('\n') : `<p>${en}</p>`;
writeFileSync(join(src, 'sections', '01-overview.html'), `<h2>${span('Overview')}</h2>\n${para('TODO: the main point first.')}\n`);
process.stdout.write(`init: created ${src} (doc-page.json, glossary.json, sections/01-overview.html)\n`);
