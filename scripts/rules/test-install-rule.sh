#!/bin/bash
# Runs install-rule.sh against throwaway home and project folders and checks the results. It never touches the real
# agent config folders. It needs bash, git and curl (for file:// downloads), and no network access.
#
# Usage:
#   bash scripts/rules/test-install-rule.sh
#
# Environment variables:
#   SH_UNDER_TEST    shell used to run the installer (default: /bin/sh)
#   KEEP_TEST_DIR=1  keep the work folder even when every check passes
#   NO_COLOR=1       no color. FORCE_COLOR=1 keeps the color in a pipe

# shellcheck disable=SC2319 # each check receives the status of the condition written right before it
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
INSTALLER="$HERE/install-rule.sh"
RULES="$(cd "$HERE/../../rules" && pwd)"
RULE="$RULES/Clear-Writing.md"
SH_UNDER_TEST="${SH_UNDER_TEST:-/bin/sh}"
START='<!-- rule:Clear-Writing:start -->'
END='<!-- rule:Clear-Writing:end -->'

if { [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; } || [ -n "${FORCE_COLOR:-}" ]; then
  GREEN=$'\033[32m'; RED=$'\033[31m'; YELLOW=$'\033[33m'; RESET=$'\033[0m'
else
  GREEN=; RED=; YELLOW=; RESET=
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/test-install-rule.XXXXXX") || exit 1
PASSES=0
FAILS=0
SKIPS=0
# The case folder whose out and err are printed when a check fails.
CASE=""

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

skip() { # name, reason
  echo "${YELLOW}SKIP${RESET} $1 ($2)"
  SKIPS=$((SKIPS + 1))
}

new_case() {
  local c="$WORK/$1"
  mkdir -p "$c/home" "$c/tmp" "$c/project"
  printf '%s\n' "$c"
}

# Runs the installer with the arguments, in the project folder of the case.
run() {
  local c="$1"; shift
  (cd "$c/project" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u RULE_BASE_URL HOME="$c/home" TMPDIR="$c/tmp" \
    "$SH_UNDER_TEST" "$INSTALLER" "$@" >"$c/out" 2>"$c/err"; echo $? >"$c/rc")
}

# Runs the installer with environment variables first: run_env <case> VAR=value... -- <arguments>.
run_env() {
  local c="$1"; shift
  local vars=()
  while [ $# -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
  shift
  (cd "$c/project" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u RULE_BASE_URL HOME="$c/home" TMPDIR="$c/tmp" \
    "${vars[@]}" "$SH_UNDER_TEST" "$INSTALLER" "$@" >"$c/out" 2>"$c/err"; echo $? >"$c/rc")
}

# Pipes the installer into the shell, as `curl ... | sh -s -- <arguments>` does. The rule comes from RULE_BASE_URL.
run_remote() {
  local c="$1" base="$2"; shift 2
  (cd "$c/project" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME HOME="$c/home" TMPDIR="$c/tmp" RULE_BASE_URL="$base" \
    "$SH_UNDER_TEST" -s -- "$@" <"$INSTALLER" >"$c/out" 2>"$c/err"; echo $? >"$c/rc")
}

rc() { cat "$1/rc"; }

snap() {
  (cd "$1" && find . | LC_ALL=C sort | while IFS= read -r f; do
    if [ -L "$f" ]; then
      printf '%s -> %s\n' "$f" "$(readlink "$f")"
    elif [ -f "$f" ]; then
      printf '%s %s\n' "$f" "$(cksum <"$f")"
    else
      printf '%s\n' "$f"
    fi
  done)
}

backups() { # folder
  find "$1" -name '*.bak.*' | wc -l | tr -d ' '
}

# The block that the installer writes for the default rule.
expected_block() {
  printf '%s\n' "$START"
  cat "$RULE"
  printf '%s\n' "$END"
}

# --- usage ---

CASE=$(new_case usage)
run "$CASE"
check "no agent: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
run "$CASE" --agent vim
check "unknown agent: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
run "$CASE" --agent claude --rule ../x
check "rule name with a slash: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
run "$CASE" --agent claude --rule .hidden
check "rule name with a leading dot: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
run "$CASE" --print --agent claude
check "--print with --agent: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
run "$CASE" --apply --print
check "--apply with --print: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
run "$CASE" --agent claude --rule No-Such-Rule
check "missing rule in a clone: exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"

# --- --print ---

CASE=$(new_case print)
run "$CASE" --print --rule Clear-Writing
check "--print: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "--print: prints the rule" "$(cmp -s "$CASE/out" "$RULE"; echo $?)"

# --- dry run ---

CASE=$(new_case dry)
mkdir -p "$CASE/home/.claude" "$CASE/home/.codex" "$CASE/home/.gemini" "$CASE/home/.devin"
before=$(snap "$CASE/home")
run "$CASE" --agent all --agent agents --rule Clear-Writing
check "dry run: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "dry run: changes nothing in home" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"
check "dry run: no project AGENTS.md" "$([ ! -e "$CASE/project/AGENTS.md" ]; echo $?)"
check "dry run: says create for claude" "$(grep -q "^create $CASE/home/.claude/rules/Clear-Writing.md (claude, Clear-Writing)$" "$CASE/out"; echo $?)"
check "dry run: says dry run" "$(grep -q '^dry run: nothing was changed' "$CASE/out"; echo $?)"

# --- claude ---

CASE=$(new_case claude)
mkdir -p "$CASE/home/.claude"
run "$CASE" --apply --agent claude --rule Clear-Writing
check "claude: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "claude: writes the rule file" "$(cmp -s "$CASE/home/.claude/rules/Clear-Writing.md" <(expected_block); echo $?)"
run "$CASE" --apply --agent claude --rule Clear-Writing
check "claude: second run says unchanged" "$(grep -q '^unchanged ' "$CASE/out"; echo $?)"
check "claude: second run makes no backup" "$([ "$(backups "$CASE/home")" = 0 ]; echo $?)"
printf 'my edit\n' >>"$CASE/home/.claude/rules/Clear-Writing.md"
run "$CASE" --agent claude --rule Clear-Writing
check "claude: dry run says outdated" "$(grep -q '^outdated ' "$CASE/out"; echo $?)"
check "claude: dry run shows a diff" "$(grep -q '^-my edit$' "$CASE/out"; echo $?)"
run "$CASE" --apply --agent claude --rule Clear-Writing
check "claude: outdated file is replaced" "$(cmp -s "$CASE/home/.claude/rules/Clear-Writing.md" <(expected_block); echo $?)"
check "claude: outdated file is backed up" "$([ "$(backups "$CASE/home")" = 1 ]; echo $?)"

CASE=$(new_case claude-config-dir)
mkdir -p "$CASE/other"
run_env "$CASE" CLAUDE_CONFIG_DIR="$CASE/other" -- --apply --agent claude --rule Clear-Writing
check "claude: uses CLAUDE_CONFIG_DIR" "$(cmp -s "$CASE/other/rules/Clear-Writing.md" <(expected_block); echo $?)"

CASE=$(new_case claude-conflict)
mkdir -p "$CASE/home/.claude/rules"
printf '# My own rule\n' >"$CASE/home/.claude/rules/Clear-Writing.md"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent claude --rule Clear-Writing
check "claude: a different file with the same name, exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
check "claude: a different file with the same name, says conflict" "$(grep -q '^conflict ' "$CASE/out"; echo $?)"
check "claude: a different file with the same name, file unchanged" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"
run "$CASE" --agent claude --rule Clear-Writing
check "claude: a different file with the same name, dry run says conflict" "$(grep -q '^conflict ' "$CASE/out"; echo $?)"
run "$CASE" --apply --force --agent claude --rule Clear-Writing
check "claude: --force, exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "claude: --force replaces the file" "$(cmp -s "$CASE/home/.claude/rules/Clear-Writing.md" <(expected_block); echo $?)"
check "claude: --force backs up the old file" "$(cat "$CASE/home/.claude/rules/Clear-Writing.md.bak."* | grep -qx '# My own rule'; echo $?)"

CASE=$(new_case claude-hand-copy)
mkdir -p "$CASE/home/.claude/rules"
cp "$RULE" "$CASE/home/.claude/rules/Clear-Writing.md"
run "$CASE" --apply --agent claude --rule Clear-Writing
check "claude: a copy of the rule without markers is updated" "$(cmp -s "$CASE/home/.claude/rules/Clear-Writing.md" <(expected_block); echo $?)"

CASE=$(new_case claude-missing)
run "$CASE" --apply --agent claude --rule Clear-Writing
check "claude: no config folder, skip" "$(grep -q '^skip claude ' "$CASE/out"; echo $?)"
check "claude: no config folder, nothing created" "$([ ! -e "$CASE/home/.claude" ]; echo $?)"

# --- codex (block) ---

CASE=$(new_case codex)
mkdir -p "$CASE/home/.codex"
printf 'line 1\nline 2' >"$CASE/home/.codex/AGENTS.md"
run "$CASE" --apply --agent chatgpt --rule Clear-Writing
check "codex: alias chatgpt, exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
{ printf 'line 1\nline 2\n\n'; expected_block; } >"$CASE/expected"
check "codex: keeps the content and adds the block after an empty line" "$(cmp -s "$CASE/home/.codex/AGENTS.md" "$CASE/expected"; echo $?)"
check "codex: backs up the file" "$([ "$(backups "$CASE/home")" = 1 ]; echo $?)"
# Change the rule inside the block and add content after it.
sed -i.tmp 's/^# Clear Writing$/# Old Title/' "$CASE/home/.codex/AGENTS.md" && rm -f "$CASE/home/.codex/AGENTS.md.tmp"
printf 'after\n' >>"$CASE/home/.codex/AGENTS.md"
run "$CASE" --agent codex --rule Clear-Writing
check "codex: dry run says outdated" "$(grep -q "^outdated $CASE/home/.codex/AGENTS.md (codex, Clear-Writing)$" "$CASE/out"; echo $?)"
run "$CASE" --apply --agent codex --rule Clear-Writing
{ printf 'line 1\nline 2\n\n'; expected_block; printf 'after\n'; } >"$CASE/expected"
check "codex: replaces only the block" "$(cmp -s "$CASE/home/.codex/AGENTS.md" "$CASE/expected"; echo $?)"

CASE=$(new_case codex-home)
mkdir -p "$CASE/codex"
run_env "$CASE" CODEX_HOME="$CASE/codex" -- --apply --agent codex --rule Clear-Writing
expected_block >"$CASE/expected"
check "codex: uses CODEX_HOME, new file is the block" "$(cmp -s "$CASE/codex/AGENTS.md" "$CASE/expected"; echo $?)"

CASE=$(new_case codex-override)
mkdir -p "$CASE/home/.codex"
printf 'main\n' >"$CASE/home/.codex/AGENTS.md"
printf 'override\n' >"$CASE/home/.codex/AGENTS.override.md"
run "$CASE" --apply --agent codex --rule Clear-Writing
{ printf 'override\n\n'; expected_block; } >"$CASE/expected"
check "codex: AGENTS.override.md gets the block" "$(cmp -s "$CASE/home/.codex/AGENTS.override.md" "$CASE/expected"; echo $?)"
check "codex: AGENTS.md is unchanged when AGENTS.override.md exists" "$([ "$(cat "$CASE/home/.codex/AGENTS.md")" = main ]; echo $?)"

CASE=$(new_case codex-broken)
mkdir -p "$CASE/home/.codex"
printf '%s\nx\n' "$START" >"$CASE/home/.codex/AGENTS.md"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent codex --rule Clear-Writing
check "codex: broken markers, exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
check "codex: broken markers, file unchanged" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"

CASE=$(new_case codex-symlink)
mkdir -p "$CASE/home/.codex" "$CASE/dotfiles"
printf 'mine\n' >"$CASE/dotfiles/AGENTS.md"
ln -s "$CASE/dotfiles/AGENTS.md" "$CASE/home/.codex/AGENTS.md"
run "$CASE" --apply --agent codex --rule Clear-Writing
check "codex: symbolic link stays a link" "$([ -L "$CASE/home/.codex/AGENTS.md" ]; echo $?)"
check "codex: the link target gets the block" "$(grep -qxF "$START" "$CASE/dotfiles/AGENTS.md"; echo $?)"

# --- antigravity ---

CASE=$(new_case antigravity)
mkdir -p "$CASE/home/.gemini"
run "$CASE" --apply --agent gemini --rule Clear-Writing
expected_block >"$CASE/expected"
check "antigravity: alias gemini writes ~/.gemini/GEMINI.md" "$(cmp -s "$CASE/home/.gemini/GEMINI.md" "$CASE/expected"; echo $?)"

# --- windsurf ---

CASE=$(new_case devin)
mkdir -p "$CASE/home/.devin"
run "$CASE" --apply --agent windsurf --rule Clear-Writing
f="$CASE/home/.devin/rules/Clear-Writing.md"
check "devin: writes ~/.devin/rules/Clear-Writing.md" "$([ -f "$f" ]; echo $?)"
check "devin: front matter has trigger always_on" "$([ "$(sed -n '1,3p' "$f")" = $'---\ntrigger: always_on\ndescription: "Clear Writing"' ]; echo $?)"
check "devin: the rule follows the front matter" "$(tail -n +6 "$f" | cmp -s - <(expected_block); echo $?)"
check "devin: no old Windsurf folder, nothing created" "$([ ! -e "$CASE/home/.codeium" ]; echo $?)"

CASE=$(new_case devin-conflict)
mkdir -p "$CASE/home/.devin/rules"
printf -- '---\ntrigger: manual\n---\n\nmine\n' >"$CASE/home/.devin/rules/Clear-Writing.md"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent devin --rule Clear-Writing
check "devin: a different file with the same name, says conflict" "$(grep -q '^conflict ' "$CASE/out"; echo $?)"
check "devin: a different file with the same name, file unchanged" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"

CASE=$(new_case windsurf-too-long)
mkdir -p "$CASE/home/.codeium/windsurf/memories"
printf 'mine\n' >"$CASE/home/.codeium/windsurf/memories/global_rules.md"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent devin --rule Clear-Writing
check "windsurf: too long, exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "windsurf: too long, says too-long" "$(grep -q '^too-long ' "$CASE/out"; echo $?)"
check "windsurf: too long, file unchanged" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"

CASE=$(new_case windsurf-short)
mkdir -p "$CASE/home/.codeium/windsurf/memories" "$CASE/rules"
printf '# Short\n\n- Be short.\n' >"$CASE/rules/Short.md"
if command -v curl >/dev/null 2>&1; then
  run_remote "$CASE" "file://$CASE/rules" --apply --agent windsurf --rule Short
  check "windsurf: short rule, adds the block" "$(grep -qxF '<!-- rule:Short:start -->' "$CASE/home/.codeium/windsurf/memories/global_rules.md"; echo $?)"
else
  skip "windsurf: short rule, adds the block" "no curl"
fi

CASE=$(new_case windsurf-missing)
run "$CASE" --apply --agent windsurf --rule Clear-Writing
check "windsurf: no folders, skip" "$(grep -q '^skip windsurf ' "$CASE/out"; echo $?)"

# --- cursor ---

CASE=$(new_case cursor)
mkdir -p "$CASE/home/.cursor"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent cursor --rule Clear-Writing
check "cursor: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "cursor: tells the user to paste the rule" "$(grep -q 'User Rules' "$CASE/out"; echo $?)"
check "cursor: changes nothing" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"

# --- agents (project AGENTS.md) ---

CASE=$(new_case agents-git)
git -C "$CASE/project" init -q
mkdir -p "$CASE/project/sub/dir"
(cd "$CASE/project/sub/dir" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME HOME="$CASE/home" TMPDIR="$CASE/tmp" \
  "$SH_UNDER_TEST" "$INSTALLER" --apply --agent agents --rule Clear-Writing >"$CASE/out" 2>"$CASE/err"; echo $? >"$CASE/rc")
expected_block >"$CASE/expected"
check "agents: default is the Git root" "$(cmp -s "$CASE/project/AGENTS.md" "$CASE/expected"; echo $?)"
check "agents: nothing in the subfolder" "$([ ! -e "$CASE/project/sub/dir/AGENTS.md" ]; echo $?)"

CASE=$(new_case agents-project)
mkdir -p "$CASE/other"
run "$CASE" --apply --agent agents --project "$CASE/other" --rule Clear-Writing
check "agents: --project writes there" "$(cmp -s "$CASE/other/AGENTS.md" <(expected_block); echo $?)"
run "$CASE" --apply --agent agents --project "$CASE/none" --rule Clear-Writing
check "agents: missing --project folder, exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"

CASE=$(new_case all-no-project)
mkdir -p "$CASE/home/.claude"
run "$CASE" --apply --agent all --rule Clear-Writing
check "all: does not write the project AGENTS.md" "$([ ! -e "$CASE/project/AGENTS.md" ]; echo $?)"

# --- remote (curl | sh) ---

if command -v curl >/dev/null 2>&1; then
  CASE=$(new_case remote)
  mkdir -p "$CASE/home/.claude"
  run_remote "$CASE" "file://$RULES" --apply --agent claude --rule Clear-Writing
  check "remote: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
  check "remote: downloads the rule" "$(cmp -s "$CASE/home/.claude/rules/Clear-Writing.md" <(expected_block); echo $?)"
  check "remote: says where the rule came from" "$(grep -qF "rule: file://$RULES/Clear-Writing.md" "$CASE/out"; echo $?)"
  run_remote "$CASE" "file://$CASE/nothing" --apply --agent claude --rule Clear-Writing
  check "remote: failed download, exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
else
  skip "remote" "no curl"
fi

# --- multiple rules ---

RULE2="$RULES/Sandbox-Rule.md"
START2='<!-- rule:Sandbox-Rule:start -->'
END2='<!-- rule:Sandbox-Rule:end -->'

# The block that the installer writes for Sandbox-Rule.
expected_block2() {
  printf '%s\n' "$START2"
  cat "$RULE2"
  printf '%s\n' "$END2"
}

# The current rules: every rule in rules/ except README.md and the outdated RIPER-5-MODE.md.
current_rules() {
  (cd "$RULES" && for f in *.md; do
    case $f in README.md | RIPER-5-MODE.md) ;; *) printf '%s\n' "${f%.md}" ;; esac
  done) | LC_ALL=C sort
}

CASE=$(new_case multi-default)
mkdir -p "$CASE/home/.claude"
run "$CASE" --apply --agent claude
check "default: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "default: installs every current rule, and no other" \
  "$([ "$(cd "$CASE/home/.claude/rules" && ls | sed 's/\.md$//' | LC_ALL=C sort)" = "$(current_rules)" ]; echo $?)"
check "default: does not install RIPER-5-MODE" "$([ ! -e "$CASE/home/.claude/rules/RIPER-5-MODE.md" ]; echo $?)"
check "default: writes Clear-Writing" "$(cmp -s "$CASE/home/.claude/rules/Clear-Writing.md" <(expected_block); echo $?)"
check "default: writes Sandbox-Rule" "$(cmp -s "$CASE/home/.claude/rules/Sandbox-Rule.md" <(expected_block2); echo $?)"
check "default: says where each rule came from" \
  "$(grep -qxF "rule: $RULE" "$CASE/out" && grep -qxF "rule: $RULE2" "$CASE/out"; echo $?)"
default_snap=$(snap "$CASE/home")

for spec in all Clear-Writing,Sandbox-Rule Sandbox-Rule,all,Clear-Writing; do
  CASE=$(new_case "multi-same-$spec")
  mkdir -p "$CASE/home/.claude"
  run "$CASE" --apply --agent claude --rule "$spec"
  check "--rule $spec: the same files as the default" "$([ "$(snap "$CASE/home")" = "$default_snap" ]; echo $?)"
done

CASE=$(new_case multi-repeat)
mkdir -p "$CASE/home/.claude"
run "$CASE" --apply --agent claude --rule Sandbox-Rule --rule Clear-Writing
check "--rule twice: installs both" "$([ "$(snap "$CASE/home")" = "$default_snap" ]; echo $?)"

CASE=$(new_case multi-dedupe)
mkdir -p "$CASE/home/.codex"
run "$CASE" --apply --agent codex --rule Clear-Writing,Clear-Writing --rule Clear-Writing
check "--rule with the same name 3 times: reads the rule once" "$([ "$(grep -c '^rule: ' "$CASE/out")" = 1 ]; echo $?)"
check "--rule with the same name 3 times: one action line" "$([ "$(grep -c '(codex, Clear-Writing)$' "$CASE/out")" = 1 ]; echo $?)"

CASE=$(new_case multi-one)
mkdir -p "$CASE/home/.claude"
run "$CASE" --apply --agent claude --rule Sandbox-Rule
check "--rule Sandbox-Rule: writes only Sandbox-Rule" "$([ "$(ls "$CASE/home/.claude/rules")" = Sandbox-Rule.md ]; echo $?)"
check "--rule Sandbox-Rule: does not print Clear-Writing" "$(! grep -q Clear-Writing "$CASE/out"; echo $?)"

CASE=$(new_case multi-usage)
for spec in Clear-Writing, ,Clear-Writing , Clear-Writing,,Sandbox-Rule 'Clear-Writing, Sandbox-Rule' Clear-Writing,../x; do
  run "$CASE" --agent claude --rule "$spec"
  check "--rule '$spec': exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
done

CASE=$(new_case multi-missing)
mkdir -p "$CASE/home/.claude" "$CASE/home/.codex"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent claude --agent codex --rule Clear-Writing,No-Such-Rule
check "a missing rule in the list: exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
check "a missing rule in the list: nothing changed" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"
check "a missing rule in the list: names the rule" "$(grep -q 'No-Such-Rule' "$CASE/err"; echo $?)"

CASE=$(new_case multi-print)
run "$CASE" --print
{ cat "$RULE"; printf '\n'; cat "$RULE2"; } >"$CASE/expected"
check "--print default: prints every current rule with an empty line between them" "$(cmp -s "$CASE/out" "$CASE/expected"; echo $?)"
run "$CASE" --print --rule Sandbox-Rule
check "--print --rule Sandbox-Rule: prints only that rule" "$(cmp -s "$CASE/out" "$RULE2"; echo $?)"
run "$CASE" --print --rule RIPER-5-MODE
check "--print --rule RIPER-5-MODE: an outdated rule can still be named" "$(cmp -s "$CASE/out" "$RULES/RIPER-5-MODE.md"; echo $?)"

CASE=$(new_case multi-codex)
mkdir -p "$CASE/home/.codex"
printf 'mine\n' >"$CASE/home/.codex/AGENTS.md"
before=$(snap "$CASE/home")
run "$CASE" --agent codex
check "codex, 2 rules, dry run: changes nothing" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"
check "codex, 2 rules, dry run: says add for each rule" \
  "$(grep -qxF "add $CASE/home/.codex/AGENTS.md (codex, Clear-Writing)" "$CASE/out" &&
    grep -qxF "add $CASE/home/.codex/AGENTS.md (codex, Sandbox-Rule)" "$CASE/out"; echo $?)"
run "$CASE" --apply --agent codex
{ printf 'mine\n\n'; expected_block; printf '\n'; expected_block2; } >"$CASE/expected"
check "codex, 2 rules: one block for each rule, in order" "$(cmp -s "$CASE/home/.codex/AGENTS.md" "$CASE/expected"; echo $?)"
check "codex, 2 rules: one backup" "$([ "$(backups "$CASE/home")" = 1 ]; echo $?)"
check "codex, 2 rules: says updated once" "$([ "$(grep -c '^updated ' "$CASE/out")" = 1 ]; echo $?)"
run "$CASE" --apply --agent codex
check "codex, 2 rules, second run: unchanged for each rule" "$([ "$(grep -c '^unchanged ' "$CASE/out")" = 2 ]; echo $?)"
check "codex, 2 rules, second run: no new backup" "$([ "$(backups "$CASE/home")" = 1 ]; echo $?)"
# Sandbox-Rule outdated, Clear-Writing up to date.
sed -i.tmp 's/^# Git Push in a Sandbox$/# Old Title/' "$CASE/home/.codex/AGENTS.md" && rm -f "$CASE/home/.codex/AGENTS.md.tmp"
run "$CASE" --agent codex
check "codex, 2 rules, dry run: outdated only for the changed rule" \
  "$(grep -qxF "unchanged $CASE/home/.codex/AGENTS.md (codex, Clear-Writing)" "$CASE/out" &&
    grep -qxF "outdated $CASE/home/.codex/AGENTS.md (codex, Sandbox-Rule)" "$CASE/out"; echo $?)"
check "codex, 2 rules, dry run: diff of the changed rule" "$(grep -qx '^-# Old Title' "$CASE/out"; echo $?)"
run "$CASE" --apply --agent codex
check "codex, 2 rules: the outdated block is replaced" "$(cmp -s "$CASE/home/.codex/AGENTS.md" "$CASE/expected"; echo $?)"

CASE=$(new_case multi-codex-new)
mkdir -p "$CASE/home/.codex"
run "$CASE" --apply --agent codex
check "codex, 2 rules, new file: says create, then add" \
  "$(grep -qxF "create $CASE/home/.codex/AGENTS.md (codex, Clear-Writing)" "$CASE/out" &&
    grep -qxF "add $CASE/home/.codex/AGENTS.md (codex, Sandbox-Rule)" "$CASE/out"; echo $?)"
{ expected_block; printf '\n'; expected_block2; } >"$CASE/expected"
check "codex, 2 rules, new file: both blocks" "$(cmp -s "$CASE/home/.codex/AGENTS.md" "$CASE/expected"; echo $?)"

CASE=$(new_case multi-codex-broken)
mkdir -p "$CASE/home/.codex"
printf 'mine\n%s\n' "$START2" >"$CASE/home/.codex/AGENTS.md"
before=$(snap "$CASE/home")
run "$CASE" --apply --agent codex
check "codex, 2 rules, broken markers of one rule: exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
check "codex, 2 rules, broken markers of one rule: file unchanged" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"

CASE=$(new_case multi-devin)
mkdir -p "$CASE/home/.devin"
run "$CASE" --apply --agent devin
check "devin, 2 rules: one file for each rule" \
  "$([ "$(ls "$CASE/home/.devin/rules" | tr '\n' ' ')" = 'Clear-Writing.md Sandbox-Rule.md ' ]; echo $?)"
check "devin, 2 rules: Sandbox-Rule has its own front matter" \
  "$([ "$(sed -n 3p "$CASE/home/.devin/rules/Sandbox-Rule.md")" = 'description: "Git Push in a Sandbox"' ]; echo $?)"

CASE=$(new_case multi-windsurf-new)
mkdir -p "$CASE/home/.codeium/windsurf"
run "$CASE" --apply --agent windsurf --rule Clear-Writing
check "windsurf, no file, the only rule too long: says too-long" "$(grep -q '^too-long ' "$CASE/out"; echo $?)"
check "windsurf, no file, the only rule too long: creates no file" "$([ ! -e "$CASE/home/.codeium/windsurf/memories" ]; echo $?)"

CASE=$(new_case multi-skip)
run "$CASE" --apply --agent claude
check "no config folder, 2 rules: skip once" "$([ "$(grep -c '^skip claude ' "$CASE/out")" = 1 ]; echo $?)"

CASE=$(new_case multi-cursor)
run "$CASE" --agent cursor
check "cursor, 2 rules: --print command names both rules" "$(grep -q -- '--print --rule Clear-Writing,Sandbox-Rule$' "$CASE/out"; echo $?)"

CASE=$(new_case multi-windsurf)
mkdir -p "$CASE/home/.codeium/windsurf/memories" "$CASE/rules"
# Each rule fits alone, but not both in one file.
{ printf '# One\n\n'; head -c 3500 /dev/zero | tr '\0' a; printf '\n'; } >"$CASE/rules/One.md"
{ printf '# Two\n\n'; head -c 3500 /dev/zero | tr '\0' b; printf '\n'; } >"$CASE/rules/Two.md"
gr="$CASE/home/.codeium/windsurf/memories/global_rules.md"
if command -v curl >/dev/null 2>&1; then
  run_remote "$CASE" "file://$CASE/rules" --agent windsurf --rule One,Two
  check "windsurf, 2 rules, dry run: says create for the first rule" "$(grep -qxF "create $gr (windsurf, One)" "$CASE/out"; echo $?)"
  check "windsurf, 2 rules, dry run: says too-long for the second rule" "$(grep -q "^too-long $gr (windsurf, Two)" "$CASE/out"; echo $?)"
  run_remote "$CASE" "file://$CASE/rules" --apply --agent windsurf --rule One,Two
  check "windsurf, 2 rules: writes the first rule" "$(grep -qxF '<!-- rule:One:start -->' "$gr"; echo $?)"
  check "windsurf, 2 rules: does not write the second rule" "$(! grep -qF 'rule:Two' "$gr"; echo $?)"

  CASE=$(new_case multi-remote)
  mkdir -p "$CASE/home/.claude"
  run_remote "$CASE" "file://$RULES" --apply --agent claude
  check "remote, default: downloads every current rule" "$([ "$(snap "$CASE/home")" = "$default_snap" ]; echo $?)"
  mkdir -p "$CASE/partial"
  cp "$RULE" "$CASE/partial/"
  rm -rf "$CASE/home/.claude/rules"
  before=$(snap "$CASE/home")
  run_remote "$CASE" "file://$CASE/partial" --apply --agent claude
  check "remote, one download fails: exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
  check "remote, one download fails: nothing changed" "$([ "$before" = "$(snap "$CASE/home")" ]; echo $?)"
  run_remote "$CASE" "file://$RULES" --agent cursor
  check "remote, cursor: a curl command for each rule" "$([ "$(grep -c '^  Print it with: curl -fsSL ' "$CASE/out")" = 2 ]; echo $?)"
else
  skip "multiple rules, remote and windsurf" "no curl"
fi

# --- outdated rules are never in all ---

# A copy of the installer whose ALL_RULES also has the outdated RIPER-5-MODE, as after a mistake in the list.
CASE=$(new_case outdated-in-all)
mkdir -p "$CASE/repo/scripts/rules" "$CASE/home/.claude"
ln -s "$RULES" "$CASE/repo/rules"
sed "s/^ALL_RULES='\(.*\)'\$/ALL_RULES='\1 RIPER-5-MODE'/" "$INSTALLER" >"$CASE/repo/scripts/rules/install-rule.sh"
check "outdated in ALL_RULES: the copy has it" \
  "$(grep -qx "ALL_RULES='.* RIPER-5-MODE'" "$CASE/repo/scripts/rules/install-rule.sh"; echo $?)"
for spec in '' all Sandbox-Rule,all; do
  rm -rf "$CASE/home/.claude/rules"
  (cd "$CASE/project" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u RULE_BASE_URL HOME="$CASE/home" TMPDIR="$CASE/tmp" \
    "$SH_UNDER_TEST" "$CASE/repo/scripts/rules/install-rule.sh" --apply --agent claude ${spec:+--rule "$spec"} \
    >"$CASE/out" 2>"$CASE/err"; echo $? >"$CASE/rc")
  check "outdated in ALL_RULES, --rule '${spec}': exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
  check "outdated in ALL_RULES, --rule '${spec}': installs only the current rules" \
    "$([ "$(cd "$CASE/home/.claude/rules" && ls | sed 's/\.md$//' | LC_ALL=C sort)" = "$(current_rules)" ]; echo $?)"
done
rm -rf "$CASE/home/.claude/rules"
(cd "$CASE/project" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u RULE_BASE_URL HOME="$CASE/home" TMPDIR="$CASE/tmp" \
  "$SH_UNDER_TEST" "$CASE/repo/scripts/rules/install-rule.sh" --apply --agent claude --rule all,RIPER-5-MODE \
  >"$CASE/out" 2>"$CASE/err"; echo $? >"$CASE/rc")
check "outdated rule named with --rule: still installed" "$([ -f "$CASE/home/.claude/rules/RIPER-5-MODE.md" ]; echo $?)"
(cd "$CASE/project" && env -u RULE_BASE_URL HOME="$CASE/home" TMPDIR="$CASE/tmp" \
  "$SH_UNDER_TEST" "$CASE/repo/scripts/rules/install-rule.sh" --list >"$CASE/out" 2>"$CASE/err"; echo $? >"$CASE/rc")
check "outdated in ALL_RULES, --list: shows it once, as outdated" \
  "$([ "$(grep -c '^RIPER-5-MODE ' "$CASE/out")" = 1 ] && grep -q '^RIPER-5-MODE .*(outdated)$' "$CASE/out"; echo $?)"

# --- --list ---

CASE=$(new_case list)
run "$CASE" --list
check "--list: exit 0" "$([ "$(rc "$CASE")" = 0 ]; echo $?)"
check "--list: one line for each rule in rules/ except README.md" \
  "$([ "$(cut -d' ' -f1 "$CASE/out" | LC_ALL=C sort)" = "$( (cd "$RULES" && ls ./*.md | sed 's|^\./||; s/\.md$//' | grep -vx README) | LC_ALL=C sort)" ]; echo $?)"
check "--list: the name, then the title of each current rule" \
  "$(grep -qx 'Clear-Writing  Clear Writing' "$CASE/out" && grep -qx 'Sandbox-Rule   Git Push in a Sandbox' "$CASE/out"; echo $?)"
check "--list: marks the outdated rule" \
  "$(grep -qx 'RIPER-5-MODE   RIPER-5 MODE: STRICT OPERATIONAL PROTOCOL (outdated)' "$CASE/out"; echo $?)"
check "--list: only RIPER-5-MODE is outdated" "$([ "$(grep -c '(outdated)$' "$CASE/out")" = 1 ]; echo $?)"
check "--list: the current rules come first" "$([ "$(tail -n 1 "$CASE/out" | cut -d' ' -f1)" = RIPER-5-MODE ]; echo $?)"
check "--list: the current rules are the default rules" \
  "$([ "$(grep -v '(outdated)$' "$CASE/out" | cut -d' ' -f1 | LC_ALL=C sort)" = "$(current_rules)" ]; echo $?)"
check "--list: nothing on stderr" "$([ ! -s "$CASE/err" ]; echo $?)"
cp "$CASE/out" "$CASE/clone-list"
for opts in '--agent claude' --apply --print '--rule Clear-Writing' '--project .' --force; do
  # shellcheck disable=SC2086 # split the options on purpose
  run "$CASE" --list $opts
  check "--list with $opts: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"
done
run "$CASE" --print --list
check "--print with --list: exit 2" "$([ "$(rc "$CASE")" = 2 ]; echo $?)"

if command -v curl >/dev/null 2>&1; then
  run_remote "$CASE" "file://$RULES" --list
  check "remote --list: the same output as in a clone" "$(cmp -s "$CASE/out" "$CASE/clone-list"; echo $?)"
  mkdir -p "$CASE/partial"
  cp "$RULE" "$RULE2" "$CASE/partial/"
  run_remote "$CASE" "file://$CASE/partial" --list
  check "remote --list, one download fails: exit 1" "$([ "$(rc "$CASE")" = 1 ]; echo $?)"
  check "remote --list, one download fails: prints no list" "$([ ! -s "$CASE/out" ]; echo $?)"
  printf 'No heading here.\n' >"$CASE/partial/RIPER-5-MODE.md"
  run_remote "$CASE" "file://$CASE/partial" --list
  check "--list, a rule without a heading: the name is the title" \
    "$(grep -qx 'RIPER-5-MODE   RIPER-5-MODE (outdated)' "$CASE/out"; echo $?)"
else
  skip "remote --list" "no curl"
fi

CASE=""
echo
echo "passed: $PASSES, failed: $FAILS, skipped: $SKIPS"
if [ "$FAILS" -gt 0 ] || [ -n "${KEEP_TEST_DIR:-}" ]; then
  echo "test folder: $WORK"
else
  rm -rf -- "$WORK"
fi
[ "$FAILS" -eq 0 ]
