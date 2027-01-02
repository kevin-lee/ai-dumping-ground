#!/bin/sh
# Creates and prints the temporary folder of the current project and the current agent session:
#   ${TMPDIR:-/tmp}/<root name>/<project key>/<session name>
#
# Usage:
#   sh temp-dir.sh --agent <agent>   the folder of the current session of this agent
#   sh temp-dir.sh --name <name>     the folder with this session name, which an earlier run printed
#   --root <root name>               with --agent or --name: the folder name under TMPDIR. Default: kapa
#
#   <agent>         the agent that runs the script: claude, codex, antigravity, grok or another name. The agent says it,
#                   because an agent that another agent starts can inherit the session ID of the other agent.
#   <project key>   the key that ai-output-dir.sh in the same folder gives, for example github.com/<owner>/<repo>. All
#                   worktrees of one repository have the same key.
#   <session name>  <agent>-<session ID>. A session that is closed and started again with the same ID gets the same
#                   folder. When the agent gives no session ID, <agent>-random-<random characters>: each run with
#                   --agent then creates a new folder, and only --name opens it again.
#
# Output, key=value lines:
#   dir=<absolute path>
#   existed=yes|no      yes: the folder was there before, so it can have files of this session
#   source=session|random|name
#
# The script deletes nothing. Only the user can open a folder that it creates.
#
# Exit codes: 0 success, 1 the folder cannot be created or is not safe to use, 2 bad usage, HOME or TMPDIR.
#
# This file is identical in every skill that has it. Change all copies together.

set -u

me=temp-dir.sh

die() { # exit code, message
  printf '%s: %s\n' "$me" "$2" >&2
  exit "$1"
}

usage="usage: sh $me (--agent <agent> | --name <session name>) [--root <root name>]"
mode=
value=
root_name=kapa
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || die 2 "$usage"
  case $2 in
    '' | . | .. | *[!A-Za-z0-9._-]*) die 2 "$1: use only letters, digits, '.', '_' and '-'. $usage" ;;
  esac
  case $1 in
    --agent | --name)
      [ -z "$mode" ] || die 2 "$usage"
      mode=$1
      value=$2 ;;
    --root) root_name=$2 ;;
    *) die 2 "$usage" ;;
  esac
  shift 2
done

name=
case $mode in
  --name)
    from=name
    name=$value ;;
  --agent)
    case $value in
      claude) id=${CLAUDE_CODE_SESSION_ID:-} ;;
      codex) id=${CODEX_THREAD_ID:-} ;;
      antigravity) id=${ANTIGRAVITY_CONVERSATION_ID:-} ;;
      grok) id=${GROK_SESSION_ID:-} ;;
      *) id= ;;
    esac
    if [ -n "$id" ]; then
      from=session
      name=$value-$(printf '%s' "$id" | tr -c 'A-Za-z0-9._-' '-')
    else
      from=random
    fi ;;
  *) die 2 "$usage" ;;
esac

tmp=${TMPDIR:-/tmp}
case $tmp in
  /*) ;;
  *) die 2 "TMPDIR must be an absolute path: $tmp" ;;
esac
while [ "${tmp%/}" != "$tmp" ]; do tmp=${tmp%/}; done
root=$tmp/$root_name

# With the temporary root as its output root, ai-output-dir.sh prints <root>/<project key> and creates nothing.
here=$(cd -- "$(dirname -- "$0")" && pwd) || exit 1
project=$(AI_AGENT_OUTPUT_DIR=$root sh "$here/ai-output-dir.sh" --print-only) || exit $?

umask 077
mkdir -p -- "$root" 2>/dev/null || die 1 "cannot create $root. If the agent runs in a sandbox, TMPDIR must be a folder that it can write."
# In a shared folder such as /tmp, another user can create the predictable path first.
if [ -L "$root" ] || [ -z "$(find "$root" -prune -user "$(id -u)" 2>/dev/null)" ]; then
  die 1 "$root is a symbolic link or belongs to another user. Set TMPDIR to a folder of your own."
fi
mkdir -p -- "$project" 2>/dev/null || die 1 "cannot create $project"

existed=no
if [ "$from" = random ]; then
  dir=$(mktemp -d "$project/$value-random-XXXXXXXX") || die 1 "cannot create a folder in $project"
else
  dir=$project/$name
  if [ -d "$dir" ]; then
    existed=yes
  else
    mkdir -- "$dir" 2>/dev/null || die 1 "cannot create $dir"
  fi
fi

printf 'dir=%s\nexisted=%s\nsource=%s\n' "$dir" "$existed" "$from"
