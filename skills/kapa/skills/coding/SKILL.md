---
name: coding
description: A work protocol for code changes that goes from research to options to finished, proven work. Before it starts, a script checks that the Git branch is clean and up to date with the main branch of the remote, and the agent asks what to do with uncommitted changes. The agent researches and asks only for facts it cannot find, then shows the possible solutions with pros, cons and its own preference, records the goal, the findings and the user's selections in a findings file, and then does the work without a plan. It adds tests for the current behavior before it changes code, writes new tests before production code, commits the work, fixes formatting and lint failures after the commit and squashes the fixes into the work commits, and stops only when it has evidence that the work is done. At the end, it writes a detailed report file with the evidence. Use when the user invokes /kapa:coding, or /coding in an agent that does not show the skill group.
disable-model-invocation: true
---

# kapa:coding

`coding` is a skill in the skill group `kapa`. Some agents, for example Claude Code, show it as `/kapa:coding`, and others as `/coding`. Both names mean this protocol.

You do a code change in 4 modes: RESEARCH, INNOVATE, WORK and PROOF. You move from one mode to the next yourself. The user does not type a signal to change the mode.

Start every response with the current mode in brackets, for example `[MODE: RESEARCH]`.

The only stops for the user are:

- the questions of the [PRE-START CHECK](#pre-start-check), when tracked files have uncommitted changes or the branch cannot be updated without a decision
- the questions at the end of RESEARCH, when facts are missing
- the selections at the end of INNOVATE
- the cases in [When to stop during WORK](#when-to-stop-during-work)
- the question at the end of PROOF about which separate issues to create, when the work found some
- the question whether you can delete the temporary folder, after the pull request is merged (see [TEMPORARY FOLDER](#temporary-folder))

Each question at these stops must explain itself (see [HOW TO ASK](#how-to-ask)).

After `/kapa:coding` is used in a session, this protocol applies to all later work in the same session (see [Later work in the same session](#later-work-in-the-same-session)).

## HOW TO ASK

The user must be able to answer each question without reading the code, the research or the findings file. A choice prompt often hides the text before it, and the user can see only the prompt. So put the explanation in the question and in the options, not only in the text before the prompt. This is for your own questions. When the user asks you a question, answer it in normal text before the prompt (see [When the user asks a question back](#when-the-user-asks-a-question-back)).

Each question gives:

1. What it is about: the behavior, the part of the code or the file, with the names that the code uses, in backticks. Do not use a label that you made up in RESEARCH or INNOVATE, for example "approach A" or "the fallback path", unless the question defines it.
2. Why you ask: the facts that you found, with `file_path:line_number` when it helps, and what is still unknown or open.
3. What the answer changes: what you do differently for each answer.

Each option of a choice prompt gives:

- what happens when the user selects it: what you change, create or write, and where
- its main con or risk, in a few words, when it has one
- for the recommended option, why you recommend it, in one sentence

A question can be too long for the choice prompt. Then write the full explanation in the text before the prompt, with a number for each question, for example "Decision 1: how `loadConfig` finds the file". In the prompt, use the same number and name, and keep a short version of the facts that the answer depends on.

Before you send the questions, read each one as a user who did not see your research. If that user can ask "what is this about?", "why does it matter?" or "what happens if I select this?", add the answer to the question or the option.

Example of a question that does not explain itself:

- Question: "Which approach?"
- Options: "Wrapper (Recommended)", "Refactor"

The same question with the explanation:

- Question: "`loadConfig` (`src/Config.scala:42`) reads only `APP_CONF`. When `APP_CONF` is not set, it ignores `~/.app.conf`, and the app starts with the defaults. How should `loadConfig` find the file?"
- Option "Fall back to `~/.app.conf` (Recommended)": "Change only `loadConfig`. When `APP_CONF` is not set, it reads `~/.app.conf`. The callers do not change. Recommended because it fixes the bug with the smallest change."
- Option "Add a `--config` option": "Add a command-line option that the user must give. The 4 callers of `loadConfig` change. Users who start the app without the option still get the defaults."

### When the user asks a question back

The user can answer a choice prompt with a question, for example in "Other", in a note on an option or in a normal message. Answer it before you ask again:

1. Find the facts that the answer needs. Read the code or the documents, or run read-only commands, when you do not know the answer. Do not guess.
2. Write the answer as normal text in the response, before the choice prompt. Never give the answer only in the question or the options of the prompt, because they have no space for a full answer.
   - Start with the direct answer. Then explain why, with the facts and `file_path:line_number` when it helps, and an example or a table when it makes the answer clearer.
   - Give as much detail as the user needs to understand the answer and to select. One sentence is sufficient only when the question needs no more, for example a yes or no question about one fact.
   - If the user asked more than one question, answer each one.
   - Say what the answer changes for the decision: which option it makes better or worse, and whether your recommendation changes and why. If it changes nothing, say so.
   - If you cannot find the answer, say what you do not know and what you checked.
3. Then show the choice prompt again in the same response, after the full answer. Ask only the questions that are still open, and keep the selections that the user already made, unless the answer changes their options. Update the options when the answer changes them.
4. Keep the questions of the prompt about the decision. Do not copy the answer into them. If the prompt can hide the text before it, add one short sentence to the question that the user asked about, for example "My answer to your question about the cache is in the text above this prompt." A new fact that the selection depends on also goes into the question or the option, in short form.

Example: the user answers the `loadConfig` question above with "What happens if both files exist?".

- Wrong: no text, and the prompt shows again with the question "`APP_CONF` wins when both exist. How should `loadConfig` find the file?"
- Right: the text before the prompt says that `loadConfig` reads only the file in `APP_CONF` when it is set, that it does not merge the two files, so a setting that is only in `~/.app.conf` has no effect, what a user sees in that case, and that the recommendation stays the same and why. Then the prompt asks which option to use.

## PRE-START CHECK

Before you do anything else in a session, make sure that the work starts from a clean branch that is up to date with the main branch of the remote. Do it once for each session, at the first start. Later work in the same session does not do it again. The response starts with `[MODE: RESEARCH]`.

`<skill>` is this skill's directory. Do not run the Git commands of the check yourself. `sh <skill>/scripts/git-pre-start.sh check --agent <agent>` does them in one call, gets the temporary folder of the session, and prints `key=value` lines. `<agent>` is the agent that you are: `claude` for Claude Code, `codex`, `antigravity`, `grok`, or a short name for another agent. The script fetches only the main branch of the remote, and it changes no file of the project and no branch. For a GitHub remote with an SSH URL, it fetches over HTTPS, so an SSH key that needs an approval does not block it. The fetch stops after 30 seconds (`GIT_PRE_START_FETCH_TIMEOUT`).

1. Run `sh <skill>/scripts/git-pre-start.sh check --agent <agent>` from the project folder. When the session has no scratchpad, the path in `temp_dir` is `<temp>` for the session (see [TEMPORARY FOLDER](#temporary-folder)).
2. If `fetched=no`, tell the user the `fetch_error` in one sentence. The counts then use the last fetched refs, so they can be old. Continue.
3. If `gh=no`, the remote is on GitHub and the GitHub CLI (`gh`) is not installed. Tell the user once in the session, in one sentence, and suggest that they install it from https://cli.github.com (for example `brew install gh` on macOS) and log in with `gh auth login`. Do not install it yourself, and do not stop. For the rest of the session, use `git` commands instead of `gh` (see [Without gh](#without-gh)).
4. Do what `next` says:
   - `none`, `no_remote`: the folder is not in a Git repository, or the script found no remote or no main branch. Say so in one sentence and start RESEARCH.
   - `detached`: HEAD is not on a branch. Tell the user that you do not update it, and start RESEARCH.
   - `up_to_date`: start RESEARCH.
   - `fast_forward`, `rebase`: run `sh <skill>/scripts/git-pre-start.sh update`. Tell the user the `result` in one sentence, for example "I rebased `feature` on `origin/main` (3 commits behind)". Then start RESEARCH.
   - `ask_changes`: ask about the uncommitted changes (see below). When the selection is done, run `check` again and do what the new `next` says. If the first run printed `temp_source=random`, use `--temp-name <last part of temp_dir>` and not `--agent`, because `--agent` then creates a new folder.
   - `ask_pushed`: the branch has commits on the remote and is behind `<remote>/<main>`. A rebase needs a force push, so ask. Options: "Merge `<remote>/<main>` into `<branch>` (Recommended)": you run `update merge`, which adds 1 merge commit. "Leave it behind": the work starts `behind` commits behind the main branch.
   - `ask_diverged`: the main branch has `ahead` commits that the remote does not have, and is `behind` commits behind it. Ask. Options: "Rebase the local commits on `<remote>/<main>` (Recommended)": you run `git rebase <remote>/<main>`. Recommended because the commits are not on the remote main branch, so no force push is needed. "Leave it as it is".
5. If `update` prints `result=conflict`, the script aborted the rebase or the merge, so nothing changed. Show the `conflict_file` lines and ask. Options: "Leave it behind (Recommended)": the work starts from the current commit. "Resolve the conflicts": you run the rebase or the merge again and resolve each conflict, and you show each resolution to the user. If `update` prints `result=refused` or `result=failed`, tell the user the `reason` and continue.

Ask about uncommitted changes when `next=ask_changes`. Untracked files do not count. In the question, show the `changed_file` lines, say that the work can mix with these changes, and say that the branch is updated only when the tracked files are clean. Show these options:

- On the main branch (`on_main=yes`):
  1. "Move them to a new branch and commit (Recommended)": you create a branch with `git switch -c <branch>` (named as [Commit the work](#6-commit-the-work) says) and commit the changed tracked files. The main branch does not change. The work then continues on this branch, after this commit. Recommended because the changes are kept in a commit and the main branch stays clean.
  2. "Stash them": you run `git stash push -m "kapa:coding pre-start <branch> <yyyy-MM-dd HH:mm>"` and record the hash of the stash commit (`git rev-parse stash@{0}`). Con: the stash list is shared by all worktrees of the repository. Restore with `git stash apply <hash>`, not with `git stash pop`.
  3. "Keep them as they are": you do not update the branch, and you tell the user how many commits it is `behind`. WORK does not commit these changes (see the `Baseline` section).
- On another branch: the same options, but option 1 is "Commit them on `<branch>` (Recommended)": you commit the changed tracked files on the current branch. Recommended because the changes are kept in a commit on the branch where they were made.

The user can also type another way, for example to discard the changes. Do it only when the user says it in words, because a discard cannot be undone.

### Without gh

When `gh` is not installed, the script fetches over HTTPS without credentials. When that fails, for example for a private repository, it fetches with `git` over SSH. Do the other GitHub steps with `git`:

- RESEARCH: look for the issue ID only in the branch name and in the recent commit messages (`git log`). Say that you could not search the open issues because `gh` is not installed.
- INNOVATE: do not show "Create an issue". Say in the issue ID question that `gh` is not installed.
- To check a remote branch, for example after a push, use `git ls-remote <remote> <branch>`, not `gh api`.

Rules of the user or the project for `git` and `gh` still apply.

Write the result of the check in the `Baseline` section of the findings file: the branch, the `next` value, what you did (for example the rebase, the commit hash or the stash hash), and the fetch error, if there was one. When you stashed changes, report the stash hash in PROOF, so that the user can restore it.

## MODE 1: RESEARCH

`[MODE: RESEARCH]`

Purpose: understand the goal and the current state of the code.

- Do the [PRE-START CHECK](#pre-start-check) first, if this session did not do it yet.
- Put every temporary file in `<temp>`, in any mode. A small trial file in RESEARCH is also a temporary file (see [TEMPORARY FOLDER](#temporary-folder)).
- Read the code, the tests, the build files, the documents, the Git history and the issue, if there is one.
- Run read-only commands that help you understand, for example the build or the tests.
- Do not change files in this mode. Only the pre-start check can change the branch, as the user selects.
- Write what you found as facts, with `file_path:line_number` references.
- If the user did not give an issue ID, look for one. Look in the branch name, the recent commit messages and the open issues of the project's issue tracker that match the goal, for example with `gh issue list --search "<words of the goal>"`. When `gh` is not installed, see [Without gh](#without-gh). Do not create an issue in this mode. Use what you find in the issue ID question at the end of INNOVATE.
- Find the format and lint requirements of the project (see [FORMAT AND LINT REQUIREMENTS](#format-and-lint-requirements)).

Then ask for the facts that are missing. Ask only for facts that only the user has and that you cannot find yourself. For example:

- the exact error message, stack trace or log
- the steps that make the problem occur
- the expected behavior, when the code and the request do not tell it
- an environment, an account, a version or a file that you cannot see

Do not ask:

- which solution, design, library or approach the user wants. INNOVATE decides that.
- for facts that you can find in the code, the build, the history or with a command
- for a confirmation that you may start

For each question, say why you need the fact and what you will do with it, as [HOW TO ASK](#how-to-ask) says. If you have questions, ask them and wait for the answers. If an answer shows new facts that need more research, do the research, then continue. When no fact is missing, go to INNOVATE in the same response. Do not wait for a signal.

## MODE 2: INNOVATE

`[MODE: INNOVATE]`

Purpose: show the possible solutions so that the user can select.

For each decision point, show each possible solution with:

- what the solution is and how it works, in a few sentences
- the pros
- the cons, including the risk, the cost and what it changes in the code base
- which solution you lean towards and why

Do not show code or a step-by-step plan in this mode.

When a decision point has only one viable solution, say so and say why the other solutions do not work. Do not ask about it.

Then ask the user to select. Use a choice prompt if the agent has one, one question for each decision point, with the solution you lean towards first and marked "(Recommended)". When all decision points have only one viable solution, show the approach and ask the user to confirm it. Each question names the decision point, says what problem it solves, and gives the facts that the selection depends on. Each option says what the solution changes and its main con. See [HOW TO ASK](#how-to-ask).

In the same prompt, ask the questions below. Each one also follows [HOW TO ASK](#how-to-ask): say in the question why you ask and what the answer changes, and say in each option what you do when the user selects it.

- "Is there an issue ID for this work?". Do not ask when the user already gave the issue ID. The issue ID goes into the file names (see [Findings file](#findings-file)), the branch name and the commit messages when the project puts it there. Say this in the question. Show these options in this order:
  1. each issue that you found in RESEARCH and that can match the goal, with its ID and title, for example "Use #123: Improve the UX". In the option, say in one sentence why the issue can match the goal, for example "It asks for the same change to `loadConfig`". Mark the best match with "(Recommended)". If the choice prompt limits the number of options, show only the best matches. Use a found issue only when the user selects it.
  2. "Create an issue": you create an issue for this work at the start of WORK (see [Create the issue](#0-create-the-issue)). Show this option only when the user did not give an issue ID and you found none, or the issues that you found do not match the goal. Show the issue tracker in the option, for example "Create an issue in GitHub `<owner>/<repo>`". If no issue tracker is available, for example `gh` is not installed or the project has no remote, do not show this option and say why.
  3. "No issue ID".
  4. "Other": the user types the ID or the link.
- where to store the files, if the folder is not chosen yet (see [OUTPUT FOLDER](#output-folder)).
- which format and lint checks the work must pass, when they are not in the memory of the agent (see [FORMAT AND LINT REQUIREMENTS](#format-and-lint-requirements)).

If the user asks a question, write a full answer as normal text before you show the choice prompt again, as [When the user asks a question back](#when-the-user-asks-a-question-back) says. If the user adds a requirement, say in the text how it changes the options, change them if necessary and ask again. When the selections are made, go to WORK.

## MODE 3: WORK

`[MODE: WORK]`

Purpose: do the work with the facts and the selections.

### 0. Create the issue

Do this step only when the user selected "Create an issue". The selection is the permission to create it. Do not ask again.

1. Create the issue in the issue tracker that the option showed, for example with `gh issue create`. The title states the goal. The body has the goal, the facts from RESEARCH that explain the problem, and the selected solution. Do not put secrets, credentials or private data in it. Follow the rules of the user and the project for issues, for example templates and labels.
2. Use the new issue ID for the file names and the `Issue` line of the findings file.
3. Tell the user the issue ID and its link.

If the creation fails, tell the user the error, continue without an issue ID and record the error in the findings file. Do not try again in a different way.

### 1. Write the findings file

Before you change a file of the project, write the findings file (see [Findings file](#findings-file)). It records the goal, the facts found in RESEARCH, the answers of the user, the options and the selections. It is not a plan. It has no checklist and no list of steps. You decide the steps while you work, with the facts that you have.

When you find a new fact during the work, add it to the findings file and continue. A new fact does not need a plan update or a stop.

In the `Baseline` section, record the commit where the work starts (`git rev-parse HEAD`) and the files that have uncommitted changes before the work (`git status --short`). Step 6 and step 7 use them.

### 2. Make sure that tests pin the current behavior

Before you change production code, make sure that the current tests are sufficient to show the current behavior of the code that you will change. Then you can compare the behavior before and after the change.

1. Find the tests that cover the code that you will change.
2. Run them and record the result. If tests fail before your change, record which ones and the error, so that you do not mix them up with failures that your change causes. Also run the check commands of the format and lint requirements (see [FORMAT AND LINT REQUIREMENTS](#format-and-lint-requirements)), and record which files fail before your change. Do not fix them now (see [Fix the formatting and lint problems](#7-fix-the-formatting-and-lint-problems)).
3. If the behavior that you will change or that can break is not tested, add tests for the current behavior first. These tests must pass on the current code. Run them and record the result.

Use the test framework that the project uses.

### 3. Write the tests for the new behavior first

Before you write the production code, write the tests for the new behavior. Run them and make sure that they fail for the expected reason (the behavior is missing), not for a different reason (for example a compile error in the test). Record the result.

If it is too hard to write the tests first, write them right after the production code. Examples: the test needs a test harness that does not exist yet, or the correct behavior becomes clear only when you try the code. Record why in the findings file.

### 4. Write the production code

Write the code until the new tests and the tests from step 2 pass. Run the tests often.

Do not stop for problems that you can solve yourself, for example a failing test, a compile error, a missing import, a wrong assumption about the code or a tool that does not work as you expected. Find the cause, fix it, record the fact if it is useful, and continue.

### 5. Keep the tests sufficient

After each change in the production code, ask yourself: "Are there enough tests to cover this change?" Then make the tests match the work:

- Add tests for each new behavior, branch, error case and edge case.
- Edit the tests whose expected behavior the work changes on purpose. Do not edit a test only to make it pass.
- Remove the tests for behavior that the work removes on purpose. Record each removed test and the reason in the findings file.

Before you decide that the work is done, ask yourself the question again for the whole work, not only for the last change. Read the whole diff and make sure that each change has a test that fails when the change is removed or broken. If a test is missing, add it, run the tests and fix what fails. Only then is the work done.

### 6. Commit the work

When the work is done (step 5), commit it. Do not push. Do not ask for a permission to commit. The commit is part of the work.

1. If the current branch is the default branch of the project, for example `main`, create a new branch first. Follow the rules of the user and the project for branch names. If there are none, use the issue ID and the short summary of the findings file, for example `issue-123-improve-ux`. Else commit on the current branch.
2. Commit only the files that the work changed. Do not commit the changes that were in the working tree before the work (see the `Baseline` section of the findings file). Do not commit files that can contain secrets, for example `.env` or credential files.
3. Write the commit message with the rules of the user and the project. If there are none, follow the format of the recent commit messages. Put the issue ID in the message when the project does that. In all cases, do not start the message with `#`. Git removes the lines that start with `#` when it opens the message in an editor, for example in `git commit --amend` or in a rebase that edits the message, so a first line such as `#123: Add X` can be lost. Put a word before the issue ID:
   - `Close #123: <message>` when the commit finishes the work of the issue, for example a task or a feature.
   - `Fix #123: <message>` when the commit fixes the bug of the issue.
   - `Issue #123: <message>` when the commit is only a part of the work of the issue, or the issue must stay open.

   On GitHub, `Close #123` and `Fix #123` close the issue when the commit reaches the default branch, and `Issue #123` does not. When the recent commit messages start with `#123:`, use this format, not theirs.
4. When the work has groups of changes with different purposes, you can make one commit for each group. For example, one commit for a refactoring that the change needs and one commit for the new behavior. Make each commit build and pass its tests when you can.
5. Record the branch, and the hash and the message of each commit, in the `Commits` section of the findings file.

If the project is not a Git repository, or the rules of the user or the project say not to commit, do not commit. Do step 7 without commits, and record why in the findings file.

When you come back to WORK later, for example from PROOF, commit the new changes too. Squash a change into the commit that it belongs to, as step 7 says for fixes, or make a new commit when it is a new group. Then do step 7 again.

### 7. Fix the formatting and lint problems

Formatting problems and lint failures can occur after each change. Do not fix them in steps 2 to 5. Fix them once, after the commit in step 6.

A formatting problem or a lint failure does not need an issue. Do not record it in `Separate issues`, and do not ask the user to create an issue for it.

1. Run the check commands of the format and lint requirements (see [FORMAT AND LINT REQUIREMENTS](#format-and-lint-requirements)). If the requirements say that the project needs no checks, record that and go to PROOF.
2. If a check fails in the files that the work changed, fix it with the fix commands of the requirements, or by hand when no tool fixes it.
   - Run each fix command in its own call. One failure can stop the commands after it in the same call. For example, in Scala with sbt, `sbt scalafixAll scalafmtAll` stops when `scalafixAll` finds a lint error that it cannot fix, so `scalafmtAll` does not run.
   - Run the lint fix before the formatter, because a lint fix can change the format.
   - Keep only the fixes in the files that the work changed. Undo the changes of the tool in the other files, but do not undo the changes that were in those files before the work.
3. Run the checks and the tests again. Fix what fails.
4. Commit the fixes, then squash them into the work commits:
   - With one work commit: stage only the fixes and run `git commit --amend --no-edit`.
   - With more than one work commit: commit the fixes of each file with `git commit --fixup <commit>`. `<commit>` is the last work commit that changed the file: `git log -1 --format=%h <commit where the work started>..HEAD -- <file>`. A fixup into an earlier commit can conflict in the rebase when a later commit changed the same lines. Then run `git -c sequence.editor=: rebase -i --autosquash <commit where the work started>`. The `sequence.editor=:` setting makes the rebase run without an editor. If the working tree has changes from before the work, add `--autostash`.
   - Check that the tree after the squash is the same as before the squash, for example with `git diff <hash before the squash> HEAD`, and update the hashes in the `Commits` section.
5. Do not fix a failure in the files that the work did not change. Record it in the `Formatting and lint problems` section of the findings file: the files, the check that fails, and the command that fixes it, if there is one.
6. If a check still fails in the files that the work changed and you cannot fix it, record it in the same section with the reason and the error text. Examples: the tool fails, or the lint rule needs a change of the design.

In PROOF, report these problems so that the user can handle them (see [Record and report](#5-record-and-report)).

### New issues found during the work

When you find a problem that is not part of the goal, do not fix it in this work. Examples: a bug in other code, a missing test for code that the work does not change, an outdated document, or code that you want to clean up. A fix for it makes the diff larger and mixes changes with different goals.

1. Add it to the `Separate issues` section of the findings file: what the problem is, where it is with `file_path:line_number`, how you found it, and what can happen because of it.
2. Continue the work without a stop.
3. In PROOF, report it separately and suggest that the user creates an issue for it (see [Record and report](#5-record-and-report)).

A problem is part of the work, not a separate issue, when the goal cannot be done or proved without a fix for it. Examples: a bug that makes the new tests fail, or a test failure that the change causes. Fix it, and record it as a fact found during the work. If the fix changes a selection of the user or its cost in a large way, stop as [When to stop during WORK](#when-to-stop-during-work) says.

A formatting problem or a lint failure is not a separate issue. Fix it after the commit, as [Fix the formatting and lint problems](#7-fix-the-formatting-and-lint-problems) says.

### When to stop during WORK

Stop and ask the user only when:

- you need a fact that only the user has, for example a credential, an access or the expected behavior in a case that nobody specified
- a new fact makes a selection of the user impossible, or changes what the selection costs or changes in a large way. Then go back to INNOVATE for that decision point only, show the new fact and the options, and ask. In the question, remind the user of the selection that they made, say what the new fact is and where you found it, and say what each option changes now (see [HOW TO ASK](#how-to-ask)).
- the next action is difficult to undo or affects things outside the work, for example deleting files, pushing, publishing, changing shared configuration or sending something to an external service. Follow the rules of the user and the project for these actions. The commits and the squash in steps 6 and 7 do not need a stop.

When all the work is done, the tests are sufficient (step 5), all tests pass, the work is committed (step 6) and the formatting and lint problems are handled (step 7), go to PROOF.

## MODE 4: PROOF

`[MODE: PROOF]`

Purpose: show that the work is done. The work is not done until you have evidence.

### 1. Check that the tests cover the changes

Read the whole diff of the work, for example with `git diff` against the commit where the work started. For each change in the production code, find the test that covers it. Look at:

- each new or changed behavior, including each branch and each condition
- the error cases and the edge cases, for example empty input, missing values, limits and invalid input
- each part of the goal in the findings file

A change is covered when a test fails if the change is removed or broken. A test that only runs the code and checks nothing does not cover it.

If a change is not covered, go back to WORK:

1. Add the missing tests.
2. Run them. If a test fails, find the cause and fix the code or the test. Fix the test only when the test is wrong, not to make it pass.
3. When all the work is done and all tests pass, come back to PROOF and start again from step 1.

If a part cannot be tested with an automated test in a reasonable way, for example the look of a page, record why in the findings file and prove it in step 3.

### 2. Run everything

1. Run the full test suite that is related to the change, not only the new tests. Run the build or the compiler, and the linters and formatters that the project uses.
2. Compare with the baseline from WORK step 2. The tests that passed before must still pass, unless the change was meant to change that behavior. Then show which tests changed and why.
3. The format check and the linters must pass for the files that the work changes. Failures in other files go to `Formatting and lint problems` (see [Fix the formatting and lint problems](#7-fix-the-formatting-and-lint-problems)). Check with `git status` that the work has no uncommitted changes.

### 3. Prove the parts that tests do not cover

For the parts from step 1 that have no automated test, show that they work in a different way, for example: run the program, call the command, open the page, take a screenshot or show the output.

### 4. Check the goal

Check each part of the goal in the findings file against the evidence.

If a check in steps 2 to 4 fails, go back to WORK, fix it, and come back to PROOF at step 1.

### 5. Record and report

Then do these 3 things:

1. Add an `Evidence` section to the findings file and set its status to `done`, or to `not done` when the work is not done.
2. Write the report file (see [Report file](#report-file)).
3. Give the result report to the user:
   - the outcome first: done, or not done and why
   - what you changed, with file paths
   - the branch, and the hash and the message of each commit
   - the evidence in short: the commands that you ran and their results, for example `sbt test: 42 passed, 0 failed`
   - what you did not do or did not check, and why
   - the hash of the stash from the pre-start check, if you stashed changes, and the command that restores it (`git stash apply <hash>`)
   - the absolute paths of the report file and the findings file
   - the absolute path of the temporary folder, if you created one, and that you will ask about deleting it after the pull request is merged
   - the separate issues from the findings file, in their own section after the result. For each one: the problem, where it is and why it matters.
   - the formatting and lint problems from the findings file, in their own section after the separate issues. For each one: the files, the check that fails, and the command that fixes it, if there is one. Do not ask to create issues for them.

When there are separate issues, ask the user which of them to create as issues, with a choice prompt if the agent has one (multi-select, one option for each separate issue, and "Create none"). Show the issue tracker. In each option, say what the problem is, where it is and what can happen because of it, so that the user can decide without the report file (see [HOW TO ASK](#how-to-ask)). Create only the issues that the user selects, as [Create the issue](#0-create-the-issue) says. Then add the new issue IDs and links to the `Separate issues` sections of the findings file and the report file. Creating these issues is not later work: it does not start the modes.

Do not say that something works when you did not run or see it.

## Later work in the same session

After `/kapa:coding` is used in a session, do all later work in the same session with this protocol, also after PROOF. The user does not need to type `/kapa:coding` again. Stop using it only when the user says so.

For each later request:

1. Start at RESEARCH. Ask only for the facts that are missing, as in MODE 1.
2. Go to INNOVATE when the request has a decision point. When the request already says exactly what to do, that is the selection. Say so and go to WORK without a question.
3. Use the same findings file, the same report file and the same issue ID. Do not write new files and do not ask for the issue ID again.
4. When WORK starts, set the status of the findings file and the outcome of the report file to `in progress`. Add a `## Later work <n>: <short title>` section to the findings file with the request, the new findings, the options and the selections. Add new facts to it while you work.
5. Do WORK and PROOF as usual. The coverage check, the test runs and the goal check cover the later work and must not break the earlier work.
6. In PROOF, update the report file: add the later work to each section, and set the outcome to `done` or `not done`. Set the status of the findings file the same way.

A question that needs no change of files, for example "why does this test fail?", does not start the modes. Answer it, and add the facts to the findings file if they are useful for the work.

## Report file

The report file is the detailed report of the work. The result report in the response is the short version of it.

Path: the same file name as the findings file, in `<output>/done/` instead of `<output>/findings/`:

- With an issue ID: `<output>/done/{yyyy-MM}/{yyyy-MM-dd}-{HHmm}-issue-{id}-{short-summary}.md`
- Without an issue ID: `<output>/done/{yyyy-MM}/{yyyy-MM-dd}-{HHmm}-{short-summary}.md`

The findings file stays in `findings/`. Each file refers to the other with a path relative to `<output>`, for example `findings/2026-12/2026-12-07-1405-issue-123-improve-ux.md`, never with an absolute path.

If PROOF runs again after more work, update the report file. Do not write a second one. Later work in the same session also updates this file (see [Later work in the same session](#later-work-in-the-same-session)).

Content:

```markdown
# <Title>: report

- Outcome: in progress | done | not done
- Issue: <id or link, or none>
- Findings: <path of the findings file, relative to <output>>

## Result

The outcome and, when the work is not done, what is missing and why.

## Goal and selections

The goal, and the selections of the user with the reason for each.

## Changes

Each changed file, with what changed and why. Include the tests that were added or changed.

## Commits

The branch, and the hash and the message of each commit, after the squash. "None" and the reason when the work was not committed.

## Test coverage of the changes

For each change in the production code, the tests that cover it. The tests that PROOF step 1 added, and the parts that have no automated test, with the reason and the proof that was used instead.

## Baseline and comparison

The test results before the change and after the change. Show which tests are new, and which tests changed their result and why.

## Evidence

For each part of the goal: the commands that were run, their results (the relevant part of the output, with exact numbers and error text) and other proof, for example the output of the program or a screenshot path.

## Facts found during the work

The facts that changed how the work was done, and how they were handled.

## Separate issues

The problems found during the work that are not part of the goal and that the work did not fix. For each one: the problem, where it is, why it matters, and the issue ID and link when an issue was created. "None" when there are none.

## Formatting and lint problems

The formatting problems and lint failures that the work did not fix, for the user to handle. For each one: the files, the check that fails, and the command that fixes it, if there is one. "None" when there are none.

## Not done or not checked

What was not done or not checked, and why.
```

## Findings file

Path:

- With an issue ID: `<output>/findings/{yyyy-MM}/{yyyy-MM-dd}-{HHmm}-issue-{id}-{short-summary}.md`
- Without an issue ID: `<output>/findings/{yyyy-MM}/{yyyy-MM-dd}-{HHmm}-{short-summary}.md`

`{HHmm}` is the current local time in 24-hour format. `{short-summary}` is a short kebab-case summary of the goal. Use the issue ID only when the user gave it in the prompt, selected or typed it as the answer at the end of INNOVATE, or when you created the issue in WORK step 0. Do not guess it, and do not use an issue that you found in RESEARCH unless the user selected it.

Content:

```markdown
# <Title>

- Status: in progress | done | not done
- Issue: <id or link, or none>
- Report: <path of the report file, relative to <output>, added in PROOF>
- Temporary folder: <absolute path, or each path when the session used more than one, or none, or deleted>

## Goal

What the user wants, and how we know that it is done.

## Findings

Facts from the research, with `file_path:line_number` references, and the answers of the user.

## Options and selections

For each decision point: the options, the one that the user selected and why.

## Baseline

The result of the pre-start check (see [PRE-START CHECK](#pre-start-check)). The commit where the work starts and the files that have uncommitted changes before the work. The tests that show the current behavior, the tests added for it, and their results before the change. The format check and lint results before the change.

## Facts found during the work

New facts, things that were different from what was expected, and how they were handled. Include why tests were written after the code, if they were.

## Separate issues

The problems found during the work that are not part of the goal. The work does not fix them (see [New issues found during the work](#new-issues-found-during-the-work)). For each one: the problem, where it is with `file_path:line_number`, how it was found, why it matters, and the issue ID and link when an issue was created.

## Commits

The branch, and the hash and the message of each commit (see [Commit the work](#6-commit-the-work)).

## Formatting and lint problems

The formatting problems and lint failures in files that the work does not change, and the ones that the work could not fix (see [Fix the formatting and lint problems](#7-fix-the-formatting-and-lint-problems)). For each one: the files, the check that fails, and the command that fixes it, if there is one.

## Evidence

The commands that were run and their results, and other proof for each part of the goal.
```

Keep the file correct while you work. It is the record of what was found and selected, so that the work can continue in a later session.

If the session continues the work of an earlier session, read its findings file first and continue from there. The `Temporary folder` line can name the folder of a different session (see [TEMPORARY FOLDER](#temporary-folder)).

## FORMAT AND LINT REQUIREMENTS

The format and lint requirements of a project are the commands that check and fix the format and the lint, or the fact that the project needs none. They depend on the tech stack and on the project. Find them once for each project, not each time that the work is done.

1. In RESEARCH, look for the requirements of the current project in the persistent memory of the agent, if it has one. If they are there, make sure that the tools still exist in the project, for example that the plugin is still in the build file. Then use them and do not ask.
2. Else find them in the project: the CI workflows (for example `.github/workflows/`), the build files, the configuration files of the tools and the documents for contributors. When CI runs format or lint checks, use the same checks. Examples for some tech stacks:
   - Scala with sbt: `.scalafmt.conf` with the `sbt-scalafmt` plugin, checked with `sbt scalafmtCheckAll` and fixed with `sbt scalafmtAll`. `.scalafix.conf` with the `sbt-scalafix` plugin, checked with `sbt "scalafixAll --check"` and fixed with `sbt scalafixAll`.
   - JavaScript or TypeScript: ESLint, checked with `npx eslint .` and fixed with `npx eslint --fix .`. Prettier, checked with `npx prettier --check .` and fixed with `npx prettier --write .`.
   - Python with Ruff: checked with `ruff check` and `ruff format --check`, and fixed with `ruff check --fix` and `ruff format`.
   - Rust: checked with `cargo fmt --check` and `cargo clippy`, and fixed with `cargo fmt`.
   A project can have more than one tech stack, for example shell scripts and Python scripts. Then the requirements can have different commands for each part, for example for each folder or each file type, and some parts can have none. Run the commands of a part only for the files of that part.
3. Ask "Which format and lint checks must the work pass?" in the prompt at the end of INNOVATE, so that the user is not stopped one more time. In the question, say where you found the checks (for example the CI workflow file) or that you found none, that the work runs the checks after the commit and fixes the failures in the changed files, and that the answer is saved in the memory of the agent so that the next work does not ask again. Show these options:
   1. the check commands and the fix commands that you found, and the files or the part of the project that each one checks. Mark it "(Recommended)".
   2. "None": the project needs no format or lint checks. Mark it "(Recommended)" when you found no tools.
   3. "Other": the user types the commands.
4. Save the answer in the persistent memory of the agent for the current project, if the agent has one, for example the auto memory of Claude Code. Save the check commands, the fix commands and the order in which to run them, or "None". Do not write it into a file of the project unless the user asks.
5. Record the requirements in the `Findings` section of the findings file.

If the user says that the requirements changed, or a command of the requirements no longer works, find them again, ask, and update the memory.

## OUTPUT FOLDER

`<skill>` is this skill's directory. `<output>` is the folder for the findings files and the report files of the current project. `findings/` and `done/` are inside it.

Choose `<output>` once per session, before the first file is written:

1. If the user's prompt names a location, use it and do not ask.
2. Else run `sh <skill>/scripts/ai-output-choices.sh` from the project folder. Do not check the folders yourself. It prints `key=value` lines:
   - `central` is the central folder, `${AI_AGENT_OUTPUT_DIR:-~/.ai}/<project key>`. The key is `<host>/<owner>/<repo>` from the Git remote, or `local/<project folder name>-<hash of the absolute project path>` when there is no remote or no Git repository. `project` is `.ai` in the project root.
   - `ask=no` means that `.ai` is a symbolic link to the central folder. Use `use` and do not ask.
   - If `central_error` is set, show it to the user. The central folder is not an option then.
3. Else ask "Where should the kapa:coding findings and report files be stored?", with a choice prompt if the agent has one. Show the options in the `order` from the script: `central`, `project` and `other` ("Other": a folder that the user types). In the question, say that the findings file records the goal, the facts and the selections, that the report file records the evidence that the work is done, and that the choice applies to the whole session. Each option shows its absolute path, and says whether the folder exists already (`central_exists`, `project_exists`). The `central` option says that the files are outside the project and cannot be committed by accident. The `project` option says that the files are in `.ai` in the project root. Mark the option named by `recommended` with "(Recommended)". When `recommended=none`, mark none. For "Other", expand a leading `~`, a relative path is relative to the current folder, and say the resulting absolute path.
4. If the user chooses `project`, tell the user how to move it to the central folder later: run `/centralize-ai-output` if that skill is installed, or run `sh <skill>/scripts/migrate-ai-output.sh findings done` from the project root (a dry run) and then the same command with `--apply`. Do not run them yourself, and do not offer the migration again.
5. When `central` is chosen, run `sh <skill>/scripts/ai-output-dir.sh` once before the first write. It creates the folder and its `.project-info`. If a sandbox blocks a write, tell the user to allow writes to that folder (`sh <skill>/scripts/ai-output-dir.sh --root` prints the central root).

Ask this question together with the selections at the end of INNOVATE, so that the user is not stopped one more time.

If the session continues the work of an earlier session, `<output>` is the folder that holds that findings file. Do not ask. Use the issue ID from that findings file, and do not ask for it again.

Choosing the folder does not change the mode.

## TEMPORARY FOLDER

`<temp>` is the folder for all temporary files and folders that you create: logs, trial scripts, downloads, test projects, commit message and issue body files, and so on. Each project and each agent session has its own `<temp>`, because two sessions can select the same file name and then overwrite the files of each other. A session that is closed and started again uses its old temporary files again.

Set `<temp>` once, before you create the first temporary file:

1. If your instructions for this session name a scratchpad directory, `<temp>` is `<scratchpad>/kapa`. `<scratchpad>` is the path in the instructions. Create the folder with `mkdir -p`. Use only a path that the instructions call the scratchpad. Do not guess it, and do not take it from an environment variable, from a folder that you find, or from the scratchpad of a different session. The subfolder keeps your files apart from the files that other skills and tools of the session put in the scratchpad.
2. Else the session has no scratchpad, and `<temp>` is the path in `temp_dir` from the [PRE-START CHECK](#pre-start-check). If the check printed `temp_error` or did not run, or if you cannot write into `temp_dir` because the check ran outside the sandbox, run `sh <skill>/scripts/temp-dir.sh --agent <agent>` from the project folder and use the path in `dir`. Do item 2 also when you cannot create `<scratchpad>/kapa`, and tell the user the error.
3. Use this path for the rest of the session, also when `TMPDIR` is different in a later command. If a message in the session says that the scratchpad is no longer available or has a new path, get `<temp>` again, and do not write into the old scratchpad. Write the path in the `Temporary folder` line of the findings file when that file exists.
4. If `temp-dir.sh` fails too, tell the user the error, and do not write temporary files in another place.

Rules:

- Never build the path from memory. Use only the path that your instructions or a script gave. `$TMPDIR/kapa` is shared by all sessions, so do not create, write or delete anything directly in it. `temp-dir.sh` closes it and the project folders in it, so listing them or creating a file in them gives `Permission denied`. That error means that the path is wrong: use `<temp>`, and do not change the mode of these folders. Inside `<temp>`, everything works as usual.
- A sandbox instruction to use `$TMPDIR` only says where writes are allowed. It does not replace `<temp>`.
- Create every temporary file and folder inside `<temp>`, not directly in `/tmp` or `$TMPDIR`, and not in the project. For a tool that selects its own temporary location, set `TMPDIR=<temp>` for that command when its files can have the same names in two sessions. The scripts of this skill make their own unique folder and delete it, so they do not need this.
- Subagents of the session can have the same `<temp>`. Give each subagent that writes files its own subfolder of `<temp>`, and put the path in its prompt.
- Do not write into the temporary folder of a different session, and do not delete it. An earlier folder of this session, from before a restart or a change of the scratchpad, is not the folder of a different session, also when its path has a different ID. You can read it when the findings file that you continue names it.
- Files that the user may want to keep, for example the findings file and the report file, go to `<output>` (see [OUTPUT FOLDER](#output-folder)). The system can delete temporary files at any time.

When the session was closed and started again, or the context was summarized, get the same `<temp>` before you write a temporary file:

- If your instructions name a scratchpad now, `<temp>` is `<scratchpad>/kapa` of this scratchpad, also when the session used a different folder before.
- Else, if you know the path of a folder from `temp-dir.sh` from the conversation, run `sh <skill>/scripts/temp-dir.sh --name <last part of the path>`. Do this also when the agent has a session ID.
- Else run the script with `--agent` again. With `source=session`, it gives the same folder. With `source=random`, the agent gives no session ID, so the folder is new.
- If `<temp>` is not the folder that the session used before, write new files only into the new `<temp>`, and read or copy the old files from the earlier folder. The conversation or the `Temporary folder` line of the findings file has its path. Keep both paths in that line.
- `existed=yes` means that the old files are still there, so you can use them. `existed=no` means that the system deleted them, or that the folder is new.

### Delete the temporary folder after the merge

Keep `<temp>` when the work is done. In PROOF, report its path. Ask whether you can delete it only after the pull request of the work is merged. This is the same for `<scratchpad>/kapa` and for a folder from `temp-dir.sh`. If this session used more than one folder, the steps below are for each of them that still exists, and you ask about all of them in one question:

1. You know that the pull request is merged when the user says so, when you merged it on the user's request, or when you see it. At the start of each later request in the session, if a temporary folder of this session still exists and you did not ask yet, check it with `gh pr view <branch> --json state,mergedAt`. When `gh` is not installed or there is no pull request, do not check, and wait until the user says that the work is merged.
2. List each folder first. Name and delete only what this session created. Ask after you finish the request of the user, not before it, with a choice prompt if the agent has one. In the question, name the merged pull request, and give the absolute path of each folder, its size and what is in it. Options: "Delete it": you delete the content of these folders, and this cannot be undone. "Keep it": you delete nothing, and the folders stay until the user or the system deletes them. Recommend "Delete it" when you need no file in them for open work, else "Keep it".
3. On "Delete it", delete only the folders that the question named, with their full paths. In a scratchpad, delete only the subfolder `kapa`, never the scratchpad itself, because other work of the session can have files there. Do not delete the folders above them, because they can have the folders of other sessions. For a folder from `temp-dir.sh`, run `find "<temp>" -mindepth 1 -delete`, which deletes the content. The empty folder stays, because the folder above it is closed. Then set the `Temporary folder` line of the findings file to `deleted`. If you need a temporary file later, get the folder again.
4. On "Keep it", do not ask again for this pull request.

Never delete a temporary folder without this answer. If the user asks you to delete it earlier, do it.
