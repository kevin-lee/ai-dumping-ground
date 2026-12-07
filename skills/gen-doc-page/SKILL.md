---
name: gen-doc-page
description: Create or update a self-contained, single-file HTML documentation page with a fixed, reusable UI (search with results in context, outline sidebar, theme, page width, zoom, color vision deficiency colors, glossary tooltips, interactive figures, code with syntax colors and diffs, optional language button). You write only the content source, and a build script puts it into the bundled template. Use when the user invokes /gen-doc-page or asks for a doc page, an explainer page or a one-page HTML guide about a topic, a codebase or a design.
disable-model-invocation: true
---

# gen-doc-page

Build one self-contained HTML file that explains a topic. The UI is fixed and comes from `assets/` through `scripts/build.mjs`. Your work is the content: the words, the structure, the figures and the glossary, written as a small source folder. You never write or edit the HTML page or the template. This keeps the UI the same on every page and keeps the token cost low.

`<skill>` below is this skill's folder.

## 0. Arguments

The text after `/gen-doc-page` may contain, in any order:

- `--help` or `help`: print `references/help.md` (the fenced block, without the fence) and stop. Make no other tool call.
- `update <short-name>`: change an existing page. Find its source (step 2), edit it, build and check. Skip the intake unless the request is unclear.
- `short-name=<name>`: lowercase letters, digits and `-`.
- Languages (see "Languages" below).
- Everything else is the subject: what the page explains, and paths, URLs or notes to read.

### Languages

A page has one language unless the user asks for more. Never ask whether the user wants more than one language.

- More than one language is on only when the prompt asks for it: a word such as `bilingual`, `bi-lingual`, `multilingual`, `multi-lingual`, `lang-mode` or `lang-mode:on`, a form such as `bilingual=Korean`, or a request in words such as "support both English and Korean" or "in English, Korean and Japanese".
- The languages are the ones the prompt names. When the prompt turns more languages on but names none, or names only one, ask which languages (question 3 of the intake).
- The primary language (the first in `languages`, the default) is the language the user writes the request in. When the prompt names the languages in an order with a word such as "primary", "main" or "default", follow it. When the request does not show it (for example `/gen-doc-page bilingual Korean English` with no other text), ask (question 4 of the intake).
- Hidden language button: when the prompt turns more languages on and also says `hide` or `hidden`, in any position, set `"langButton": "param"`. The button then shows only when the address has `?lang-mode=on`. Else the button shows. Examples:
  - `/gen-doc-page lang-mode:on hidden` and `/gen-doc-page hidden multilingual`: hidden button, and the skill asks for the languages.
  - `/gen-doc-page lang-mode:on English, Korean hide`: English and Korean, hidden button.
  - `/gen-doc-page lang-mode:on English, Korean` and `/gen-doc-page bilingual English Korean`: English and Korean, visible button.
  - `hide` or `hidden` without a word that turns more languages on does not turn them on.
- Codes: `English` → `en`, `Korean` → `ko`, `Japanese` → `ja`, `Chinese` → `zh` (`zh-Hans` and `zh-Hant` when the page has both scripts), `French` → `fr`, `German` → `de`, `Spanish` → `es`.
- The button morphs between short labels (`EN`, `한`, `日`, `简`). 2 languages: a click switches. 3 languages: a click goes to the next language, and dots show the position. 4 or more: a click or `l` opens a menu with the native names.

## 1. Intake

Ask only what the prompt and the arguments do not answer, in one `AskUserQuestion` call with up to four questions, before you read sources:

1. **Subject** (only when no subject is given).
2. **Short name** (only when not given): propose 2 or 3 names from the subject, such as `rag-pipeline`. The user can type another.
3. **Languages** (only when the prompt turns more languages on and does not name at least two): "Which languages should the page have?" Options: 2 or 3 likely sets from the context, such as "English and Korean". The user can type another set.
4. **Primary language** (only when more languages are on and the request does not show the primary language): "Which language is the primary one?" Options: the languages of the page.

## 2. Output location

The page has two parts: `<base>/docs/<short-name>/<short-name>.html` and `<base>/docs/<short-name>/source/`.

1. If the user names a location, use it.
2. If `docs/<short-name>/source/doc-page.json` exists in the current folder, `<base>` is the current folder. This is an update.
3. Run `sh <skill>/scripts/ai-output-choices.sh` from the project folder. Do not check the folders yourself. It prints `key=value` lines: `central`, `central_exists`, `central_error`, `project`, `project_exists`, `ask`, `use`, `recommended`, `order`, `migrate`. If `<central or project>/docs/<short-name>/source/doc-page.json` exists, use that folder as `<base>`. This is an update.
4. Else ask "Where should the doc page go?" with these options, each with its absolute path:
   - "This folder is for doc pages": `<base>` is the current folder (`./docs/<short-name>/`).
   - The project folder `.ai` (`project`), not shown when `ask=no`.
   - The central folder (`central`, or `use` when `ask=no`), not shown when `central_error` is set. Show the error then.
   - "Other" is added by the tool. Expand a leading `~`. A relative path is relative to the current folder.

   Mark one option "(Recommended)" and show it first. Recommend "This folder is for doc pages" when the current folder has no project build files (`package.json`, `build.sbt`, `pom.xml`, `build.gradle*`, `go.mod`, `Cargo.toml`, `pyproject.toml`, `Makefile`, `src/`) or is named like a docs repository. Else recommend the option that `recommended` names. With `recommended=none`, mark none.
5. When `central` is chosen, run `sh <skill>/scripts/ai-output-dir.sh` once before the first write. It creates the folder. If a sandbox blocks the write, tell the user to allow writes to that folder (`sh <skill>/scripts/ai-output-dir.sh --root` prints the root).
6. When `project` is chosen, tell the user once that `/centralize-ai-output`, or the `migrate` command (a dry run, then the same command with `--apply`), moves it to the central folder later. Do not run it.

A source made before the rename to `gen-doc-page` has `site.json` in place of `doc-page.json`. In steps 2 and 3, a `source/site.json` also marks an update: rename it with `mv <source>/site.json <source>/doc-page.json` before the build, and tell the user. The build fails on a source that has only `site.json`.

Say the two absolute paths before you continue.

## 3. Read the sources

Read what the user gave and what the subject needs: files, folders, URLs (with WebFetch when available), and enough code to explain why, not only what. Do not read files that do not relate to the subject. Do not put credentials, tokens, email addresses or private personal data into the page.

## 4. Plan the content

Decide, in this order:

1. The reader and the question the page answers. Put the answer in the first section.
2. The sections: 3 to 9 files, each with one `<h2>`, in reading order. Use `<h3>` for parts.
3. The figures. Use as many as the content supports: each section should have at least one figure or one building block (table, cards, steps, stat tiles, callout) unless it is very short. Pick the type by the job (table in `references/source-format.md`). Prefer an interactive figure (flow with steps, sequence) for anything with moving parts. Use real numbers only. Never invent data for a chart. If you have no numbers, use a flow, a tree, a timeline or a table.
4. The glossary: every uncommon term, with a definition, and references when a good one exists.
5. Code and diffs, only when the subject is code.

## 5. Write the source

For a new page, create the skeleton:

```
node <skill>/scripts/init.mjs --source <base>/docs/<short-name>/source --id <short-name> --title "<title>" [--langs en,ko] [--lang-button show|param]
```

Then read `references/source-format.md` once and write `doc-page.json`, `glossary.json` and `sections/*.html`. Replace every `TODO` that `init.mjs` wrote. Do not read `assets/` or `scripts/build.mjs`.

Writing rules for every visible string:

- Put the point first: the answer, then the reasons, then the details.
- Make the doer the subject and the action the verb: "The retriever searches the index", not "A search of the index is performed".
- Use plain, specific words, the names from the code in `<code>`, and numbers instead of "some" or "many".
- One idea per sentence. Short paragraphs. No filler, no praise, no closing summary that repeats the body.
- Write out an acronym the first time in the text, for example "Retrieval-Augmented Generation (RAG)", and add it to the glossary when it is uncommon.
- With two languages, write the second language as natural text for its readers, not word by word. Every element gets its twin.

## 6. Build

```
node <skill>/scripts/build.mjs --source <base>/docs/<short-name>/source --out <base>/docs/<short-name>/<short-name>.html
```

The build fails on a missing anchor, invalid figure JSON, a figure that names an unknown node, a duplicate id, or a bad `doc-page.json` or `glossary.json`. Fix the source and build again. Read every warning: a missing translation, a glossary term that does not appear in the text, a section without `<h2>`, a language without a grammar. Fix it or say in the final message why it stays.

When the page has code, the first build downloads highlight.js into `~/.cache/gen-doc-page`. When the download fails, the build prints a warning and the page has no syntax colors. If a sandbox blocked the network or the cache folder, tell the user, and run the build again with the hosts `cdn.jsdelivr.net` and `unpkg.com` allowed, or with `GEN_DOC_PAGE_CACHE` set to a folder that can be written.

## 7. Look once

If a browser or headless Chrome is available, open the page once at a desktop width and look at the first screen, one figure and the language button (when there is one). Fix problems in the source, build again, then stop. Do not loop on screenshots. Headless Chrome: pass `--host-resolver-rules="MAP * ~NOTFOUND"` and do not use a `#fragment` address.

## 8. Finish

Report:

- The absolute path of the HTML file as a markdown link, and a `file://` link. For `langButton: "param"`, also the `file://` link with `?lang-mode=on`.
- The source folder, and that the user changes the page with `/gen-doc-page update <short-name> ...` or by editing the source and running the build command.
- One sentence on the content: sections, figures, glossary terms, languages.
- Warnings that remain and why.

Nothing is committed, pushed or published.

## What not to do

- Do not edit the generated HTML. The source is the only input, and the build is the only writer.
- Do not change files in `<skill>/assets/` to change one page. The template is shared by every page.
- Do not add `<script>` or `<style>` to a section. Use a `<viz>` figure or a building block. If no figure type fits, write an SVG file into `source/images/` and use `<img src="images/<name>.svg" alt="...">`. The build embeds it.
- Do not publish the page to an external service unless the user asks.
- Do not invent numbers, quotes or references. Quote a source and link it.
