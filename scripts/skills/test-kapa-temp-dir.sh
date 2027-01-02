#!/usr/bin/env bash
# Runs temp-dir.sh of the kapa skills and pr-analysis against throwaway projects in a temporary folder and checks the results.
# It needs no network access.
#
# Usage:
#   bash scripts/skills/test-kapa-temp-dir.sh
#
# Environment variables:
#   SH_UNDER_TEST    shell used to run the script (default: /bin/sh)
#   KEEP_TEST_DIR=1  keep the work folder even when every check passes

# shellcheck disable=SC2319 # each check receives the status of the condition written right before it
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
SCRIPT="$REPO/skills/kapa/skills/coding/scripts/temp-dir.sh"
SH_UNDER_TEST="${SH_UNDER_TEST:-/bin/sh}"

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID ANTIGRAVITY_CONVERSATION_ID GROK_SESSION_ID AI_AGENT_OUTPUT_DIR

WORK=$(mktemp -d "${TMPDIR:-/tmp}/test-kapa-temp-dir.XXXXXX") || exit 1
WORK=$(cd -P "$WORK" && pwd)
PASSES=0
FAILS=0
mkdir -p "$WORK/home" "$WORK/tmp"
export HOME="$WORK/home" TMPDIR="$WORK/tmp"
ROOT="$TMPDIR/kapa"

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

run() { # folder, [NAME=value ...] -- args... Sets OUT, STATUS, DIR and EXISTED.
  local dir=$1 vars=()
  shift
  while [ "$1" != -- ]; do vars+=("$1"); shift; done
  shift
  OUT=$(cd "$dir" && env ${vars[@]+"${vars[@]}"} "$SH_UNDER_TEST" "$SCRIPT" "$@" 2>&1)
  STATUS=$?
  DIR=$(printf '%s\n' "$OUT" | sed -n 's/^dir=//p')
  EXISTED=$(printf '%s\n' "$OUT" | sed -n 's/^existed=//p')
}

P="$WORK/project"
git init -q -b main "$P"
git -C "$P" commit -q --allow-empty -m first
git -C "$P" remote add origin git@github.com:Owner/Repo.git
Q="$WORK/other"
git init -q -b main "$Q"
git -C "$Q" remote add origin https://github.com/owner/other.git
mkdir -p "$WORK/plain"

# The path: project and session.
run "$P" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$STATUS" -eq 0 ] && [ "$DIR" = "$ROOT/github.com/owner/repo/claude-s-1" ] && [ -d "$DIR" ] && [ "$EXISTED" = no ]
check "claude: creates <root>/<project key>/claude-<session ID>" $?
first="$ROOT/github.com/owner/repo/claude-s-1"
echo old > "$first/file.txt" || exit 1

run "$P" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$first" ] && [ "$EXISTED" = yes ] && [ "$(cat "$DIR/file.txt")" = old ]
check "the same session again: same folder, old files are there" $?

run "$P" CLAUDE_CODE_SESSION_ID=s-2 -- --agent claude
[ "$STATUS" -eq 0 ] && [ -d "$DIR" ] && [ "$DIR" != "$first" ] && [ ! -e "$DIR/file.txt" ]
check "another session: another folder" $?

run "$Q" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$ROOT/github.com/owner/other/claude-s-1" ]
check "another project: another folder" $?

run "$P" CODEX_THREAD_ID=t-1 CLAUDE_CODE_SESSION_ID=s-1 -- --agent codex
[ "$DIR" = "$ROOT/github.com/owner/repo/codex-t-1" ]
check "codex started from claude: uses its own ID" $?

run "$P" ANTIGRAVITY_CONVERSATION_ID=c-1 -- --agent antigravity
[ "$DIR" = "$ROOT/github.com/owner/repo/antigravity-c-1" ]
check "antigravity: uses its conversation ID" $?
run "$P" GROK_SESSION_ID=g-1 -- --agent grok
[ "$DIR" = "$ROOT/github.com/owner/repo/grok-g-1" ]
check "grok: uses its session ID" $?

mkdir -p "$P/sub/dir"
run "$P/sub/dir" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$first" ]
check "a subfolder of the project: same folder" $?

run "$WORK/plain" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$STATUS" -eq 0 ] && case $DIR in "$ROOT"/local/plain-????????/claude-s-1) true ;; *) false ;; esac
check "outside Git: local project key" $?

# No session ID: random name, opened again by name.
run "$P" -- --agent claude
[ "$STATUS" -eq 0 ] && [ -d "$DIR" ] && case $DIR in "$ROOT"/github.com/owner/repo/claude-random-??????*) true ;; *) false ;; esac
check "no session ID: random name" $?
random=$DIR

run "$P" CLAUDE_CODE_SESSION_ID=s-1 -- --agent grok
[ "$STATUS" -eq 0 ] && case $DIR in */grok-random-??????*) true ;; *) false ;; esac
check "an agent without a known variable does not use the ID of claude" $?

run "$P" -- --agent claude
[ "$DIR" != "$random" ] && [ "$EXISTED" = no ]
check "no session ID: a second session gets another folder" $?

run "$P" -- --name "${random##*/}"
[ "$DIR" = "$random" ] && [ "$EXISTED" = yes ]
check "--name opens the folder again" $?

chmod 700 "${random%/*}"
rmdir "$random"
run "$P" -- --name "${random##*/}"
[ "$DIR" = "$random" ] && [ "$EXISTED" = no ] && [ -d "$random" ]
check "--name creates a folder that the system deleted" $?

# Another name for the folder under TMPDIR, for skills outside the group kapa.
run "$P" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude --root pr-analysis
[ "$STATUS" -eq 0 ] && [ "$DIR" = "$TMPDIR/pr-analysis/github.com/owner/repo/claude-s-1" ] && [ -d "$DIR" ] && [ "$EXISTED" = no ]
check "--root: the folder is under the other name" $?
run "$P" CLAUDE_CODE_SESSION_ID=s-1 -- --root pr-analysis --agent claude
[ "$DIR" = "$TMPDIR/pr-analysis/github.com/owner/repo/claude-s-1" ] && [ "$EXISTED" = yes ]
check "--root before --agent: the same folder" $?
run "$P" -- --name claude-s-1 --root pr-analysis
[ "$DIR" = "$TMPDIR/pr-analysis/github.com/owner/repo/claude-s-1" ] && [ "$EXISTED" = yes ]
check "--root with --name opens the folder again" $?
run "$P" -- --agent claude --root pr-analysis
case $DIR in "$TMPDIR"/pr-analysis/github.com/owner/repo/claude-random-??????*) true ;; *) false ;; esac
check "--root without a session ID: random name" $?
for bad in ../x a/b .. ''; do
  run "$P" -- --agent claude --root "$bad"
  [ "$STATUS" -eq 2 ] && [ -z "$DIR" ]
  check "--root '$bad' is an error" $?
done
run "$P" -- --root pr-analysis
[ "$STATUS" -eq 2 ] && [ -z "$DIR" ]
check "--root alone: usage error" $?
run "$P" -- --agent claude --name x
[ "$STATUS" -eq 2 ] && [ -z "$DIR" ]
check "--agent and --name together: usage error" $?
run "$P" -- --agent claude --root
[ "$STATUS" -eq 2 ] && [ -z "$DIR" ]
check "an option without a value: usage error" $?

# Independent of the output folder, and nothing else is written.
run "$P" AI_AGENT_OUTPUT_DIR=relative CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$first" ]
check "AI_AGENT_OUTPUT_DIR has no effect" $?
[ -z "$(ls -A "$HOME")" ] && [ -z "$(git -C "$P" status --porcelain)" ]
check "writes nothing into the home folder or the project" $?

# Worktrees of one project.
git -C "$P" worktree add -q "$WORK/wt" -b wt 2>/dev/null
run "$WORK/wt" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$first" ]
check "a worktree has the project key of its repository" $?

# TMPDIR forms.
run "$P" TMPDIR="$WORK/tmp///" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$first" ]
check "TMPDIR with trailing slashes" $?
mkdir -p "$WORK/with space"
run "$P" TMPDIR="$WORK/with space" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$DIR" = "$WORK/with space/kapa/github.com/owner/repo/claude-s-1" ] && [ -d "$DIR" ]
check "TMPDIR with a space" $?
run "$P" TMPDIR=relative CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$STATUS" -eq 2 ] && [ -z "$DIR" ] && [ ! -e "$P/relative" ]
check "a relative TMPDIR is an error" $?

# Safety.
run "$P" CLAUDE_CODE_SESSION_ID='../../x y' -- --agent claude
[ "$DIR" = "$ROOT/github.com/owner/repo/claude-..-..-x-y" ]
check "a session ID cannot leave the project folder" $?
for bad in ../x a/b .. . '' 'a b'; do
  run "$P" -- --name "$bad"
  [ "$STATUS" -eq 2 ] && [ -z "$DIR" ]
  check "--name '$bad' is an error" $?
done
for bad in ../x a/b '' 'a b'; do
  run "$P" -- --agent "$bad"
  [ "$STATUS" -eq 2 ] && [ -z "$DIR" ]
  check "--agent '$bad' is an error" $?
done
run "$P" --
[ "$STATUS" -eq 2 ]
check "no arguments: usage error" $?
run "$P" -- --other x
[ "$STATUS" -eq 2 ]
check "an unknown option: usage error" $?

mode=$(find "$first" -prune -perm 700)
[ "$mode" = "$first" ]
check "only the user can open the folder" $?

# The folders above the session folders are closed: an agent can pass through them, but it cannot list or change them.
closed() { # root folder, project folder. Every folder from the project folder up to the root folder has mode 100.
  local d=$2
  while :; do
    [ "$(find "$d" -prune -perm 100 2>/dev/null)" = "$d" ] || return 1
    [ "$d" != "$1" ] || return 0
    d=${d%/*}
  done
}
if [ "$(id -u)" -eq 0 ]; then
  echo "SKIP closed folders: permissions do not stop the user root"
else
  C="$WORK/closed-tmp"
  mkdir -p "$C"
  K="$C/kapa"
  run "$P" TMPDIR="$C" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
  s1=$DIR
  [ "$STATUS" -eq 0 ] && closed "$K" "${s1%/*}"
  check "the folders above a new session folder are closed" $?
  run "$P" TMPDIR="$C" CLAUDE_CODE_SESSION_ID=s-2 -- --agent claude
  s2=$DIR
  [ "$STATUS" -eq 0 ] && [ -d "$s2" ] && [ "$EXISTED" = no ] && closed "$K" "${s1%/*}"
  check "a second session gets its folder in the closed folder" $?
  run "$Q" TMPDIR="$C" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
  [ "$STATUS" -eq 0 ] && [ -d "$DIR" ] && closed "$K" "${DIR%/*}" && closed "$K" "${s1%/*}"
  check "a second project gets its folder in the closed folder" $?
  run "$P" TMPDIR="$C" -- --agent claude
  [ "$STATUS" -eq 0 ] && [ -d "$DIR" ] && closed "$K" "${DIR%/*}"
  check "a random name works in the closed folder" $?
  run "$P" TMPDIR="$C" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude --root pr-analysis
  [ "$STATUS" -eq 0 ] && closed "$C/pr-analysis" "${DIR%/*}"
  check "--root: the folders are closed too" $?

  # The session can use its folder in every way.
  (cd "$s1" && mkdir -p a/b && echo one > a/b/f && echo two >> a/b/f && [ "$(wc -l < a/b/f)" -eq 2 ] \
    && [ "$(find "$s1" -name f)" = "$s1/a/b/f" ] && [ "$(ls "$s1")" = a ] && grep -rq two "$s1" \
    && [ "$(/bin/pwd)" = "$s1" ] && mv a/b a/c && rm -rf a && [ -z "$(ls -A)" ])
  check "create, write, read, list, search, move and delete work in the session folder" $?
  (cd "$s1" && git init -q repo && cd repo && git commit -q --allow-empty -m x && git clone -q . ../clone && git -C ../clone log --oneline | grep -q x)
  check "git init and git clone work in the session folder" $?
  echo keep > "$s2/keep.txt"
  [ "$(cat "$s2/keep.txt")" = keep ] && [ "$(ls "$s2")" = keep.txt ]
  check "an agent can read and list another session folder with its full path" $?

  # The shared folders do not accept files, and a delete command leaves the session folders.
  ! (echo x > "$K/log.txt") 2>/dev/null && ! mkdir -p "$K/work" 2>/dev/null && ! mkdir "${s1%/*}/work" 2>/dev/null
  check "an agent cannot create a file or a folder in the shared folders" $?
  for d in "$K" "$K/github.com" "$K/github.com/owner" "$K/github.com/owner/repo"; do
    rm -rf "$d" 2>/dev/null
    [ "$(cat "$s2/keep.txt" 2>/dev/null)" = keep ] && [ -d "$s1/repo/.git" ]
    check "rm -rf ${d#"$C"/} leaves the files of the sessions" $?
  done
  find "$s1" -mindepth 1 -delete
  [ -d "$s1" ] && [ -z "$(ls -A "$s1")" ] && [ -f "$s2/keep.txt" ]
  check "the delete command of SKILL.md empties only the session folder" $?

  # Folders from an earlier version are open.
  O="$WORK/open-tmp"
  mkdir -p "$O/kapa/github.com/owner/repo/claude-s-1"
  echo old > "$O/kapa/github.com/owner/repo/claude-s-1/f"
  run "$P" TMPDIR="$O" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
  [ "$EXISTED" = yes ] && [ "$(cat "$DIR/f")" = old ] && closed "$O/kapa" "${DIR%/*}"
  check "folders of an earlier version are closed, and their files stay" $?

  # Sessions that start together open and close the same folders.
  R="$WORK/race-tmp"
  mkdir -p "$R"
  pids=()
  for i in $(seq 40); do
    (cd "$P" && TMPDIR="$R" CLAUDE_CODE_SESSION_ID="r-$i" "$SH_UNDER_TEST" "$SCRIPT" --agent claude > "$WORK/race-out-$i" 2>&1) &
    pids+=($!)
  done
  bad=0
  for pid in "${pids[@]}"; do wait "$pid" || bad=$((bad + 1)); done
  OUT=$(cat "$WORK"/race-out-*)
  STATUS="$bad of 40 failed"
  for i in $(seq 40); do [ -d "$R/kapa/github.com/owner/repo/claude-r-$i" ] || bad=$((bad + 1)); done
  [ "$bad" -eq 0 ] && closed "$R/kapa" "$R/kapa/github.com/owner/repo"
  check "40 sessions that start together all get a folder, and the shared folders are closed" $?
fi

mkdir -p "$WORK/link-tmp" "$WORK/target"
ln -s "$WORK/target" "$WORK/link-tmp/kapa"
run "$P" TMPDIR="$WORK/link-tmp" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$STATUS" -eq 1 ] && [ -z "$DIR" ] && [ -z "$(ls -A "$WORK/target")" ]
check "a kapa folder that is a symbolic link is an error" $?

mkdir -p "$WORK/file-tmp/kapa/github.com/owner/repo"
: > "$WORK/file-tmp/kapa/github.com/owner/repo/claude-s-1"
run "$P" TMPDIR="$WORK/file-tmp" CLAUDE_CODE_SESSION_ID=s-1 -- --agent claude
[ "$STATUS" -eq 1 ] && [ -z "$DIR" ]
check "a file at the path of the folder is an error" $?

# Every skill in the group has the script and uses it.
for skill in "$REPO"/skills/kapa/skills/*/; do
  name=$(basename "$skill")
  cmp -s "$SCRIPT" "$skill/scripts/temp-dir.sh"
  check "kapa:$name has the same temp-dir.sh" $?
  cmp -s "$REPO/skills/kapa/skills/coding/scripts/ai-output-dir.sh" "$skill/scripts/ai-output-dir.sh"
  check "kapa:$name has ai-output-dir.sh, which temp-dir.sh needs" $?
  grep -qF 'scripts/temp-dir.sh --agent' "$skill/SKILL.md"
  check "kapa:$name tells the agent to run temp-dir.sh" $?
  # The scratchpad comes first, in a subfolder, and temp-dir.sh is only for a session without one.
  section=$(awk '/^## /{on = ($0 == "## TEMPORARY FOLDER")} on' "$skill/SKILL.md")
  first=$(printf '%s\n' "$section" | grep -nE '^[0-9]+\. .*<scratchpad>/kapa' | head -n 1 | cut -d: -f1)
  second=$(printf '%s\n' "$section" | grep -nE '^[0-9]+\. .*no scratchpad.*scripts/temp-dir\.sh --agent' | head -n 1 | cut -d: -f1)
  [ -n "$first" ] && [ -n "$second" ] && [ "$first" -lt "$second" ]
  check "kapa:$name uses the scratchpad first, and temp-dir.sh only without one" $?
  # shellcheck disable=SC2016 # the backticks are text
  grep -qF 'scripts/git-pre-start.sh check --agent <agent>' "$skill/SKILL.md" \
    && printf '%s\n' "$section" | grep -qE '^[0-9]+\. .*no scratchpad.*`temp_dir`'
  check "kapa:$name gets the folder in the pre-start check" $?
  # shellcheck disable=SC2016 # the text $TMPDIR, not its value
  printf '%s\n' "$section" | grep -qF 'Never build the path from memory' \
    && printf '%s\n' "$section" | grep -qF '`$TMPDIR/kapa` is shared by all sessions'
  check "kapa:$name forbids a path from memory and the shared folder" $?
  printf '%s\n' "$section" | grep -qF 'List each folder first. Name and delete only what this session created.'
  check "kapa:$name lists the folder before it deletes" $?
  printf '%s\n' "$section" | grep -qF 'find "<temp>" -mindepth 1 -delete'
  check "kapa:$name empties a folder from temp-dir.sh, because the folder above it is closed" $?
  printf '%s\n' "$section" | grep -qF 'never the scratchpad itself'
  check "kapa:$name never deletes the scratchpad itself" $?
  printf '%s\n' "$section" | grep -qF 'delete only the folders that the question named'
  check "kapa:$name deletes each folder of the session that the question named" $?
  [ -n "$section" ] && ! printf '%s\n' "$section" | grep -qF 'also true when the agent has its own scratch folder'
  check "kapa:$name does not tell the agent to ignore the scratchpad" $?
done

# pr-analysis is outside the group and uses its own folder name.
PR="$REPO/skills/pr-analysis"
cmp -s "$SCRIPT" "$PR/scripts/temp-dir.sh"
check "pr-analysis has the same temp-dir.sh" $?
grep -qF 'scripts/temp-dir.sh --root pr-analysis --agent' "$PR/SKILL.md"
check "pr-analysis tells the agent to run temp-dir.sh" $?
! grep -rqF '<scratchpad>' "$PR/SKILL.md" "$PR/references"
check "pr-analysis does not use the scratchpad" $?
# shellcheck disable=SC2016 # the text $TMPDIR, not its value
grep -qF 'Never build the path from memory' "$PR/SKILL.md" \
  && [ "$(grep -rhoF '$TMPDIR/pr-analysis' "$PR/SKILL.md" "$PR/references" | grep -c .)" -eq 1 ] \
  && grep -qF '`$TMPDIR/pr-analysis` is shared by all sessions' "$PR/SKILL.md"
check "pr-analysis forbids a path from memory and the shared folder" $?

echo
echo "$PASSES passed, $FAILS failed"
if [ "$FAILS" -eq 0 ] && [ "${KEEP_TEST_DIR:-0}" != 1 ]; then chmod -R u+rwx "$WORK" && rm -rf "$WORK"; else echo "work folder: $WORK"; fi
[ "$FAILS" -eq 0 ]
