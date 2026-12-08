# Source format

The source folder holds everything that is specific to one page. The template holds the UI. `build.mjs` joins them into one HTML file. Do not read the template or the scripts to write content. This file has everything you need.

```
source/
├── doc-page.json      title, languages, language button
├── glossary.json      uncommon terms (optional)
├── sections/          one HTML fragment per top-level section, in file name order
│   ├── 01-overview.html
│   └── 02-architecture.html
├── code/              files for <code-block src> and <diff-block before after> (optional)
└── images/            local images, embedded by the build (optional)
```

## doc-page.json

```json
{
  "id": "rag-pipeline",
  "title": { "en": "How the RAG pipeline answers a question", "ko": "RAG 파이프라인이 질문에 답하는 방법" },
  "subtitle": { "en": "One sentence about the document.", "ko": "문서를 설명하는 한 문장." },
  "meta": [{ "en": "Updated 2026-12-04", "ko": "2026-12-04 수정" }],
  "languages": ["en", "ko"],
  "langButton": "show"
}
```

- `id`: the short name. Lowercase letters, digits and `-`. It is also the folder name and the file name.
- A localized value is a plain string (the same in every language) or an object keyed by language code. `subtitle` and `meta` may contain inline HTML.
- `languages`: the first one is the primary language and the default. Known codes get a short label and a native name (`en` → `EN`, `ko` → `한`, `ja` → `日`, `zh` → `中`, `zh-Hans` → `简`, `zh-Hant` → `繁`, `fr` → `FR`, and others). Use `{ "code": "en", "label": "EN", "name": "English" }` to set your own. Keep a label to 1 character or 2 capital letters.
- The language button morphs between the labels. 2 languages: a click switches. 3 languages: a click goes to the next language, and dots under the label show the position. 4 or more: a click opens a menu with the label and the native name of each language. `l` goes to the next language, or opens and closes the menu.
- `langButton`: `"show"` (default) shows the language button. `"param"` hides it unless the address has `?lang-mode=on`. Use `"param"` only when the request says `hide` or `hidden` with the words that turn more languages on. `?lang=<code>` opens a language directly.
- `sections` (optional): an array of file names that sets the order. Without it, the build uses every `.html` file in `sections/`, sorted by name.

## Section fragments

Each file is one top-level section. Start it with one `<h2>`. Use `<h3>` for sub-sections. The outline in the sidebar lists `h2` and `h3`. The build wraps the file in `<section class="doc-section" id="<file name without the number prefix>">`, so `02-architecture.html` gets `id="architecture"`.

Write plain HTML: `p`, `ul`, `ol`, `table`, `blockquote`, `a`, `strong`, `em`, `code`, `kbd`, `img`. Do not add `<script>` or `<style>`. Do not write the glossary section. The page makes it.

### Languages in the content

With two or more languages, give each text element one twin per language with a `lang` attribute. The page shows only the active language. An element without `lang` shows in every language.

```html
<h2><span lang="en">Overview</span><span lang="ko">개요</span></h2>
<p lang="en">The service uses RAG.</p>
<p lang="ko">이 서비스는 RAG를 사용합니다.</p>
```

Keep the twins next to each other. The build warns when the number of `lang="en"` and `lang="ko"` elements in a file is different.

### Building blocks

| Block | HTML |
|---|---|
| Callout | `<div class="callout note">…</div>`. Kinds: `note`, `tip`, `warn`, `danger`. No kind gives a neutral callout. |
| Stat tiles | `<div class="stats"><div class="stat"><div class="v">92%</div><div class="l">Label</div><div class="d up">+6 pt</div></div>…</div>`. `d` is optional, with `up` or `down`. |
| Cards | `<div class="cards"><div class="card"><h4>Title</h4><p>…</p></div>…</div>` for options or parts side by side. |
| Numbered steps | `<ol class="steps"><li><strong>Step</strong> text</li>…</ol>` |
| Tabs | `<div class="tabs"><div role="tablist"><button role="tab">A</button><button role="tab">B</button></div><div role="tabpanel">…</div><div role="tabpanel">…</div></div>` |
| Details | `<details class="more"><summary>More</summary>…</details>` for long material that most readers skip. |
| Table | A plain `<table>`. Add `class="num"` to `th` and `td` that hold numbers. Wide tables scroll inside their frame. |
| Image | `<img src="images/arch.svg" alt="...">` with the file in `source/images/`. The build embeds local images (svg, png, jpg, gif, webp), so the page stays one file. Use it only when no figure type fits. |
| Link in the page | `<a href="#id">`. The build fails when no element has that id. Section ids come from the file names. Give an `h3` an `id` when you link to it. |

### Code

Write the code as it is. Do not escape `<` or `&`. The build escapes it.

```html
<code-block lang="scala" title="Main.scala">
object Main extends App {
  println("hi")
}
</code-block>
<code-block src="code/Main.scala" lines="10-30"></code-block>
```

`lang` is a highlight.js language name or alias (`scala`, `java`, `kotlin`, `python`, `js`, `ts`, `bash`, `sql`, `json`, `yaml`, `toml`, `xml`, `html`, `css`, `go`, `rust`, `ruby`, `swift`, `c`, `cpp`, `cs`, `diff`, `dockerfile`, `makefile`, `graphql`, `proto`, `markdown`). Use `text` for plain output. With `src`, the file extension sets the language. The common indentation of inline code is removed.

Diffs:

```html
<diff-block lang="scala" before="code/v1/Main.scala" after="code/v2/Main.scala" title="Main.scala"></diff-block>
<diff-block lang="json"><before>
{"a": 1}
</before><after>
{"a": 2}
</after></diff-block>
```

Every code block gets a copy button. Every diff gets two: one for the original code and one for the new code. The Code view panel in the top bar holds the global toggles: line wrap for all blocks, and for diffs side by side, show whole files and ignore whitespace. Diffs show the changed lines with 3 lines of context. A reader expands the rest.

Use code only when the document is about code. Do not add code to make the page look technical.

## Figures

`<viz type="TYPE">` holds a JSON spec. The build checks the JSON and fails on an error. Every text value in a spec can be a localized object. Every type takes `title` (needed) and `caption` (optional, may contain inline HTML).

Pick the type by the job:

| Job | Type |
|---|---|
| Compare amounts across categories | `bar` (grouped, stacked, horizontal) |
| Show change over time or an ordered x | `line` |
| Show the parts of one whole, 6 parts at most | `donut` |
| Show components and what flows between them, or a process with branches | `flow` |
| Show who calls whom, in order | `sequence` |
| Show dated events | `timeline` |
| Show a hierarchy (folders, a taxonomy, a breakdown) | `tree` |
| Show one headline number | stat tiles, not a chart |

### bar

```json
{"title": "Latency by stage", "unit": "ms", "categories": ["Embed", "Search"],
 "series": [{"name": "v1", "values": [90, 140]}, {"name": "v2", "values": [80, 120]}],
 "stacked": false, "horizontal": false, "decimals": 1, "categoryLabel": "Stage", "height": 280}
```

One value per category in each series. Use `horizontal` for long category names. Hover shows the values, the legend hides and shows a series, and the Table button shows the numbers.

### line

```json
{"title": "Answers with a source", "unit": "%", "x": ["W1", "W2", "W3"],
 "series": [{"name": "v1", "values": [80, 82, 85]}, {"name": "v2", "values": [null, 88, 90]}],
 "yMin": 0, "xLabel": "Week"}
```

`null` leaves a gap. Up to 4 series get a label at the line end. Hover or the arrow keys move a crosshair.

### donut

```json
{"title": "Where the time goes", "unit": "ms", "centerLabel": "Total",
 "items": [{"label": "Search", "value": 120}, {"label": "Generate", "value": 1000}]}
```

### flow

```json
{"title": "Request path", "direction": "LR",
 "groups": {"core": "Core", "data": "Data"},
 "nodes": [
   {"id": "api", "label": "API gateway", "group": "core", "desc": "Checks the token."},
   {"id": "db", "label": "Vector index", "shape": "db", "group": "data", "desc": "One vector per passage."}
 ],
 "edges": [{"from": "api", "to": "db", "label": "k=10", "style": "dashed"}],
 "steps": [{"nodes": ["api", "db"], "edges": ["api>db"], "text": "The API searches the index."}]}
```

- The layout is automatic. Without `direction` the figure is left to right when it fits, else top to bottom. `"LR"` or `"TB"` forces one.
- `shape`: `box` (default), `pill` (start or end, a person), `db` (storage), `square`, `dashed` (optional or external).
- `group` colors the node and adds a legend entry. `desc` shows when a reader selects the node, with the incoming and outgoing nodes. The description stays on screen when the flow is taller than the window (see [Figures taller than the window](#figures-taller-than-the-window)).
- `steps` (optional) adds Previous, Play, Next and Show all. Each step highlights its nodes and either the listed `edges` (`"from>to"`) or every edge between its nodes, and shows its `text`. A flow with `steps` keeps its step buttons on screen when it is taller than the window (see [Figures taller than the window](#figures-taller-than-the-window)).
- Keep labels short (2 to 4 words). Put the explanation in `desc`. Up to about 12 nodes per figure. Split a bigger system into two figures.

### sequence

```json
{"title": "Calls for one question",
 "actors": [{"id": "c", "label": "Client"}, {"id": "a", "label": "API"}],
 "messages": [
   {"from": "c", "to": "a", "label": "POST /ask", "note": "The client sends the question."},
   {"from": "a", "to": "a", "label": "validate"},
   {"from": "a", "to": "c", "label": "200 OK", "reply": true}
 ]}
```

`reply: true` draws a dashed arrow. A message to the same actor draws a loop. The step buttons walk through the messages and show the `note`. `hint` sets the text that shows before the reader selects a message.

The step buttons keep their place on screen when the diagram is taller than the window (see [Figures taller than the window](#figures-taller-than-the-window)).

#### Figures taller than the window

This applies to every `flow` and every `sequence`.

- The step buttons (Previous, Play, Next, Show all and the step count) are above the diagram, and the description is below it. A `flow` without `steps` has no step buttons.
- When the buttons, the diagram and the longest description do not fit in the window together, the buttons and the description move to a panel right of the diagram. The panel stays on screen while the reader scrolls the diagram. In a `flow` without `steps`, only the description moves to the panel.
- At 900px window width or less, the figure always uses one column, and the button row sticks below the top bar while the figure is on screen.
- Previous, Next and Play scroll the current message or the nodes of the current step into view.
- Print always uses one column.

The widest actor label sets the minimum column width (at least 110px). With the side panel, a diagram with 5 or more actors can scroll sideways in the standard page width. Keep actor labels short, and keep the number of actors small.

### timeline

```json
{"title": "Releases", "groups": {"feat": "Feature", "fix": "Fix"},
 "events": [{"when": "2026-03", "title": "v1", "group": "feat", "desc": "First release."}]}
```

A reader selects an event to read its `desc`. The legend filters the groups.

### tree

```json
{"title": "Repository layout", "openDepth": 1,
 "root": {"label": "app/", "children": [{"label": "api/", "note": "routes", "children": [{"label": "ask.py"}]}]}}
```

Use `items` (an array) instead of `root` for several top-level nodes. `open: true` on a node opens it at the start.

## glossary.json

```json
[
  {"id": "rag", "term": "RAG",
   "full": {"en": "Retrieval-Augmented Generation", "ko": "검색 증강 생성"},
   "def": {"en": "A method that finds related documents first ...", "ko": "관련 문서를 먼저 찾고 ..."},
   "match": ["retrieval-augmented generation"],
   "refs": [{"title": "Lewis et al. 2020", "url": "https://arxiv.org/abs/2005.11401"}]}
]
```

- Add uncommon terms: domain acronyms (RAG, ERP, ROI, SLA, CQRS), jargon, and project names a new reader does not know. Do not add common terms (ID, UUID, AI, API, URL, HTTP, JSON, CPU).
- `term` is the text to find. `match` adds other forms (plural, the long form, the Korean form). A form with no lowercase letter matches only with the same case. Other forms ignore case.
- The page marks every occurrence in the text (not in headings, code, links or figures) with a dotted underline and a tooltip. The tooltip links to the glossary entry. The entry links back to every occurrence and lists `refs`.
- `def` may contain inline HTML. Write it in one or two plain sentences.
- The build warns when a term does not appear in the text. Then use the term in the text, add a `match` form, or remove the entry.
