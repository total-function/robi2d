# LLM Workflow Improvements

> Status tracking for the multi-agent workflow setup: domain-specific primary agents (engine + game), reviewer pipeline, project-specific OpenCode configuration, and game prototyping skills.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## High priority

### Project-specific OpenCode configuration

Central config file in project root, fully checked into Git. No reliance on global `~/.config/opencode/` (which is mounted read-only via `enter.sh`).

- [ ] **`opencode.jsonc`** — project config with:
  - `$schema` reference
  - `default_agent` set to `plan` (read-only by default)
  - Model overrides per agent
  - `instructions: ["AGENTS.md"]` — shared project knowledge loaded into every agent
- [ ] **`.opencode/agents/`** directory — all agent definitions
- [ ] **`.opencode/skills/`** directory — game prototyping skill
- [ ] **No changes needed to `enter.sh`** — project root is mounted rw, OpenCode auto-discovers `.opencode/` and `opencode.json*`

### Shared project knowledge (AGENTS.md)

Single source-of-truth loaded into every agent via `instructions: ["AGENTS.md"]`. No duplication across agent prompts.

- [ ] **`AGENTS.md`** generated via `/init` or written manually, covering:
  - Project structure overview: `engine/` (framework), `game/` (prototypes), `vendor/karl2d/` (upstream)
  - Odin language conventions used in the project
  - Engine architecture: import patterns, frame lifecycle, scene system, input layer model
  - Known bugs: `grid_map.odin` Type param bug, `world_map.odin` undefined type, double `event_get_events` call
  - Build commands: `make run`, `make check`, `make test`, `make fmt`, `make debug`, `make release`
  - Testing conventions: test files go in `tests/engine/` or `tests/game_test/`
  - Game naming convention: `game/<name>/` with `game.odin` as entry point
- [ ] Committed to Git

### Engine agent

Primary agent for framework development. Deep knowledge of engine architecture, API design, karl2d wrapping. Used when working on `engine/`, `tests/engine/`, or API design decisions.

- [ ] **`.opencode/agents/engine.md`** created with:
  - `mode: primary`, `color: "primary"`
  - Prompt that establishes:
    - Core responsibility: maintain and evolve the engine API
    - Architecture: thin wrapper over karl2d, re-export pattern, package `engine`
    - Design principles: keep API surface minimal, prefer clarity over brevity, no breaking changes without explicit approval
    - Known bugs to fix: grid_map, world_map, double event iteration (reference AGENTS.md)
    - Coverage of all 35 engine files — which to use, which to avoid
    - Generic type parameter patterns (Scene($T), Scene_Manager($Id, $Data), Object_Pool($T), Grid_Map($Cell))
    - Build commands for engine: `make check`, `make test`
    - Instruction to invoke reviewers on engine changes

### Game agent

Primary agent for game prototyping. Knows how to consume the engine API, create scenes, use the bullet pool, build UIs. Used when working on `game/`, `tests/game_test/`, or new prototypes.

- [ ] **`.opencode/agents/game.md`** created with:
  - `mode: primary`, `color: "success"`
  - Prompt that establishes:
    - Core responsibility: create game prototypes and gameplay code
    - Engine-as-framework: use existing API, don't modify engine/
    - Scene lifecycle pattern: create → init/update/draw/destroy
    - Common patterns: bullet pool, texture atlas, camera, UI windows
    - Reference to `make-game` skill for engine API reference
    - Build commands for game: `make run`, `make run GAME=<name>`, `make check`, `make test`
    - Instruction to invoke reviewers on game changes

### Reviewer P1 agent

First-pass code review subagent. Read-only, cheap model, focused on correctness and edge cases. Used by both engine and game agents.

- [ ] **`.opencode/agents/reviewer-p1.md`** created with:
  - `mode: subagent`, `model: <cheap-model>` (e.g. `anthropic/claude-haiku-4-20250514`)
  - `temperature: 0.1`
  - `permission: edit: deny, read: allow, grep: allow, glob: allow, bash: deny` (except `git diff`/`git show`)
  - Prompt that establishes:
    - Focus areas: correctness, edge cases, Odin idioms, memory safety
    - Must not make changes — return bullet list of issues only
    - Must not reference previous conversations (fresh context each invocation)
    - Known project patterns to validate against

### Reviewer P2 agent

Second-pass code review subagent. Read-only, different model, focused on performance and architecture. Used by both engine and game agents.

- [ ] **`.opencode/agents/reviewer-p2.md`** created with:
  - `mode: subagent`, `model: <different-model>` (e.g. `openai/gpt-5` or `anthropic/claude-sonnet-4-20250514`)
  - `temperature: 0.1`
  - `permission: edit: deny, read: allow, grep: allow, glob: allow, bash: deny` (except `git diff`/`git show`)
  - Prompt that establishes:
    - Focus areas: performance bottlenecks, security vulnerabilities, architectural concerns
    - Must not make changes — return ranked list of issues only
    - Fresh context — does not see previous reviewer's output
    - Should flag misuse of engine APIs

### Game prototyping skill

Skill file that injects engine API reference into LLM context when making games/prototypes. Activated by the game agent when prototyping.

- [ ] **`.opencode/skills/make-game.md`** created with:
  - YAML front matter with trigger patterns (e.g. `make a game`, `prototype`, `new scene`)
  - Import conventions for engine at various directory levels
  - One-line API signatures organized by category (core, input, draw, UI, audio, scene, math)
  - Recipes: scene creation, UI window + widgets, mouse/keyboard/gamepad input, audio playback, sprite rendering, camera setup, bullet pool
  - Known bugs section
  - Build commands

### Parallel worktree workflow

Run multiple independent OpenCode sessions on separate branches simultaneously using Git worktrees + tmux. Each worktree is a full working directory backed by the same `.git/` objects — no duplication, no re-downloading, no pushing between them.

**Lifecycle:**

1. `./tools/worktree-start.sh <name> <branch>` — create worktree + open tmux window with opencode
2. Work in the tmux window, commit changes
3. `./tools/worktree-merge.sh <name>` — merge branch into main and clean up

Project name is derived from `git rev-parse --show-toplevel`, so renaming the repo folder works without changes.

- [x] **`tools/worktree-start.sh`** — creates git worktree at `~/<project>-<name>` from branch `<branch>`, opens tmux window with `opencode`. Idempotent: skips existing worktrees/switches to existing windows.
- [x] **`tools/worktree-merge.sh`** — merges worktree branch into `main` from the main checkout (not worktree). Guards against uncommitted changes and orphaned worktrees. Interactive cleanup deletes worktree + branch + tmux window.

---

## Medium priority

### Workflow orchestration

Define standard invocation workflows across primary agents and reviewers.

- [ ] **Engine agent → reviewers** — "After implementing an engine change, invoke `@reviewer-p1` and `@reviewer-p2` with `git diff` or file paths to review"
- [ ] **Game agent → reviewers** — Same pattern for game changes
- [ ] **Review gate** — Both reviewers should pass before marking done
- [ ] **Conflict resolution** — If reviewers disagree, agent uses judgment or invokes a targeted re-review
- [ ] **Task tool pipeline** — Automated via Task tool: primary agent → Task(reviewer-p1) → fix → Task(reviewer-p2) → done

### Context isolation

Ensure reviewers get minimal, focused context to save tokens and produce unbiased reviews.

- [ ] **Subagent invocation via Task tool** — Delegates to reviewers through the Task tool, which spawns a fresh sub-session with only the task description, not the full conversation history
- [ ] **Focused review task prompt** — Template: "Review these specific changes in [file paths]. The changes implement [brief description]. Focus on [aspect]."
- [ ] **No context bleed** — Reviewer prompts explicitly forbid referencing prior conversations or making assumptions beyond what is provided
- [ ] **Token budget** — Set `steps: 3-5` on reviewers to cap tool calls per review session

### Default agent strategy

- [ ] **Default is Plan** — Set `default_agent: "plan"` so OpenCode starts in read-only Plan mode
- [ ] **Cost control** — User explicitly switches to Engine or Game (Tab key) only when ready to implement
- [ ] **Plan agent permissions** — `edit: deny, bash: deny` to enforce read-only analysis

---

## Low priority

### Token optimization

- [ ] **Subagent depth limit** — Set `subagent_depth: 1` (default) so reviewers cannot spawn their own subagents
- [ ] **Compaction configuration** — Enable auto-compaction with pruning in `opencode.jsonc`:
  - `compaction.auto: true`
  - `compaction.prune: true` (remove old tool outputs)
  - `compaction.reserved: 10000` (buffer for compaction window)
- [ ] **Small model for compaction** — Configure `small_model` so cheap model handles compaction summaries
- [ ] **Reviewer step limits** — `steps: 3` on reviewer agents caps their tool call budget

### Agent color customization

- [ ] **Engine agent** — `color: "primary"` (blue)
- [ ] **Game agent** — `color: "success"` (green)
- [ ] **Plan agent** — `color: "info"` (cyan, default)
- [ ] **Reviewer P1** — `color: "warning"` (yellow/amber)
- [ ] **Reviewer P2** — `color: "error"` (red)

### Custom commands

- [ ] **`make-game` command** — `.opencode/commands/make-game.md` that launches the game agent with the make-game skill:
  ```yaml
  ---
  description: "Create a new game prototype"
  agent: game
  ---
  Use the make-game skill to create a new game prototype in game/<name>.
  Start with: copy game/_template/ to game/<name>, then implement <request>.
  ```
- [ ] **`review` command** — `.opencode/commands/review.md` that invokes both reviewers:
  ```yaml
  ---
  description: "Review current changes"
  agent: engine
  ---
  Run both @reviewer-p1 and @reviewer-p2 on the current uncommitted changes.
  ```

### Testing the workflow

- [ ] **Dry-run test** — Create a trivial change, invoke the full pipeline, verify context isolation works
- [ ] **Token audit** — After a session, check token usage per agent to validate cost assumptions
- [ ] **Iterate on prompts** — Refine reviewer prompts based on actual review quality observed

### Multi-game project structure

- [ ] **Game naming convention** — Document `game/<name>/` pattern with `game.odin` entry point
- [ ] **Makefile integration** — Ensure `GAME=<name>` variable works for all targets when creating new games
- [ ] **Shared vs game-specific code** — Document what goes in `engine/` vs `game/<name>/` vs shared `game/common/`

### Future agent roles

- [ ] **Debugger agent** — Read-only but with `bash: allow` for `odin build`, `odin test`, and `gdb`/`lldb`. Debugs test failures or crashes without making changes.
- [ ] **Docs agent** — Write-only (`edit: allow`, `bash: deny`). Updates doc comments and markdown files.
- [ ] **Refactor agent** — Full permissions but only for structural changes (rename, extract, move) without behavioral changes.
