#!/usr/bin/env bash
# Build the example source of gen-doc-site in a temporary folder and check the page in Chrome.
# Needs node, uv and Google Chrome (or Playwright's Chromium). Set KEEP_TEST_DIR=1 to keep the folder with screenshots.
set -u
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL="$REPO/skills/gen-doc-site"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test-gen-doc-site.XXXXXX")"
cleanup() { if [ "${KEEP_TEST_DIR:-0}" = 1 ]; then echo "kept $TMP"; else rm -rf "$TMP"; fi; }
trap cleanup EXIT
fails=0

if node "$SKILL/scripts/build.mjs" --source "$SKILL/assets/example/source" --out "$TMP/site/example.html"; then
  echo "PASS: build of the example source"
else
  echo "FAIL: build of the example source"; exit 1
fi

# The build must fail on a broken source.
mkdir -p "$TMP/bad/sections"
printf '{"id":"bad","title":"Bad","languages":["en"]}\n' > "$TMP/bad/site.json"
printf '<h2>A</h2>\n<a href="#nowhere">x</a>\n<viz type="bar">{not json}</viz>\n' > "$TMP/bad/sections/01-a.html"
if node "$SKILL/scripts/build.mjs" --source "$TMP/bad" --out "$TMP/bad.html" --no-highlight 2> "$TMP/bad.err"; then
  echo "FAIL: build accepts a broken source"; fails=$((fails + 1))
elif grep -q 'link to #nowhere' "$TMP/bad.err" && grep -q 'invalid JSON' "$TMP/bad.err"; then
  echo "PASS: build reports a missing anchor and invalid figure JSON"
else
  echo "FAIL: build error text"; cat "$TMP/bad.err"; fails=$((fails + 1))
fi

# init creates a source that builds.
if node "$SKILL/scripts/init.mjs" --source "$TMP/new/source" --id new-site --title "New site" --langs en,ko --lang-button param >/dev/null &&
   node "$SKILL/scripts/build.mjs" --source "$TMP/new/source" --out "$TMP/new/new-site.html" --no-highlight >/dev/null 2>&1; then
  echo "PASS: init creates a source that builds"
else
  echo "FAIL: init creates a source that builds"; fails=$((fails + 1))
fi
if node "$SKILL/scripts/init.mjs" --source "$TMP/new/source" --id new-site --title "Again" >/dev/null 2>&1; then
  echo "FAIL: init overwrites an existing source"; fails=$((fails + 1))
else
  echo "PASS: init refuses an existing source"
fi

# The same example with "langButton": "param", to check that the language button hides.
mkdir -p "$TMP/param"
cp -R "$SKILL/assets/example/source/." "$TMP/param/"
sed -i.bak 's/"langButton": "show"/"langButton": "param"/' "$TMP/param/site.json"
if ! node "$SKILL/scripts/build.mjs" --source "$TMP/param" --out "$TMP/site/param.html" --no-highlight >/dev/null 2>&1; then
  echo "FAIL: build of the param example"; fails=$((fails + 1))
fi

# The same example with 3 languages (cycle with dots) and 5 languages (menu). The added languages have no text.
for v in "three:en,ko,ja" "five:en,ko,ja,zh-Hans,fr"; do
  name=${v%%:*}; langs=${v#*:}
  mkdir -p "$TMP/$name"
  cp -R "$SKILL/assets/example/source/." "$TMP/$name/"
  node -e 'const f=process.argv[1], j=JSON.parse(require("fs").readFileSync(f,"utf8")); j.languages=process.argv[2].split(","); require("fs").writeFileSync(f, JSON.stringify(j))' "$TMP/$name/site.json" "$langs"
  if ! node "$SKILL/scripts/build.mjs" --source "$TMP/$name" --out "$TMP/site/$name.html" --no-highlight >/dev/null 2>&1; then
    echo "FAIL: build of the $name example"; fails=$((fails + 1))
  fi
done

if uv run --quiet "$REPO/scripts/skills/test_gen_doc_site.py" "$TMP/site/example.html" "$TMP/shots"; then :; else fails=$((fails + 1)); fi
if [ "$fails" = 0 ]; then echo "all tests passed"; else echo "$fails test group(s) failed"; exit 1; fi
