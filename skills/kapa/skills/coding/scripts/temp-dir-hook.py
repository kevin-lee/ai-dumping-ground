#!/usr/bin/env python3
"""The PreToolUse hook of kapa:coding and pr-analysis for Claude Code. The frontmatter of SKILL.md starts it for Bash,
Write and Edit.

Usage: python3 temp-dir-hook.py [--root <root name>]   the root name that the skill gives to temp-dir.sh. Default: kapa

It denies a call that uses the root folder directly in the temporary folder of the system, for example $TMPDIR/kapa/x or
/tmp/claude-501/kapa. That folder is the parent of the folders of all sessions. temp-dir.sh makes a folder for each
session in it: <root name>/<project key>/<agent>-<session ID>.

Allowed:
  - a path in a session folder. An earlier folder of the same session can have a different ID, and the input of the hook
    does not say which IDs are earlier ones. So the hook allows the folder of each session. SKILL.md forbids the folders
    of other sessions.
  - the scratchpad, and each path that is not in the temporary folder of the system
  - a Bash command that only reads, for example `ls $TMPDIR/kapa`. An output redirection into the folder is denied, and
    so is a list of files that goes to xargs or into a command substitution.

Input: the JSON of the hook on stdin. Bash has tool_input.command, Write and Edit have tool_input.file_path.
Exit codes: 0 allow, 2 deny (Claude gets the reason from stderr), 1 the hook could not check the input. Claude Code does
not block on exit code 1, it shows the warning.

Limits: the hook reads a command as text and does not run it. It cannot see a path that is hidden, for example in a
variable from an earlier command, in a glob such as $TMPDIR/kap*, in a relative path after cd, in a script file or in
code for another language such as python3 -c. It knows $TMPDIR, the usual temporary folders of macOS and Linux, and the
TMPDIR of its own process, which can be different from the TMPDIR of the Bash tool. It does not know another path that
TMPDIR has only in the Bash tool, when a command has that path in full. The hook prevents a mistake. It is not a
security boundary.

This file is identical in every skill that has it. Change all copies together.
"""

import json
import os
import posixpath
import re
import shlex
import sys

TMP = "\0"  # stands for the value of $TMPDIR
SHELLS = {"sh", "bash", "zsh", "dash", "ksh", "eval"}
READERS = {
    "[", "[[", "basename", "cat", "cmp", "diff", "dirname", "du", "echo", "egrep", "fgrep", "file", "find", "grep",
    "head", "ls", "printf", "readlink", "realpath", "rg", "stat", "tail", "test", "tree", "wc",
}
KEYWORDS = {"if", "then", "elif", "else", "while", "until", "do", "!", "{", "time"}
FIND_ACTIONS = re.compile(r"-(delete|exec|execdir|ok|okdir|fprint0?|fprintf|fls)$")
ASSIGNMENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*\+?=")
TMPDIR_NAME = re.compile(r"\$TMPDIR(?![A-Za-z0-9_])")
TMPDIR_BRACES = re.compile(r"\$\{TMPDIR(?![A-Za-z0-9_])")


class Command:
    """One simple command: its words, the targets of its output redirections, and its here-documents."""

    def __init__(self):
        self.words, self.outputs, self.documents = [], [], []


def closing(text, start, opening, end):
    """The index after the bracket that closes the one before `start`, or the end of the text. Skips quoted text."""
    depth, i, quote = 1, start, ""
    while i < len(text):
        c = text[i]
        if c == "\\" and quote != "'":
            i += 1
        elif quote:
            quote = "" if c == quote else quote
        elif c in "'\"":
            quote = c
        elif c == opening:
            depth += 1
        elif c == end:
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return len(text)


def parse(text):
    """Splits shell text. Returns the simple commands and the texts of the command substitutions."""
    commands, nested, waiting = [Command()], [], []
    word, redirect = None, ""  # word is None between two words
    i = 0

    def end_word():
        nonlocal word, redirect
        if word is None:
            return
        if redirect == ">":
            commands[-1].outputs.append(word)
        elif redirect in ("<<", "<<-"):
            waiting.append((word, redirect == "<<-", commands[-1]))
        elif redirect == "":
            commands[-1].words.append(word)
        word, redirect = None, ""

    def expansion(at):
        """Reads an expansion at `at`. Returns its text in the word and the index after it, or None."""
        name = TMPDIR_NAME.match(text, at)
        if name:
            return TMP, name.end()
        if text.startswith("${", at):
            end = closing(text, at + 2, "{", "}")
            return (TMP if TMPDIR_BRACES.match(text, at) else text[at:end]), end
        if text.startswith("$(", at):
            end = closing(text, at + 2, "(", ")")
            nested.append(text[at + 2:end].rstrip(")"))
            return "$()", end
        if text[at] == "`":
            end = text.find("`", at + 1)
            end = len(text) if end < 0 else end
            nested.append(text[at + 1:end])
            return "$()", end + 1
        return None

    while i < len(text):
        c = text[i]
        if c == "\\":
            if text[i + 1:i + 2] != "\n":
                word = (word or "") + text[i + 1:i + 2]
            i += 2
        elif c == "'":
            end = text.find("'", i + 1)
            end = len(text) if end < 0 else end
            word = (word or "") + text[i + 1:end]
            i = end + 1
        elif c == '"':
            word = word or ""
            i += 1
            while i < len(text) and text[i] != '"':
                found = expansion(i)
                if found:
                    word += found[0]
                    i = found[1]
                elif text[i] == "\\":
                    word += text[i + 1:i + 2].replace("\n", "")
                    i += 2
                else:
                    word += text[i]
                    i += 1
            i += 1
        elif c in "$`" and expansion_starts(text, i):
            piece, i = expansion(i)
            word = (word or "") + piece
        elif c == "#" and word is None:
            end = text.find("\n", i)
            i = len(text) if end < 0 else end
        elif c in " \t\r":
            end_word()
            i += 1
        elif c in "<>":
            end_word()
            operator = re.compile(r"<<<|<<-|<<|<>|<&|<|>>|>\||>&|>").match(text, i).group()
            redirect = operator if operator in ("<<", "<<-") else ("<" if operator.startswith("<") else ">")
            if operator == "<>":
                redirect = ">"
            i += len(operator)
        elif c in ";&|()\n":
            end_word()
            redirect = "" if c != "&" else redirect
            i += 1
            if c == "\n" and waiting:
                for delimiter, tabs, command in waiting:
                    body = []
                    while i < len(text):
                        end = text.find("\n", i)
                        end = len(text) if end < 0 else end
                        line = text[i:end]
                        i = end + 1
                        if (line.lstrip("\t") if tabs else line) == delimiter:
                            break
                        body.append(line)
                    command.documents.append("\n".join(body))
                waiting.clear()
            commands.append(Command())
        else:
            word = (word or "") + c
            i += 1
    end_word()
    return commands, nested


def expansion_starts(text, i):
    return text[i] == "`" or text.startswith(("$(", "${"), i) or TMPDIR_NAME.match(text, i) is not None


class Checker:
    def __init__(self, data, root_name):
        self.cwd = data.get("cwd") or "/"
        self.scratchpad = data.get("scratchpad_dir") or ""
        roots = [
            re.escape(TMP),
            r"(?:/private)?(?:/tmp|/var/tmp|/var/folders/[^/]+/[^/]+/T)(?:/claude(?:-[0-9]+)?)?",
        ]
        own = os.environ.get("TMPDIR", "").rstrip("/")
        if own.startswith("/"):
            roots.append(re.escape(posixpath.normpath(own)))
        self.shared = re.compile(r"(?:%s)/%s(?P<rest>/.*)?" % ("|".join(roots), re.escape(root_name)), re.DOTALL)
        session = re.sub(r"[^A-Za-z0-9._-]", "-", str(data.get("session_id") or "")) or "none"
        self.session = re.compile(
            r"(?:/[^/]+){2,}/[A-Za-z0-9._]+-(?:%s|random-[A-Za-z0-9]{8}|[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})"
            r"(?:/.*)?" % re.escape(session),
            re.DOTALL,
        )

    def is_shared(self, path):
        """Whether the path is in the shared folder and not in a session folder or the scratchpad."""
        if not path.startswith(("/", TMP)):
            return False
        path = re.sub("^//+", "/", posixpath.normpath(path))
        if self.scratchpad and (path + "/").startswith(self.scratchpad.rstrip("/") + "/"):
            return False
        found = self.shared.fullmatch(path)
        return found is not None and not self.session.fullmatch(found.group("rest") or "")

    def shared_in_word(self, word):
        """The shared path that a word has: the word, a value after = : or , (--dir=<path>), or an option value (-C<path>)."""
        parts = [word, re.sub(r"^-[A-Za-z]", "", word)] + re.split("[=:,]", word)
        return next((part for part in parts if self.is_shared(part)), None)

    def in_command(self, text, may_read=True):
        """The first shared path that the shell text uses in a way that is not allowed, or None."""
        commands, nested = parse(text)
        names = []
        for command in commands:
            words = list(command.words)
            while words and (words[0] in KEYWORDS or ASSIGNMENT.match(words[0])):
                # An assignment before a command, or alone, is checked with the other words.
                words.pop(0)
            names.append(posixpath.basename(words[0]) if words else "")
        may_read = may_read and not {"xargs", "parallel"} & set(names)
        for name, command in zip(names, commands):
            reads = name in READERS and not (name == "find" and any(FIND_ACTIONS.match(w) for w in command.words))
            words = command.outputs + ([] if reads and may_read else command.words)
            for word in words:
                found = self.shared_in_word(word)
                if found:
                    return found
            if name in SHELLS:
                for script in [w for w in command.words if re.search(r"\s", w)] + command.documents:
                    found = self.in_command(script)
                    if found:
                        return found
        for script in nested:
            found = self.in_command(script, may_read=False)
            if found:
                return found
        return None


def text_field(tool_input, key):
    value = tool_input[key]
    if not isinstance(value, str):
        raise TypeError("tool_input.%s is not text" % key)
    return value


def root_name_of(arguments):
    """The root name from the arguments. Does not use argparse, because that exits with 2, which denies every call."""
    if not arguments:
        return "kapa"
    if len(arguments) == 2 and arguments[0] == "--root" and re.fullmatch(r"[A-Za-z0-9._-]+", arguments[1]):
        return arguments[1]
    raise ValueError("usage: temp-dir-hook.py [--root <root name>]")


def reason(path, root_name):
    """What the agent must do instead."""
    script = shlex.quote(os.path.join(os.path.dirname(os.path.abspath(__file__)), "temp-dir.sh"))
    text = "%s is in the folder that all sessions share, not in the folder of this session. Do not build the path yourself." % (
        path.replace(TMP, "$TMPDIR")
    )
    if root_name == "kapa":
        return (
            "kapa: %s Use the path in temp_dir, which git-pre-start.sh check printed. If you do not have it, run `sh %s "
            "--agent claude` from the project folder and use the path in dir. If your instructions name a scratchpad, use "
            "<scratchpad>/kapa." % (text, script)
        )
    return "%s: %s Run `sh %s --root %s --agent claude` from the project folder and use the path in dir." % (
        root_name, text, script, root_name
    )


def main():
    root_name = root_name_of(sys.argv[1:])
    data = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))
    tool, tool_input = data["tool_name"], data["tool_input"]
    checker = Checker(data, root_name)
    if tool == "Bash":
        found = checker.in_command(text_field(tool_input, "command"))
    else:
        path = posixpath.join(checker.cwd, text_field(tool_input, "file_path"))
        found = path if checker.is_shared(path) else None
    if found is None:
        return 0
    sys.stderr.write(reason(found, root_name) + "\n")
    return 2


if __name__ == "__main__":
    try:
        status = main()
    except Exception as error:  # a fault of the hook must not block the work
        sys.stderr.write(
            "temp-dir-hook.py did not check this call for the shared temporary folder: %s: %s\n"
            % (type(error).__name__, error)
        )
        status = 1
    sys.exit(status)
