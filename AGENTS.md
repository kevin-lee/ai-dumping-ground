# AGENTS

Instructions for AI agents that change this repository.

## AI output folder

Before you change one of these files, read [docs/ai-output-folder-maintenance.md](docs/ai-output-folder-maintenance.md). It records the issues, the invariants, the decisions and the rejected options. A change made without them can break them again.

- `ai-output-dir.sh`, `ai-output-choices.sh` and `migrate-ai-output.sh` in `skills/riper-5/scripts/`, `skills/kapa/skills/coding/scripts/`, `skills/pr-analysis/scripts/`, `skills/gen-motion-graphics/scripts/`, `skills/gen-doc-page/scripts/` and `skills/centralize-ai-output/scripts/`
- `video-output-choices.sh` in `skills/gen-motion-graphics/scripts/`
- all files in `skills/centralize-ai-output/`
- the parts of `skills/riper-5/SKILL.md`, `skills/kapa/skills/coding/SKILL.md`, `skills/pr-analysis/SKILL.md`, `skills/gen-motion-graphics/SKILL.md` and `skills/gen-doc-page/SKILL.md` that choose the output folder
- `scripts/skills/test-ai-output-scripts.sh` and `scripts/skills/test-ai-output-scripts-linux.sh`

Update the document in the same change when your change adds, renames or removes a script, changes an invariant or a decision, or removes a limit. When a new file uses the output folder, add it to the list above.

## Skill folders

Do not put `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` or other notes for maintainers in `skills/<name>/`. `aiskills` installs the whole skill folder, so the file goes to every user, and the paths in it do not exist there. Put them at the repository root or in `docs/`.

## Skill groups

A skill group is a folder `skills/<group>/` with `.claude-plugin/plugin.json` (its `name` is the group name) and the skills in `skills/<group>/skills/<skill>/`. `aiskills` finds the group only through this manifest.

- Set `name` in the `SKILL.md` to the skill name without the group, for example `coding`, not `kapa:coding`. Codex adds the group itself, so it would show `kapa:kapa:coding`.
- Claude Code (`/kapa:coding`) and Codex (`$kapa:coding`) show the group. Antigravity and Grok show only the skill name (`/coding`). So do not give two skills in this repository the same skill name, also not in different groups.
- Each skill in `skills/kapa/` puts the temporary files of the agent in `<scratchpad>/kapa` when the session has a scratchpad directory, and else in the folder that `scripts/temp-dir.sh` prints, one for each project and each agent session. It deletes only its own folder, never the scratchpad. A new skill in the group needs its own identical copy of `temp-dir.sh` and `ai-output-dir.sh` (`temp-dir.sh` runs it to get the project key), and a `TEMPORARY FOLDER` section in its `SKILL.md`. `pr-analysis` has the same copy of `temp-dir.sh` and runs it with `--root pr-analysis`, also when the session has a scratchpad. `bash scripts/skills/test-kapa-temp-dir.sh` checks the copies.

## Closed temporary folders

`temp-dir.sh` sets mode 100 on the folders that all sessions share: `$TMPDIR/kapa` or `$TMPDIR/pr-analysis`, and each folder down to the project folder. An agent built the shared path from memory and offered to delete it with the files of all sessions, so text in `SKILL.md` was not sufficient. Run `bash scripts/skills/test-kapa-temp-dir.sh` after a change.

- Do not use mode 500 to let agents list the folders. `rm -rf` can then list them too, and it empties the session folders.
- The project folders must be closed too. Else `rm -rf` of a folder inside the root deletes the sessions in it.
- Keep the retry in `create_in`. Sessions that start together open and close the same folders.
- `rm -rf <session folder>` cannot remove the folder itself, so `kapa:coding` empties it with `find "<temp>" -mindepth 1 -delete`. A test that deletes its work folder must run `chmod -R u+rwx` first.
