# Git Push in a Sandbox

When you work in a sandbox, Git can push to the remote but cannot write to `.git/config`. The sandbox lets Git write to the rest of the `.git` folder, so the push itself works, but it blocks writes to `.git/config`. In a Git worktree, `.git/config` belongs to the main repository, and the sandbox blocks it there too. A command that changes `.git/config` then fails with `could not lock config file .../.git/config: Operation not permitted`. Examples: `git push -u`, `git branch --set-upstream-to`, `git config` without `--global`, and `git remote add`.

1. Push without `-u`: `git push origin <branch>`. Do not use `git push -u` or `git push --set-upstream`.
2. Do not depend on the upstream setting. Name the remote and the branch in each command, for example `git push origin <branch>`, `git pull origin <branch>` and `gh pr create --head <branch>`.
3. Check the push result with `gh api repos/<owner>/<repo>/branches/<branch> -q .commit.sha`, and compare it with `git rev-parse HEAD`. Do not push again when only the config write failed. The output then has `unable to write upstream branch configuration` and the push itself worked.
4. Do not run a command outside the sandbox only to set the upstream branch. If the user needs the upstream setting, give them the command to run:
   `git branch --set-upstream-to=origin/<branch> <branch>`
5. In the report, say that the push worked and that the upstream branch is not set. Do not report it as a failed push.
