#!/bin/sh
# Installs rules from the rules/ folder of the ai-dumping-ground repository (default: all current rules) for AI agents.
#
# Usage:
#   sh install-rule.sh --agent <agent>... [--rule <names>]... [--project <dir>]           dry run. Print what would change
#   sh install-rule.sh --apply --agent <agent>... [--rule <names>]... [--project <dir>]   write the rules
#   sh install-rule.sh --print [--rule <names>]...                                        print the rule text
#   sh install-rule.sh --list                                                             list the rules
#
# Agents:
#   claude       ${CLAUDE_CONFIG_DIR:-~/.claude}/rules/<name>.md, one file for each rule, with the rule between markers
#   codex        ${CODEX_HOME:-~/.codex}/AGENTS.md, a marked block for each rule. When AGENTS.override.md exists in that folder,
#                the block goes there, because Codex then reads it instead of AGENTS.md. Alias: chatgpt
#   antigravity  ~/.gemini/GEMINI.md, a marked block for each rule. Gemini CLI reads this file too. Alias: gemini
#   windsurf     ~/.devin/rules/<name>.md (Devin Desktop, the new name of Windsurf), one file for each rule with
#                "trigger: always_on" front matter, and ~/.codeium/windsurf/memories/global_rules.md (old Windsurf),
#                a marked block for each rule. Each one only when its folder exists. The old Windsurf reads only the
#                first 6,000 characters of global_rules.md, so the script does not add a rule to that file when the
#                result is longer ("too-long"). Alias: devin
#   cursor       Cursor has no global rule file. The script tells you to paste the text from --print into
#                Cursor Settings > Rules > User Rules
#   agents       AGENTS.md in the project folder, a marked block for each rule. Codex, Cursor, Windsurf, Antigravity and other agents
#                read it. There is no standard global AGENTS.md
#   all          claude, codex, antigravity, windsurf and cursor. Not agents, because it changes a project
#
# --list           print one line for each rule: the name and the title (the first "# " heading). The current rules
#                  come first, then the outdated rules, marked "(outdated)". It reads or downloads each rule
# --rule <names>   the rule files rules/<name>.md: one name, or names separated by commas, for example
#                  Clear-Writing,Sandbox-Rule. "all" is every current rule. --rule can be given more than once. The
#                  script installs the rules in the order given, each one once. Default: all. The current rules are
#                  Clear-Writing and Sandbox-Rule. RIPER-5-MODE is outdated, so only --rule RIPER-5-MODE installs it
# --force          replace a whole rule file (claude, devin) that has the same name but that this script did not write
# --project <dir>  the project folder for agents. Default: the root of the Git repository of the current folder, or
#                  the current folder outside Git
#
# In a clone, the script reads the rules from ../../rules/<name>.md. Outside a clone, for example with
# "curl ... | sh -s -- <options>", it downloads the rules from $RULE_BASE_URL/<name>.md with curl. Default RULE_BASE_URL:
# https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/rules
# The script reads or downloads all rules before it changes a file. When one rule is missing, it changes nothing.
#
# A global agent whose config folder does not exist is skipped.
#
# Actions, one line for each rule and file, for example "add ~/.codex/AGENTS.md (codex, Sandbox-Rule)":
#   create     the file does not exist
#   add        the file exists and has no block
#   outdated   the installed rule is different from the rule that this script writes. A dry run shows a diff
#   unchanged  the installed rule is up to date
#   too-long   (old Windsurf only) the file would be longer than 6,000 characters with this rule. The rule is not added
#   conflict   (claude, devin) a file with the same name exists, but it has no markers of the rule and it is not a
#              copy of the rule. Nothing is changed, and the exit code is 1. --force replaces it
#   force      the same as conflict, but --force is given. The file is replaced after a backup
#
# The script applies all rules to a copy of each file, so a dry run shows the true result, and it writes each file once.
# Before it changes an existing file, the script copies it to <file>.bak.<YYYYmmdd-HHMMSS>. Content outside the blocks
# is kept. A symbolic link stays a symbolic link, and the file that it points to is changed.
#
# Exit codes: 0 success, 1 a read or write failed, the markers in a file are broken, or a conflict, 2 bad usage.
# A file with broken markers of one rule is not changed at all.

set -u

me=install-rule.sh

die() { # exit code, message
  printf '%s: %s\n' "$me" "$2" >&2
  exit "$1"
}

# The current rules, for --rule all and the default, in the order of rules/README.md. RIPER-5-MODE is outdated, so it
# is not in the list. test-install-rule.sh checks the list against rules/.
ALL_RULES='Clear-Writing Sandbox-Rule'
# The outdated rules. Only --list shows them, and only --rule <name> installs them. test-install-rule.sh checks that
# ALL_RULES and OUTDATED_RULES together have every rule in rules/.
OUTDATED_RULES='RIPER-5-MODE'
# The rules that the default and --rule all install: ALL_RULES without the outdated rules, also when a rule is in both
# lists by mistake.
current_rules=
for x in $ALL_RULES; do
  case " $OUTDATED_RULES " in
    *" $x "*) ;;
    *) current_rules="$current_rules $x" ;;
  esac
done

usage="usage: sh $me [--apply] [--force] --agent claude|codex|chatgpt|antigravity|gemini|windsurf|devin|cursor|agents|all... [--rule <name>[,<name>...]|all]... [--project <dir>] | sh $me --print [--rule <name>[,<name>...]|all]... | sh $me --list"
mode=dry
force=false
agents=
rules=
project=
while [ $# -gt 0 ]; do
  case $1 in
    --apply)
      [ "$mode" = dry ] || die 2 "$usage"
      mode=apply ;;
    --print)
      [ "$mode" = dry ] || die 2 "$usage"
      mode=print ;;
    --list)
      [ "$mode" = dry ] || die 2 "$usage"
      mode=list ;;
    --force)
      force=true ;;
    --agent)
      [ $# -ge 2 ] || die 2 "$usage"
      case $2 in
        claude | codex | antigravity | windsurf | cursor | agents) a=$2 ;;
        chatgpt) a=codex ;;
        gemini) a=antigravity ;;
        devin) a=windsurf ;;
        all) a='claude codex antigravity windsurf cursor' ;;
        *) die 2 "unknown agent: $2. $usage" ;;
      esac
      for x in $a; do
        case " $agents " in
          *" $x "*) ;;
          *) agents="$agents $x" ;;
        esac
      done
      shift ;;
    --rule)
      [ $# -ge 2 ] || die 2 "$usage"
      # Split the value at the commas. An empty name, as in ",x", "x," or "x,,y", is an error.
      rest=$2,
      while [ -n "$rest" ]; do
        r=${rest%%,*}
        rest=${rest#*,}
        case $r in
          all) r=$current_rules ;;
          '' | .* | *[!A-Za-z0-9._-]*)
            die 2 "bad rule name: '$r'. Use the file name in rules/ without .md, names separated by commas, or all" ;;
        esac
        for x in $r; do
          case " $rules " in
            *" $x "*) ;;
            *) rules="$rules $x" ;;
          esac
        done
      done
      shift ;;
    --project)
      [ $# -ge 2 ] || die 2 "$usage"
      project=$2
      shift ;;
    *)
      die 2 "$usage" ;;
  esac
  shift
done

if [ "$mode" = list ]; then
  [ -z "$agents" ] && [ -z "$project" ] && [ -z "$rules" ] && ! $force || die 2 "$usage"
  rules="$current_rules $OUTDATED_RULES"
fi
[ -n "$rules" ] || rules=$current_rules
if [ "$mode" = list ]; then
  :
elif [ "$mode" = print ]; then
  [ -z "$agents" ] && [ -z "$project" ] || die 2 "$usage"
else
  [ -n "$agents" ] || die 2 "choose at least one agent. $usage"
fi
case ${HOME:-} in
  /*) ;;
  *) die 2 "HOME is not set to an absolute path" ;;
esac

work=$(mktemp -d "${TMPDIR:-/tmp}/install-rule.XXXXXX") || die 1 "cannot create a temporary folder"
trap 'rm -rf -- "$work"' EXIT
mkdir -- "$work/r" || die 1 "cannot create a folder in $work"

# The rule texts: the files in the clone, or downloads. All rules are read before a file is changed.
# For each rule <name>, $work/r/<name>.md is the text and $work/r/<name>.src is where it came from.
HERE=$(cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=
in_clone=false
if [ -n "$HERE" ] && [ -f "$HERE/$me" ] && [ -d "$HERE/../../rules" ]; then
  in_clone=true
  rules_dir=$(cd -- "$HERE/../../rules" && pwd)
  for r in $rules; do
    [ -f "$rules_dir/$r.md" ] || die 1 "no rule $r.md in $rules_dir"
    cp -- "$rules_dir/$r.md" "$work/r/$r.md" || die 1 "cannot read $rules_dir/$r.md"
    printf '%s\n' "$rules_dir/$r.md" >"$work/r/$r.src"
  done
else
  base=${RULE_BASE_URL:-https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/rules}
  command -v curl >/dev/null 2>&1 || die 1 "the rules are not next to this script, and curl is not installed to download them"
  for r in $rules; do
    curl -fsSL -- "$base/$r.md" >"$work/r/$r.md" || die 1 "cannot download $base/$r.md"
    printf '%s\n' "$base/$r.md" >"$work/r/$r.src"
  done
fi
for r in $rules; do
  [ -s "$work/r/$r.md" ] || die 1 "the rule is empty: $(cat "$work/r/$r.src")"
  # Add the missing newline at the end of the rule.
  if [ "$(tail -c 1 "$work/r/$r.md" | wc -l)" -eq 0 ]; then printf '\n' >>"$work/r/$r.md"; fi
done

if [ "$mode" = print ]; then
  first=true
  for r in $rules; do
    $first || printf '\n'
    cat "$work/r/$r.md"
    first=false
  done
  exit 0
fi

start_marker() { printf '<!-- rule:%s:start -->' "$1"; }
end_marker() { printf '<!-- rule:%s:end -->' "$1"; }

# The first "# " heading of a rule, or its name when it has none.
rule_title() { # rule
  t=$(sed -n 's/^# *//p' "$work/r/$1.md" | head -n 1)
  [ -n "$t" ] || t=$1
  printf '%s\n' "$t"
}

if [ "$mode" = list ]; then
  width=0
  for r in $rules; do
    [ "${#r}" -le "$width" ] || width=${#r}
  done
  for r in $rules; do
    case " $OUTDATED_RULES " in
      *" $r "*) outdated=' (outdated)' ;;
      *) outdated= ;;
    esac
    printf "%-${width}s  %s%s\n" "$r" "$(rule_title "$r")" "$outdated"
  done
  exit 0
fi

# For each rule <name>:
#   <name>.block        the rule between its markers
#   <name>.devin        the block with front matter for Devin Desktop. The description is the first "# " heading
#   <name>.devin-plain  the rule with the front matter, without markers, to recognize a copy that was made by hand
for r in $rules; do
  rf=$work/r/$r
  { start_marker "$r"; printf '\n'; cat "$rf.md"; end_marker "$r"; printf '\n'; } >"$rf.block"
  title=$(rule_title "$r")
  {
    printf '%s\n' '---' 'trigger: always_on'
    printf 'description: %s\n' "$(printf '%s' "$title" | sed 's/["\\]/\\&/g; s/.*/"&"/')"
    printf '%s\n' '---' ''
  } >"$rf.front"
  cat "$rf.front" "$rf.block" >"$rf.devin"
  cat "$rf.front" "$rf.md" >"$rf.devin-plain"
done

# Prints the state of the markers of a rule in a file: none, ok or broken.
markers() { # file, rule
  if [ ! -f "$1" ]; then
    printf '%s\n' none
    return 0
  fi
  m_start=$(start_marker "$2")
  m_end=$(end_marker "$2")
  m_s=$(grep -cxF -e "$m_start" "$1")
  m_e=$(grep -cxF -e "$m_end" "$1")
  if [ "$m_s" -eq 0 ] && [ "$m_e" -eq 0 ]; then
    printf '%s\n' none
  elif [ "$m_s" -ne 1 ] || [ "$m_e" -ne 1 ] ||
    [ "$(grep -nxF -e "$m_start" "$1" | cut -d: -f1)" -gt "$(grep -nxF -e "$m_end" "$1" | cut -d: -f1)" ]; then
    printf '%s\n' broken
  else
    printf '%s\n' ok
  fi
}

# Writes the new content of a block file into $3: the block of the rule replaced, or appended after one empty line.
with_block() { # file, rule, output
  w_block=$work/r/$2.block
  if [ ! -f "$1" ] || [ ! -s "$1" ]; then
    cat "$w_block" >"$3"
    return 0
  fi
  if [ "$(markers "$1" "$2")" = none ]; then
    cat "$1" >"$3"
    if [ "$(tail -c 1 "$1" | wc -l)" -eq 0 ]; then printf '\n' >>"$3"; fi
    printf '\n' >>"$3"
    cat "$w_block" >>"$3"
    return 0
  fi
  awk -v s="$(start_marker "$2")" -v e="$(end_marker "$2")" '
    NR == FNR { b = b $0 "\n"; next }
    $0 == s { printf "%s", b; skip = 1; next }
    skip && $0 == e { skip = 0; next }
    !skip { print }
  ' "$w_block" "$1" >"$3"
}

# Writes $2 into the file $1, with a backup of an existing file.
write_file() { # file, new content
  if [ ! -e "$1" ] && [ ! -L "$1" ]; then
    mkdir -p -- "$(dirname -- "$1")" || die 1 "cannot create the folder of $1"
    cat "$2" >"$1" || die 1 "cannot write $1"
    printf 'created %s\n' "$1"
    return 0
  fi
  backup=$1.bak.$(date +%Y%m%d-%H%M%S)
  [ ! -e "$backup" ] || backup=$backup.$$
  cp -p -- "$1" "$backup" || die 1 "cannot back up $1"
  if [ -L "$1" ]; then
    cat "$2" >"$1" || die 1 "cannot write $1"
  else
    tmp=$(mktemp "$(dirname -- "$1")/.install-rule.XXXXXX") || die 1 "cannot write next to $1"
    # cp -p first, so the new file keeps the mode of the old one.
    if ! { cp -p -- "$1" "$tmp" && cat "$2" >"$tmp" && mv -- "$tmp" "$1"; }; then
      rm -f -- "$tmp"
      die 1 "cannot write $1"
    fi
  fi
  printf 'updated %s (backup: %s)\n' "$1" "$backup"
}

failed=false
WINDSURF_LIMIT=6000

# Prints the action for one rule in one file. In a dry run, an outdated rule also gets a diff.
report() { # action, file, label, rule, current content, new content
  printf '%s %s (%s, %s)\n' "$1" "$2" "$3" "$4"
  if [ "$mode" = dry ] && [ "$1" = outdated ]; then
    diff -u -- "$5" "$6" | sed -e '1s/^--- .*/--- installed/' -e '2s/^+++ .*/+++ new/'
  fi
}

# Installs one rule as a whole file (claude, devin). The script changes an existing file only when it is its own: the
# file has the markers of the rule, or it is the rule without markers (a copy made by hand). Another file with the
# same name is a conflict, and only --force replaces it.
install_file() { # label, file, rule, content, the same content without markers
  f_file=$2
  if [ -e "$f_file" ] || [ -L "$f_file" ]; then
    if ! cmp -s -- "$4" "$f_file" && [ "$(markers "$f_file" "$3")" != ok ] && ! cmp -s -- "$5" "$f_file"; then
      if ! $force; then
        printf 'conflict %s (%s, %s): a different file with this name exists. Nothing was changed.\n' "$f_file" "$1" "$3"
        printf '  Rename or remove it, or run again with --force to replace it (the script backs it up first).\n'
        failed=true
        return 0
      fi
      printf 'force %s (%s, %s): replaces a different file with this name.\n' "$f_file" "$1" "$3"
    fi
    if cmp -s -- "$4" "$f_file"; then
      report unchanged "$f_file" "$1" "$3"
      return 0
    fi
    report outdated "$f_file" "$1" "$3" "$f_file" "$4"
  else
    report create "$f_file" "$1" "$3"
  fi
  [ "$mode" = dry ] || write_file "$f_file" "$4"
}

# Installs a marked block for each rule into one file. The rules are applied to a copy of the file one after the other,
# so the action of each rule includes the rules before it, and the file is written once.
install_block() { # label, config folder, file
  b_file=$3
  if [ ! -d "$2" ]; then
    printf 'skip %s (no folder %s)\n' "$1" "$2"
    return 0
  fi
  b_exists=false
  if [ -e "$b_file" ] || [ -L "$b_file" ]; then b_exists=true; fi
  b_cur=$work/current
  b_new=$work/new
  if [ -f "$b_file" ]; then
    cat "$b_file" >"$b_cur" || die 1 "cannot read $b_file"
  else
    : >"$b_cur"
  fi
  # A file with broken markers of a rule is not changed at all.
  b_broken=false
  for b_r in $rules; do
    if [ "$(markers "$b_cur" "$b_r")" = broken ]; then
      printf '%s: %s has broken %s markers. Fix them manually, then run this script again.\n' "$me" "$b_file" "$b_r" >&2
      b_broken=true
    fi
  done
  if $b_broken; then
    failed=true
    return 0
  fi
  for b_r in $rules; do
    with_block "$b_cur" "$b_r" "$b_new"
    # The old Windsurf ignores the text after the first 6,000 characters of global_rules.md. A rule that is cut off
    # is worse than no rule, so the script does not add it.
    if [ "$1" = windsurf ]; then
      b_chars=$(wc -m <"$b_new" | tr -d ' ')
      if [ "$b_chars" -gt "$WINDSURF_LIMIT" ]; then
        printf 'too-long %s (%s, %s): it would have %s characters, and Windsurf reads only the first %s.\n' "$b_file" "$1" "$b_r" "$b_chars" "$WINDSURF_LIMIT"
        printf '  The rule was not added. Use Devin Desktop (~/.devin/rules/) or a workspace rule in .windsurf/rules/.\n'
        continue
      fi
    fi
    if ! $b_exists && [ ! -s "$b_cur" ]; then
      b_action=create
    elif [ "$(markers "$b_cur" "$b_r")" = none ]; then
      b_action=add
    elif cmp -s -- "$b_new" "$b_cur"; then
      b_action=unchanged
    else
      b_action=outdated
    fi
    report "$b_action" "$b_file" "$1" "$b_r" "$b_cur" "$b_new"
    cp -- "$b_new" "$b_cur" || die 1 "cannot write in $work"
  done
  [ "$mode" = apply ] || return 0
  if $b_exists; then
    [ -f "$b_file" ] && cmp -s -- "$b_cur" "$b_file" && return 0
  else
    [ -s "$b_cur" ] || return 0
  fi
  write_file "$b_file" "$b_cur"
}

claude_dir=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
codex_dir=${CODEX_HOME:-$HOME/.codex}

for r in $rules; do
  printf 'rule: %s\n' "$(cat "$work/r/$r.src")"
done
for a in $agents; do
  case $a in
    claude)
      if [ ! -d "$claude_dir" ]; then
        printf 'skip claude (no folder %s)\n' "$claude_dir"
      else
        for r in $rules; do
          install_file claude "$claude_dir/rules/$r.md" "$r" "$work/r/$r.block" "$work/r/$r.md"
        done
      fi ;;
    codex)
      # Codex reads AGENTS.override.md instead of AGENTS.md when it exists.
      codex_file=$codex_dir/AGENTS.md
      if [ -e "$codex_dir/AGENTS.override.md" ] || [ -L "$codex_dir/AGENTS.override.md" ]; then
        codex_file=$codex_dir/AGENTS.override.md
      fi
      install_block codex "$codex_dir" "$codex_file" ;;
    antigravity) install_block antigravity "$HOME/.gemini" "$HOME/.gemini/GEMINI.md" ;;
    windsurf)
      if [ ! -d "$HOME/.devin" ] && [ ! -d "$HOME/.codeium/windsurf" ]; then
        printf 'skip windsurf (no folder %s or %s)\n' "$HOME/.devin" "$HOME/.codeium/windsurf"
      else
        if [ -d "$HOME/.devin" ]; then
          for r in $rules; do
            install_file devin "$HOME/.devin/rules/$r.md" "$r" "$work/r/$r.devin" "$work/r/$r.devin-plain"
          done
        fi
        [ -d "$HOME/.codeium/windsurf" ] && install_block windsurf "$HOME/.codeium/windsurf" "$HOME/.codeium/windsurf/memories/global_rules.md"
      fi ;;
    cursor)
      printf 'cursor: Cursor has no global rule file. Paste the rule text into Cursor Settings > Rules > User Rules.\n'
      if $in_clone; then
        rules_csv=
        for r in $rules; do rules_csv=${rules_csv:+$rules_csv,}$r; done
        printf '  Print it with: sh %s/%s --print --rule %s\n' "$HERE" "$me" "$rules_csv"
      else
        for r in $rules; do
          printf '  Print it with: curl -fsSL %s\n' "$(cat "$work/r/$r.src")"
        done
      fi ;;
    agents)
      if [ -z "$project" ]; then
        project=$(git rev-parse --show-toplevel 2>/dev/null) || project=$PWD
      fi
      [ -d "$project" ] || die 2 "the project folder does not exist: $project"
      project=$(cd -- "$project" && pwd) || die 1 "cannot open $project"
      install_block agents "$project" "$project/AGENTS.md" ;;
  esac
done

if [ "$mode" = dry ]; then
  printf '%s\n' 'dry run: nothing was changed. Run again with --apply to write.'
fi
if $failed; then exit 1; fi
exit 0
