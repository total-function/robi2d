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

### Skill for game prototyping

Create an OpenCode skill `.opencode/skills/make-game.md` that injects concise engine API reference into LLM context.

- [ ] **Skill file structure** — YAML front matter + markdown body matching OpenCode skill spec
- [ ] **Import conventions** — How to import engine from game code at various directory levels
- [ ] **Core API summary** — One-line signatures for every exported proc, organized by category
- [ ] **Scene recipe** — Minimal scene create/init/update/draw/destroy example
- [ ] **UI recipe** — Minimal UI window + widget example
- [ ] **Input recipe** — Mouse + keyboard + gamepad usage with layer system
- [ ] **Audio recipe** — Load + play + stop a sound
- [ ] **Sprite recipe** — Load texture atlas + draw animated/static sprite
- [ ] **Camera recipe** — Camera setup and usage
- [ ] **Bullet pool recipe** — Object pool usage pattern
- [ ] **Known bugs section** — Files/functions that are broken and should not be used
- [ ] **Build commands** — `make run`, `make check`, `make test`, `make fmt`

### Known bug annotations in source

Add inline `// KNOWN BUG` or `// TODO: FIX` annotations to broken functions so LLMs immediately see the issue without reading docs.

- [ ] `world_map.odin` — annotate any remaining internal gotchas (`_Tile_Layer` bounds, chunk pooling per layer)
- [x] `event.odin` — the double iteration issue is fixed: `Input_Manager` owns one event list, and `input_begin` is the single fetch point.
- [x] `ui_core.odin` — the command overflow is fixed: `_ui_push_command` returns nil, the draw is skipped, and `dropped_commands` counts it.
- [x] The Phase 5 defects are fixed, so no in-source annotations were needed. A new defect gets a regression test and a roadmap track, not a comment that outlives it.

---

## Medium priority

### API signature reference in code

- [~] **Type-annotated signatures** — The generic types say what they need (`Object_Pool` requires a `handle` field, `Scene` requires a data type). No `// Use:` example with a concrete instantiation exists yet.
- [~] **Return value documentation** — Most procs that return `(T, bool)` name the condition in the doc comment, for example "returns found = false for a stale handle". A few wrappers still just say "returns true on success".
- [~] **Allocator convention** — A proc that takes an allocator accepts it as the last parameter and documents who frees the result. `docs/engine_architecture.md` records the rule; a per-proc audit is still missing.

### Minimal game template

- [ ] **`game/_template/`** — Minimal skeleton that compiles and runs:
  - `main.odin` with init/step/shutdown lifecycle
  - Empty scene with update/draw
  - Empty UI window
  - Camera setup
  - Import paths adjusted for the template location
- [ ] **Template Makefile target** — `make new GAME=my_game` copies template and adds a Makefile target

### Test-based documentation

- [x] **Engine tests as doc**: `engine/` has 39 `*_test.odin` files: 37 hold 582 `@(test)` cases, `ui_test.odin` holds the shared UI test helpers, and `ui_api_test.odin` is the compile check. Tests use `@(test)` + `core:testing` with Given/When/Then style in `package engine`; `tests/integration/` has 12 test cases that run with a karl2d fake for the render and audio backends.
- [x] **Test naming convention**: Test procs follow `<subject>_<behavior>`; files use `<subject>_test.odin` in `package engine`.
- [x] **Compile-check only tests** — `engine/ui_api_test.odin` assigns every public UI proc to a typed field and names every public UI type, so a renamed or reshaped export fails `make test` before a test runs. Deferred and generic procs are called from an uncalled proc, which is type-checked.

### Naming consistency

- [x] **Verb prefix convention** — Spot-check is clean (`camera_world_to_screen`, `scene_manager_switch_scene_instant`, `world_map_pixel_to_tile`); the old `drid_map_position` typo is gone with `grid_map.odin`.
- [ ] **Parameter order convention** — Ensure consistent ordering: `(ctx, input, output, options)` or `(target, source, params)`
- [ ] **Boolean parameter convention** — Replace bare `bool` params with named enums or struct options (e.g. `screen_set_blend_mode(.Alpha)` instead of `screen_set_blend_mode(true)`)

### Error handling for LLM feedback

- [ ] **`@(require_results)` annotations** — Add to functions that return errors so the compiler warns on unused results, catching LLM mistakes
- [~] **Better error messages** — The engine has no bare `assert(false)`. Most public checks carry a message, but several internal stack invariants are still bare, for example `assert(ctx.clip_stack.idx > 0)`.
- [ ] **Panic-free defaults** — Where possible, return zero values + false instead of panicking on invalid input, so LLM-generated code fails gracefully

---

## Low priority

### Code generation / scaffolding tooling

- [ ] **Odin codegen script** — `tools/generate_scene.odin` that prints a scene boilerplate
- [ ] **Odin codegen script** — `tools/generate_game.odin` that creates the full game directory structure
- [ ] **Entity generator** — Generate entity boilerplate from a struct definition

### IDE / LSP improvements

- [ ] **`package.odin` files** — Ensure each directory has a `package.odin` with doc comment for LSP hover
- [x] **Odin `#config` defaults** — All 16 engine `#config` values live at the top of `engine/ui_types.odin`, each with a comment above it. There are no `#config` values outside that file.
- [ ] **Vet suppression** — Suppress known false positives from `odin check -vet -strict-style` to keep `make check` clean for LLM contributions

### LLM context optimization

- [ ] **Concise type summary** — Create a single `engine/types.odin` that re-exports all public types with minimal doc, so an LLM can read one file instead of 35
- [ ] **Concise proc summary** — Create a single `engine/procs.odin` with one-line signatures of all exported procedures
- [~] **Import map** — `docs/engine_architecture.md` groups every engine file by role, which covers the package dependencies. Per-file imports are not listed. The engine package imports only `vendor/karl2d` and the core library.

### Documentation format

- [ ] **Cross-reference links** — In doc comments, reference related functions with `See: some_other_proc`
- [ ] **`@(example)` annotations** — Add code examples in doc comments for the most common patterns (scene, sprite, input, UI)
- [ ] **ASCII art diagrams** — For complex systems (input layer model, UI command pipeline), add ASCII diagrams
