#!/bin/bash
# Runs setup-metals-mcp.sh against throwaway Git repositories and folders, and checks the results. It never touches a
# real project, the real home folder or the real Git config.
#
# Usage:
#   bash scripts/skills/test-setup-metals-mcp.sh
#
# Environment variables:
#   BASH_UNDER_TEST  bash used to run the script (default: /bin/bash)
#   KEEP_TEST_DIR=1  keep the work folder even when every check passes

# shellcheck disable=SC2319 # each check receives the status of the condition written right before it
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT="$HERE/../../skills/setup-metals-mcp/scripts/setup-metals-mcp.sh"
BASH_UNDER_TEST="${BASH_UNDER_TEST:-/bin/bash}"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/test-setup-metals-mcp.XXXXXX") || exit 1
WORK=$(cd "$WORK" && pwd -P)
PASSES=0
FAILS=0
CASE=""

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] || [ -n "${FORCE_COLOR:-}" ]; then
  GREEN=$'\033[32m'; RED=$'\033[31m'; RESET=$'\033[0m'
else
  GREEN=""; RED=""; RESET=""
fi

check() { # name, status
  if [ "$2" -eq 0 ]; then
    echo "${GREEN}PASS${RESET} $1"
    PASSES=$((PASSES + 1))
  else
    echo "${RED}FAIL${RESET} $1"
    FAILS=$((FAILS + 1))
    if [ -n "$CASE" ]; then
      echo "  --- out ---"; cat "$CASE/out" 2>/dev/null
      echo "  --- err ---"; cat "$CASE/err" 2>/dev/null
    fi
  fi
}

# Makes a case folder with its own home, a fake metals-mcp on PATH, and a Git repository at p/ unless $2 is "nogit".
new_case() { # name, [nogit]
  local c="$WORK/$1"
  mkdir -p "$c/home/.config/git" "$c/tmp" "$c/bin" "$c/p"
  printf '#!/bin/sh\nexit 0\n' > "$c/bin/metals-mcp"
  chmod +x "$c/bin/metals-mcp"
  if [ "${2:-}" != "nogit" ]; then
    git -C "$c/p" init -q
  fi
  printf '%s\n' "$c"
}

git_env() { # case folder
  printf '%s\n' HOME="$1/home" XDG_CONFIG_HOME="$1/home/.config" GIT_CONFIG_NOSYSTEM=1 TMPDIR="$1/tmp"
}

# Runs the script in <case>/<dir> (default: p). Extra arguments go to the script.
run_in() { # case folder, dir under the case, script arguments...
  local c="$1" d="$2"; shift 2
  # shellcheck disable=SC2046 # git_env prints one VAR=value per line, without spaces
  (cd "$c/$d" && env -u GIT_CONFIG_GLOBAL -u CLAUDE_CONFIG_DIR $(git_env "$c") PATH="$c/bin:$PATH" \
    "$BASH_UNDER_TEST" "$SCRIPT" ${1+"$@"} >"$c/out" 2>"$c/err"; echo $? >"$c/rc")
}

run() { # case folder, script arguments...
  local c="$1"; shift
  run_in "$c" p ${1+"$@"}
}

rc() { cat "$1/rc"; }

entry() { # case folder, jq path under .mcpServers["metals-mcp"]
  jq -r ".mcpServers[\"metals-mcp\"]$2" "$1/p/.mcp.json"
}

# shellcheck disable=SC2012 # ls -ld on one path, only the permission column is used
snap() {
  (cd "$1" && find . -path ./.git -prune -o -print | LC_ALL=C sort | while IFS= read -r f; do
    if [ -f "$f" ]; then
      printf '%s %s %s\n' "$f" "$(cksum < "$f")" "$(ls -ld "$f" | cut -c1-10)"
    else
      printf '%s\n' "$f"
    fi
  done)
}

# shellcheck disable=SC2016 # the text is the wrapper script, so nothing is expanded here
EXPECTED_WRAPPER='#!/bin/sh
# Self-locate the project root from this script'"'"'s own path, independent of cwd.
# .claude/metals-mcp.sh  ->  project root is one level up from .claude/
scriptdir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
root=$(CDPATH= cd -- "$scriptdir/.." && pwd -P)
exec metals-mcp --workspace "$root" --transport stdio'

command -v jq >/dev/null 2>&1 || { echo "jq is required"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "git is required"; exit 1; }

# --- a new Git repository, no global gitignore: everything is created ---
CASE=$(new_case fresh)
mkdir -p "$CASE/p/sub/dir"
run_in "$CASE" p/sub/dir
check "fresh: exit 0" "$(rc "$CASE")"
[ "$(cat "$CASE/p/.claude/metals-mcp.sh")" = "$EXPECTED_WRAPPER" ]
check "fresh: the wrapper is at the root of the repository, not in the current folder" $?
[ -x "$CASE/p/.claude/metals-mcp.sh" ]
check "fresh: the wrapper is executable" $?
[ "$(entry "$CASE" .command)" = "$CASE/p/.claude/metals-mcp.sh" ] && [ "$(entry "$CASE" .type)" = "stdio" ]
check "fresh: .mcp.json has the absolute path of the wrapper" $?
[ "$(cat "$CASE/p/.gitignore")" = ".mcp.json" ]
check "fresh: auto adds .mcp.json to .gitignore when Git does not ignore it" $?
[ ! -e "$CASE/p/sub/dir/.mcp.json" ] && [ ! -e "$CASE/p/sub/dir/.claude" ]
check "fresh: nothing is written in the current folder" $?

# --- a second run changes nothing ---
before=$(snap "$CASE/p")
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ "$(snap "$CASE/p")" = "$before" ] && grep -q 'already up to date' "$CASE/out"
check "rerun: nothing changes" $?

# --- the wrapper works: it runs metals-mcp with the project root, also from another folder ---
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/args"\n' "$CASE" > "$CASE/bin/metals-mcp"
(cd "$CASE/home" && PATH="$CASE/bin:$PATH" "$CASE/p/.claude/metals-mcp.sh")
[ "$(tr '\n' ' ' < "$CASE/args")" = "--workspace $CASE/p --transport stdio " ]
check "wrapper: runs metals-mcp --workspace <root> --transport stdio from another folder" $?

# --- the global gitignore already ignores .mcp.json ---
CASE=$(new_case global)
printf '/.mcp.json\n' > "$CASE/home/.config/git/ignore"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ ! -e "$CASE/p/.gitignore" ] && grep -q 'Git already ignores .mcp.json' "$CASE/out"
check "auto + global gitignore: .gitignore is not created" $?

CASE=$(new_case global-add)
printf '.mcp.json\n' > "$CASE/home/.config/git/ignore"
run "$CASE" --gitignore add
[ "$(rc "$CASE")" = 0 ] && [ "$(cat "$CASE/p/.gitignore")" = ".mcp.json" ]
check "add + global gitignore: .mcp.json is added to the project's .gitignore" $?

CASE=$(new_case global-exclude)
printf '.mcp.json\n' >> "$CASE/p/.git/info/exclude"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ ! -e "$CASE/p/.gitignore" ]
check "auto + .git/info/exclude: .gitignore is not created" $?

CASE=$(new_case excludesfile)
printf '.mcp.json\n' > "$CASE/home/my-ignore"
printf '[core]\n\texcludesFile = %s\n' "$CASE/home/my-ignore" > "$CASE/home/.gitconfig"
run "$CASE" --gitignore=auto
[ "$(rc "$CASE")" = 0 ] && [ ! -e "$CASE/p/.gitignore" ]
check "auto + core.excludesFile: .gitignore is not created" $?

# --- the project's .gitignore ---
CASE=$(new_case project-has)
printf 'target/\n/.mcp.json\n' > "$CASE/p/.gitignore"
run "$CASE" --gitignore add
[ "$(rc "$CASE")" = 0 ] && [ "$(cat "$CASE/p/.gitignore")" = "$(printf 'target/\n/.mcp.json')" ]
check "add + the project's .gitignore has it: no second line" $?

CASE=$(new_case no-newline)
printf 'target/' > "$CASE/p/.gitignore"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ "$(cat "$CASE/p/.gitignore")" = "$(printf 'target/\n.mcp.json')" ]
check "auto: a .gitignore with no newline at the end gets .mcp.json on a new line" $?

CASE=$(new_case skip)
run "$CASE" --gitignore skip
[ "$(rc "$CASE")" = 0 ] && [ ! -e "$CASE/p/.gitignore" ] && [ -f "$CASE/p/.mcp.json" ]
check "skip: .gitignore is not created" $?

CASE=$(new_case tracked)
printf '{}\n' > "$CASE/p/.mcp.json"
git -C "$CASE/p" add -f .mcp.json
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && grep -q 'Git tracks .mcp.json' "$CASE/err"
check "tracked .mcp.json: a warning" $?

# --- outside Git ---
CASE=$(new_case nogit nogit)
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ "$(cat "$CASE/p/.gitignore")" = ".mcp.json" ] && [ "$(entry "$CASE" .command)" = "$CASE/p/.claude/metals-mcp.sh" ]
check "outside Git: auto writes .gitignore, the current folder is the project" $?

# --- --project ---
CASE=$(new_case project-opt)
mkdir -p "$CASE/p/sub"
run_in "$CASE" . --project p/sub
[ "$(rc "$CASE")" = 0 ] && [ -f "$CASE/p/sub/.claude/metals-mcp.sh" ] && [ -f "$CASE/p/sub/.mcp.json" ] && [ ! -e "$CASE/p/.mcp.json" ]
check "--project: uses the given folder as it is" $?

run_in "$CASE" . --project "$CASE/missing"
[ "$(rc "$CASE")" = 1 ]
check "--project with a missing folder: exit 1" $?

# --- a worktree gets its own .mcp.json ---
CASE=$(new_case worktree)
git -C "$CASE/p" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$CASE/p" worktree add -q "$CASE/wt" 2>/dev/null
run_in "$CASE" wt
[ "$(rc "$CASE")" = 0 ] && [ "$(jq -r '.mcpServers["metals-mcp"].command' "$CASE/wt/.mcp.json")" = "$CASE/wt/.claude/metals-mcp.sh" ] && [ ! -e "$CASE/p/.mcp.json" ]
check "worktree: .mcp.json in the worktree points to the wrapper of the worktree" $?

# --- an existing .mcp.json ---
CASE=$(new_case existing)
cat > "$CASE/p/.mcp.json" <<'EOF'
{
  "mcpServers": {
    "other": { "command": "other-server" },
    "metals-mcp": {
      "type": "stdio",
      "command": "sh",
      "args": ["-c", "metals-mcp --workspace \"$PWD\" --transport stdio"],
      "env": { "JAVA_HOME": "/opt/java" }
    }
  },
  "extra": true
}
EOF
run "$CASE"
[ "$(rc "$CASE")" = 0 ] &&
  [ "$(jq -r '.mcpServers.other.command' "$CASE/p/.mcp.json")" = "other-server" ] &&
  [ "$(jq -r '.extra' "$CASE/p/.mcp.json")" = "true" ] &&
  [ "$(entry "$CASE" .env.JAVA_HOME)" = "/opt/java" ] &&
  [ "$(entry "$CASE" .args)" = "null" ] &&
  [ "$(entry "$CASE" .command)" = "$CASE/p/.claude/metals-mcp.sh" ] &&
  grep -q 'Replace metals-mcp' "$CASE/out"
check "existing .mcp.json: keeps other entries and env, removes args, sets command" $?

for bad in 'not json' '[1]' '{"mcpServers": []}' '{"mcpServers": {"metals-mcp": "x"}}'; do
  CASE=$(new_case "bad-$(printf '%s' "$bad" | cksum | cut -d' ' -f1)")
  printf '%s\n' "$bad" > "$CASE/p/.mcp.json"
  run "$CASE"
  [ "$(rc "$CASE")" = 1 ] && [ "$(cat "$CASE/p/.mcp.json")" = "$bad" ]
  check "bad .mcp.json ($bad): exit 1, file not changed" $?
done

CASE=$(new_case blank)
printf '  \n' > "$CASE/p/.mcp.json"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ "$(entry "$CASE" .type)" = "stdio" ]
check "blank .mcp.json: written" $?

CASE=$(new_case symlink)
printf '{}\n' > "$CASE/real.json"
ln -s ../real.json "$CASE/p/.mcp.json"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ -L "$CASE/p/.mcp.json" ] && [ "$(jq -r '.mcpServers["metals-mcp"].type' "$CASE/real.json")" = "stdio" ]
check "symbolic link .mcp.json: the link stays, the target changes" $?

# --- an existing wrapper ---
CASE=$(new_case wrapper-custom)
mkdir -p "$CASE/p/.claude"
printf '#!/bin/sh\nexport JAVA_HOME=/opt/java\n' > "$CASE/p/.claude/metals-mcp.sh"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ "$(cat "$CASE/p/.claude/metals-mcp.sh")" = "$(printf '#!/bin/sh\nexport JAVA_HOME=/opt/java')" ] &&
  [ -x "$CASE/p/.claude/metals-mcp.sh" ] && grep -q 'different from the wrapper' "$CASE/err"
check "different wrapper: kept, made executable, warning" $?

run "$CASE" --force
[ "$(rc "$CASE")" = 0 ] && [ "$(cat "$CASE/p/.claude/metals-mcp.sh")" = "$EXPECTED_WRAPPER" ] && [ -x "$CASE/p/.claude/metals-mcp.sh" ] &&
  compgen -G "$CASE/p/.claude/metals-mcp.sh.bak.*" >/dev/null
check "different wrapper + --force: replaced after a backup" $?

CASE=$(new_case wrapper-mode)
mkdir -p "$CASE/p/.claude"
printf '%s\n' "$EXPECTED_WRAPPER" > "$CASE/p/.claude/metals-mcp.sh"
chmod 644 "$CASE/p/.claude/metals-mcp.sh"
run "$CASE"
[ "$(rc "$CASE")" = 0 ] && [ -x "$CASE/p/.claude/metals-mcp.sh" ]
check "same wrapper that is not executable: made executable" $?

# --- --dry-run ---
CASE=$(new_case dry)
printf '{"mcpServers": {"other": {}}}\n' > "$CASE/p/.mcp.json"
before=$(snap "$CASE/p")
run "$CASE" --dry-run
[ "$(rc "$CASE")" = 0 ] && [ "$(snap "$CASE/p")" = "$before" ] && grep -q '^Would write .*metals-mcp.sh' "$CASE/out" &&
  grep -q '^Would add metals-mcp' "$CASE/out" && grep -q '^Would write .*\.gitignore' "$CASE/out"
check "--dry-run: reports and changes nothing" $?

# --- piped into bash, as curl ... | bash -s -- does ---
CASE=$(new_case pipe)
# shellcheck disable=SC2046
(cd "$CASE/p" && env -u GIT_CONFIG_GLOBAL -u CLAUDE_CONFIG_DIR $(git_env "$CASE") PATH="$CASE/bin:$PATH" \
  "$BASH_UNDER_TEST" -s -- --gitignore skip < "$SCRIPT" >"$CASE/out" 2>"$CASE/err"; echo $? >"$CASE/rc")
[ "$(rc "$CASE")" = 0 ] && [ -x "$CASE/p/.claude/metals-mcp.sh" ] && [ -f "$CASE/p/.mcp.json" ] && [ ! -e "$CASE/p/.gitignore" ]
check "piped into bash -s --: works with options" $?

# --- warnings and usage ---
CASE=$(new_case warn)
rm "$CASE/bin/metals-mcp"
printf '{"mcpServers": {"metals-mcp": {"command": "metals-mcp", "args": ["--transport", "stdio"]}}}\n' > "$CASE/home/.claude.json"
# shellcheck disable=SC2046
(cd "$CASE/p" && env -u GIT_CONFIG_GLOBAL -u CLAUDE_CONFIG_DIR $(git_env "$CASE") PATH="$(dirname "$(command -v jq)"):$(dirname "$(command -v git)"):/usr/bin:/bin" \
  "$BASH_UNDER_TEST" "$SCRIPT" >"$CASE/out" 2>"$CASE/err"; echo $? >"$CASE/rc")
[ "$(rc "$CASE")" = 0 ] && grep -q 'metals-mcp is not on PATH' "$CASE/err" && grep -q 'user-scope metals-mcp entry' "$CASE/err"
check "warnings: metals-mcp not on PATH, user-scope entry without --workspace" $?

CASE=$(new_case usage)
run "$CASE" --nope
[ "$(rc "$CASE")" = 2 ] && [ ! -e "$CASE/p/.mcp.json" ]
check "unknown option: exit 2, nothing written" $?
run "$CASE" --gitignore always
[ "$(rc "$CASE")" = 2 ]
check "bad --gitignore value: exit 2" $?
run "$CASE" --help
[ "$(rc "$CASE")" = 0 ] && grep -q -- '--gitignore auto' "$CASE/out" && [ ! -e "$CASE/p/.mcp.json" ]
check "--help: prints the options" $?

echo
echo "$PASSES passed, $FAILS failed"
if [ "$FAILS" -eq 0 ] && [ -z "${KEEP_TEST_DIR:-}" ]; then
  rm -rf "$WORK"
else
  echo "Work folder: $WORK"
fi
[ "$FAILS" -eq 0 ]
