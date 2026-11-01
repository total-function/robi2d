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

- [x] **Done in Phase 4.1.** Every exported top-level name in the core, input, render, and UI files has a `//` doc comment, and non-obvious struct fields are documented. `odin doc engine` shows the comments. The per-file checklist is gone because the work is complete.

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
- [ ] Add annotations for the defects in `docs/roadmap.md` Phase 5 as each one is confirmed, then remove them with the fix.

---

## Medium priority

### API signature reference in code

- [ ] **Type-annotated signatures** — Where Odin's `$Type` polymorphism is used, add a comment showing the concrete instantiation pattern (e.g. `// Use: pool := object_pool_init(Bullet, allocator)`)
- [ ] **Return value documentation** — For functions that return `(T, bool)`, document what the bool means (success/failure, found/not found)
- [ ] **Allocator convention** — Document which functions take an explicit allocator vs using `context.allocator`

### Minimal game template

- [ ] **`game/_template/`** — Minimal skeleton that compiles and runs:
  - `main.odin` with init/step/shutdown lifecycle
  - Empty scene with update/draw
  - Empty UI window
  - Camera setup
  - Import paths adjusted for the template location
- [ ] **Template Makefile target** — `make new GAME=my_game` copies template and adds a Makefile target

### Test-based documentation

- [x] **Engine tests as doc**: `engine/` has 35 `*_test.odin` files with 526 test cases, using `@(test)` + `core:testing` with Given/When/Then style in `package engine`; `tests/integration/` has 12 test cases that run with a karl2d fake for the render and audio backends.
- [x] **Test naming convention**: Test procs follow `<subject>_<behavior>`; files use `<subject>_test.odin` in `package engine`.
- [ ] **Compile-check only tests** — Add tests that just verify types/API compiles, even if they don't do runtime assertions

### Naming consistency

- [x] **Verb prefix convention** — Spot-check is clean (`camera_world_to_screen`, `scene_manager_switch_scene_instant`, `world_map_pixel_to_tile`); the old `drid_map_position` typo is gone with `grid_map.odin`.
- [ ] **Parameter order convention** — Ensure consistent ordering: `(ctx, input, output, options)` or `(target, source, params)`
- [ ] **Boolean parameter convention** — Replace bare `bool` params with named enums or struct options (e.g. `screen_set_blend_mode(.Alpha)` instead of `screen_set_blend_mode(true)`)

### Error handling for LLM feedback

- [ ] **`@(require_results)` annotations** — Add to functions that return errors so the compiler warns on unused results, catching LLM mistakes
- [ ] **Better error messages** — Replace `assert(false)` with `assert(condition, "descriptive message: got %v", val)` so failures are self-explanatory
- [ ] **Panic-free defaults** — Where possible, return zero values + false instead of panicking on invalid input, so LLM-generated code fails gracefully

---

## Low priority

### Code generation / scaffolding tooling

- [ ] **Odin codegen script** — `tools/generate_scene.odin` that prints a scene boilerplate
- [ ] **Odin codegen script** — `tools/generate_game.odin` that creates the full game directory structure
- [ ] **Entity generator** — Generate entity boilerplate from a struct definition

### IDE / LSP improvements

- [ ] **`package.odin` files** — Ensure each directory has a `package.odin` with doc comment for LSP hover
- [ ] **Odin `#config` defaults** — Document all `#config` variables at the top of affected files so LSP shows them
- [ ] **Vet suppression** — Suppress known false positives from `odin check -vet -strict-style` to keep `make check` clean for LLM contributions

### LLM context optimization

- [ ] **Concise type summary** — Create a single `engine/types.odin` that re-exports all public types with minimal doc, so an LLM can read one file instead of 35
- [ ] **Concise proc summary** — Create a single `engine/procs.odin` with one-line signatures of all exported procedures
- [ ] **Import map** — Document the import graph (which files import which) so LLMs understand dependencies

### Documentation format

- [ ] **Cross-reference links** — In doc comments, reference related functions with `See: some_other_proc`
- [ ] **`@(example)` annotations** — Add code examples in doc comments for the most common patterns (scene, sprite, input, UI)
- [ ] **ASCII art diagrams** — For complex systems (input layer model, UI command pipeline), add ASCII diagrams
