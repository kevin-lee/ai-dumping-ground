# ai-dumping-ground

Use [ai-skills](https://github.com/kevin-lee/ai-skills) to install the skills in this repository.

```
aiskills install kevin-lee/ai-dumping-ground
```

## Table of contents

- [kapa:coding (experimental)](#kapacoding-experimental)
- [Skill output folder](#skill-output-folder)
  - [Migration from the old `.ai/` folder](#migration-from-the-old-ai-folder)
  - [centralize-ai-output](#centralize-ai-output)
  - [Tests](#tests)
- [gen-doc-page token cost](#gen-doc-page-token-cost)
- [Scripts](#scripts)
  - [Claude Code status line](#claude-code-status-line)
    - [Tests](#tests-1)
  - [Rule installer](#rule-installer)
    - [Tests](#tests-2)
  - [metals-mcp setup](#metals-mcp-setup)
    - [Tests](#tests-3)

## kapa:coding (experimental)

> [!WARNING]
> `kapa:coding` is experimental. Its steps and the format of its files can change.

`kapa:coding` is a work protocol for code changes. It is the skill `coding` in the skill group `kapa` (Kapability: work protocols that go from research to finished, proven work). The command to start it depends on the agent:

| Agent | Command |
|---|---|
| Claude Code | `/kapa:coding` |
| Codex | `$kapa:coding` |
| Antigravity, Grok | `/coding` |

The old name of this skill is `kapability`. `aiskills update` does not change an installed `kapability` into `kapa:coding`. Install `kapa:coding`:

```
aiskills install kevin-lee/ai-dumping-ground/skills/kapa/skills/coding
```

Before it starts, `kapa:coding` runs `skills/kapa/skills/coding/scripts/git-pre-start.sh check`. In one call, this script finds whether the folder is in a Git repository, which tracked files have uncommitted changes, and how the current branch compares with the main branch of the remote. It fetches only the main branch. For a GitHub remote with an SSH URL, it fetches over HTTPS, so an SSH key that needs an approval does not block it. When the GitHub CLI (`gh`) is not installed, the agent suggests that you install it and continues with `git`: the script fetches a private repository with `git` over SSH when the HTTPS fetch fails, and the agent looks for the issue ID only in the branch name and the commit messages. When tracked files have uncommitted changes, the agent asks you what to do with them: commit them (on the main branch, on a new branch), stash them, or keep them. Then `git-pre-start.sh update` brings the branch up to date: a fast-forward, or a rebase on the main branch when the branch is not on the remote. When the branch is on the remote, or when the main branch has its own commits, the agent asks you first. On a conflict, the script aborts the rebase or the merge, and the agent asks you.

It has 4 modes, and the agent changes the mode without a signal from you:

1. RESEARCH: the agent reads the code and asks only for facts that it cannot find, for example an error message.
2. INNOVATE: the agent explains each possible solution with its pros and cons and the one that it leans towards. You select. It also asks for the issue ID. It shows the issues that it found for the goal, and when it found none, it offers to create one. It also asks which format and lint checks the work must pass, when they are not in its memory, and saves the answer there for the next time. Each question says what it is about, why the agent asks and what happens for each option, so that you can answer without reading the code. When you answer with a question of your own, the agent writes a full answer as normal text first, and then shows the choices again.
3. WORK: the agent records the goal, the findings and your selections in a findings file. This file is not a plan. The agent adds tests for the current behavior, writes the new tests before the production code, and keeps the tests sufficient while it works. When it finds a problem that is not part of the goal, it does not fix it. It records the problem as a separate issue. When the work is done, the agent commits it on a work branch, without a push. The commit message never starts with `#`, because Git removes such a line when it opens the message in an editor. With an issue ID, the message starts with `Close #123:`, `Fix #123:` or `Issue #123:`, also when the recent commits start with `#123:`. Then it runs the format check and the linters, fixes the failures in the files that the work changed, and squashes the fixes into the work commits. A formatting problem or a lint failure is not a separate issue.
4. PROOF: the agent checks that tests cover each change, runs the tests, the build and the linters, and writes a detailed report file with the evidence. It reports the separate issues and asks which of them to create as issues. It also reports the formatting and lint problems that it did not fix, with the command that fixes them, so that you can handle them. It does not offer issues for them.

The agent puts its temporary files in a folder of its own session, so that two sessions do not overwrite the files of each other. When the session has a scratchpad directory, for example in Claude Code, the folder is `<scratchpad>/kapa/`. If the scratchpad has a different path after you close the session and start it again, the agent uses the new one and reads its old files from the path in the findings file.

When the session has no scratchpad, the folder is `${TMPDIR:-/tmp}/kapa/<project>/<session>/`. The check at the start creates it with `skills/kapa/skills/coding/scripts/temp-dir.sh` and prints its path, so the agent does not have to remember a separate step. `<project>` is the same key as in the [skill output folder](#skill-output-folder), and `<session>` comes from the session ID of the agent, for example `claude-<session ID>`. So a session that you close and start again uses the same folder, with its old files if the system did not delete them. When the agent gives no session ID, the name is random, and the agent uses the path from the conversation to open the folder again.

In Claude Code, `kapa:coding` also has a `PreToolUse` hook, `skills/kapa/skills/coding/scripts/temp-dir-hook.py`. After you start the skill, the hook denies each `Bash`, `Write` and `Edit` call that uses the shared parent folder `${TMPDIR:-/tmp}/kapa` directly, and tells the agent how to get its own folder. Commands that only read, for example `ls`, are allowed. The hook reads commands as text, so it cannot see every case, for example a path in a variable. It needs `python3`. Without it, the hook shows a warning and blocks nothing.

In both cases, the agent keeps the folder when the work is done and tells you the path. After the pull request is merged, it asks you whether it can delete the folder. In a scratchpad, it deletes only the subfolder `kapa`. The agent cannot see a merge while it is idle, so it asks at your next request in that session, or when you say that the pull request is merged.

Later work in the same session also uses the protocol and updates the same files. The findings files go to `findings/` and the report files to `done/` in the [skill output folder](#skill-output-folder).

## Skill output folder

`riper-5`, `kapa:coding`, `pr-analysis`, `gen-motion-graphics` and `gen-doc-page` can write their outputs to one central folder, `${AI_AGENT_OUTPUT_DIR:-~/.ai}/<project>/`, not into the project. Outputs in the central folder are in one location for all projects, and they cannot be committed by accident.

Each skill asks where to store its outputs. `riper-5`, `kapa:coding` and `pr-analysis` offer the project's `.ai/` folder, the central folder and another folder. `gen-motion-graphics` offers `video/` in the current folder, `.ai/video/` in the project root, `video/` in the central folder (with its exact path) and another folder. `riper-5`, `kapa:coding` and `pr-analysis` recommend the project folder and show it first, unless only the central folder exists. Then they recommend the central folder. `gen-motion-graphics` recommends the first folder that exists, in the order shown, and the current folder when none exists. `gen-doc-page` offers the same folders as `pr-analysis`, after `docs/<short-name>/` in the current folder for a folder that holds only doc pages.

`<project>` identifies the project:

- In a Git repository with a remote: `<host>/<owner>/<repo>` from the `origin` remote, or from the first remote by name when there is no `origin`. The user, the credentials, the port and the `.git` suffix are removed, and the key is in lowercase. All clones and worktrees of one repository share one folder. For example, `git@github.com:kevin-lee/ai-dumping-ground.git` gives `~/.ai/github.com/kevin-lee/ai-dumping-ground/`.
- In a Git repository with no remote or with a local-path remote, and outside Git: `local/<name>-<hash>`. `<name>` is the folder name without leading dots, and `<hash>` is 8 hexadecimal digits of the `cksum` value of the absolute path, so the folder is one level under `local/`. All worktrees of one repository share one folder. For example, `/Users/me/work/notes` gives `~/.ai/local/notes-995faa70/`. Its `.project-info` file has the full path. When that folder does not exist, but a folder `local/<name>-<other hash>` has a `.project-info` with the same `canonical=` path, that folder is used. This happens when the same project is opened through another path with the same name, for example through a symbolic link.
- A path with a symbolic link keeps the symbolic link, as `$PWD` shows it.

Layout:

```
~/.ai/<project>/
├── .project-info   kind, remote, and every path that used this folder
├── plans/          riper-5 plans
├── done/           riper-5 plans after review, kapa:coding reports
├── findings/       kapa:coding findings files
├── docs/pr/        pr-analysis reports
├── docs/<name>/    gen-doc-page pages (<name>.html and source/)
└── video/          gen-motion-graphics videos
```

`AI_AGENT_OUTPUT_DIR` changes the root. An absolute path works, and so do `~`, `~/x`, `$HOME/x` and `${HOME}/x`, also when a settings file does not expand them. A relative path or `~user/x` is an error. Each skill has `scripts/ai-output-dir.sh`, which prints the folder for the current project. `--root` prints only the root.

### Temporary work folder of pr-analysis

`pr-analysis` gathers the pull request and writes the source of the report in `${TMPDIR:-/tmp}/pr-analysis/<project>/<session>/pr-<N>/`. This folder is not in the output folder. `<session>` comes from the session ID of the agent, so two sessions that analyze the same pull request do not overwrite the files of each other, and a session that you close and start again uses the same folder. In Claude Code, a hook denies direct use of the shared parent folder `${TMPDIR:-/tmp}/pr-analysis`, with the same script and the same limits as in `kapa:coding`. At the end, the agent gives the path and asks whether to delete the folder or keep it for more updates of the report.

### Migration from the old `.ai/` folder

Before this change, the skills wrote to `.ai/` in each project. The skills do not offer to move it, because the project's `.ai/` is also a valid place. When you choose `.ai/`, `riper-5`, `kapa:coding` and `pr-analysis` tell you how to move it later. You can run the migration yourself from the project folder, with `<skill>` as the installed skill folder:

```
sh <skill>/scripts/migrate-ai-output.sh plans done            # riper-5, dry run
sh <skill>/scripts/migrate-ai-output.sh findings done         # kapa:coding, dry run
sh <skill>/scripts/migrate-ai-output.sh docs/pr               # pr-analysis, dry run
sh <skill>/scripts/migrate-ai-output.sh video                 # gen-motion-graphics, dry run
sh <skill>/scripts/migrate-ai-output.sh --from "$PWD" video   # gen-motion-graphics, old ./video outside Git
sh <skill>/scripts/migrate-ai-output.sh --all                 # everything in .ai/, dry run
```

Without an option, the script only shows what it would do. Add `--apply` to move the files. It never deletes and never overwrites a file. A file whose destination exists stays in place and is reported. With item names, other content, for example `.ai/examples`, is not touched. `--all` moves every entry in `.ai/`, files at the top level included. At the end it lists what is left, so you can decide what to do with it.

### centralize-ai-output

The `centralize-ai-output` skill moves a whole project to the central folder and makes agents use it by default. Run `/centralize-ai-output` in the project. It shows the state, then offers these steps. Each step starts with a dry run and changes something only after you agree.

- `migrate`: move everything in `.ai/` to the output folder (`migrate-ai-output.sh --all`).
- `link`: replace the empty `.ai/` with a symbolic link to the output folder (`link-ai-folder.sh`). Then any agent or tool that writes `.ai/...` writes into the output folder. This step removes only `.DS_Store` files and empty folders, and it refuses when other files are still in `.ai/`.
- `install-rule`: add a rule that tells agents to write their outputs into the output folder unless you name another location (`install-rule.sh`). For Claude it writes `~/.claude/rules/Centralize-AI-Output.md`. For Codex and Gemini it adds a marked block to `~/.codex/AGENTS.md` and `~/.gemini/GEMINI.md`, with a backup of each changed file. For Cursor it prints the text to paste into Cursor Settings > Rules > User Rules. The rule of each agent runs the `ai-output-dir.sh` in that agent's copy of the skill when it exists. The rule has no key format, so a change of the project key needs no rule update. A dry run says `outdated` when an installed rule is different from the rule that the script writes now, and shows a diff. When a rule is outdated, `ai-output-dir.sh` of `centralize-ai-output` (the script that the rule runs) prints a note that tells the agent to tell you. `AI_AGENT_OUTPUT_RULE_CHECK=0` turns the note off.

For maintainers of these skills, [docs/ai-output-folder-maintenance.md](docs/ai-output-folder-maintenance.md) records the issues, the considerations and the decisions.

A gitignore pattern `.ai/` matches only a folder, so Git does not ignore the `.ai` symbolic link. Use `.ai` (no slash) in your global gitignore or in the project's `.gitignore`. The `link` step warns when `.ai` is not ignored.

### Tests

[test-ai-output-scripts.sh](scripts/skills/test-ai-output-scripts.sh) runs `ai-output-dir.sh` and `migrate-ai-output.sh` against throwaway Git repositories and folders in a temporary folder and checks the results. It also tests `ai-output-choices.sh`, `video-output-choices.sh`, `link-ai-folder.sh` and `install-rule.sh`, and checks that the copies in the skills are identical. It never touches your real output folder. It needs `bash` and `git`, and no network access.

```
bash scripts/skills/test-ai-output-scripts.sh
```

Each check prints `PASS`, `FAIL` or `SKIP`, and the script exits with 1 if any check fails. Set `KEEP_TEST_DIR=1` to keep the temporary folder for inspection, or `SH_UNDER_TEST` to run the scripts with a different shell (default: `/bin/sh`). The output is in color when it goes to a terminal. Set `NO_COLOR=1` to turn the color off, or `FORCE_COLOR=1` to keep it in a pipe.

[test-ai-output-scripts-linux.sh](scripts/skills/test-ai-output-scripts-linux.sh) runs the same tests on Linux in Debian 12, Debian 13 and Alpine containers, using Podman or Docker:

```
bash scripts/skills/test-ai-output-scripts-linux.sh
```

To test other images, pass their names. This needs network access to pull the images and install `git` in them.

[test-kapa-coding-git-pre-start.sh](scripts/skills/test-kapa-coding-git-pre-start.sh) runs `git-pre-start.sh` of `kapa:coding` against throwaway Git repositories with local bare remotes in a temporary folder. It checks each `next` value, the updates, the conflicts, a worktree, a GitHub SSH remote that is fetched over HTTPS, the SSH fetch when `gh` is not installed, the fetch time limit with a fake `ssh` that hangs, and the temporary folder that `check --agent` prints. It needs `bash` and `git`, and no network access. Set `SH_UNDER_TEST` to run the script with another shell, for example `/bin/dash`.

```bash
bash scripts/skills/test-kapa-coding-git-pre-start.sh
```

[test-temp-dir-hook.sh](scripts/skills/test-temp-dir-hook.sh) gives hook input to `temp-dir-hook.py` of `kapa:coding` and `pr-analysis` and checks which `Bash`, `Write` and `Edit` calls it denies, and that invalid input gives a warning and does not block. It also runs the hook command from each `SKILL.md` and checks that the copies are identical. It runs none of the commands in the input. It needs `bash`, `jq` and `python3`, and no network access. Set `PYTHON_UNDER_TEST` to use another Python, or `SH_UNDER_TEST` to run the hook command with another shell.

```bash
bash scripts/skills/test-temp-dir-hook.sh
```

[test-kapa-temp-dir.sh](scripts/skills/test-kapa-temp-dir.sh) runs `temp-dir.sh` of the `kapa` skills and `pr-analysis` against throwaway projects in a temporary folder. It checks that a session always gets the same folder, that other sessions and other projects get other folders, the random name when there is no session ID, and the unsafe names and folders that the script refuses. It also checks that each skill in `skills/kapa/` and `pr-analysis` have the script and use it, and that the `SKILL.md` of each skill in `skills/kapa/` uses the scratchpad of the session first. It needs `bash` and `git`, and no network access. Set `SH_UNDER_TEST` to run the script with another shell, for example `/bin/dash`.

```bash
bash scripts/skills/test-kapa-temp-dir.sh
```

[test-gen-motion-graphics-check.sh](scripts/skills/test-gen-motion-graphics-check.sh) builds a small page with `build_html.py` of `gen-motion-graphics` in a temporary folder. It checks that no line of the page starts with `.` and a letter (Slack shows such a page as a binary file), and that `render_video.py --check` passes on the page and fails on a copy that has such lines. It needs `python3`, `uv` and Google Chrome (or Playwright's Chromium).

```
bash scripts/skills/test-gen-motion-graphics-check.sh
```

[test-gen-doc-page.sh](scripts/skills/test-gen-doc-page.sh) builds the example source of `gen-doc-page` in a temporary folder. It checks that the build reports a broken source and an old `site.json`, that `init.mjs` creates a source that builds, that the cache folder and the variables have the new names, that no old name is left in the skill folder, and it opens the page in Chrome with [test_gen_doc_page.py](scripts/skills/test_gen_doc_page.py) to use the search, the top bar controls, the sidebar, the glossary, the figures, the code toggles and the language button. It needs `node`, `uv` and Google Chrome (or Playwright's Chromium), and network access to download Playwright and, on the first run, highlight.js. Set `KEEP_TEST_DIR=1` to keep the temporary folder with the screenshots.

```
bash scripts/skills/test-gen-doc-page.sh
```

## gen-doc-page token cost

With `gen-doc-page`, the fixed cost of the UI for one new page is about 9,000 input tokens (about $0.11), because the agent writes only the content. Without the skill, an agent must write the same UI from a prompt for each page. The skill saves about $2.60 to $21 for each page, so it pays for itself after 2 to 10 pages. [docs/gen-doc-page-token-cost/](docs/gen-doc-page-token-cost/README.md) has the method, the numbers, the limits and the scripts that read the Claude Code session logs.

## Scripts

### Claude Code status line

[setup-statusline.sh](scripts/config/claude/setup-statusline.sh) installs [statusline-command.sh](scripts/config/claude/statusline-command.sh) as the Claude Code status line. The status line shows the model and effort level, the current folder and git branch, context window usage, the time left on the prompt cache, the session cost and the session duration.

Requirements: `bash` and `jq` on macOS or Linux. Running it from GitHub also needs `curl`.

Run it from GitHub:

```
curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/scripts/config/claude/setup-statusline.sh | bash
```

Or from a clone of this repository:

```
bash scripts/config/claude/setup-statusline.sh
```

The script uses the Claude Code config folder, which is `$CLAUDE_CONFIG_DIR` if it is set, otherwise `~/.claude`. To install into a different folder, set it for the script:

```
curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/scripts/config/claude/setup-statusline.sh | CLAUDE_CONFIG_DIR=/path/to/claude-config bash
```

What it does:

- Copies `statusline-command.sh` into the config folder.
- Sets `statusLine.type` to `command` and `statusLine.command` in the config folder's `settings.json`. The command is `bash ~/.claude/statusline-command.sh`, or `bash "$CLAUDE_CONFIG_DIR/statusline-command.sh"` when `CLAUDE_CONFIG_DIR` points to another folder.
- Keeps every other setting, including other `statusLine` fields such as `padding` and `refreshInterval`.
- Before changing an existing file, saves a copy next to it as `<file name>.bak.<YYYYmmdd-HHMMSS>` and prints its path.
- Creates the config folder and `settings.json` if they don't exist.
- Changes nothing if both files are already up to date.
- Stops without changing anything if `settings.json` is not valid JSON, is not a single JSON object, or has a `statusLine` that is not an object.
- If `settings.json` is a symlink, keeps the symlink and updates the file it points to.

If Claude Code is running and the status line does not appear, restart Claude Code.

#### Tests

[test-setup-statusline.sh](scripts/config/claude/test-setup-statusline.sh) runs `setup-statusline.sh` against throwaway config folders in a temporary folder and checks the results. It never touches your real Claude Code config. It needs `bash` and `jq`, and no network access.

```
bash scripts/config/claude/test-setup-statusline.sh
```

Each check prints `PASS`, `FAIL` or `SKIP`, and the script exits with 1 if any check fails. Set `KEEP_TEST_DIR=1` to keep the temporary folder for inspection, or `BASH_UNDER_TEST` to run the installer with a different `bash` (default: `/bin/bash`).

[test-setup-statusline-linux.sh](scripts/config/claude/test-setup-statusline-linux.sh) runs the same tests on Linux in Debian 12, Debian 13 and Alpine containers, using Podman or Docker:

```
bash scripts/config/claude/test-setup-statusline-linux.sh
```

To test other images, pass their names, for example `bash scripts/config/claude/test-setup-statusline-linux.sh debian:bookworm-slim`. This needs network access to pull the images and install `jq` in them.

### Rule installer

[install-rule.sh](scripts/rules/install-rule.sh) installs rules from [rules/](rules) for AI agents. By default, it installs all current rules: [Clear-Writing.md](rules/Clear-Writing.md) and [Sandbox-Rule.md](rules/Sandbox-Rule.md). It does not install the outdated [RIPER-5-MODE.md](rules/RIPER-5-MODE.md) unless you name it with `--rule`.

Requirements: a POSIX `sh` on macOS or Linux. Running it from GitHub also needs `curl`.

Choose one or more agents with `--agent`. Without `--apply`, the script only shows what it would change.

```
sh scripts/rules/install-rule.sh --agent claude --agent codex            # dry run
sh scripts/rules/install-rule.sh --apply --agent claude --agent codex    # write
sh scripts/rules/install-rule.sh --apply --agent all                     # every global agent
sh scripts/rules/install-rule.sh --print                                 # print the rule texts
sh scripts/rules/install-rule.sh --list                                  # list the rules
```

Or run it from GitHub:

```
curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/scripts/rules/install-rule.sh | sh -s -- --apply --agent claude
```

To install only the `Clear-Writing` rule:
```
curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/scripts/rules/install-rule.sh | sh -s -- --apply --agent claude --rule Clear-Writing
```

To choose more than one rule, separate the names with commas or give `--rule` more than once:
```
sh scripts/rules/install-rule.sh --apply --agent claude --rule Clear-Writing,Sandbox-Rule
sh scripts/rules/install-rule.sh --apply --agent claude --rule Clear-Writing --rule Sandbox-Rule
```

| `--agent` | Where the rule goes |
|---|---|
| `claude` | one file for each rule, for example `${CLAUDE_CONFIG_DIR:-~/.claude}/rules/Clear-Writing.md` |
| `codex` or `chatgpt` | a marked block for each rule in `${CODEX_HOME:-~/.codex}/AGENTS.md`, or in `AGENTS.override.md` in the same folder when that file exists, because Codex then reads it instead of `AGENTS.md` |
| `antigravity` or `gemini` | a marked block for each rule in `~/.gemini/GEMINI.md`. Gemini CLI reads this file too |
| `windsurf` or `devin` | one file for each rule, for example `~/.devin/rules/Clear-Writing.md`, with `trigger: always_on` front matter (Devin Desktop, the new name of Windsurf), and a marked block for each rule in `~/.codeium/windsurf/memories/global_rules.md` (old Windsurf). Each one only when its folder exists |
| `cursor` | nowhere. Cursor has no global rule file. The script tells you to paste the text from `--print` into Cursor Settings > Rules > User Rules |
| `agents` | a marked block for each rule in `AGENTS.md` of the project. Codex, Cursor, Windsurf, Antigravity and other agents read it. Claude Code does not |
| `all` | `claude`, `codex`, `antigravity`, `windsurf` and `cursor`. Not `agents`, because it changes a project |

Options:

- `--rule <names>`: install `rules/<name>.md` for each name. Give one name, or names separated by commas, for example `--rule Clear-Writing,Sandbox-Rule`. `all` means all current rules, the same as no `--rule`. It never includes an outdated rule. To install an outdated rule, give its name, for example `--rule RIPER-5-MODE`. You can give `--rule` more than once. The script installs the rules in the order given, and each rule once.
- `--list`: print one line for each rule in `rules/`: the name and the title, which is the first `# ` heading. The current rules come first, then the outdated rules, marked `(outdated)`. It reads each rule, or downloads it when you run the script from GitHub. It cannot be combined with other options.
- `--force`: replace a rule file of `claude` or `windsurf` that has the same name but that the script did not write. The script backs it up first.
- `--project <dir>`: the project folder for `agents`. The default is the root of the Git repository of the current folder, or the current folder outside Git.

What it does:

- Reads or downloads all rules first. When one rule is missing, it changes nothing and exits with 1.
- Prints one line for each rule and file, for example `add ~/.codex/AGENTS.md (codex, Sandbox-Rule)`.
- Skips a global agent whose config folder does not exist.
- Never replaces an existing `AGENTS.md`, `GEMINI.md` or `global_rules.md`. It adds the rule as a marked block, and keeps the content outside the block between `<!-- rule:<name>:start -->` and `<!-- rule:<name>:end -->`. A second run replaces only the block. Each rule has its own block.
- Applies all rules to a copy of each file and writes the file once, with one backup. So a dry run shows the true result of all rules together.
- Before changing an existing file, saves a copy next to it as `<file name>.bak.<YYYYmmdd-HHMMSS>`.
- Changes nothing when the rule is already up to date.
- If a file is a symbolic link, keeps the link and updates the file it points to.
- Does not change a file that has broken markers, and exits with 1.
- For `claude` and `windsurf`, writes the rule between the same markers into its own file, for example `~/.claude/rules/Clear-Writing.md`. When a file with that name exists, the script changes it only when the file has the markers or is a copy of the rule. Otherwise it reports `conflict`, changes nothing, and exits with 1. Use `--force` to replace the file.
- Does not add a rule to the old Windsurf `global_rules.md` when the result would be longer than 6,000 characters, because the old Windsurf reads only the first 6,000 characters. It reports `too-long` for that rule and still adds the other rules that fit. `Clear-Writing.md` alone is longer than that, so use Devin Desktop or a workspace rule in `.windsurf/rules/`.

There is no global `AGENTS.md` that all agents read. Some agents, for example Kimi Code, read `~/.agents/AGENTS.md`, but Claude Code, Codex and Cursor do not, so the script does not write it.

#### Tests

[test-install-rule.sh](scripts/rules/test-install-rule.sh) runs `install-rule.sh` against throwaway home and project folders in a temporary folder and checks the results. It never touches your real agent config. It needs `bash`, `git` and `curl` (for `file://` downloads), and no network access.

```
bash scripts/rules/test-install-rule.sh
```

Each check prints `PASS`, `FAIL` or `SKIP`, and the script exits with 1 if any check fails. Set `KEEP_TEST_DIR=1` to keep the temporary folder for inspection, or `SH_UNDER_TEST` to run the installer with a different shell (default: `/bin/sh`).

### metals-mcp setup

[setup-metals-mcp.sh](skills/setup-metals-mcp/scripts/setup-metals-mcp.sh) sets up metals-mcp for a Scala project, for the Claude Code CLI and for "Code" in the Claude Desktop app. It does the same job as the `setup-metals-mcp` skill, without an AI agent. The skill runs this script. Use it, for example, in the setup script of a new worktree, because a new worktree has no `.mcp.json`.

Requirements: `bash` and `jq` on macOS or Linux. Running it from GitHub also needs `curl`. metals-mcp itself needs `metals-mcp` (`cs install metals-mcp`) and Java on `PATH`.

Run it from GitHub in the project folder:

```
curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/skills/setup-metals-mcp/scripts/setup-metals-mcp.sh | bash
```

To give options, use `bash -s --`:

```
curl -fsSL https://raw.githubusercontent.com/kevin-lee/ai-dumping-ground/main/skills/setup-metals-mcp/scripts/setup-metals-mcp.sh | bash -s -- --gitignore add
```

Or from a clone of this repository:

```
bash skills/setup-metals-mcp/scripts/setup-metals-mcp.sh --project /path/to/project
```

What it does:

- Finds the project folder: the root of the Git repository or worktree of the current folder, or the current folder outside Git. `--project <dir>` sets it.
- Writes `.claude/metals-mcp.sh` and makes it executable. This wrapper finds the project root from its own path and runs `metals-mcp --workspace <root> --transport stdio`. It does not depend on the current folder, because Claude Code in the Desktop app starts MCP servers in the home folder ([claude-code#75266](https://github.com/anthropics/claude-code/issues/75266)). Commit the wrapper.
- When `.claude/metals-mcp.sh` exists and is different, keeps it and prints a warning, because you can add `JAVA_HOME` or `PATH` to it. `--force` replaces it after it copies the file to `.claude/metals-mcp.sh.bak.<YYYYmmdd-HHMMSS>`.
- Sets `mcpServers["metals-mcp"]` in `.mcp.json` to `{"type": "stdio", "command": "<absolute path of the wrapper>"}`. It keeps all other entries, and keeps other fields of an existing `metals-mcp` entry, such as `env`. It removes `args`, `url` and `headers` from that entry. Because of the absolute path, `.mcp.json` is machine-local. Do not commit it.
- Makes Git ignore `.mcp.json`, as `--gitignore` says:

| `--gitignore` | What happens |
|---|---|
| `auto` (default) | Adds `.mcp.json` to the project's `.gitignore` only when Git does not ignore `.mcp.json` yet, for example through the global gitignore (`core.excludesFile`) or `.git/info/exclude`. Outside Git, adds it only when the project's `.gitignore` does not have it |
| `add` | Adds `.mcp.json` to the project's `.gitignore`, unless that file already has it |
| `skip` | Does not change `.gitignore` |

- Changes nothing that is already up to date, so you can run it again.
- Stops without changing `.mcp.json` when it is not valid JSON, is not a single JSON object, or has an `mcpServers` or `metals-mcp` entry that is not an object.
- If `.mcp.json` is a symbolic link, keeps the link and updates the file it points to.
- Warns when Git tracks `.mcp.json`, when `metals-mcp` is not on `PATH`, and when `~/.claude.json` has a user-scope `metals-mcp` entry with no `--workspace`.

`--dry-run` prints what the script would change and changes nothing. `--help` prints the options.

After the script runs, restart Claude Code, or reopen "Code" in the Claude Desktop app. The setup does not work in the plain chat of the Claude Desktop app.

#### Tests

[test-setup-metals-mcp.sh](scripts/skills/test-setup-metals-mcp.sh) runs `setup-metals-mcp.sh` against throwaway Git repositories and folders in a temporary folder and checks the results. It uses its own home folder and Git config, so it never touches your real projects or your global gitignore. It needs `bash`, `git` and `jq`, and no network access.

```
bash scripts/skills/test-setup-metals-mcp.sh
```

Each check prints `PASS` or `FAIL`, and the script exits with 1 if any check fails. Set `KEEP_TEST_DIR=1` to keep the temporary folder for inspection, or `BASH_UNDER_TEST` to run the script with a different `bash` (default: `/bin/bash`).
