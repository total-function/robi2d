# LLM Improvements

> Status tracking for improvements to make the engine more LLM-friendly for small game and prototype creation.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## High priority

### Doc comments on all engine exports

Zero doc comments exist across all 35 engine files. An LLM must read raw source to infer intent, parameters, and return types for every function. Adding concise `//` doc comments on every exported proc dramatically reduces context needed.

- [ ] **`engine.odin`** — doc comments on `engine_init`, `engine_update`, `engine_shutdown`, `get_frame_time`, `get_time`
- [ ] **`window.odin`** — doc comments on `Window`, `Window_Mode`, `window_init`, `window_update`, `window_set_position`, `window_set_mode`
- [ ] **`screen.odin`** — doc comments on `Screen`, `screen_init`, `screen_clear`, `screen_present`, `screen_set_scissor_rect`, `screen_set_blend_mode`, screen size helpers
- [ ] **`camera.odin`** — doc comments on `Camera`, `camera_init`, `camera_update`, `screen_to_world`, `world_to_screen`, `is_visible`
- [ ] **`vec.odin`** — doc comments on `Vec2`, `Vec3`, `Vec4`, `vec_rotate`
- [ ] **`rect.odin`** — doc comments on `Rect`, overlap/collision/intersect helpers, cut/shrink/expand
- [ ] **`color.odin`** — doc comments on `Color` and all color constants
- [ ] **`texture.odin`** — doc comments on create/load/destroy/draw/update
- [ ] **`texture_atlas.odin`** — doc comments on atlas load/draw/animation
- [ ] **`shader.odin`** — doc comments on load/destroy/set/set_constant
- [ ] **`render_texture.odin`** — doc comments on create/destroy/set
- [ ] **`text.odin`** — doc comments on font load/destroy/measure/draw
- [ ] **`shapes.odin`** — doc comments on all shape draw functions
- [ ] **`audio_buffer.odin`** — doc comments on load/destroy
- [ ] **`audio_sound.odin`** — doc comments on load/create/play/stop/volume/pan/pitch/loop
- [ ] **`audio_stream.odin`** — doc comments on load/destroy/update/play/stop/pause/volume/pan/pitch/loop
- [ ] **`input_manager.odin`** — doc comments on `Input_Layer`, `Input_Peripheral_Event`, init/begin/query/consume
- [ ] **`mouse.odin`** — doc comments on all mouse query functions
- [ ] **`keyboard.odin`** — doc comments on all keyboard query functions
- [ ] **`gamepad.odin`** — doc comments on all gamepad query functions
- [ ] **`event.odin`** — doc comments on `event_get_events` and all event types
- [ ] **`cursor.odin`** — doc comments on `cursor_set_visible`
- [ ] **`object_pool.odin`** — doc comments on generic `Object_Pool(T)` init/add/remove/get/len/valid/iterate
- [ ] **`grid_map.odin`** — doc comments on generic `Grid_Map(Cell)` init/add/delete/get/calculate_index (include known bug notes)
- [ ] **`world_map.odin`** — doc comments on `World_Map`, `World_Map_Chunk` (include known bug notes)
- [ ] **`scene.odin`** — doc comments on `Scene(Scene_Data)` struct and init/update/draw/destroy proc type signatures
- [ ] **`scene_manager.odin`** — doc comments on `Scene_Manager(Scene_Id, Scene_Data)` init/add/switch/update/draw
- [ ] **`game_state.odin`** — doc comments on `Game_State` and `game_state_update`
- [ ] **`logger.odin`** — doc comments on all log level functions
- [ ] **`ui_types.odin`** — doc comments on all UI type definitions
- [ ] **`ui_core.odin`** — doc comments on core engine lifecycle, themes, command types
- [ ] **`ui_engine.odin`** — doc comments on `UI` struct, init/begin/end/set_theme/render
- [ ] **`ui_layout.odin`** — doc comments on all layout functions
- [ ] **`ui_containers.odin`** — doc comments on all container functions
- [ ] **`ui_widgets.odin`** — doc comments on all widget functions

### Package-level architecture doc

- [ ] Add `engine/package.md` or package-level `///` doc explaining:
  - Module relationships and dependency graph
  - How subsystems communicate (e.g. input_manager feeds ui_engine via events)
  - The frame lifecycle (update order: events → input → camera → UI → scene → draw → present)
  - How generic types (`Scene`, `Scene_Manager`, `Object_Pool`, `Grid_Map`) are parameterized
  - The input layer system and event consumption pattern
  - Known bugs / files to avoid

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

- [ ] `grid_map.odin` — annotate `Entity` → `Cell` bug, missing position arg in add/delete/get
- [ ] `world_map.odin` — annotate undefined `Size_In_Chunk` type
- [ ] `event.odin` — annotate double iteration issue
- [ ] `ui_core.odin` — annotate command overflow (release build silent corruption)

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

- [x] **Engine tests as doc** — `tests/unit/` has 7 files (`test_camera`, `test_debug`, `test_input`, `test_object_pool`, `test_scene_manager`, `test_texture_atlas`, `test_ui_engine`) using `@(test)` + `core:testing` with Given/When/Then style (`import under_test "../../engine"`); integration tests in `tests/integration/` run against a karl2d fake
- [~] **Test naming convention** — Test procs follow `test_<subsystem>_<feature>_when_<cond>`; file names are still single-segment `test_<subsystem>.odin`
- [ ] **Compile-check only tests** — Add tests that just verify types/API compiles, even if they don't do runtime assertions

### Naming consistency

- [~] **Verb prefix convention** — Spot-check is clean (`camera_world_to_screen`, `scene_manager_switch_scene_instant`, `grid_map_pixel_position_to_grid_position`); one straggler typo remains: `grid_map.odin:28` parameter `drid_map_position` (missing 'g')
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
- [ ] **Vet suppression** — Suppress known false positives from `odin check -vet -strict-style` to keep CI green for LLM contributions

### LLM context optimization

- [ ] **Concise type summary** — Create a single `engine/types.odin` that re-exports all public types with minimal doc, so an LLM can read one file instead of 35
- [ ] **Concise proc summary** — Create a single `engine/procs.odin` with one-line signatures of all exported procedures
- [ ] **Import map** — Document the import graph (which files import which) so LLMs understand dependencies

### Documentation format

- [ ] **Cross-reference links** — In doc comments, reference related functions with `See: some_other_proc`
- [ ] **`@(example)` annotations** — Add code examples in doc comments for the most common patterns (scene, sprite, input, UI)
- [ ] **ASCII art diagrams** — For complex systems (input layer model, UI command pipeline), add ASCII diagrams
