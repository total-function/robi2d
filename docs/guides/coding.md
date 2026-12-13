# Odin coding guide

Rules for the Odin code in `engine/`, `engine_runtime/`, `engine_sdl3/`, `game/`,
`tests/`, and the shell scripts in `tools/`. Follow them when you write code and
when you review it.

## 1. Scope

This guide covers Odin and shell. `vendor/` is a downloaded tree: do not edit it.
A needed karl2d change lives in `tools/patches/` and is recorded in
`docs/vendor/karl2d_changes.md`.

The local gate is:

```sh
make check
make test
make fmt
```

`make check` checks the game and the integration tests with the vet flags.
`make test` runs the unit and integration tests. `make fmt` rewrites the source
and must leave no diff. On a machine with SDL3, `make SDL3=1 check` and
`make SDL3=1 test` cover the desktop wrapper. CI is not planned.

`make check-leaks` is an optional local check. It builds a debug demo, runs it
for five seconds, sends SIGINT, and fails when the tracking allocator reports
unfreed memory. It needs a display and an audio device, so it is not part of
`make check`.

## 2. Naming

### Cases

The cases follow the Odin naming and style convention
(<https://github.com/odin-lang/examples/wiki/Naming-and-style-convention>).

| Thing | Case | Example |
|---|---|---|
| Types and enum values | `Ada_Case` | `World_Map`, `Camera_Mode.Follow` |
| Procedures and local variables | `snake_case` | `arena_alloc`, `viewport_rect` |
| Import names | `snake_case`, prefer one word | `import "core:mem"` |
| Constants | `SCREAMING_SNAKE_CASE` | `UI_MAX_TOASTS` |

### Procedure names carry the file prefix

This is the one delta from the upstream convention, which uses plain
`snake_case` for procedures.

> Every top-level procedure in a file is named `<file_prefix>_<procedure_name>`.

**`<file_prefix>` is the file name without its extension.** No list of prefixes
exists. The file name is the list.

```text
engine/world_map.odin         prefix world_map         world_map_set, world_map_get
engine/asset_cache.odin       prefix asset_cache       asset_cache_load_texture
game/game_test/physics_scene.odin
                              prefix physics_scene     physics_scene_init
```

Reason: Odin has no file-scoped namespace inside a package. The prefix gives you
one, so `world_map_get` and `asset_cache_release` can coexist in `package engine`
without reading as a family.

A `main` package's helpers may use the program-name prefix when `main.odin` has
no natural subject. For example, `tools/assetc/main.odin` uses `assetc_run`.

Use the noun that reads best when the file name is plural or a compound.
`engine/particles.odin` uses `particle_pool_*` and `particle_emitter_*`, because
`particles_pool_*` reads worse and the file is the only particle module.
`engine/raycast.odin` uses `ray_rect` and `ray_world_map`, because
`raycast_rect` is clunky. These are established names; do not rename them to
match the file.

Private helpers take a leading underscore and keep the same prefix, for example
`_ui_layout_next` in `engine/ui_layout.odin`.

This applies to top-level procedures only. Types keep `Ada_Case` and are named
for what they are. A multi-word type name is a compound noun (`World_Map`,
`Asset_Cache`, `Physics_World`): the file prefix is a procedure rule and is neither
required nor banned in a type name. Pick a name that reads without its file:
`World_Map` yes, `Map` no. Local variables and parameters keep plain
`snake_case`.

### Abbreviations

> A name is spelled out unless the short form is on the list below.

A name that is not on the list is spelled out. The list does not grow to suit a
new case, because a list that grows on demand settles nothing.

| Allowed | Means |
|---|---|
| `alloc` | allocator, allocate |
| `buf` | buffer |
| `dst` | destination |
| `err` | error |
| `idx` | index |
| `len` | length |
| `num` | number |
| `pos` | position |
| `ptr` | pointer, in `rawptr` and `uintptr` code |
| `src` | source |
| `str` | string |
| `tmp` | temporary |

Words that are not abbreviations are never restricted: `ok`, `value`, `count`,
`name`, `kind`, `size`, `rect`, `color`.

```text
wrong:  tok, elem, arg, res, cfg, spec, impl
right:  token, element, argument, result, config, specification
```

### Engine exception

`engine/` uses a small set of subsystem and graphics terms that predate this
guide. They are allowed where the type makes the meaning clear.

- The `ui_*.odin` files share one `ui_` subsystem prefix: public names use `ui_`,
  private names use `_ui_`, and types use `UI_`. For example, `ui_button` lives in
  `ui_widgets.odin` and `_ui_layout_next` lives in `ui_layout.odin`. Treating
  each file as its own prefix would rename 100 or more procedures and break the
  public API.
- `Vec2`, `Vec3`, `Vec4`, `Rect`, `Color`, `ctx` (a `^UI_Context` or a context
  parameter), `id`, and the `k2` import alias are the engine's graphics
  vocabulary. Spell them out only when a name would otherwise be ambiguous.
- `w`, `h`, `r`, `g`, `b`, and `a` are the field names of `Rect` and `Color`.
  Keep them in those types and do not copy them into unrelated names.
- `engine_sdl3/engine_sdl3.odin` uses the `sdl3_` prefix (`sdl3_init`,
  `sdl3_update`), because the package name is already `engine_sdl3`.

Do not use these short forms in new code outside the places above.

## 3. Visibility

Odin has three states. A name marks the first two with a leading underscore.

| State | Attribute | Name | Reachable from |
|---|---|---|---|
| Exported | none | `prefix_name` | any package |
| Package-private | `@(private)` | `_prefix_name` | any file in the package, tests included |
| File-private | `@(private="file")` | `_prefix_name` | the same file only |

> A name starting with `_` carries `@(private)` or `@(private="file")`. A name
> without a leading underscore carries neither.

That is the whole rule, and a reviewer can check it without reading any code.

Two notes on the spelling. `@(private)` is the same as `@(private="package")`.
And `@private`, with no parentheses, is not Odin syntax and will not compile.

Choose the narrowest state that works. If a file-private name needs a test, move
it to `@(private)`, which is a one-attribute change and never widens the exported
surface.

## 4. Returns and parameters

> Every `return` in a procedure with named results names those results. A naked
> return is forbidden.

```odin
// wrong
camera_zoom_by :: proc(camera: ^Camera, steps: f32) -> (zoom: f32) {
	zoom = camera.zoom + steps * camera.zoom_delta
	return
}

// right
camera_zoom_by :: proc(camera: ^Camera, steps: f32) -> (zoom: f32) {
	zoom = camera.zoom + steps * camera.zoom_delta
	return zoom
}
```

Reasons. The value is set far from the `return`, so the reader has to trace back.
And `defer` cannot change named results in Odin, because it runs after the values
are returned, so a `defer` that tries to fix a result silently does nothing.

A `return` in a procedure with no results is not a naked return. Early exits in
void procedures are fine.

```odin
@(private)
_arena_release_if_owned :: proc(arena: ^Arena, index: int) {
	if index < 0 {
		return
	}
	// ...
}
```

### Parameter order

> Order parameters as `(subject, inputs..., outputs..., options, allocator, loc)`.

1. **Subject or context** (`^Camera`, `^UI_Context`, `^Physics_World`, `^World_Map`):
   the state the procedure reads or mutates comes first. Draw procedures that bind
   a shared resource before the item, such as `texture_atlas_draw_tile(atlas, tile, ...)`
   or `sprite_animation_player_draw(atlas, player, ...)`, put that resource first.
2. **Required inputs** (`position`, `source`, `delta_time`, `path`): values the
   call needs every time.
3. **In-out or output pointers** (`dst`, `out`, `state: ^bool`): buffers or widget
   state that the procedure fills in place when a return value does not fit.
4. **Optional parameters and options structs** (`options := Draw_Options{}`,
   `tint: Color = COLOR_WHITE`): defaulted values and grouped options.
5. **Allocator and caller location** (`allocator := context.allocator`,
   `loc := #caller_location`): always at the end, in that order.

### Boolean parameters

> Do not use a bare `bool` parameter when an enum or options struct makes the
> call site self-explanatory.

A bare `true` or `false` at a call site hides what the flag controls:
`rect_split(rect, 0.5, .Vertical)` and `physics_soft_add_rope(&world, a, b, 8, .Pinned)`
read on one pass, while `rect_split(rect, 0.5, true)` and
`physics_soft_add_rope(&world, a, b, 8, true)` force the reader to look up the
signature.

A `bool` parameter is allowed only in two cases:

- **Single-property toggle setter**, where the procedure name already states the
  boolean property, such as `audio_sound_set_loop(&sound, true)` or
  `engine_init_options_set_vsync(&builder, true)`.
- **Two-way widget state binding**, where the widget mutates caller-owned state
  through `^bool`, such as `ui_checkbox(ctx, "Mute", &muted)` or
  `ui_toggle(ctx, "Post FX", &enabled)`.

Every other two-state choice uses a two-value enum (`Rect_Split_Direction`,
`Color_Hex_Format`, `Cursor_Visibility`, `Skeleton_Flip`, `Sprite_Animation_Loop`,
`Sprite_Animation_Switch`, `Soft_Pin_Mode`, `Rigid_Chain_Topology`) or a field on
an options struct.

## 5. Allocation

The engine uses three lifetimes. Pick one before you write an allocation.

| Lifetime | Allocator | Freed by |
|---|---|---|
| One frame | `context.temp_allocator` | the main loop after the frame |
| One scene | `Engine_State.scene_arena` | `scene_manager_switch_scene_instant` |
| Whole game | `Engine_State.gameplay_arena`, the heap, or a field in the game's shared struct | shutdown or the owner |

Rules:

> Do not store a pointer past the lifetime of its allocator. A `scene_arena`
> pointer dies on the next scene switch. A `temp_allocator` pointer dies at the
> end of the frame.

> A map or other container that grows or frees at run time lives on the heap.
> `arena_reset` invalidates it, and freeing an arena allocation is a no-op.

> Take the allocator as a parameter when a subsystem allocates. Pass
> `arena_allocator(&engine_state.scene_arena)` from the caller. Do not read
> `context.allocator` inside a subsystem.

> Engine services live in `Engine_State`. Per-scene game data lives in
> `Scene_Data`. Shared game data lives in one game-owned struct. `Scene_Manager`
> holds a `^Game_Data` pointer and passes it to every scene callback. The engine
> never reads it.

An explicit allocator is the last parameter and defaults to `context.allocator`
when the caller has no reason to choose. The doc comment says who frees the
result. A helper that returns frame data may default to `context.temp_allocator`
instead; `color_to_hex` and `shapes_rounded_rect_points` do this, so the caller
copies the result to keep it past the frame. `#caller_location` may follow the
allocator, as `engine_init` and `engine_start` show.

```odin
world_map_init(
	&world_map,
	World_Map_Config(World_Tile) {
		tile_size = 32,
		layer_count = 3,
		chunk_width = 16,
		chunk_height = 16,
		allocator = arena_allocator(&engine_state.scene_arena),
	},
)
```

Allocation failure is a recoverable error where the API has one. Do not panic.
`asset_cache` returns `Asset_Error`, `object_pool_add` returns
`runtime.Allocator_Error`, and `world_map_set` returns `false` for a rejected
position.

See `docs/guides/architecture.md` for the arena model and the frame order.

## 6. Pointers and type erasure

Use the typed pointer. `^T` says what the value points at, and the compiler
checks it. Do not reach for `rawptr` because a type is inconvenient.

`rawptr` is allowed only at these boundaries:

| Boundary | Why it is erased | Example |
|---|---|---|
| Callback context | The engine calls a game-supplied proc and does not know its type | `asset_cache` `load_data`, `world_map` `chunk_load_data` |
| Opaque handle | The owner never dereferences it through this type | `UI_Font` is `distinct uintptr` |
| Byte view | Hashing or copying raw memory | `_asset_cache_hash` |
| Buffer offset | A command stream stores a jump target as an address | `UI_Command_Jump.dst: uintptr` |

Rules:

> Prefer `^T` in fields, parameters, and returns. Use `rawptr` only when the type
> is erased at that boundary.

> Put one cast helper next to the owner of an erased value. Assert that the
> pointer is not nil, then cast once. Do not repeat the cast at every call site.

> A `rawptr` field that crosses a public API must say which type the caller must
> pass and who owns it.

> Do not store an address as `uintptr` unless you do arithmetic on it or hash it.
> Convert back to a pointer at the use site.

A new `rawptr` needs a reason in the doc comment. "It was easier" is not a
reason. If a typed pointer works, use it.

## 7. Errors and asserts

Two channels. They are not converted into each other.

| Channel | Use for | Form |
|---|---|---|
| Recoverable failure | a missing file, bad data, a full pool, an invalid position | an error return value, a `found` flag, or `false` |
| Programmer bug | a broken invariant the caller cannot cause | `assert` with a message |

> A recoverable failure never becomes an `assert`. An invariant never becomes a
> silent `false`.

Loaders return `(value, err: Asset_Error)`. Lookups return `(value, found)`. The
caller decides whether to log, retry, or show a message.

```odin
texture, err := texture_load_from_file("player.png")
if !asset_error_ok(err) {
	message_buf: [256]u8
	logger_errorf("player sprite: %s", asset_error_format(err, message_buf[:]))
}
```

Use `assert` for an invariant, for example a layer index outside the map or a
scene manager without a current scene. Add a message when the condition is not
obvious. A few internal stack-depth asserts stay bare, because the condition is
the whole message.

Do not call `panic` with a message. If the condition is an invariant, it is an
`assert`. If the type system makes the branch impossible, it is `unreachable()`.
The engine has no `unreachable()` today.

Do not leave a `TODO` comment in engine code. Open a checkbox in
`docs/plans/backlog.md` or a track in `docs/plans/roadmap.md` instead.

## 8. Numbers and units

| Data | Type | Unit |
|---|---|---|
| World position, velocity, acceleration | `f32` (`Vec2`) | world pixels, pixels per second |
| Time, frame time, fixed step | `f32` | seconds |
| Screen-space draws, mouse, and touch | `f32` (`Vec2`, `Rect`) | logical pixels |
| Framebuffer readback, screenshots, GIF capture, render texture allocation, GPU scissor | `int`, `f32` | physical pixels |
| UI layout and UI mouse coordinates | `i32` (`UI_Rect`, `UI_Vec2`) | logical pixels |
| Tile and chunk coordinates | `int` | tiles |
| Color channels | `u8` | 0 to 255 |

Rules:

> The window has one screen space for games: logical pixels. `screen_get_size`,
> raw shapes, texture, sprite, and text draws, `camera_world_to_screen`,
> `camera_screen_to_world`, `mouse_get_position`, `mouse_get_delta`,
> `touch_get_all`, and `event_get_events` all use logical pixels on the window.

> Physical pixels appear only at a real boundary: framebuffer readback,
> screenshots, GIF capture, render texture allocation, and the GPU scissor rect.
> `screen_set_scissor_rect` converts logical coordinates to physical itself.
> `screen_get_width`, `screen_get_height`, `screen_get_physical_size`, and
> `mouse_get_physical_position` stay physical. Use them only at those boundaries.

> A render texture uses its own pixel space by default. Bind a screen-sized
> target with `render_texture_set_scaled(texture, window_get_scale())` when the
> same logical camera should fill it.

> Physics runs in world pixels, not meters. The demo defines 32 pixels per meter
> and derives gravity from it. Keep compliance and spacing at the same scale. See
> `docs/guides/physics.md`.

> The fixed step is 1/60 s. Do not divide a frame time by another frame time.

## 9. Style

The style follows the Odin naming and style convention, with the gate below.

- Compile cleanly with `-vet -strict-style -vet-tabs -warnings-as-errors
  -vet-style -vet-shadowing -vet-when-shadowing -vet-cast -vet-using-param`.
- Opening brace at the end of the line.
- Prefer `val := Some_Type {` over `val: Some_Type = {`.
- Prefer type inference.
- Use initializers when possible.
- Write `val: int` and `val := 5`.
- Do not overuse `defer`.
- Tabs for indentation, spaces for alignment.

The flags do most of the work here. They catch unused variables, shadowing, and
tab misuse as build failures.

`make check` runs the set above without `-disallow-do`. `vendor/karl2d` still
uses `do`, so the flag fails on the dependency. The engine, runtime, and game
sources have no `do`, and `odinfmt` converts a new one to braces.

## 10. Formatting

`odinfmt` formats the code. It ships with `ols`
(<https://github.com/DanielGavin/ols>) and lands in `.tools/ols/` when you run
`make ols`. Its configuration is `odinfmt.json`, pinned at the repo root.

`odinfmt` has no check mode. It takes one path per call. The check is:

```sh
for dir in game engine engine_runtime engine_sdl3 tests tools; do odinfmt -path:"$dir/" -w; done
git diff --quiet
```

A non-zero exit means a file was not formatted. The command names the source
dirs on purpose. `vendor/` and `.tools/` are downloaded trees, and the build must
not rewrite them.

`make fmt` runs `odinfmt` on `game/`, `engine/`, `engine_runtime/`,
`engine_sdl3/`, `tests/`, and `tools/`. The `tools/` path holds the generator
programs, including `generate_api_index.odin`.
`make check` also runs `odin check` on `tests/integration`, so the integration
tests get the same vet flags as the game. The shell scripts in `tools/` follow
`shfmt` and `shellcheck` when those tools are installed.

`odinfmt.json` holds the defaults except for two deliberate choices:
`newline_style` is `LF`, because the repo uses Unix line endings, and
`convert_do` is `true`, which matches the style rule.

## 11. Tests

> Unit tests live beside the source, in the same package.

`engine/camera.odin` gets `engine/camera_test.odin`, both `package engine`. Tests
reach every name in the package, including `@(private)` names. They do not reach
a `@(private="file")` name declared in another file.

`tests/integration/` holds runs that need the karl2d fake. The fake shares global
state, so the integration target pins one test thread.

A test is an `@(test)` procedure taking `^testing.T`, named
`<subject>_<behavior>`, with Given-When-Then comments.

```odin
@(test)
arena_block_is_reclaimed_at_owner_exit :: proc(t: ^testing.T) {
	// Given an arena owned by a procedure
	// When the procedure returns
	// Then the arena's block is reclaimed
}
```

Test procedures use the subject as their prefix, not the test file's prefix.
Helpers and types in a test file may do the same, so the test reads as one story.

Use `testing.expect`, `expect_value`, and `expectf` for the checks. Prefer
`expect_value` when comparing one value to another, because it builds the message
for you.

Every fix lands with a regression test in the same commit. If a module needs a
window, GPU, or audio device, do not fake coverage: name the gap in
`docs/plans/backlog.md`.

The runner tracks memory by default and reports leaks and bad frees. That also
catches an allocation that escaped its lifetime.

## 12. Doc comments

> Every new exported top-level name gets a `//` doc comment. Non-obvious struct
> fields get one too.

The engine files follow this today. A few runtime and game files still have
gaps; add a comment when you touch a name there. Do not widen the gap.

The comment answers what the reader cannot see from the signature:

- the unit, when it is not obvious from the type;
- who owns a returned buffer or handle;
- what the zero value, `false`, or `nil` means;
- the valid range of an index or a value.

```odin
// camera_screen_to_world converts a point in the active target's content space
// to world coordinates. On the window that is logical pixels, the same space as
// mouse_get_position.
camera_screen_to_world :: proc(camera: Camera, screen_pos: Vec2) -> Vec2 {
```

When a change alters a documented behavior, update the comment and the doc in the
same commit. The tracking doc is `docs/plans/backlog.md`. The architecture and
frame order live in `docs/guides/architecture.md`.

## 13. Review contract

Rules come in two kinds. A reviewer's job differs for each.

**Mechanical.** A tool settles these. A reviewer runs the tool and does not argue
with the result.

- Section 3 visibility. The underscore and the attribute must agree.
- Section 9 style. The vet flags catch it.
- Section 10 formatting. `odinfmt` settles it.
- Section 11 tests. `make test` settles whether they pass.

**Judgement.** A reviewer decides these and says why.

- Section 2 names, including whether a short form is on the allowlist.
- Section 4 where a `return` is hard to read, whether parameters follow the order rule, and whether a bare `bool` should be an enum.
- Section 5 whether data has the right lifetime and allocator.
- Section 6 whether a pointer is typed and whether an erased value names its owner.
- Section 7 whether a condition is an invariant or a recoverable failure.
- Section 11 whether a test proves what it claims.
- Section 12 whether a doc comment matches the code.

When a review disagrees with a mechanical rule, the tool wins and the rule is
changed in this file, not in the review.
