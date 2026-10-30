# LLM Workflow — Stripped Down

> Status tracking for a minimal OpenCode workflow: one primary agent sharing project knowledge, one read-only reviewer subagent, a prototyping skill, and a read-only default mode.


## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Keep (do this)

### Project configuration

Central config in project root, fully checked into Git. No reliance on global `~/.config/opencode/` (mounted read-only via `enter.sh`).

- [ ] **`opencode.jsonc`** — project config with:
  - `$schema` reference
  - `default_agent: "plan"` (read-only by default)
  - `instructions: ["AGENTS.md"]` — shared project knowledge loaded into every agent
  - Model override for the reviewer subagent (cheap model)
- [ ] **`.opencode/agents/reviewer.md`** — single read-only review subagent:
  - `mode: subagent`, `model: <cheap-model>` (e.g. `anthropic/claude-haiku-4-20250514`), `temperature: 0.1`
  - `permission: edit: deny, read: allow, grep: allow, glob: allow, bash: deny` (except `git diff`/`git show`)
  - Prompt: correctness, edge cases, Odin idioms, and engine-API misuse. Returns a ranked bullet list only. No changes. Fresh context — must not reference prior conversations.
- [ ] **`.opencode/skills/make-game.md`** — game prototyping skill:
  - YAML front matter with trigger patterns (`make a game`, `prototype`, `new scene`)
  - Import conventions for engine at various directory levels
  - One-line API signatures by category (core, input, draw, UI, audio, scene, math)
  - Recipes: scene, UI window + widgets, mouse/keyboard/gamepad, audio, sprite, camera, bullet pool
  - Known bugs + build commands
- [ ] **No changes to `enter.sh`** — project root is mounted rw, OpenCode auto-discovers `.opencode/` and `opencode.json*`

### Shared project knowledge (AGENTS.md)

Single source-of-truth loaded into every agent. No duplication across prompts.

- [ ] **`AGENTS.md`** covering:
  - Project structure: `engine/` (framework), `game/` (prototypes), `vendor/karl2d/` (upstream)
  - Odin language conventions used in the project
  - Engine architecture: import patterns, frame lifecycle, scene system, input layer model
  - Known bugs: `grid_map.odin` Type param bug, `world_map.odin` undefined type
  - Build commands: `make run`, `make check`, `make test`, `make fmt`, `make debug`, `make release`
  - Testing conventions: unit tests live beside the source in `engine/*_test.odin`; k2_fake-backed integration tests live in `tests/integration/` (single-threaded, `make test-integration`)
  - Game naming: `game/<name>/` with `game.odin` as entry point
- [ ] Committed to Git

### Parallel worktree workflow

Run independent OpenCode sessions on separate branches via Git worktrees + tmux. No duplication, no re-downloading, no pushing between them. Works as-is — keep it.

- [x] **`tools/worktree-start.sh`** — creates git worktree at `~/<project>-<name>` from branch `<branch>`, opens tmux window with `opencode`. Idempotent.
- [x] **`tools/worktree-merge.sh`** — merges worktree branch into `main` from the main checkout. Guards against uncommitted changes/orphaned worktrees. Interactive cleanup.

---

## Usage (keep it light)

- **Default is Plan.** OpenCode starts read-only. Switch to a primary agent (Tab) only when ready to implement.
- **Review gate for non-trivial changes.** After implementing, invoke `@reviewer` with `git diff` or file paths. Do not split into P1/P2 passes or multiple models — add that only if one reviewer actually misses real issues.
- **Prototyping.** Invoke the `make-game` skill when creating a new `game/<name>/`. Start by copying `game/_template/`, then implement.
