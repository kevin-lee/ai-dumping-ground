# Rules

[install-rule.sh](../scripts/rules/install-rule.sh) installs all current rules by default, or the rules that you name with `--rule`, for example `--rule Clear-Writing,Sandbox-Rule`. `install-rule.sh --list` lists the rules. When you add or remove a rule here, change `ALL_RULES` or `OUTDATED_RULES` in the script too. See [Rule installer](../README.md#rule-installer).

* [Clear-Writing.md](Clear-Writing.md): Rules for clear writing, from Joseph M. Williams and Joseph Bizup, *Style: The Basics of Clarity and Grace*, and Zonder Labs, "Why is AI Slop so Frustrating to Read?". Install only this rule with `--rule Clear-Writing`.
* [Sandbox-Rule.md](Sandbox-Rule.md): Rules for Git push in a sandbox, where Git can push but cannot write to `.git/config`. It tells agents to push without `-u`, to name the remote and the branch in each command, and to report a push that worked as a push that worked. Install only this rule with `--rule Sandbox-Rule`.
* [RIPER-5-MODE.md](RIPER-5-MODE.md): From https://forum.cursor.com/t/i-created-an-amazing-mode-called-riper-5-mode-fixes-claude-3-7-drastically/65516

> [!CAUTION]
> This rule is outdated. `install-rule.sh` installs it only with `--rule RIPER-5-MODE`.
> 
> Please use [RIPER-5 skill](../skills/riper-5) instead.
