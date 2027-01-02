#!/usr/bin/env bash
# Runs temp-dir-hook.py, the PreToolUse hook of kapa:coding and pr-analysis, with hook input as JSON and checks which calls it denies.
# It also runs the hook command from the frontmatter of each SKILL.md. The hook only reads its input, so no command of the
# tests runs. It needs bash, jq and python3, and no network access.
#
# Usage:
#   bash scripts/skills/test-temp-dir-hook.sh
#
# Environment variables:
#   PYTHON_UNDER_TEST  python used to run the hook (default: python3)
#   SH_UNDER_TEST      shell used to run the hook command of SKILL.md (default: /bin/sh)

# shellcheck disable=SC2016 # the commands must have the text $TMPDIR, not its value
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
GROUP="$REPO/skills/kapa"
SKILL="$GROUP/skills/coding"
SCRIPT="$SKILL/scripts/temp-dir-hook.py"
PR="$REPO/skills/pr-analysis"
ARGS=()
PYTHON_UNDER_TEST="${PYTHON_UNDER_TEST:-python3}"
SH_UNDER_TEST="${SH_UNDER_TEST:-/bin/sh}"

ID=607e785b-3c91-4f82-ab95-5ab1fa34e8c2
OTHER=11111111-2222-3333-4444-555555555555
SCRATCH="/private/tmp/claude-501/-Users-me-project/$ID/scratchpad"
KEY=github.com/owner/repo
WORK=$(mktemp -d "${TMPDIR:-/tmp}/test-kapa-hook.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT
# The TMPDIR of the hook is not the TMPDIR of the Bash tool.
export TMPDIR=/hook/process/tmp
PASSES=0
FAILS=0

check() { # name, status
  if [ "$2" -eq 0 ]; then
    echo "PASS $1"
    PASSES=$((PASSES + 1))
  else
    echo "FAIL $1"
    printf '  exit %s, output:\n%s\n' "$STATUS" "$OUT" | sed 's/^/    /'
    FAILS=$((FAILS + 1))
  fi
}

input() { # tool, command or path
  jq -n --arg tool "$1" --arg value "$2" --arg id "$ID" --arg scratch "$SCRATCH" '{session_id: $id, cwd: "/work/project",
    scratchpad_dir: $scratch, hook_event_name: "PreToolUse", tool_name: $tool,
    tool_input: (if $tool == "Bash" then {command: $value}
      elif $tool == "Write" then {file_path: $value, content: "text about /tmp/kapa/x"}
      else {file_path: $value, old_string: "/tmp/kapa/a", new_string: "/tmp/kapa/b"} end)}'
}

run() { # tool, command or path
  OUT=$(input "$1" "$2" | "$PYTHON_UNDER_TEST" "$SCRIPT" ${ARGS[@]+"${ARGS[@]}"} 2>&1)
  STATUS=$?
}

deny() { # tool, command or path
  run "$1" "$2"
  [ "$STATUS" -eq 2 ] && case $OUT in *"all sessions share"*temp-dir.sh*--agent\ claude*) true ;; *) false ;; esac
  check "deny $1: $2" $?
}

allow() { # tool, command or path
  run "$1" "$2"
  [ "$STATUS" -eq 0 ] && [ -z "$OUT" ]
  check "allow $1: $2" $?
}

# The shared folder.
deny Bash 'mkdir -p $TMPDIR/kapa'
deny Bash 'mkdir -p "$TMPDIR/kapa"'
deny Bash 'mkdir -p "$TMPDIR"/kapa/logs'
deny Bash 'echo x > "$TMPDIR/kapa/a.log"'
deny Bash 'sbt test >"$TMPDIR/kapa/a.log" 2>&1'
deny Bash 'sbt test &> $TMPDIR/kapa/a.log'
deny Bash 'touch ${TMPDIR}/kapa/x'
deny Bash 'touch ${TMPDIR:-/tmp}/kapa/x'
deny Bash 'touch "${TMPDIR%/}/kapa/x"'
deny Bash 'touch /tmp/kapa/x'
deny Bash 'touch /private/tmp//kapa/./x'
deny Bash 'touch /var/folders/ab/cd123/T/kapa/x'
deny Bash 'git clone https://example.invalid/a.git /tmp/claude-501/kapa/clone-1'
deny Bash 'rm -rf $TMPDIR/kapa'
deny Bash "rm -rf \$TMPDIR/kapa/$KEY"
deny Bash "rm -rf \$TMPDIR/kapa/$KEY/*"
deny Bash "rm -rf \$TMPDIR/kapa/$KEY/claude-*"
deny Bash "rm -rf \$TMPDIR/kapa/$KEY/claude-$ID/.."
deny Bash 'cd $TMPDIR/kapa && git clone https://example.invalid/a.git'
deny Bash 'cd /work; D=$TMPDIR/kapa; mkdir -p "$D"'
deny Bash 'sh -c "mkdir -p $TMPDIR/kapa"'
deny Bash "bash -c 'mkdir -p \$TMPDIR/kapa'"
deny Bash $'bash <<END\nmkdir -p $TMPDIR/kapa\nEND'
deny Bash 'dd if=/dev/zero of=/tmp/kapa/x'
deny Bash 'sbt -Djava.io.tmpdir=$TMPDIR/kapa test'
deny Bash 'rm -rf $(ls -d $TMPDIR/kapa/*)'
deny Bash 'ls -d $TMPDIR/kapa/* | xargs rm -rf'
deny Bash 'find $TMPDIR/kapa -name "*.log" -delete'
deny Bash 'find /tmp/kapa -type d -exec rm -rf {} +'
deny Bash 'for d in $TMPDIR/kapa/*; do rm -rf "$d"; done'
deny Bash $'# make the folder\nmkdir -p \\\n  $TMPDIR/kapa'
deny Bash $'cat > "$TMPDIR/kapa/msg.txt" <<\'END\'\nhello\nEND'
for tool in Write Edit; do
  deny "$tool" /tmp/kapa/x
  deny "$tool" /tmp/claude-501/kapa/clone-1/a.txt
  deny "$tool" "/private/tmp/kapa/$KEY/a.txt"
  deny "$tool" /var/folders/ab/cd123/T/kapa/a.log
done

# The TMPDIR of the hook is only one more root.
deny Write /hook/process/tmp/kapa/a.txt

# The folder of the session, and session folders that cannot be told from an earlier folder of this session.
for id in "claude-$ID" "claude-$OTHER" claude-random-aB3dE5gH "codex-$OTHER"; do
  allow Bash "echo x > \"\$TMPDIR/kapa/$KEY/$id/a b.log\""
  allow Bash "rm -rf /tmp/claude-501/kapa/$KEY/$id"
  allow Write "/tmp/claude-501/kapa/$KEY/$id/a.txt"
  allow Edit "/tmp/kapa/local/plain-1a2b3c4d/$id/a.txt"
done

# The scratchpad.
allow Bash "mkdir -p $SCRATCH/kapa"
allow Bash "echo x > '$SCRATCH/kapa/a.log'"
allow Write "$SCRATCH/kapa/a.log"
allow Edit "$SCRATCH/kapa/a.log"

# No temporary kapa folder.
allow Bash 'sed -n 1,5p skills/kapa/skills/coding/SKILL.md'
allow Bash 'touch skills/kapa/a'
allow Bash 'mkdir -p $TMPDIR/kapability $TMPDIR/other/kapa'
allow Bash 'mkdir -p /tmp/claude-501/claude-sessions/x/kapa'
allow Bash 'sbt test'
for tool in Write Edit; do
  allow "$tool" "$SKILL/SKILL.md"
  allow "$tool" /tmp/work/skills/kapa/skills/coding/SKILL.md
done

# The scripts of the skill, also when the skill is in a temporary folder.
allow Bash "sh $SKILL/scripts/temp-dir.sh --agent claude"
allow Bash "sh '/Users/a b/.claude/skills/kapa/skills/coding/scripts/git-pre-start.sh' check --agent claude"

# Read-only commands, and text that only names the folder.
allow Bash 'ls $TMPDIR/kapa'
allow Bash 'ls -la /tmp/kapa | head -n 5; du -sh "$TMPDIR/kapa"'
allow Bash 'find $TMPDIR/kapa -maxdepth 3 -type d 2>/dev/null'
allow Bash 'cat < /tmp/kapa/a.log'
allow Bash 'if [ -d "$TMPDIR/kapa" ]; then echo yes; fi'
allow Bash "grep -rn '\$TMPDIR/kapa' skills"
allow Bash 'git commit -m "Close #1: use ${TMPDIR:-/tmp}/kapa/<project key>/<session name>/ and not /tmp/kapa"'
allow Bash $'cat > msg.txt <<\'END\'\nmkdir -p $TMPDIR/kapa\nEND'
allow Bash 'sbt test # not in /tmp/kapa/x'
deny Bash 'ls $TMPDIR/kapa && mkdir -p $TMPDIR/kapa'
deny Bash 'cat a.txt > $TMPDIR/kapa/b.txt'

# Text that is not a complete shell command must not break the hook.
allow Bash 'echo "unterminated'
allow Bash 'echo $(unterminated'
allow Bash ''

# Input that the hook cannot read: allow with a warning. Exit code 1 does not block.
bad() { # name, input
  OUT=$(printf '%s' "$2" | "$PYTHON_UNDER_TEST" "$SCRIPT" ${ARGS[@]+"${ARGS[@]}"} 2>&1)
  STATUS=$?
  [ "$STATUS" -eq 1 ] && case $OUT in *"did not check"*) true ;; *) false ;; esac
  check "invalid input, $1: exit 1 and a warning" $?
}
bad "empty" ''
bad "not JSON" 'mkdir -p $TMPDIR/kapa'
bad "not an object" '[1]'
bad "no tool_input" '{"tool_name":"Bash"}'
bad "command is not text" '{"tool_name":"Bash","tool_input":{"command":1}}'
bad "no file_path" '{"tool_name":"Write","tool_input":{}}'
OUT=$(printf '%s' '{"tool_name":"Bash","tool_input":{"command":"mkdir -p /tmp/kapa"}}' | "$PYTHON_UNDER_TEST" "$SCRIPT" ${ARGS[@]+"${ARGS[@]}"} 2>&1)
STATUS=$?
case $OUT in *temp_dir*) [ "$STATUS" -eq 2 ] ;; *) false ;; esac
check "no session_id and no scratchpad_dir: still denies" $?

# pr-analysis: the same script with --root pr-analysis.
cmp -s "$SCRIPT" "$PR/scripts/temp-dir-hook.py"
STATUS=$? OUT=
check "pr-analysis has the same temp-dir-hook.py" "$STATUS"
SCRIPT="$PR/scripts/temp-dir-hook.py"
ARGS=(--root pr-analysis)
run Bash 'mkdir -p $TMPDIR/pr-analysis'
case $OUT in *"--root pr-analysis --agent claude"*) ! printf '%s' "$OUT" | grep -qE 'temp_dir|git-pre-start|scratchpad' ;; *) false ;; esac
check "pr-analysis: the message has its own command and nothing of kapa:coding" $?
deny Bash 'node skills/pr-analysis/scripts/gather.mjs --pr 70 --out "$TMPDIR/pr-analysis/pr-70"'
deny Bash 'node skills/pr-analysis/scripts/gather.mjs --pr 70 --out=/tmp/claude-501/pr-analysis/pr-70'
deny Bash 'rm -rf ${TMPDIR:-/tmp}/pr-analysis'
deny Bash 'rm -rf $TMPDIR/pr-analysis/github.com/owner/repo'
deny Write /tmp/pr-analysis/pr-70/content/manifest.json
deny Edit /private/tmp/claude-501/pr-analysis/pr-70/content/manifest.json
allow Bash "node skills/pr-analysis/scripts/gather.mjs --pr 70 --out \"\$TMPDIR/pr-analysis/$KEY/claude-$ID/pr-70\""
allow Bash "rm -rf /tmp/claude-501/pr-analysis/$KEY/claude-$ID/pr-70"
allow Write "/tmp/claude-501/pr-analysis/$KEY/claude-$ID/pr-70/content/manifest.json"
allow Edit "/tmp/claude-501/pr-analysis/$KEY/claude-$ID/pr-70/content/manifest.json"
allow Bash 'ls $TMPDIR/pr-analysis'
allow Bash 'sh skills/pr-analysis/scripts/temp-dir.sh --root pr-analysis --agent claude'
allow Write "$PR/SKILL.md"
allow Bash 'mkdir -p $TMPDIR/kapa'
ARGS=()
allow Bash 'mkdir -p $TMPDIR/pr-analysis'
for args in "--root" "--root a/b" "--other x"; do
  # shellcheck disable=SC2206 # the words are separate arguments
  ARGS=($args)
  bad "arguments $args" '{"tool_name":"Bash","tool_input":{"command":"ls"}}'
done
ARGS=()

# The hook command of each SKILL.md.
read_command() { # skill folder. Sets MATCHER and COMMAND.
  FRONT=$(awk '/^---$/{n++; next} n == 1' "$1/SKILL.md")
  MATCHER=$(printf '%s\n' "$FRONT" | sed -n 's/^ *- matcher: *"\(.*\)"$/\1/p')
  COMMAND=$(printf '%s\n' "$FRONT" | sed -n "s/^ *command: '\(.*\)'\$/\1/p")
  OUT=$FRONT STATUS=-
  [ "$MATCHER" = 'Bash|Write|Edit' ] && [ -n "$COMMAND" ]
  check "${1##*/}: SKILL.md declares the hook for Bash, Write and Edit" $?
}
read_command "$SKILL"

run_command() { # plugin root, tool, value
  OUT=$(input "$2" "$3" | env CLAUDE_PLUGIN_ROOT="$1" HOME="$WORK/home" CLAUDE_CONFIG_DIR="${CONFIG:-}" \
    CLAUDE_PROJECT_DIR="${PROJECT:-$WORK/none}" "$SH_UNDER_TEST" -c "$COMMAND" 2>&1)
  STATUS=$?
}
cp -R "$GROUP" "$WORK/group with space"
cp -R "$SKILL" "$WORK/skill alone"
for root in "$GROUP" "$WORK/group with space" "$WORK/skill alone"; do
  run_command "$root" Bash 'mkdir -p $TMPDIR/kapa'
  [ "$STATUS" -eq 2 ]
  check "hook command in ${root##*/}: denies" $?
  run_command "$root" Bash 'ls'
  [ "$STATUS" -eq 0 ] && [ -z "$OUT" ]
  check "hook command in ${root##*/}: allows" $?
done
for root in "$WORK/missing" ""; do
  run_command "$root" Bash 'ls'
  [ "$STATUS" -eq 1 ] && [ -n "$OUT" ]
  check "hook command with the plugin root '${root##*/}', no script: a warning that does not block" $?
done

# pr-analysis is not in a plugin. CLAUDE_PLUGIN_ROOT is then the skill folder. Without it, the command looks in the
# folders where Claude Code finds skills.
read_command "$PR"
pr_command() { # name, expected to find the script: yes|no
  run_command "$ROOT_DIR" Bash 'mkdir -p $TMPDIR/pr-analysis'
  if [ "$2" = yes ]; then [ "$STATUS" -eq 2 ]; else [ "$STATUS" -eq 1 ] && [ -n "$OUT" ]; fi
  check "pr-analysis hook command, $1" $?
}
ROOT_DIR=$PR pr_command "CLAUDE_PLUGIN_ROOT is the skill folder" yes
ROOT_DIR="" pr_command "no script: a warning that does not block" no
mkdir -p "$WORK/home/.claude/skills" "$WORK/config dir/skills" "$WORK/a project/.claude/skills"
cp -R "$PR" "$WORK/config dir/skills/"
ROOT_DIR="" CONFIG="$WORK/config dir" pr_command "found in CLAUDE_CONFIG_DIR" yes
cp -R "$PR" "$WORK/a project/.claude/skills/"
ROOT_DIR="" PROJECT="$WORK/a project" pr_command "found in the project" yes
cp -R "$PR" "$WORK/home/.claude/skills/"
ROOT_DIR="" pr_command "found in the home folder" yes

echo
echo "$PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
