#!/bin/sh
# The pre-start check of kapa:coding: tells whether the current folder is in a Git repository, whether tracked files have
# uncommitted changes, and how the current branch compares with the main branch of the remote. Then it can bring the
# branch up to date. One call gives the agent all the facts, so the agent does not run the Git commands one by one.
#
# Usage:
#   sh git-pre-start.sh check [--agent <agent> | --temp-name <name>]
#                                      fetch the main branch of the remote and print the state. Changes no file of the
#                                      project and no branch. In Git, it only updates refs/remotes/<remote>/<main>.
#                                      With an option, it also runs temp-dir.sh in the same folder, which creates the
#                                      temporary folder of the session when it does not exist:
#       --agent <agent>      the agent that runs the script, as for temp-dir.sh: claude, codex, ...
#       --temp-name <name>   the last part of the temp_dir that an earlier check printed. Opens that folder again. Use
#                            it after temp_source=random, because --agent then creates a new folder in each run.
#   sh git-pre-start.sh update         do what check says in next=fast_forward or next=rebase. Does not fetch.
#   sh git-pre-start.sh update merge   merge the main branch of the remote into the current branch (not the main
#                                      branch), for next=ask_pushed when the user selects a merge.
#
# Output of check, one key=value per line. The temp_ lines come first, and only with --agent or --temp-name:
#   temp_dir=<absolute path>      the temporary folder of the session
#   temp_existed=yes|no           yes: the folder was there before, so it can have files of this session
#   temp_source=session|random|name   name only with --temp-name
#   temp_error=<message>          instead of the 3 lines above when temp-dir.sh fails. The Git check continues, and the
#                                 exit code does not change.
#   git=yes|no
#   branch=<name>                 empty for a detached HEAD
#   main=<name>                   the main branch of the remote, for example main or master
#   remote=<name>                 the upstream remote of the branch, else origin, else the only remote. Empty for none.
#   github=yes|no                 yes when the remote is on github.com
#   gh=yes|no                     only with github=yes: whether the GitHub CLI (gh) is installed
#   on_main=yes|no
#   worktree=yes|no               yes in a linked worktree
#   changed=<count>               tracked files with staged or unstaged changes. Untracked files do not count.
#   changed_file=<XY> <path>      one line for each of them, as in git status --porcelain
#   fetch_url=<url>               the URL of the fetch. Empty without a remote.
#   fetched=yes|no
#   fetch_error=<message>         only with fetched=no. The counts then use the last fetched refs.
#   behind=<count>                commits of <remote>/<main> that HEAD does not have
#   ahead=<count>                 commits of HEAD that <remote>/<main> does not have
#   pushed=yes|no                 yes when a commit of the branch, after <remote>/<main>, is on a ref of the remote
#   next=<what to do>             one of:
#     none            not a Git repository
#     no_remote       no remote or no main branch found. Nothing to update.
#     detached        detached HEAD. Nothing to update.
#     ask_changes     tracked files have changes. Ask the user what to do with them, then run check again.
#     up_to_date      nothing to do
#     fast_forward    run update. The branch has no own commits, so update fast-forwards it.
#     rebase          run update. The branch is not on the remote, so update rebases it on <remote>/<main>.
#     ask_pushed      the branch is on the remote. Ask the user: update merge, or leave it behind.
#     ask_diverged    the main branch has own commits and is behind. Ask the user.
#
# Output of update: result=updated|up_to_date|refused|conflict|failed, then reason=<text> for refused and failed,
# conflict_file=<path> for each file with a conflict, and head=<commit> (not for refused). A conflict aborts the rebase or the merge, so nothing changes.
#
# Fetch: a GitHub remote with an SSH URL (git@github.com:<owner>/<repo> or ssh://git@github.com/<owner>/<repo>) is
# fetched over HTTPS, https://github.com/<owner>/<repo>.git, because an SSH key can need an approval that blocks the
# fetch. A GitHub HTTPS fetch uses `gh auth git-credential` when gh is installed, for private repositories. Without gh,
# when the HTTPS fetch fails, the script fetches the remote as it is, with git over ssh. Other remotes are fetched as
# they are. Every ssh call uses -o BatchMode=yes, and Git never prompts. Each fetch stops after
# GIT_PRE_START_FETCH_TIMEOUT seconds (default 30). GIT_PRE_START_GH names the gh command (default gh), for the tests.
#
# Exit codes: 0 success, 1 a conflict or a Git error in update, 2 bad usage, 3 update refused.

set -u

me=git-pre-start.sh

usage() {
  printf '%s: usage: sh %s check [--agent <agent> | --temp-name <name>] | update [merge]\n' "$me" "$me" >&2
  exit 2
}

cmd=${1:-}
case $cmd in
  check) [ $# -eq 1 ] || { [ $# -eq 3 ] && { [ "$2" = --agent ] || [ "$2" = --temp-name ]; }; } || usage ;;
  update) [ $# -eq 1 ] || { [ $# -eq 2 ] && [ "$2" = merge ]; } || usage ;;
  *) usage ;;
esac
mode=${2:-}

# Prints the temporary folder of the session, or temp_error.
print_temp() { # --agent or --name, value
  pt_dir=$(dirname -- "$0")
  pt_out=$(sh "$pt_dir/temp-dir.sh" "$1" "$2" 2>&1)
  pt_status=$?
  if [ "$pt_status" -eq 0 ]; then
    printf '%s\n' "$pt_out" | sed -n -e 's/^dir=/temp_dir=/p' -e 's/^existed=/temp_existed=/p' \
      -e 's/^source=/temp_source=/p'
  else
    pt_error=$(printf '%s\n' "$pt_out" | grep . | tr '\n' ' ' | sed 's/ *$//')
    printf 'temp_error=%s\n' "${pt_error:-temp-dir.sh failed with exit code $pt_status}"
  fi
}

if [ "$cmd" = check ]; then
  case $mode in
    --agent) print_temp --agent "$3" ;;
    --temp-name) print_temp --name "$3" ;;
  esac
fi

export GIT_TERMINAL_PROMPT=0 GIT_EDITOR=: GIT_MERGE_AUTOEDIT=no
timeout_secs=${GIT_PRE_START_FETCH_TIMEOUT:-30}

refuse() { # reason
  printf 'result=refused\nreason=%s\n' "$1"
  exit 3
}

# Fetches the main branch from a URL or a remote with the time limit. Sets fetched and fetch_error.
fetch_main() { # URL or remote
  if with_timeout "$timeout_secs" git_net fetch --quiet --no-tags "$1" \
    "+refs/heads/$main:refs/remotes/$remote/$main" > "$tmp/fetch" 2>&1; then
    fetched=yes
    fetch_error=""
  else
    fm_status=$?
    fetched=no
    if [ "$fm_status" -eq 124 ]; then
      fetch_error="the fetch did not end in $timeout_secs seconds"
    else
      fetch_error=$(grep . "$tmp/fetch" | tr '\n' ' ' | sed 's/ *$//')
      [ -n "$fetch_error" ] || fetch_error="git fetch failed with exit code $fm_status"
    fi
  fi
}

# Runs a command with a time limit. Returns 124 when the time is over.
with_timeout() { # seconds, command...
  wt_secs=$1
  shift
  "$@" &
  wt_pid=$!
  # The watcher writes to /dev/null, so its sleep does not keep a pipe of the caller open.
  (
    sleep "$wt_secs"
    kill -TERM "$wt_pid" 2>/dev/null && : > "$wt_flag"
  ) >/dev/null 2>&1 &
  wt_watcher=$!
  wait "$wt_pid"
  wt_status=$?
  kill "$wt_watcher" 2>/dev/null
  wait "$wt_watcher" 2>/dev/null
  if [ -e "$wt_flag" ]; then
    rm -f "$wt_flag"
    return 124
  fi
  return "$wt_status"
}

# Prints the HTTPS URL for a GitHub SSH URL. Fails for other URLs.
github_https() { # url
  case $1 in
    git@github.com:*) gh_path=${1#git@github.com:} ;;
    ssh://git@github.com/*) gh_path=${1#ssh://git@github.com/} ;;
    ssh://github.com/*) gh_path=${1#ssh://github.com/} ;;
    *) return 1 ;;
  esac
  gh_path=${gh_path%/}
  gh_path=${gh_path%.git}
  printf 'https://github.com/%s.git\n' "$gh_path"
}

if ! command -v git >/dev/null 2>&1 || [ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" != true ]; then
  [ "$cmd" = update ] && refuse "not a Git repository"
  printf 'git=no\nnext=none\n'
  exit 0
fi

branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || branch=""

# The remote: the upstream remote of the branch, else origin, else the only remote.
remote=""
[ -n "$branch" ] && remote=$(git config --get "branch.$branch.remote" 2>/dev/null)
[ "$remote" = . ] && remote=""
if [ -z "$remote" ]; then
  remotes=$(git remote)
  if printf '%s\n' "$remotes" | grep -qx origin; then
    remote=origin
  elif [ "$(printf '%s\n' "$remotes" | grep -c .)" -eq 1 ]; then
    remote=$remotes
  fi
fi

remote_url=""
fetch_target=$remote
fetch_url=
github=no
if [ -n "$remote" ]; then
  remote_url=$(git remote get-url "$remote" 2>/dev/null)
  fetch_url=$remote_url
  if https=$(github_https "$remote_url"); then
    fetch_target=$https
    fetch_url=$https
    github=yes
  else
    case $remote_url in https://github.com/*) github=yes ;; esac
  fi
fi

gh_cmd=${GIT_PRE_START_GH:-gh}
has_gh=no
command -v "$gh_cmd" >/dev/null 2>&1 && has_gh=yes

# Git with the settings for the network: no prompt, ssh in batch mode, and gh for GitHub HTTPS credentials.
git_net() {
  if [ "$github" = yes ] && [ "$has_gh" = yes ]; then
    GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes" \
      git -c credential.helper= -c "credential.helper=!\"$gh_cmd\" auth git-credential" "$@"
  else
    GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes" git "$@"
  fi
}

tmp=$(mktemp -d "${TMPDIR:-/tmp}/git-pre-start.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
wt_flag="$tmp/timed-out"

# The main branch: <remote>/HEAD, else the HEAD of the remote (only in check, it needs the network), else main or
# master when one of them exists.
main=""
if [ -n "$remote" ]; then
  main=$(git symbolic-ref --quiet --short "refs/remotes/$remote/HEAD" 2>/dev/null) && main=${main#"$remote"/}
  if [ -z "$main" ] && [ "$cmd" = check ]; then
    if with_timeout "$timeout_secs" git_net ls-remote --symref "$fetch_target" HEAD > "$tmp/symref" 2>/dev/null; then
      main=$(sed -n 's|^ref: refs/heads/\([^[:space:]]*\)[[:space:]]*HEAD$|\1|p' "$tmp/symref" | head -n 1)
    fi
  fi
  if [ -z "$main" ]; then
    for b in main master; do
      if git show-ref --verify --quiet "refs/remotes/$remote/$b" || git show-ref --verify --quiet "refs/heads/$b"; then
        main=$b
        break
      fi
    done
  fi
fi

on_main=no
[ -n "$branch" ] && [ "$branch" = "$main" ] && on_main=yes

worktree=no
[ "$(cd "$(git rev-parse --git-dir)" && pwd -P)" != "$(cd "$(git rev-parse --git-common-dir)" && pwd -P)" ] && worktree=yes

git status --porcelain --untracked-files=no > "$tmp/status"
changed=$(grep -c . "$tmp/status")

fetched=no
fetch_error=""
if [ "$cmd" = check ] && [ -n "$main" ]; then
  fetch_main "$fetch_target"
  # Without gh, the HTTPS fetch of a private GitHub repository fails. Then fetch the remote as it is, with git over ssh.
  # With gh, do not: gh gives the HTTPS credentials, and an SSH key can need an approval that blocks the fetch.
  if [ "$fetched" = no ] && [ "$fetch_target" != "$remote" ] && [ "$has_gh" = no ]; then
    https_error=$fetch_error
    fetch_main "$remote"
    fetch_url=$remote_url
    [ "$fetched" = no ] && fetch_error="HTTPS: $https_error | SSH: $fetch_error"
  fi
fi

ref=""
[ -n "$main" ] && git show-ref --verify --quiet "refs/remotes/$remote/$main" && ref="refs/remotes/$remote/$main"

behind=0
ahead=0
pushed=no
if [ -n "$ref" ]; then
  behind=$(git rev-list --count "HEAD..$ref")
  ahead=$(git rev-list --count "$ref..HEAD")
  if [ "$ahead" -gt 0 ]; then
    unpushed=$(git rev-list --count HEAD --not "--remotes=$remote")
    [ "$unpushed" -lt "$ahead" ] && pushed=yes
  fi
fi

if [ -z "$ref" ]; then
  next=no_remote
elif [ -z "$branch" ]; then
  next=detached
elif [ "$changed" -gt 0 ]; then
  next=ask_changes
elif [ "$behind" -eq 0 ]; then
  next=up_to_date
elif [ "$ahead" -eq 0 ]; then
  next=fast_forward
elif [ "$on_main" = yes ]; then
  next=ask_diverged
elif [ "$pushed" = yes ]; then
  next=ask_pushed
else
  next=rebase
fi

if [ "$cmd" = check ]; then
  printf 'git=yes\nbranch=%s\nmain=%s\nremote=%s\ngithub=%s\n' "$branch" "$main" "$remote" "$github"
  [ "$github" = yes ] && printf 'gh=%s\n' "$has_gh"
  printf 'on_main=%s\nworktree=%s\nchanged=%s\n' "$on_main" "$worktree" "$changed"
  sed 's/^/changed_file=/' "$tmp/status"
  printf 'fetch_url=%s\nfetched=%s\n' "$fetch_url" "$fetched"
  [ "$fetched" = no ] && printf 'fetch_error=%s\n' "${fetch_error:-no main branch found}"
  printf 'behind=%s\nahead=%s\npushed=%s\nnext=%s\n' "$behind" "$ahead" "$pushed" "$next"
  exit 0
fi

# update
conflict() { # what to abort: rebase or merge
  printf 'result=conflict\n'
  git diff --name-only --diff-filter=U | sed 's/^/conflict_file=/'
  git "$1" --abort >/dev/null 2>&1
  printf 'head=%s\n' "$(git rev-parse HEAD)"
  exit 1
}

[ "$mode" = merge ] && [ "$on_main" = yes ] && refuse "merge is only for a branch that is not the main branch"

case $next in
  no_remote) refuse "no remote or no main branch found" ;;
  detached) refuse "detached HEAD" ;;
  ask_changes) refuse "tracked files have uncommitted changes" ;;
  up_to_date)
    printf 'result=up_to_date\nhead=%s\n' "$(git rev-parse HEAD)"
    exit 0
    ;;
esac

if [ "$mode" = merge ]; then
  git merge --quiet --no-edit "$ref" > "$tmp/out" 2>&1 || conflict merge
else
  case $next in
    fast_forward) git merge --quiet --ff-only "$ref" > "$tmp/out" 2>&1 || {
      printf 'result=failed\nreason=%s\nhead=%s\n' "$(tr '\n' ' ' < "$tmp/out")" "$(git rev-parse HEAD)"
      exit 1
    } ;;
    rebase) git rebase --quiet "$ref" > "$tmp/out" 2>&1 || conflict rebase ;;
    ask_pushed) refuse "the branch is on the remote. Ask the user, then run update merge" ;;
    ask_diverged) refuse "the main branch has own commits and is behind. Ask the user" ;;
  esac
fi
printf 'result=updated\nhead=%s\n' "$(git rev-parse HEAD)"
