```
gen-doc-site - single-page HTML documentation site with a fixed, reusable UI

USAGE
  /gen-doc-site <what the site explains, paths, URLs>
  /gen-doc-site <...> short-name=<name>
  /gen-doc-site <...> bilingual | multilingual | lang-mode[:on] [languages] [hide | hidden]
  /gen-doc-site update <short-name> <what to change>
  /gen-doc-site --help

ARGUMENTS
  short-name=<name>     Folder and file name (lowercase letters, digits, -).
                        When omitted, the intake proposes one.
  bilingual, multilingual, bi-lingual, multi-lingual, lang-mode, lang-mode:on,
  or words such as "support both English and Korean"
                        Turn on more than one language. Without them the site
                        has one language, and the skill does not ask. When no
                        languages are named, the skill asks for them. The primary
                        language is the one you write the request in, else the
                        skill asks.
  hide, hidden          With the words above, in any position: show the language
                        button only when the address has ?lang-mode=on.
                          /gen-doc-site lang-mode:on English, Korean hide
                          /gen-doc-site hidden multilingual
  LANGUAGE BUTTON       2 languages: a click switches (EN / 한).
                        3 languages: a click goes to the next one, dots show where.
                        4 or more: a click or l opens a menu with native names.
  update <short-name>   Change an existing site: edit its source and build again.
  --help                Print this help and stop.

OUTPUT
  When the current folder is for the doc site itself:
    ./docs/<short-name>/<short-name>.html
    ./docs/<short-name>/source/
  When the site is supplementary docs for a project, in the AI output folder
  (the project's .ai, the central ~/.ai/<project>, or a folder you type):
    <output>/docs/<short-name>/<short-name>.html
    <output>/docs/<short-name>/source/
  The source folder is what you edit. The build writes the HTML file.

WHAT THE PAGE HAS
  Top bar: search with results in context (/ focuses it, scope Whole page or
  Current section), Move to top, page width (standard, wide, full), theme
  (System, Light, Dark), zoom panel (50 to 200%, scales the text, figures, code
  and tables of the content), color vision deficiency
  colors, Code view panel when the page has code, language button, and ? for
  the keyboard shortcuts at the very right.
  The zoom, Code view and shortcut panels float: they stay open while you
  use the page, close with their x button, and move when you drag their title.
  Left sidebar: outline, resizable, collapses to a narrow bar with an expand
  button and an outline button that opens the outline in a pop-up.
  Glossary: tooltips on uncommon terms, entries that link to every occurrence.
  Figures: bar, line, donut, flow (with steps), sequence (with steps), timeline, tree.
  Code: syntax colors (Atelier Dune Light, Atom One Dark), copy, global line wrap.
  Diffs: copy the original code or the new code, side by side, show whole files,
  ignore whitespace, all toggles global.

SHORTCUTS (not while you type in a text box)
  /  search           [  collapse or expand the outline    v  color vision deficiency colors
  c  Code view panel  z  zoom panel                         w  page width
  t  move to top      l  next language, or the language menu with 4 or more   ?  this list
  Esc  close the pop-up that has the focus, else the last one opened
  In the zoom panel:  <- and ->  zoom out and in by 10%    r  reset to 100%

URL PARAMETERS
  theme=system|light|dark   width=standard|wide|full   zoom=50..200   cvd=on|off
  lang=<code>   lang-mode=on   scope=section   wrap=on|off   split=on|off
  full=on|off   ws=on|off

REQUIREMENTS
  Node 18 or newer. Network access on the first build that has code: the build
  downloads highlight.js 11.12.0 into ~/.cache/gen-doc-site and checks the
  pinned SHA-256 sums. GEN_DOC_SITE_CACHE sets another cache folder,
  GEN_DOC_SITE_VENDOR_BASE a mirror that serves jsDelivr paths. Without network
  the page builds without syntax colors. The page itself needs no network.
```
