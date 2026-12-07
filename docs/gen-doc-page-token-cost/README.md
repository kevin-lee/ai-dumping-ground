# gen-doc-page: token cost with the skill compared with a new prompt every time

The skill was named `gen-doc-site` when these numbers were measured. Issue #92 renamed it to `gen-doc-page`, and `site.js` and `site.css` to `doc-page.js` and `doc-page.css`. The numbers below are for the files before the rename.

Date: 2026-12-05. Model: Claude Opus 5.5. Skill version: commit `185aa1d` (after PR #86).

## Result

With the skill, the fixed cost of the User Interface (UI) for one new page is about 9,000 input tokens (about $0.11). The agent writes only the content.

Without the skill, an agent that writes the same UI from a prompt must generate the UI code every time:

| Comparison | Saved for each new page | The skill pays for itself after |
|---|---|---|
| Lower bound: the agent writes the UI once, with no fixes | about 86,500 output tokens and 1.6M cache-read tokens, about $2.60 | about 9 to 10 pages |
| Upper bound: the agent writes the UI and fixes it until it has the quality of the skill | about 250,000 output tokens and 41M cache-read tokens, about $21 | the 2nd page |

The real saving is between these 2 bounds. A page that the agent writes in one pass usually needs some fixes, but it does not need all the work of the session that made the skill. The content costs the same with and without the skill, so this document leaves it out.

## Method

### Token cost of a character, calibrated from real sessions

The measurement does not use a tokenizer. No API key was available for `count_tokens`, and `tiktoken` counts tokens for a different model. Instead, it reads the usage numbers in the 2 Claude Code session logs that worked on this skill.

- Output: in an assistant message whose only large output is one Write call, `output_tokens` divided into the written characters. This number includes the thinking tokens, so it shows the real cost of writing the file.
- Input: the growth of the context (input + cache write + cache read) between 2 requests, around a large tool result.

| File | Characters | Output tokens | Characters for each output token |
|---|---|---|---|
| `viz.js` | 52,209 | 28,552 | 1.83 |
| `doc-page.js` | 42,061 | 19,581 | 2.15 |
| `doc-page.css` | 32,437 | 15,671 | 2.07 |
| `code.js` | 10,694 | 6,549 | 1.63 |
| `template.html` | 10,291 | 5,113 | 2.01 |
| UI total | 147,692 | 75,466 | 1.96 |

For input, code costs about 2.0 to 2.2 characters for each token, and English prose costs about 2.6. The cost numbers below use 2.1 for code and 2.6 for prose.

### Prices

From the `claude-api` skill (cached 2026-11-03), for each million tokens: input $4, output $20, cache write $5 (5-minute) or $8 (1-hour), cache read $0.20. Claude Code wrote all cache entries in these sessions with the 1-hour time-to-live.

### Sizes today

| Part | Characters | Who reads or writes it |
|---|---|---|
| `SKILL.md` | 11,202 | The agent reads it once (skill path) |
| `references/source-format.md` | 12,188 | The agent reads it once (skill path) |
| UI: `template.html`, `doc-page.css`, `doc-page.js`, `viz.js`, `code.js` | 169,619 | Only `build.mjs` reads them (skill path). The agent must write them (prompt path) |
| Example content in `assets/example/source` | 11,548 | The agent writes it on both paths |
| Built page of the test source | 216,674 | Nobody reads it into the context |

`SKILL.md` tells the agent not to read `assets/` or `scripts/build.mjs`. So the UI never goes into the context on the skill path.

## Cost for each new page

`R` is the number of requests in the session after the UI is in the context. Each request reads the whole context from the cache again. The example uses `R = 20`. The session that made the skill had 141 requests, and the session of PR #86 had about 40.

### With the skill

- Reading `SKILL.md` and `source-format.md`: (11,202 + 12,188) / 2.6 = about 9,000 input tokens.
- Cache write: 9,000 x $8 / 1M = $0.072.
- Cache reads: R x 9,000 x $0.20 / 1M = $0.036 when `R = 20`.
- Total: about $0.11.

### With a new prompt every time, lower bound

- Writing the UI: 169,619 / 1.96 = about 86,500 output tokens, $1.73.
- The written UI stays in the context: 169,619 / 2.1 = about 80,800 tokens. Cache write $0.65. Cache reads R x 80,800 x $0.20 / 1M = $0.32 when `R = 20`.
- Total: about $2.70. This does not count the prompt that describes the UI, which adds a few thousand tokens.

Saving: about $2.60 for each page. The one-time cost of the skill was $23.91 (next section), so the skill pays for itself after about 9 to 10 pages.

### With a new prompt every time, upper bound

The session that made the skill shows what a UI of this quality costs when an agent writes it from prompts and fixes it until the browser checks pass:

| Session | Requests | Output tokens | Cache write | Cache read | Cost |
|---|---|---|---|---|---|
| Made the skill (`98b834f0`) | 141 | 251,740 | 954,011 | 41,452,471 | $20.96 |
| This update, PR #86 (`17c6a9c9`) | about 40 | 41,988 | 153,118 | 4,427,621 | $2.95 |

If each new page needed the same work, each page would cost about $21. The skill then pays for itself at the 2nd page. This bound is too high in one way: the first session also wrote `SKILL.md`, the build and init scripts, the tests and the AI output folder scripts, which a hand-written page does not need.

## Costs that the numbers above do not show

- Time. The lower bound makes the agent generate about 86,500 output tokens before it writes any content. Output tokens are the slow part of a response.
- Same UI on every page. With a new prompt, each page has a different UI, different bugs and different keyboard shortcuts.
- Fixes reach every page. A fix such as PR #86 goes into `assets/` once. An old page gets it when you run `build.mjs` again. A hand-written page needs its own fix, and the agent must read parts of a 200 KB page to make it.
- Updates. With the skill, an update changes only `source/`, which is small. With a hand-written page, the agent must find and change text inside the page.

## Limits

- No session has used the skill to make a real page yet. The skill-path numbers come from file sizes and the rule in `SKILL.md`, not from a measured run.
- The characters-for-each-token ratios come from 8 output samples and 8 input samples. The output ratio includes thinking tokens, which change from run to run.
- The prices come from the cached table in the `claude-api` skill. Nobody checked the live pricing page.
- A real agent that writes a page from a prompt probably writes a smaller UI than this one. Each 10,000 characters of UI code costs about 5,100 output tokens ($0.10), plus the cache cost.

## Files

- [`scripts/calib.py`](scripts/calib.py): characters for each output token, from Write calls in a session log.
- [`scripts/calib_in.py`](scripts/calib_in.py): characters for each input token, from the growth of the context.
- [`scripts/cost.py`](scripts/cost.py): the token totals and the cost of a session log.

Run each one from this folder with the paths of the Claude Code session logs, for example `python3 scripts/cost.py ~/.claude/projects/<project>/<session>.jsonl`.
