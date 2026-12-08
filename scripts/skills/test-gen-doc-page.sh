#!/usr/bin/env bash
# Build the example source of gen-doc-page in a temporary folder and check the page in Chrome.
# Needs node, uv and Google Chrome (or Playwright's Chromium). Set KEEP_TEST_DIR=1 to keep the folder with screenshots.
set -u
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL="$REPO/skills/gen-doc-page"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test-gen-doc-page.XXXXXX")"
cleanup() { if [ "${KEEP_TEST_DIR:-0}" = 1 ]; then echo "kept $TMP"; else rm -rf "$TMP"; fi; }
trap cleanup EXIT
fails=0

if node "$SKILL/scripts/build.mjs" --source "$SKILL/assets/example/source" --out "$TMP/page/example.html"; then
  echo "PASS: build of the example source"
else
  echo "FAIL: build of the example source"; exit 1
fi

# The build must fail on a broken source.
mkdir -p "$TMP/bad/sections"
printf '{"id":"bad","title":"Bad","languages":["en"]}\n' > "$TMP/bad/doc-page.json"
printf '<h2>A</h2>\n<a href="#nowhere">x</a>\n<viz type="bar">{not json}</viz>\n' > "$TMP/bad/sections/01-a.html"
if node "$SKILL/scripts/build.mjs" --source "$TMP/bad" --out "$TMP/bad.html" --no-highlight 2> "$TMP/bad.err"; then
  echo "FAIL: build accepts a broken source"; fails=$((fails + 1))
elif grep -q 'link to #nowhere' "$TMP/bad.err" && grep -q 'invalid JSON' "$TMP/bad.err"; then
  echo "PASS: build reports a missing anchor and invalid figure JSON"
else
  echo "FAIL: build error text"; cat "$TMP/bad.err"; fails=$((fails + 1))
fi

# init creates a source that builds.
if node "$SKILL/scripts/init.mjs" --source "$TMP/new/source" --id new-page --title "New page" --langs en,ko --lang-button param >/dev/null &&
   node "$SKILL/scripts/build.mjs" --source "$TMP/new/source" --out "$TMP/new/new-page.html" --no-highlight >/dev/null 2>&1; then
  echo "PASS: init creates a source that builds"
else
  echo "FAIL: init creates a source that builds"; fails=$((fails + 1))
fi
if node "$SKILL/scripts/init.mjs" --source "$TMP/new/source" --id new-page --title "Again" >/dev/null 2>&1; then
  echo "FAIL: init overwrites an existing source"; fails=$((fails + 1))
else
  echo "PASS: init refuses an existing source"
fi

# init writes doc-page.json, not the old site.json.
if [ -f "$TMP/new/source/doc-page.json" ] && [ ! -e "$TMP/new/source/site.json" ]; then
  echo "PASS: init writes doc-page.json"
else
  echo "FAIL: init writes doc-page.json"; ls "$TMP/new/source"; fails=$((fails + 1))
fi

# A source with only the old site.json fails with a message that says to rename it.
mkdir -p "$TMP/old/sections"
printf '{"id":"old","title":"Old","languages":["en"]}\n' > "$TMP/old/site.json"
printf '<h2>A</h2>\n' > "$TMP/old/sections/01-a.html"
if node "$SKILL/scripts/build.mjs" --source "$TMP/old" --out "$TMP/old.html" --no-highlight 2> "$TMP/old.err"; then
  echo "FAIL: build accepts a source with only site.json"; fails=$((fails + 1))
elif grep -qi 'rename site.json to doc-page.json' "$TMP/old.err"; then
  echo "PASS: build tells to rename site.json to doc-page.json"
else
  echo "FAIL: build error text for site.json"; cat "$TMP/old.err"; fails=$((fails + 1))
fi

if node "$SKILL/scripts/init.mjs" --source "$TMP/old" --id old --title "Old" 2> "$TMP/old-init.err"; then
  echo "FAIL: init accepts a source with the old site.json"; fails=$((fails + 1))
elif grep -qi 'rename site.json to doc-page.json' "$TMP/old-init.err" && [ ! -e "$TMP/old/doc-page.json" ]; then
  echo "PASS: init refuses a source with the old site.json"
else
  echo "FAIL: init error text for site.json"; cat "$TMP/old-init.err"; fails=$((fails + 1))
fi

# The built page has the new names.
if grep -q '<meta name="generator" content="gen-doc-page">' "$TMP/page/example.html" &&
   grep -q 'id="doc-page-data"' "$TMP/page/example.html" &&
   ! grep -qE 'gen-doc-site|docsite\.|site-data' "$TMP/page/example.html"; then
  echo "PASS: the page has the gen-doc-page names"
else
  echo "FAIL: the page has the gen-doc-page names"; fails=$((fails + 1))
fi

# Cache folder and variables. HOME is a new folder, so no real cache is used.
# The vendor base points to a closed port, so a build that needs a download fails to get syntax colors.
# The files can be split over the caches of gen-doc-page, the old gen-doc-site and pr-analysis, so merge them.
VENDOR_SRC="$TMP/vendor-merged/vendor"
for d in "$HOME/.cache/pr-analysis/vendor" "$HOME/.cache/gen-doc-site/vendor" "$HOME/.cache/gen-doc-page/vendor"; do
  if [ -d "$d" ]; then mkdir -p "$VENDOR_SRC"; cp -R "$d/." "$VENDOR_SRC/"; fi
done
if ! ls "$VENDOR_SRC"/highlightjs@*/core.min.js "$VENDOR_SRC"/highlightjs@*/python.min.js "$VENDOR_SRC"/highlightjs@*/bash.min.js >/dev/null 2>&1; then
  echo "SKIP: cache tests (no highlight.js cache with core, python and bash, run the example build with network first)"
else
  build_cache() { # $1 = HOME, rest = env assignments. Prints the build output.
    h="$1"; shift
    env -u GEN_DOC_PAGE_CACHE -u GEN_DOC_PAGE_VENDOR_BASE -u GEN_DOC_SITE_CACHE -u GEN_DOC_SITE_VENDOR_BASE \
      HOME="$h" GEN_DOC_PAGE_VENDOR_BASE=http://127.0.0.1:9/ "$@" \
      node "$SKILL/scripts/build.mjs" --source "$SKILL/assets/example/source" --out "$h/out.html" 2>&1
  }
  mkdir -p "$TMP/home1/.cache/gen-doc-page" "$TMP/home2" "$TMP/home3" "$TMP/cache2"
  cp -R "$VENDOR_SRC" "$TMP/home1/.cache/gen-doc-page/vendor"
  cp -R "$VENDOR_SRC" "$TMP/cache2/vendor"
  if build_cache "$TMP/home1" | grep -q '0 downloaded'; then
    echo "PASS: the default cache is ~/.cache/gen-doc-page"
  else
    echo "FAIL: the default cache is ~/.cache/gen-doc-page"; fails=$((fails + 1))
  fi
  if build_cache "$TMP/home2" GEN_DOC_PAGE_CACHE="$TMP/cache2" | grep -q '0 downloaded'; then
    echo "PASS: GEN_DOC_PAGE_CACHE sets the cache folder"
  else
    echo "FAIL: GEN_DOC_PAGE_CACHE sets the cache folder"; fails=$((fails + 1))
  fi
  out3="$(build_cache "$TMP/home3" GEN_DOC_SITE_CACHE="$TMP/cache2")"
  if printf '%s\n' "$out3" | grep -q 'syntax highlighting skipped' && printf '%s\n' "$out3" | grep -q '127.0.0.1:9/'; then
    echo "PASS: GEN_DOC_PAGE_VENDOR_BASE is used and the old GEN_DOC_SITE_CACHE is ignored"
  else
    echo "FAIL: GEN_DOC_PAGE_VENDOR_BASE is used and the old GEN_DOC_SITE_CACHE is ignored"; printf '%s\n' "$out3"; fails=$((fails + 1))
  fi
fi

# No old name is left in the skill folder. The ai-output scripts are copies that must stay identical in every skill.
# Only the lines that tell to rename an old site.json to doc-page.json may name site.json.
renames='site\.json.*doc-page\.json|doc-page\.json.*site\.json|before the rename'
old_names="$(grep -rnE 'gen-doc-site|GEN_DOC_SITE|docsite|site\.json|site\.js|site\.css|site-data|\bSITE\b' "$SKILL" \
  --exclude=ai-output-dir.sh --exclude=ai-output-choices.sh --exclude=migrate-ai-output.sh | grep -vE "$renames")"
site_words="$(grep -rniwE 'sites?' "$SKILL" --exclude=ai-output-dir.sh --exclude=ai-output-choices.sh --exclude=migrate-ai-output.sh | grep -vE "$renames")"
if [ -z "$old_names" ] && [ -z "$site_words" ]; then
  echo "PASS: the skill folder has no old name and no word site"
else
  echo "FAIL: the skill folder has old names or the word site"; printf '%s\n' "$old_names" "$site_words" | head -40; fails=$((fails + 1))
fi

# The same example with "langButton": "param", to check that the language button hides.
mkdir -p "$TMP/param"
cp -R "$SKILL/assets/example/source/." "$TMP/param/"
sed -i.bak 's/"langButton": "show"/"langButton": "param"/' "$TMP/param/doc-page.json"
if ! node "$SKILL/scripts/build.mjs" --source "$TMP/param" --out "$TMP/page/param.html" --no-highlight >/dev/null 2>&1; then
  echo "FAIL: build of the param example"; fails=$((fails + 1))
fi

# The same example with 3 languages (cycle with dots) and 5 languages (menu). The added languages have no text.
for v in "three:en,ko,ja" "five:en,ko,ja,zh-Hans,fr"; do
  name=${v%%:*}; langs=${v#*:}
  mkdir -p "$TMP/$name"
  cp -R "$SKILL/assets/example/source/." "$TMP/$name/"
  node -e 'const f=process.argv[1], j=JSON.parse(require("fs").readFileSync(f,"utf8")); j.languages=process.argv[2].split(","); require("fs").writeFileSync(f, JSON.stringify(j))' "$TMP/$name/doc-page.json" "$langs"
  if ! node "$SKILL/scripts/build.mjs" --source "$TMP/$name" --out "$TMP/page/$name.html" --no-highlight >/dev/null 2>&1; then
    echo "FAIL: build of the $name example"; fails=$((fails + 1))
  fi
done

# Figures that are taller than the window: a top-to-bottom flow with 14 nodes, a short flow and a sequence with 26 messages, all with steps,
# and the same short flow and tall flow without steps.
mkdir -p "$TMP/tall/sections"
printf '{"id":"tall","title":"Tall figures","languages":["en"]}\n' > "$TMP/tall/doc-page.json"
printf '[]\n' > "$TMP/tall/glossary.json"
node -e '
const n = 14, ids = Array.from({ length: n }, (_, i) => "n" + (i + 1));
const tall = { title: "Tall flow", direction: "TB",
  nodes: ids.map((id, i) => ({ id, label: "Node " + (i + 1), desc: "Node " + (i + 1) + " does one thing." })),
  edges: ids.slice(1).map((id, i) => ({ from: ids[i], to: id })),
  steps: [{ nodes: ["n1", "n2"], text: "The first two nodes." }, { nodes: ["n13", "n14"], text: "The last two nodes." }, { nodes: ["n7"], text: "The node in the middle." }] };
const short = { title: "Short flow", groups: { x: "X", y: "Y" }, nodes: [{ id: "a", label: "A", group: "x" }, { id: "b", label: "B", group: "y" }],
  edges: [{ from: "a", to: "b" }], steps: [{ nodes: ["a", "b"], text: "A calls B." }] };
const seq = { title: "Tall sequence", actors: [{ id: "c", label: "Client" }, { id: "s", label: "Server" }],
  messages: Array.from({ length: 26 }, (_, i) => ({ from: i % 2 ? "s" : "c", to: i % 2 ? "c" : "s", label: "call " + (i + 1), reply: i % 2 === 1 })) };
const noSteps = (s, title) => Object.assign({}, s, { title, steps: undefined });
const fig = (t, s) => "<viz type=\"" + t + "\">" + JSON.stringify(s) + "</viz>\n";
require("fs").writeFileSync(process.argv[1], "<h2>Figures</h2>\n" + "<p>Start.</p>\n".repeat(30) + "<p>Short.</p>\n" + fig("flow", short) + "<p>Tall.</p>\n" + fig("flow", tall) + "<p>Sequence.</p>\n" + fig("sequence", seq) +
  "<p>Short without steps.</p>\n" + fig("flow", noSteps(short, "Short flow without steps")) + "<p>Tall without steps.</p>\n" + fig("flow", noSteps(tall, "Tall flow without steps")) + "<p>End.</p>\n".repeat(30));
' "$TMP/tall/sections/01-figures.html"
if ! node "$SKILL/scripts/build.mjs" --source "$TMP/tall" --out "$TMP/page/tall.html" --no-highlight >/dev/null 2>&1; then
  echo "FAIL: build of the tall figures example"; fails=$((fails + 1))
fi

if uv run --quiet "$REPO/scripts/skills/test_gen_doc_page.py" "$TMP/page/example.html" "$TMP/shots"; then :; else fails=$((fails + 1)); fi
if [ "$fails" = 0 ]; then echo "all tests passed"; else echo "$fails test group(s) failed"; exit 1; fi
