#!/usr/bin/env bash
# Runs git-pre-start.sh of kapa:coding against throwaway Git repositories in a temporary folder and checks the results.
# The remotes are local bare repositories. A fake ssh command tests the fetch time limit. It needs no network access.
#
# Usage:
#   bash scripts/skills/test-kapa-coding-git-pre-start.sh
#
# Environment variables:
#   SH_UNDER_TEST    shell used to run the script (default: /bin/sh)
#   KEEP_TEST_DIR=1  keep the work folder even when every check passes

# shellcheck disable=SC2319 # each check receives the status of the condition written right before it
set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
SCRIPT="$REPO/skills/kapa/skills/coding/scripts/git-pre-start.sh"
SH_UNDER_TEST="${SH_UNDER_TEST:-/bin/sh}"

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
unset GIT_SSH_COMMAND GIT_PRE_START_FETCH_TIMEOUT
# GIT_PRE_START_GH is set to a fake gh below, so the results do not depend on whether gh is installed.

WORK=$(mktemp -d "${TMPDIR:-/tmp}/test-kapa-coding-git-pre-start.XXXXXX") || exit 1
WORK=$(cd -P "$WORK" && pwd)
PASSES=0
FAILS=0
printf '#!/bin/sh\nexit 1\n' > "$WORK/fake-gh"
chmod +x "$WORK/fake-gh"
export GIT_PRE_START_GH="$WORK/fake-gh"

check() { # name, status
  if [ "$2" -eq 0 ]; then
    echo "PASS $1"
    PASSES=$((PASSES + 1))
  else
    echo "FAIL $1"
    FAILS=$((FAILS + 1))
  fi
}

run() { # folder, args... Runs the script in the folder. Sets OUT and STATUS.
  local dir=$1
  shift
  OUT=$(cd "$dir" && "$SH_UNDER_TEST" "$SCRIPT" "$@" 2>&1)
  STATUS=$?
}

has() { # line. Succeeds when OUT has the exact line.
  printf '%s\n' "$OUT" | grep -qxF -- "$1"
}

show_on_fail() { # status
  [ "$1" -eq 0 ] || printf '  output:\n%s\n' "$OUT" | sed 's/^/    /'
}

expect() { # name, lines... Checks that OUT has each line.
  local name=$1 line ok=0
  shift
  for line in "$@"; do
    has "$line" || { ok=1; echo "  missing: $line"; }
  done
  show_on_fail $ok
  check "$name" $ok
}

commit() { # folder, file, content, message
  printf '%s\n' "$3" > "$1/$2"
  git -C "$1" add "$2" && git -C "$1" commit -qm "$4"
}

# A bare remote with main, a clone of it, and a second clone that pushes new commits to the remote.
new_setup() { # name. Sets REMOTE, W (the work clone) and O (the other clone).
  REMOTE="$WORK/$1/remote.git"
  W="$WORK/$1/work"
  O="$WORK/$1/other"
  git init -q --bare -b main "$REMOTE"
  git clone -q "$REMOTE" "$O" 2>/dev/null
  git -C "$O" checkout -q -b main 2>/dev/null
  commit "$O" a.txt a "first"
  git -C "$O" push -q origin main
  git clone -q "$REMOTE" "$W"
}

push_other() { # file, content. Adds a commit on the remote main.
  commit "$O" "$1" "$2" "add $1"
  git -C "$O" push -q origin main
}

# 1. Not a Git repository.
mkdir -p "$WORK/plain"
run "$WORK/plain" check
expect "not a Git repository: git=no, next=none" "git=no" "next=none"
check "not a Git repository: exit 0" "$STATUS"

# 2. Main, clean, up to date.
new_setup up
run "$W" check
expect "main up to date" "github=no" "git=yes" "branch=main" "main=main" "remote=origin" "on_main=yes" "worktree=no" \
  "changed=0" "fetched=yes" "behind=0" "ahead=0" "next=up_to_date"

# 3. Main, clean, behind: check fetches and says fast_forward, update fast-forwards.
new_setup ff
push_other b.txt b
before=$(git -C "$W" rev-parse HEAD)
run "$W" check
expect "main behind: next=fast_forward" "fetched=yes" "behind=1" "ahead=0" "next=fast_forward"
[ "$(git -C "$W" rev-parse HEAD)" = "$before" ]
check "check does not change HEAD" $?
run "$W" update
expect "main behind: update fast-forwards" "result=updated"
[ "$(git -C "$W" rev-parse HEAD)" = "$(git -C "$REMOTE" rev-parse main)" ]
check "main behind: HEAD is the remote main after update" $?
run "$W" update
expect "main up to date: update does nothing" "result=up_to_date"

# 4. Changed tracked files: ask_changes, untracked files do not count, update refuses.
new_setup dirty
push_other b.txt b
printf 'untracked\n' > "$W/new.txt"
run "$W" check
expect "only untracked files: changed=0" "changed=0" "next=fast_forward"
printf 'changed\n' > "$W/a.txt"
run "$W" check
expect "changed tracked file: next=ask_changes" "changed=1" "changed_file= M a.txt" "next=ask_changes"
before=$(git -C "$W" rev-parse HEAD)
run "$W" update
[ "$STATUS" -eq 3 ] && has "result=refused"
check "changed tracked file: update refuses with exit 3" $?
[ "$(git -C "$W" rev-parse HEAD)" = "$before" ] && grep -qx changed "$W/a.txt"
check "changed tracked file: update changes nothing" $?
git -C "$W" add a.txt
run "$W" check
expect "staged change counts too" "changed=1" "changed_file=M  a.txt" "next=ask_changes"

# 5. Main with its own commits and behind: ask_diverged, update refuses.
new_setup diverged
push_other b.txt b
commit "$W" c.txt c "local"
run "$W" check
expect "main diverged: next=ask_diverged" "behind=1" "ahead=1" "next=ask_diverged"
run "$W" update
[ "$STATUS" -eq 3 ] && has "result=refused"
check "main diverged: update refuses" $?

# 6. Main with its own commits, not behind: up to date.
new_setup ahead
commit "$W" c.txt c "local"
run "$W" check
expect "main ahead only: next=up_to_date" "behind=0" "ahead=1" "next=up_to_date"

# 7. Branch not pushed and behind: rebase.
new_setup rebase
git -C "$W" checkout -q -b feature
commit "$W" f.txt f "feature"
push_other b.txt b
run "$W" check
expect "unpushed branch behind: next=rebase" "branch=feature" "on_main=no" "behind=1" "ahead=1" "pushed=no" \
  "next=rebase"
run "$W" update
expect "unpushed branch behind: update rebases" "result=updated"
git -C "$W" merge-base --is-ancestor origin/main HEAD && [ "$(git -C "$W" rev-list --count origin/main..HEAD)" = 1 ] \
  && [ "$(git -C "$W" rev-list --merges --count HEAD)" = 0 ]
check "unpushed branch: rebased on origin/main without a merge commit" $?

# 8. Branch not ahead and behind: fast_forward, also when pushed.
new_setup branchff
git -C "$W" checkout -q -b feature
git -C "$W" push -q origin feature
push_other b.txt b
run "$W" check
expect "branch with no own commits: next=fast_forward" "ahead=0" "behind=1" "next=fast_forward"
run "$W" update
expect "branch with no own commits: update fast-forwards" "result=updated"

# 9. Branch pushed and behind: ask_pushed, update refuses, update merge merges.
new_setup pushed
git -C "$W" checkout -q -b feature
commit "$W" f.txt f "feature"
git -C "$W" push -q origin feature
push_other b.txt b
run "$W" check
expect "pushed branch behind: next=ask_pushed" "pushed=yes" "next=ask_pushed"
before=$(git -C "$W" rev-parse HEAD)
run "$W" update
[ "$STATUS" -eq 3 ] && has "result=refused" && [ "$(git -C "$W" rev-parse HEAD)" = "$before" ]
check "pushed branch: update without merge refuses" $?
run "$W" update merge
expect "pushed branch: update merge merges" "result=updated"
git -C "$W" merge-base --is-ancestor origin/main HEAD && git -C "$W" merge-base --is-ancestor "$before" HEAD \
  && [ "$(git -C "$W" rev-list --merges --count "$before"..HEAD)" = 1 ]
check "pushed branch: one merge commit keeps the branch commits" $?

# 10. merge is refused on main.
new_setup mergemain
run "$W" update merge
[ "$STATUS" -eq 3 ] && has "result=refused"
check "update merge on main refuses" $?

# 11. Rebase conflict: abort, report the files, keep HEAD.
new_setup conflict
git -C "$W" checkout -q -b feature
commit "$W" a.txt mine "feature edits a"
push_other a.txt theirs
run "$W" check
has "next=rebase"
check "rebase conflict: check says rebase" $?
before=$(git -C "$W" rev-parse HEAD)
run "$W" update
[ "$STATUS" -eq 1 ] && has "result=conflict" && has "conflict_file=a.txt"
st=$?
show_on_fail $st
check "rebase conflict: result=conflict with the file" $st
[ "$(git -C "$W" rev-parse HEAD)" = "$before" ] && [ ! -d "$(git -C "$W" rev-parse --git-path rebase-merge)" ] \
  && [ -z "$(git -C "$W" status --porcelain)" ]
check "rebase conflict: aborted, HEAD and working tree unchanged" $?

# 12. Merge conflict: abort.
new_setup mconflict
git -C "$W" checkout -q -b feature
commit "$W" a.txt mine "feature edits a"
git -C "$W" push -q origin feature
push_other a.txt theirs
run "$W" check
has "next=ask_pushed"
check "merge conflict: check says ask_pushed" $?
before=$(git -C "$W" rev-parse HEAD)
run "$W" update merge
[ "$STATUS" -eq 1 ] && has "result=conflict" && has "conflict_file=a.txt" \
  && [ "$(git -C "$W" rev-parse HEAD)" = "$before" ] && [ -z "$(git -C "$W" status --porcelain)" ]
st=$?
show_on_fail $st
check "merge conflict: aborted, HEAD and working tree unchanged" $st

# 13. Worktree.
new_setup wt
push_other b.txt b
git -C "$W" worktree add -q -b wt-branch "$WORK/wt/tree" HEAD~0 2>/dev/null
run "$WORK/wt/tree" check
expect "worktree: worktree=yes and next=fast_forward" "worktree=yes" "branch=wt-branch" "next=fast_forward"
commit "$WORK/wt/tree" w.txt w "worktree commit"
run "$WORK/wt/tree" check
expect "worktree with a commit: next=rebase" "next=rebase"
run "$WORK/wt/tree" update
expect "worktree: update rebases" "result=updated"

# 14. Subfolder of the repository.
new_setup sub
mkdir -p "$W/d/e"
run "$W/d/e" check
expect "subfolder: same result" "git=yes" "next=up_to_date"

# 15. No origin/HEAD: the main branch comes from the remote.
new_setup nohead
git -C "$W" remote set-head origin -d
git -C "$W" checkout -q -b feature
run "$W" check
expect "no origin/HEAD: main found from the remote" "main=main" "next=up_to_date"

# 15b. No origin/HEAD and a default branch that is not main or master: only the remote can tell it.
REMOTE="$WORK/trunk/remote.git"
git init -q --bare -b trunk "$REMOTE"
git clone -q "$REMOTE" "$WORK/trunk/o" 2>/dev/null
git -C "$WORK/trunk/o" checkout -q -b trunk 2>/dev/null
commit "$WORK/trunk/o" a.txt a first
git -C "$WORK/trunk/o" push -q origin trunk
git clone -q "$REMOTE" "$WORK/trunk/w"
git -C "$WORK/trunk/w" remote set-head origin -d
git -C "$WORK/trunk/w" checkout -q -b feature
run "$WORK/trunk/w" check
expect "no origin/HEAD, default branch trunk: found from the remote" "main=trunk" "fetched=yes" "next=up_to_date"

# 16. master as the default branch.
REMOTE="$WORK/master/remote.git"
git init -q --bare -b master "$REMOTE"
git clone -q "$REMOTE" "$WORK/master/o" 2>/dev/null
git -C "$WORK/master/o" checkout -q -b master 2>/dev/null
commit "$WORK/master/o" a.txt a first
git -C "$WORK/master/o" push -q origin master
git clone -q "$REMOTE" "$WORK/master/w"
run "$WORK/master/w" check
expect "master default branch" "main=master" "on_main=yes" "next=up_to_date"

# 17. No remote.
mkdir -p "$WORK/noremote"
git init -q -b main "$WORK/noremote"
commit "$WORK/noremote" a.txt a first
run "$WORK/noremote" check
expect "no remote: next=no_remote" "remote=" "next=no_remote"
run "$WORK/noremote" update
[ "$STATUS" -eq 3 ] && has "result=refused"
check "no remote: update refuses" $?

# 18. Detached HEAD.
new_setup detached
git -C "$W" checkout -q --detach
run "$W" check
expect "detached HEAD: next=detached" "branch=" "next=detached"

# 19. A GitHub SSH remote is fetched over HTTPS. insteadOf sends the HTTPS URL to the local bare remote.
for url in "git@github.com:owner/repo.git" "ssh://git@github.com/owner/repo" "git@github.com:owner/repo"; do
  new_setup "gh-$(printf '%s' "$url" | tr -c '[:lower:]' '_')"
  push_other b.txt b
  git -C "$W" remote set-url origin "$url"
  git -C "$W" config "url.file://$REMOTE.insteadOf" "https://github.com/owner/repo.git"
  run "$W" check
  expect "GitHub SSH remote $url: fetched over HTTPS" "fetch_url=https://github.com/owner/repo.git" "fetched=yes" \
    "behind=1" "next=fast_forward"
done

# 19b. Not a GitHub remote: no gh line, also without gh.
new_setup nogh
OUT=$(cd "$W" && GIT_PRE_START_GH=no-such-gh-command "$SH_UNDER_TEST" "$SCRIPT" check 2>&1)
has "github=no" && ! printf '%s\n' "$OUT" | grep -q '^gh='
st=$?
show_on_fail $st
check "not a GitHub remote: github=no and no gh line" $st

# 19c. GitHub SSH remote without gh, and the HTTPS fetch fails (a private repository): the script fetches again with
# the remote as it is, over ssh. A fake ssh serves the local bare remote.
new_setup sshretry
push_other b.txt b
git -C "$W" remote set-url origin "git@github.com:owner/repo.git"
git -C "$W" config "url.file://$WORK/missing.git.insteadOf" "https://github.com/owner/repo.git"
cat > "$WORK/serve-ssh" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$WORK/serve-ssh.args"
exec git upload-pack "$REMOTE"
EOF
chmod +x "$WORK/serve-ssh"
OUT=$(cd "$W" && GIT_SSH_COMMAND="$WORK/serve-ssh" GIT_PRE_START_GH=no-such-gh-command "$SH_UNDER_TEST" "$SCRIPT" check 2>&1)
expect "GitHub remote without gh: gh=no, fetched again over ssh" "github=yes" "gh=no" \
  "fetch_url=git@github.com:owner/repo.git" "fetched=yes" "behind=1" "next=fast_forward"
grep -q -- "BatchMode=yes" "$WORK/serve-ssh.args"
check "GitHub remote without gh: the ssh fetch uses BatchMode=yes" $?

# 19d. The same with gh: no ssh fetch, so an SSH key is never used.
rm -f "$WORK/serve-ssh.args"
OUT=$(cd "$W" && GIT_SSH_COMMAND="$WORK/serve-ssh" "$SH_UNDER_TEST" "$SCRIPT" check 2>&1)
expect "GitHub remote with gh: HTTPS fails, no ssh fetch" "github=yes" "gh=yes" \
  "fetch_url=https://github.com/owner/repo.git" "fetched=no"
[ ! -e "$WORK/serve-ssh.args" ]
check "GitHub remote with gh: ssh is not called" $?

# 20. Fetch time limit: a fake ssh that hangs. The check ends with fetched=no.
new_setup timeout
cat > "$WORK/fake-ssh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "${0%/*}/fake-ssh.args"
sleep 30
EOF
chmod +x "$WORK/fake-ssh"
git -C "$W" remote set-url origin "ssh://git@example.invalid/owner/repo.git"
start=$(date +%s)
OUT=$(cd "$W" && GIT_SSH_COMMAND="$WORK/fake-ssh" GIT_PRE_START_FETCH_TIMEOUT=2 "$SH_UNDER_TEST" "$SCRIPT" check 2>&1)
end=$(date +%s)
expect "hanging ssh: fetched=no with a time-limit error" "fetched=no" \
  "fetch_error=the fetch did not end in 2 seconds" "fetch_url=ssh://git@example.invalid/owner/repo.git"
[ $((end - start)) -lt 15 ]
check "hanging ssh: check ends in time ($((end - start)) s)" $?
grep -q -- "BatchMode=yes" "$WORK/fake-ssh.args"
check "ssh gets -o BatchMode=yes" $?

# 21. Fetch failure: the counts use the last fetched refs.
new_setup fail
git -C "$W" remote set-url origin "$WORK/does-not-exist.git"
run "$W" check
has "fetched=no" && printf '%s\n' "$OUT" | grep -q '^fetch_error=.' && has "next=up_to_date"
st=$?
show_on_fail $st
check "failed fetch: fetched=no, fetch_error, counts from the old refs" $st

# 22. Bad usage.
run "$WORK/plain" nope
[ "$STATUS" -eq 2 ]
check "bad usage: exit 2" $?
run "$WORK/plain" update
expect "update outside Git: result=refused" "result=refused"

# 23. check --agent: the temporary folder of the session, in every case, and the Git facts do not change.
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID ANTIGRAVITY_CONVERSATION_ID GROK_SESSION_ID AI_AGENT_OUTPUT_DIR
mkdir -p "$WORK/temp dir"
TMPDIR_BEFORE=${TMPDIR-}
export TMPDIR="$WORK/temp dir"

value() { # key. Prints the value of the first line with this key in OUT.
  printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -n 1
}

git_lines() { # Prints OUT without the temp_ lines.
  printf '%s\n' "$OUT" | grep -v '^temp_'
}

new_setup temp
run "$W" check
[ "$STATUS" -eq 0 ] && ! printf '%s\n' "$OUT" | grep -q '^temp_' && [ ! -e "$TMPDIR/kapa" ]
check "check without --agent: no temp_ lines and no folder" $?
plain_out=$OUT

export CLAUDE_CODE_SESSION_ID=s-1
run "$W" check --agent claude
expect "check --agent: session folder" "temp_existed=no" "temp_source=session" "next=up_to_date"
dir=$(value temp_dir)
[ "$STATUS" -eq 0 ] && [ -d "$dir" ] && case $dir in "$TMPDIR"/kapa/*/claude-s-1) true ;; *) false ;; esac
check "check --agent: temp_dir is the folder of the session, in a TMPDIR with a space" $?
[ "$(git_lines)" = "$plain_out" ]
check "check --agent: the other lines are the same as without --agent" $?
run "$W" check --agent claude
expect "check --agent again in the same session: the same folder" "temp_dir=$dir" "temp_existed=yes" "temp_source=session"

run "$WORK/plain" check --agent claude
expect "check --agent outside Git" "temp_source=session" "git=no" "next=none"
[ "$STATUS" -eq 0 ] && [ -d "$(value temp_dir)" ]
check "check --agent outside Git: exit 0 and the folder exists" $?
run "$WORK/noremote" check --agent claude
expect "check --agent without a remote" "temp_source=session" "next=no_remote"
run "$WORK/detached/work" check --agent claude
expect "check --agent with a detached HEAD" "temp_source=session" "next=detached"

mkdir -p "$WORK/project with space"
git init -q -b main "$WORK/project with space"
run "$WORK/project with space" check --agent claude
expect "check --agent in a project path with spaces" "temp_source=session" "git=yes"
[ -d "$(value temp_dir)" ]
check "check --agent in a project path with spaces: the folder exists" $?

# No session ID: a random folder, which --temp-name opens again.
unset CLAUDE_CODE_SESSION_ID
run "$W" check --agent claude
expect "no session ID: random folder" "temp_existed=no" "temp_source=random"
random=$(value temp_dir)
run "$W" check --temp-name "${random##*/}"
expect "--temp-name opens the random folder again" "temp_dir=$random" "temp_existed=yes" "temp_source=name" "next=up_to_date"
chmod u+r "${random%/*}" # temp-dir.sh closes this folder, so nothing can list it
[ "$(find "${random%/*}" -name 'claude-random-*' | grep -c .)" -eq 1 ]
check "--temp-name creates no second random folder" $?

# temp-dir.sh fails: temp_error, and the Git check still works.
run "$W" check --agent ../x
[ "$STATUS" -eq 0 ] && [ -n "$(value temp_error)" ] && [ -z "$(value temp_dir)" ] && [ "$(git_lines)" = "$plain_out" ]
check "a refused agent name: temp_error, same Git lines, exit 0" $?
mkdir -p "$WORK/skill copy"
cp "$(dirname "$SCRIPT")"/*.sh "$WORK/skill copy/"
printf '#!/bin/sh\necho "first line" >&2\necho "second line" >&2\nexit 1\n' > "$WORK/skill copy/temp-dir.sh"
real_script=$SCRIPT
SCRIPT="$WORK/skill copy/git-pre-start.sh"
run "$W" check --agent claude
expect "a failing temp-dir.sh: temp_error in one line" "temp_error=first line second line" "next=up_to_date"
[ "$STATUS" -eq 0 ] && [ "$(git_lines)" = "$plain_out" ]
check "a failing temp-dir.sh: same Git lines, exit 0" $?
run "$WORK/plain" check --agent claude
[ "$STATUS" -eq 0 ] && has "temp_error=first line second line" && has "next=none"
check "a failing temp-dir.sh outside Git: temp_error and next=none" $?
printf '#!/bin/sh\nexit 7\n' > "$WORK/skill copy/temp-dir.sh"
run "$W" check --agent claude
expect "a silent failure of temp-dir.sh: temp_error has the exit code" "temp_error=temp-dir.sh failed with exit code 7"
rm "$WORK/skill copy/temp-dir.sh"
run "$W" check --agent claude
[ "$STATUS" -eq 0 ] && [ -n "$(value temp_error)" ] && has "next=up_to_date"
check "no temp-dir.sh: temp_error and the Git check still works" $?
SCRIPT=$real_script

for args in "--agent" "--temp-name" "--agent a --temp-name b" "--agent a --agent b" "--other x" "merge"; do
  # shellcheck disable=SC2086 # the words are separate arguments
  run "$W" check $args
  [ "$STATUS" -eq 2 ]
  check "check $args: usage error" $?
done
run "$W" update --agent claude
[ "$STATUS" -eq 2 ]
check "update --agent: usage error" $?
if [ -n "$TMPDIR_BEFORE" ]; then export TMPDIR=$TMPDIR_BEFORE; else unset TMPDIR; fi

echo
echo "$PASSES passed, $FAILS failed"
if [ "$FAILS" -eq 0 ] && [ -z "${KEEP_TEST_DIR:-}" ]; then
  chmod -R u+rwx "$WORK" # temp-dir.sh closes the shared folders
  rm -rf "$WORK"
else
  echo "work folder: $WORK"
fi
[ "$FAILS" -eq 0 ]
