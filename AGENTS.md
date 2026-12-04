# Robi2D

Read `docs/start_here.md` first. It names the gate, the frame loop, and where
state lives.

## Before you call a task done

1. Run `make gate`. It runs `make check`, `make check-fmt`, `make test`,
   `make test-game`, `make check-assets`, `make check-tracks`,
   `make check-dist`, and `make check-game`.
2. Run `make test-game GAME=<game>` when you touched a game package.
3. Run `make check-dist` when you touched `game/_template`, the `robi2d`
   collection, or the archive scripts.
4. Run `make check-assets` and `make check-assets-repro` when you touched the
   asset pack or its generator.
5. Run `make play SCENARIO=<name>` when you touched an example scene. Scenarios
   live in `game/examples/scenarios/`.
6. Run `make api-index` after a public engine API change.
7. Do not edit `vendor/karl2d/` directly. Put a needed change in
   `tools/patches/`, record it in `docs/vendor/karl2d_changes.md`, and apply it
   with `tools/sync_vendor.sh`.

Coding rules are in `docs/guides/coding.md`. Testing is in
`docs/guides/testing.md`.

## Merging pull requests

Use squash merge only. The pull request title becomes the commit subject, so
write it in the repo style. GitHub appends the pull request number, for example
`engine: add X (#42)`.

Merge with `gh pr merge <n> --squash --delete-branch`. Do not use rebase merge
or a merge commit. Rebase merge drops the pull request number and the signature.
A merge commit keeps both but makes the history non-linear, and this repo keeps
it linear.

## Writing style

Use simple English in chat replies, documentation, commit messages, and code comments. Format text so a reader understands it on one read.

## Language

- Keep sentences short. Aim for 20 words or fewer; split long sentences.
- Prefer common words. Define a technical term in a few words at first use, for example "idempotent (safe to run twice)".
- Use active voice and simple tenses. Name the actor: "You run the migration."
- One idea per sentence, one topic per paragraph.
- One word, one meaning, per text. Pick one of check, verify, confirm, validate and reuse it.
- State facts. Cut words that add no fact: simply, seamlessly, robust, powerful, comprehensive, leverage, crucial, in order to, it is worth noting.
- Do not use em-dashes. Use a comma, a colon, or two sentences.
- Do not use "not just X, it is Y" or decorative triplets.
- Name what the reader needs before the action: the host, the flag, the prior step.
- For steps, put the condition before the command: "If the build fails, read the log."

## Formatting

Formatting helps the reader. Use it.

- Use headings, bullet lists, numbered steps, tables, and bold key terms when they make the text easier to scan.
- Match the structure to the content: steps as numbered lists, options as bullets, comparisons as tables.
- Keep code, commands, identifiers, file paths, and quoted errors exact.
- Start answers with the result; add detail after.
- Default to a short reply. Add length only when the task needs it.
- Do not add filler sections such as "Conclusion" or "Summary" unless asked.

## Research how others solve it

Look up how other projects solve the problem before you propose options. Do this when the problem has known patterns. Always do this when the user asks.

- Find two or three real examples: other projects, libraries, or official docs.
- Say where each pattern comes from and what problem it solves.
- Read this codebase first. Research adds evidence. It does not pick the option.
- Weight a pattern by how close its problem is to yours. Popularity is not a fit.
- Adapt the pattern to this codebase. State what you changed and why.
- Say when a common pattern does not fit here. Give the reason.
- Name a source when it drives the recommendation, or when the user asks.

## Context first

Give the reader the background before the detail. Do not assume the reader knows the topic or the options.

- Name the decision and why it matters before any list, table, or step.
- Explain each option in plain words: what it is, how it works, and when it fits.
- Keep context to a few sentences. Add more only when the reader cannot decide without it. Then give the detail, table, or steps.

## Comparing options

When the user must choose, give the context, compare the options, then ask the question.

- List every option before the table: **name**: one line on what it does.
- Use a table: one row per property that differs, one column per option.
- State what each option rules out, and what a later change costs.
- Add one short example after the table when possible.
- End with your recommendation and one reason.
- Ask the question after the comparison.
