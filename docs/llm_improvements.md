# LLM Improvements

> Status tracking for improvements to make the engine more LLM-friendly for small game and prototype creation.
> Open defects and their fix order are in `docs/roadmap.md`.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## High priority

### Doc comments on all engine exports

- [x] **Core, input, render, and UI files.** Every exported top-level name in those files has a `//` doc comment, and non-obvious struct fields are documented. `odin doc engine` shows the comments.
- [ ] **Gameplay and support files** — `xpbd.odin`, `particles.odin`, `animation.odin`, `collision.odin`, `raycast.odin`, `pathfinding.odin`, `world_map.odin`, `world_map_render.odin`, `world_map_asset.odin`, `sprite_animation.odin`, `sprite_animation_state_machine.odin`, `shapes.odin`, `rect.odin`, `color.odin`, `vec.odin`, `arena.odin`, `asset.odin`, `asset_cache.odin`, and `audio_*.odin` still have exported names without a comment. Add them as those files change.

### Package-level architecture doc

- [x] **Done in Phase 4.1.** `docs/engine_architecture.md` covers the frame order, module graph, arena rules, input layers, and fixed step. The shared `AGENTS.md` holds the writing style.

### Agent-facing docs

An agent needs fast, accurate answers from the repo. Do not add an OpenCode
skill that copies the API into `.opencode/skills/`: the copy drifts from the
code and hides stale advice. Keep one source and generate the index from it.

- [x] **Generated API index** — `docs/api_index.md` comes from
  `tools/generate_api_index.odin`. It groups procs by task and shows one-line
  signatures with a short intent. `make api-index` writes it and `make check`
  fails when it is stale.
- [x] **Task recipes** — `docs/recipes/` has a short file for scene, sprite, UI
  panel, input action, asset load, physics body, and save file. Each recipe
  points at a compiled test or the demo.
- [x] **Start-here guide** — `docs/start_here.md` covers the gate commands, the
  scene lifecycle, the engine state and game state split, and the first
  example. The minimal game template is the first runnable example.
- [x] **Cross-references and examples** — The main entry procs link to the
  recipes and show a short `Example:` line in the doc comment. This uses a
  plain comment convention; Odin has no example attribute.
- [x] **Rejected: skill file** — `.opencode/skills/make-game.md` would duplicate
  the API index and the recipes. The repo is the source.

### Known bug annotations in source (rejected)

A new defect gets a regression test and a roadmap track, not a `// KNOWN BUG`
comment. The comment outlives the fix and teaches an LLM stale behavior.

- [x] `event.odin` — the double iteration issue is fixed: `Input_Manager` owns one event list, and `input_begin` is the single fetch point.
- [x] `ui_core.odin` — the command overflow is fixed: `_ui_push_command` returns nil, the draw is skipped, and `dropped_commands` counts it.
- [x] `world_map.odin` — no annotation needed. The internal gotchas are covered by `engine/world_map_test.odin`.
- [x] The Phase 5 defects are fixed. A new defect gets a test and a track, not an annotation.

---

## Medium priority

### API signature reference in code

- [~] **Type-annotated signatures** — The generic types say what they need (`Object_Pool` requires a `handle` field, `Scene` requires a data type). No `// Use:` example with a concrete instantiation exists yet.
- [~] **Return value documentation** — Most procs that return `(T, bool)` name the condition in the doc comment, for example "returns found = false for a stale handle". A few wrappers still just say "returns true on success".
- [~] **Allocator convention** — A proc that takes an allocator accepts it as the last parameter and documents who frees the result. `docs/engine_architecture.md` records the rule; a per-proc audit is still missing.

### Minimal game template

- [x] **`game/_template/`** — Minimal skeleton that compiles and runs:
  - `main.odin` with init/step/shutdown lifecycle
  - Empty scene with update/draw
  - Empty UI window
  - Camera setup
  - Import paths adjusted for the template location
- [x] **Template Makefile target** — `make new GAME=my_game` copies the
  template. `make run GAME=my_game` builds and runs the copy. `make check`
  also checks that the template still compiles.

### Test-based documentation

- [x] **Engine tests as doc**: `engine/` has 50 `*_test.odin` files: 48 hold 669 `@(test)` cases (668 compile on Linux), `ui_test.odin` holds the shared UI test helpers, and `ui_api_test.odin` is the compile check. Tests use `@(test)` + `core:testing` with Given/When/Then style in `package engine`; `tests/integration/` has 23 test cases that run with a karl2d fake for the render and audio backends.
- [x] **Test naming convention**: Test procs follow `<subject>_<behavior>`; files use `<subject>_test.odin` in `package engine`.
- [x] **Compile-check only tests** — `engine/ui_api_test.odin` assigns every public UI proc to a typed field and names every public UI type, so a renamed or reshaped export fails `make test` before a test runs. Deferred and generic procs are called from an uncalled proc, which is type-checked.

### Naming consistency

- [x] **Verb prefix convention** — Spot-check is clean (`camera_world_to_screen`, `scene_manager_switch_scene_instant`, `world_map_pixel_to_tile`); the old `drid_map_position` typo is gone with `grid_map.odin`.
- [ ] **Parameter order convention** — Ensure consistent ordering: `(ctx, input, output, options)` or `(target, source, params)`
- [ ] **Boolean parameter convention** — Replace bare `bool` params with named enums or struct options (e.g. `screen_set_blend_mode(.Alpha)` instead of `screen_set_blend_mode(true)`)

### Error handling for LLM feedback

- [x] **`@(require_results)` annotations** — Every proc in `engine/` that returns an error or an error with a value carries `@(require_results)`. `engine_sdl3/` has no error-returning proc. Call sites in `engine/`, `game/game_test/`, and the tests now handle or explicitly discard the result, so the compiler catches an ignored error.
- [x] **Better error messages** — The engine has no bare `assert(false)`. Every runtime `assert` names its invariant, except the two generic stack-depth checks in `_ui_push` and `_ui_pop`, where the condition is the whole message.
- [ ] **Panic-free defaults** — Where possible, return zero values + false instead of panicking on invalid input, so LLM-generated code fails gracefully

---

## Low priority

### Code generation / scaffolding tooling

- [x] **API index generator** — `tools/generate_api_index.odin`, used by
  `make api-index`. It parses the engine package and writes
  `docs/api_index.md`.
- [ ] **Odin codegen script** — `tools/generate_scene.odin` that prints a scene boilerplate
- [ ] **Odin codegen script** — `tools/generate_game.odin` that creates the full game directory structure
- [ ] **Entity generator** — Generate entity boilerplate from a struct definition

### IDE / LSP improvements

- [ ] **`package.odin` files** — Ensure each directory has a `package.odin` with doc comment for LSP hover
- [x] **Odin `#config` defaults** — All 16 engine `#config` values live at the top of `engine/ui_types.odin`, each with a comment above it. There are no `#config` values outside that file.
- [ ] **Vet suppression** — Suppress known false positives from `odin check -vet -strict-style` to keep `make check` clean for LLM contributions

### LLM context optimization

- [x] **Generated API index in the docs** — `docs/api_index.md` replaces a second `engine/types.odin` or `engine/procs.odin`. The index stays in `docs/`, so it cannot conflict with the engine package.
- [~] **Import map** — `docs/engine_architecture.md` groups every engine file by role, which covers the package dependencies. Per-file imports are not listed. The engine package imports only `vendor/karl2d` and the core library.

### Documentation format

- [x] **Cross-reference links** — The main entry procs name their recipe with `See docs/recipes/<name>.md`.
- [x] **Examples in doc comments** — The scene, sprite, UI window, and input bind comments carry a short `Example:` line. This is a plain comment convention, not a compiler attribute.
- [ ] **ASCII art diagrams** — For complex systems (input layer model, UI command pipeline), add ASCII diagrams
