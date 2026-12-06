#!/bin/bash
# Sets up metals-mcp for a project, for the Claude Code CLI and for "Code" in the Claude Desktop app.
#
# Usage:
#   bash setup-metals-mcp.sh [--project <dir>] [--gitignore auto|add|skip] [--force] [--dry-run]
#   curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/skills/setup-metals-mcp/scripts/setup-metals-mcp.sh | bash -s -- [options]
#
# What it does:
#   1. Writes <project>/.claude/metals-mcp.sh, a wrapper that finds the project root from its own path and runs
#      "metals-mcp --workspace <root> --transport stdio". The wrapper does not depend on the current folder, because
#      Claude Code in the Desktop app starts MCP servers in $HOME (claude-code#75266). Commit the wrapper.
#   2. Sets mcpServers["metals-mcp"] in <project>/.mcp.json to {"type": "stdio", "command": "<absolute path of the
#      wrapper>"}. It keeps all other entries, and keeps other fields of an existing metals-mcp entry, such as "env".
#      It removes "args", "url" and "headers" from that entry. Because of the absolute path, .mcp.json is
#      machine-local. Do not commit it.
#   3. Makes Git ignore .mcp.json, as --gitignore says.
#
# Options:
#   --project <dir>   the project folder. Default: the root of the Git repository or worktree of the current folder,
#                     or the current folder outside Git
#   --gitignore auto  (default) add ".mcp.json" to the project's .gitignore only when Git does not ignore .mcp.json
#                     yet, for example through the global gitignore (core.excludesFile) or .git/info/exclude.
#                     Outside Git, add it only when the project's .gitignore does not have it
#   --gitignore add   add ".mcp.json" to the project's .gitignore, unless that file already has it
#   --gitignore skip  do not change .gitignore
#   --force           replace an existing .claude/metals-mcp.sh that is different from the wrapper of this script.
#                     The script first copies it to .claude/metals-mcp.sh.bak.<YYYYmmdd-HHMMSS>. Without --force,
#                     the script keeps it, because a user can add JAVA_HOME or PATH to it
#   --dry-run         print what the script would change, and change nothing
#   -h, --help        print this help
#
# Requirements: bash and jq.
#
# Exit codes: 0 success, 1 failure, 2 bad usage.

set -euo pipefail

ME=setup-metals-mcp.sh
WRAPPER_REL=".claude/metals-mcp.sh"
MCP_JSON=".mcp.json"
IGNORE_LINE=".mcp.json"

# shellcheck disable=SC2016 # the text is the wrapper script, so nothing is expanded here
WRAPPER_TEXT='#!/bin/sh
# Self-locate the project root from this script'"'"'s own path, independent of cwd.
# .claude/metals-mcp.sh  ->  project root is one level up from .claude/
scriptdir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
root=$(CDPATH= cd -- "$scriptdir/.." && pwd -P)
exec metals-mcp --workspace "$root" --transport stdio'

# shellcheck disable=SC2016 # $cmd is a jq variable, not a shell one
UPDATE_FILTER='.mcpServers = ((.mcpServers // {}) | .["metals-mcp"] = (((.["metals-mcp"] // {}) | del(.args, .url, .headers)) + {type: "stdio", command: $cmd}))'

PROJECT=""
GITIGNORE_MODE="auto"
FORCE=0
DRY_RUN=0
TMP_DIR=""
PENDING_TMP=""

die() { # exit code, message
  printf '%s: error: %s\n' "$ME" "$2" >&2
  exit "$1"
}

info() {
  printf '%s\n' "$1"
}

warn() {
  printf '%s: warning: %s\n' "$ME" "$1" >&2
}

# Prints "Would <text>" in a dry run, and "<Text>" otherwise. The caller does the change only when DRY_RUN is 0.
report() { # verb in lowercase, rest of the message
  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Would %s %s\n' "$1" "$2"
  else
    printf '%s%s %s\n' "$(printf '%s' "${1:0:1}" | tr '[:lower:]' '[:upper:]')" "${1:1}" "$2"
  fi
}

cleanup() {
  if [ -n "$PENDING_TMP" ]; then rm -f "$PENDING_TMP"; fi
  if [ -n "$TMP_DIR" ]; then rm -rf "$TMP_DIR"; fi
}

usage() {
  sed -n '2,/^# Exit codes/s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" 2>/dev/null ||
    printf 'usage: bash %s [--project <dir>] [--gitignore auto|add|skip] [--force] [--dry-run]\n' "$ME"
}

parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --project)
        [ "$#" -ge 2 ] || die 2 "--project needs a folder"
        PROJECT="$2"; shift 2 ;;
      --project=*)
        PROJECT="${1#--project=}"; shift ;;
      --gitignore)
        [ "$#" -ge 2 ] || die 2 "--gitignore needs auto, add or skip"
        GITIGNORE_MODE="$2"; shift 2 ;;
      --gitignore=*)
        GITIGNORE_MODE="${1#--gitignore=}"; shift ;;
      --force)
        FORCE=1; shift ;;
      --dry-run)
        DRY_RUN=1; shift ;;
      -h|--help)
        if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
          usage
        else
          printf 'usage: bash %s [--project <dir>] [--gitignore auto|add|skip] [--force] [--dry-run]\n' "$ME"
        fi
        exit 0 ;;
      *)
        die 2 "unknown option: $1. Run with --help to see the options." ;;
    esac
  done
  case "$GITIGNORE_MODE" in
    auto|add|skip) ;;
    *) die 2 "--gitignore must be auto, add or skip, not: $GITIGNORE_MODE" ;;
  esac
}

# Prints 0 when the folder is in a Git work tree, and 1 otherwise.
in_git() {
  if command -v git >/dev/null 2>&1 && git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    printf '0\n'
  else
    printf '1\n'
  fi
}

resolve_project() {
  local dir="${PROJECT:-$PWD}" top
  [ -d "$dir" ] || die 1 "the project folder does not exist: $dir"
  if [ -z "$PROJECT" ] && [ "$(in_git "$dir")" -eq 0 ]; then
    top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || top=""
    if [ -n "$top" ]; then dir="$top"; fi
  fi
  PROJECT=$(CDPATH='' cd -- "$dir" && pwd -P) || die 1 "cannot open the project folder: $dir"
}

# Replaces the target in one rename, so Claude Code never reads a half-written file.
install_file() { # content file, target, mode for a new file
  local content="$1" target="$2" new_mode="$3"
  PENDING_TMP=$(mktemp "$(dirname "$target")/.$(basename "$target").XXXXXX")
  if [ -e "$target" ]; then
    cp -p "$target" "$PENDING_TMP"
  else
    chmod "$new_mode" "$PENDING_TMP"
  fi
  cat "$content" > "$PENDING_TMP"
  mv -f "$PENDING_TMP" "$target"
  PENDING_TMP=""
}

# Follows symbolic links without `readlink -f`, which older macOS does not have.
resolve_link() {
  local path="$1" hops=0 target
  while [ -L "$path" ]; do
    hops=$((hops + 1))
    [ "$hops" -le 40 ] || die 1 "$1 has too many levels of symbolic links. Nothing was changed."
    target=$(readlink "$path")
    case "$target" in
      /*) path="$target" ;;
      *) path="$(dirname "$path")/$target" ;;
    esac
  done
  printf '%s\n' "$path"
}

setup_wrapper() {
  local wrapper="$PROJECT/$WRAPPER_REL" expected="$TMP_DIR/metals-mcp.sh" backup
  printf '%s\n' "$WRAPPER_TEXT" > "$expected"

  if [ -L "$wrapper" ] || { [ -e "$wrapper" ] && [ ! -f "$wrapper" ]; }; then
    die 1 "$wrapper is not a regular file. Nothing was changed."
  fi

  if [ ! -e "$wrapper" ]; then
    report "write" "$wrapper"
    if [ "$DRY_RUN" -eq 0 ]; then
      mkdir -p "$PROJECT/.claude"
      install_file "$expected" "$wrapper" 755
    fi
  elif cmp -s "$expected" "$wrapper"; then
    if [ -x "$wrapper" ]; then
      info "$wrapper is already up to date"
    else
      report "make" "$wrapper executable"
      if [ "$DRY_RUN" -eq 0 ]; then chmod +x "$wrapper"; fi
    fi
  elif [ "$FORCE" -eq 1 ]; then
    backup="$wrapper.bak.$(date +%Y%m%d-%H%M%S)"
    [ ! -e "$backup" ] || die 1 "backup file already exists: $backup. Nothing was changed."
    report "back up" "$wrapper to $backup"
    report "replace" "$wrapper"
    if [ "$DRY_RUN" -eq 0 ]; then
      cp -p "$wrapper" "$backup"
      install_file "$expected" "$wrapper" 755
      chmod +x "$wrapper"
    fi
  else
    warn "$wrapper is different from the wrapper of this script. The script keeps it. Run with --force to replace it."
    if [ ! -x "$wrapper" ]; then
      report "make" "$wrapper executable"
      if [ "$DRY_RUN" -eq 0 ]; then chmod +x "$wrapper"; fi
    fi
  fi
}

setup_mcp_json() {
  local path="$PROJECT/$MCP_JSON" resolved state new="$TMP_DIR/mcp.json" old_entry err
  resolved=$(resolve_link "$path")
  if [ -L "$path" ] && [ ! -e "$resolved" ]; then
    die 1 "$path is a symbolic link to $resolved, which does not exist. Nothing was changed."
  fi
  if [ -e "$resolved" ] && [ ! -f "$resolved" ]; then
    die 1 "$resolved is not a regular file. Nothing was changed."
  fi

  if [ ! -e "$resolved" ]; then
    state=missing
  elif [ -z "$(LC_ALL=C tr -d ' \t\r\n' < "$resolved")" ]; then
    state=blank
  else
    state=object
    if ! err=$(jq -s . "$resolved" 2>&1 >/dev/null); then
      die 1 "$path is not valid JSON. Nothing was changed.
$err"
    fi
    jq -e -s 'length == 1 and (.[0] | type == "object")' "$resolved" >/dev/null 2>&1 ||
      die 1 "$path must contain a single JSON object. Nothing was changed."
    jq -e '.mcpServers == null or (.mcpServers | type == "object")' "$resolved" >/dev/null 2>&1 ||
      die 1 "\"mcpServers\" in $path is not an object. Nothing was changed."
    jq -e '.mcpServers["metals-mcp"] == null or (.mcpServers["metals-mcp"] | type == "object")' "$resolved" >/dev/null 2>&1 ||
      die 1 "\"mcpServers\".\"metals-mcp\" in $path is not an object. Nothing was changed."
  fi

  local cmd="$PROJECT/$WRAPPER_REL"
  if [ "$state" = "object" ]; then
    jq --arg cmd "$cmd" "$UPDATE_FILTER" "$resolved" > "$new"
    if [ "$(jq -S . "$resolved")" = "$(jq -S . "$new")" ]; then
      info "metals-mcp in $path is already up to date"
      return
    fi
    old_entry=$(jq -c '.mcpServers["metals-mcp"] // empty' "$resolved")
    if [ -n "$old_entry" ]; then
      report "replace" "metals-mcp in $path. The old entry: $old_entry"
    else
      report "add" "metals-mcp to $path"
    fi
  else
    jq -n --arg cmd "$cmd" "{} | $UPDATE_FILTER" > "$new"
    report "write" "$path"
  fi

  if [ "$DRY_RUN" -eq 0 ]; then
    install_file "$new" "$resolved" 644
  fi
}

# Prints 0 when the project's .gitignore has a line that ignores .mcp.json at the root, and 1 otherwise.
project_gitignore_has_it() {
  local file="$PROJECT/.gitignore"
  if [ -f "$file" ] && grep -Eq '^[[:space:]]*/?\.mcp\.json[[:space:]]*$' "$file"; then
    printf '0\n'
  else
    printf '1\n'
  fi
}

add_to_project_gitignore() {
  local file="$PROJECT/.gitignore"
  if [ -e "$file" ] && [ ! -f "$file" ]; then
    die 1 "$file is not a regular file."
  fi
  if [ -e "$file" ]; then
    report "add" "$IGNORE_LINE to $file"
  else
    report "write" "$file with $IGNORE_LINE"
  fi
  if [ "$DRY_RUN" -eq 0 ]; then
    # Starts a new line when the last line has no newline at the end.
    if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then
      printf '\n' >> "$file"
    fi
    printf '%s\n' "$IGNORE_LINE" >> "$file"
  fi
}

setup_gitignore() {
  local git=1 source
  git=$(in_git "$PROJECT")

  case "$GITIGNORE_MODE" in
    skip)
      info "--gitignore skip: .gitignore is not changed" ;;
    add)
      if [ "$(project_gitignore_has_it)" -eq 0 ]; then
        info "$PROJECT/.gitignore already ignores $MCP_JSON"
      else
        add_to_project_gitignore
      fi ;;
    auto)
      if [ "$git" -eq 0 ]; then
        # --no-index checks the patterns also when Git tracks the file.
        if source=$(git -C "$PROJECT" check-ignore -v --no-index -- "$MCP_JSON" 2>/dev/null); then
          info "Git already ignores $MCP_JSON (${source%%$'\t'*}), so .gitignore is not changed"
        else
          add_to_project_gitignore
        fi
      elif [ "$(project_gitignore_has_it)" -eq 0 ]; then
        info "$PROJECT/.gitignore already ignores $MCP_JSON"
      else
        add_to_project_gitignore
      fi ;;
  esac

  if [ "$git" -eq 0 ] && git -C "$PROJECT" ls-files --error-unmatch -- "$MCP_JSON" >/dev/null 2>&1; then
    warn "Git tracks $MCP_JSON, so a .gitignore pattern does not stop changes to it from being committed. To stop tracking it, run: git -C \"$PROJECT\" rm --cached $MCP_JSON"
  fi
}

check_environment() {
  if ! command -v metals-mcp >/dev/null 2>&1; then
    warn "metals-mcp is not on PATH. Install it with \"cs install metals-mcp\" (Coursier). It needs Java on PATH."
  fi

  local user_config
  if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
    user_config="${CLAUDE_CONFIG_DIR%/}/.claude.json"
  else
    user_config="${HOME:-}/.claude.json"
  fi
  if [ -f "$user_config" ] &&
    jq -e '(.mcpServers["metals-mcp"] | type == "object") and ((.mcpServers["metals-mcp"].args // []) | index("--workspace") | not)' "$user_config" >/dev/null 2>&1; then
    warn "$user_config has a user-scope metals-mcp entry with no --workspace. It fails with \"--workspace is required\". To remove it, run: claude mcp remove --scope user metals-mcp"
  fi
}

main() {
  parse_args "$@"
  command -v jq >/dev/null 2>&1 || die 1 "jq is required but was not found. Install jq and run this script again."

  resolve_project
  TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/setup-metals-mcp.XXXXXX")
  trap cleanup EXIT

  if [ "$DRY_RUN" -eq 1 ]; then info "Dry run. Nothing is changed."; fi
  info "Project: $PROJECT"

  # The wrapper first: then .mcp.json never points to a missing file.
  setup_wrapper
  setup_mcp_json
  setup_gitignore
  check_environment

  if [ "$DRY_RUN" -eq 0 ]; then
    info "Done. Commit $WRAPPER_REL. Do not commit $MCP_JSON, because it has an absolute path. Restart Claude Code, or reopen \"Code\" in the Claude Desktop app."
  fi
}

main "$@"
