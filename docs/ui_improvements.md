# UI Improvements

> Status tracking for planned UI system enhancements.
> Open defects and their fix order are in `docs/roadmap.md`.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Completed

- [x] **Progress bar** — `ui_progressbar(ctx, current, max, overlay)`. Non-interactive filled bar. Background uses `SURFACE`, fill uses `ACCENT`.
- [x] **Color role system** — Replaced `UI_Color_Type` with `UI_Color_Role` (semantic roles: `ACCENT`, `SURFACE`, `ERROR`, `ON_SURFACE`, etc.). Enables clean theme swapping via `ctx.style.roles = THEME`.
- [x] **Toggle button** — `ui_toggle(ctx, label, &state, options) -> UI_Result_Set`. Pressed/unpressed state button. When on: fill rect with `ACCENT` before drawing frame. When off: normal `SURFACE` frame. Used for settings toggles (fullscreen, mute, show hitboxes).
- [x] **Radio button** — `ui_radio(ctx, label, &enum_value, option, options) -> UI_Result_Set`. Mutually exclusive options within an enum group. Uses polymorphic `$E` for type safety. Square indicator with `.SURFACE` frame, filled with `ON_SURFACE` when selected. Only flips on click if `selected^ != value`. Example in `test_ui.odin` Settings window.
- [x] **Toast / notification** — `ui_toast(ctx, text, icon, duration_frames)` draws an overlay message with auto-dismiss. Lifetime tracked via `ctx.toasts: [dynamic]UI_Toast`. Positioned at top-center by default. Icons supported.
- [x] **`ui_hud_window`** — `ui_hud_window(ctx, id, rect) -> UI_Result_Set`. Wrapper around `ui_window` with `.NO_TITLE, .NO_RESIZE, .NO_SCROLL, .AUTO_SIZE` by default. Optional `opts: UI_Window_Opts` vararg for overrides. Defined in `ui_containers.odin`.
- [x] **Grid layout** — `ui_layout_grid(ctx, columns, item_size, spacing)`. Arranges children in a fixed-column grid. Each cell gets an auto-incrementing ID. Calls `_ui_push_layout` internally; returns index on click. Defined in `ui_layout.odin`.
- [x] **ListBox** — `ui_listbox(ctx, items: []string, selected: ^int, item_height: i32)`. Scrollable list with single selection. Manages internal scroll; `SURFACE` bg rows, `SELECTION` highlight; click + keyboard nav. Defined in `ui_widgets.odin`.
- [x] **Modal dialog** — `ui_modal(ctx, title, message, buttons: []string) -> int`. Defined in `ui_containers.odin`. It draws a dim layer, blocks hover, focus, and submit for every other root, clears focus when it opens, and lays its buttons in one row. `.NO_CLOSE` is forced, so the dialog closes through a button result. Covered by `ui_modal_blocks_a_control_in_another_root` in `ui_widgets_test.odin`.
- [x] **Named theme constants** — `DARK_THEME` and `LIGHT_THEME` package-level `UI_Style` constants. Usage: `ui_set_theme(ui, LIGHT_THEME)`. Defined in `ui_core.odin`.
- [x] **Dropdown / ComboBox** — `ui_dropdown(ctx, items: []string, selected: ^int, label: string)`. Button-like display of current selection; click opens popup with clickable rows. Defined in `ui_widgets.odin`.
- [x] **Tab control** — `ui_tab_bar(ctx, tabs: []string, active: ^int)`. Row of tab headers; content area visibility tied to active tab; active styled with `ACCENT`. Defined in `ui_widgets.odin`.
- [x] **Tooltip** — `ui_tooltip(ctx, text, hover_id)`. Small popup near cursor when hovered widget matches. Optional frame delay. Defined in `ui_widgets.odin`.
- [x] **Image rendering in UI** — `ui_image(ctx, texture, source, tint)` via `UI_Command_Image` struct. Renders textures within UI layout. Defined in `ui_widgets.odin`.
- [x] **Style simplification** — Removed `_style`/`style` pointer indirection from `UI_Context`. `ctx.style` is now a direct `UI_Style` value instead of `^UI_Style`. Eliminated redundant 8-byte pointer field.
- [x] **Responsive panel layout** — `ui_screen_size`, `ui_anchor_rect`, and the `.RESPONSIVE` window option let a panel follow a window resize and stay inside a small screen. The Test and World demos merged their right column into one tabbed, scrollable panel, so they fit a tiled window instead of running off the right edge. See `docs/engine_architecture.md`.
- [x] **DPI scaling** — UI renders in logical units scaled by `window_get_scale()` at draw time (`ui_render`, `_ui_rect_to_engine`); mouse input is converted to logical pixels in `ui_begin`. Hardcoded theme sizes (e.g. `DARK_THEME` in `ui_core.odin`) are logical pixels and auto-scale on HiDPI.

---

## Critical bugs

- [x] **UI command list overflow in release builds** — `_ui_push_command` returns nil when the buffer is full, the draw call is skipped, and `UI_Context.dropped_commands` counts the drop. `last_dropped_commands` is shown in the Stats windows and the debug overlay. Covered by `engine/ui_core_test.odin`.

---

## High priority

### Separator

Horizontal divider line to visually separate sections within a window. Pure cosmetic, one rect draw.

- [x] `ui_separator(ctx)` — draws a horizontal line using `OUTLINE` color across the current layout width
- [x] `ui_separator_text(ctx, label)` — separator with a text label in the middle

### Begin disabled / End disabled

Grey out an entire block of widgets so they don't respond to input. Essential for settings panels where one toggle gates a group of options (e.g. mute → volume slider).

- [x] `ui_begin_disabled(ctx)` / `ui_end_disabled(ctx)` — the depth counter on `UI_Context` makes `_ui_update_control` skip hover, focus, and submit. Draw colors keep their RGB and halve their alpha. `_ui_end` asserts the depth is back to zero and resets it, so a missed end cannot freeze the next frame.

### Group box

Framed titled box grouping related widgets together. Title rendered in the top border.

- [x] `ui_begin_groupbox(ctx, label)` / `ui_end_groupbox(ctx)` — draws a bordered rect with `OUTLINE`, and the title sits in a gap in the top border line. The title is the widget id scope, so it must be unique among siblings.
- [x] Body area uses the standard layout, inset on both sides, so any widgets can be placed inside.

### Minimap widget

Display a scaled-down view of the game world as a texture within a UI panel. karl2d has render textures, and `post_process.odin` already uses them, so the minimap can draw the world into a small render target. `texture_load_from_bytes_raw` remains an option for a CPU-composed map that changes rarely.

- [ ] `ui_minimap(ctx, texture, camera_world_rect) -> (world_pos: Vec2, clicked: bool)` — draws a framed minimap with a camera viewport indicator overlay.
  - Frame: uses `ui_hud_window` internally (no title, no resize, no scroll)
  - Texture: pre-rendered at 1px-per-tile, uploaded once, redrawn only on map changes
  - Viewport indicator: outlined rect showing what the camera currently sees, computed from `camera_world_rect`
  - Click: converts click position within the minimap to world coordinates
  - Filter: sets texture filter to `.Point` for crisp pixel-art scaling
  - Open: the 8.5 design decision keeps the minimap a game widget until a second game needs it.

### Clipboard support

- [x] **Copy/paste in text fields** — Ctrl+C/V/X run through `textedit.copy` / `paste` / `cut`. `ui_set_clipboard` stores the `set_clipboard`, `get_clipboard`, and user data callbacks that the text field already calls. Tests use fake callbacks for copy, paste, cut, and a rejected write.
- [x] **Native clipboard backend** — `engine_sdl3` supplies copy and paste on desktop through `ui_set_clipboard`. On Linux it prefers SDL's X11 driver when `DISPLAY` is set, because the Wayland clipboard needs a focused SDL window. The web build stays on karl2d and has no native clipboard yet.

## Medium priority

### Same-line layout

Place multiple small widgets on one row without manual row sizing.

- [x] `ui_same_line(ctx, spacing, y_offset)` — adds one slot to the current row and places the next widget at the row's `y`, with an optional spacing override and y offset.
- [x] Works by adjusting the layout position and item count instead of advancing to a new row.

### Spinner / indeterminate progress

Animated loading indicator for asset loading screens. No specific value, just spins.

- [x] `ui_spinner(ctx, label, radius)` — draws a rotating arc from `ctx.time`; uses `ACCENT` color. The arc is a `UI_Command_Arc` drawn with `shapes_draw_arc`.
- [x] Optional text label next to the spinner. Pass an empty label to draw the arc alone. Covered by `ui_spinner_draws_an_accent_arc_and_a_label`.

### Dummy / spacer

Explicit blank space for layout control. Useful for pushing widgets apart or reserving space.

- [x] `ui_dummy(ctx, width, height)` — consumes one layout slot and draws nothing. A width of 0 keeps the row's slot width, and a height of 0 keeps the row height.

### Font size stack

Per-widget font and font size overrides. Add a font state stack to `UI_Context` so nested widgets can push/pop custom fonts and sizes.

- [x] Add `UI_Font_State` struct (`font: UI_Font, size: f32`) and stack to `UI_Context`
- [x] Add `ui_push_font(ctx, font, size)` / `ui_pop_font(ctx)` API. `_ui_end` asserts the stack is balanced.
- [x] Add `size: f32` field to `UI_Command_Text` so each draw command carries its own size
- [x] Update `_ui_draw_text` to accept and store `size` in the command
- [x] Update `_ui_text_width`/`_ui_text_height` and the `ctx.text_width`/`ctx.text_height` callbacks to take `size`
- [x] Update `ui_render` to read `size` from the command instead of a global
- [x] Update `test_ui.odin` and the integration test to pass the current size
- [x] Remove global `_ui_font_size`. The current size lives in `UI_Context.font_size`.

### Context menu

Right-click popup with menu items. Can be built from existing `ui_popup` + right-click support.

- [x] `ui_menuitem(ctx, label) -> UI_Result_Set` — styled button, returns SUBMIT on click, and closes the root popup that holds it. Covered by `ui_menuitem_submits_and_closes_its_popup`.
- [x] Pattern: check right-click on widget, open popup, render menu items. The Widgets tab in `game/game_test/test_ui.odin` shows it.
- [ ] Optional: nested submenus via hover-triggered additional popups. Not needed yet.

### UI inspector overlay

Dev debug tool for UI widgets. Hover a widget and read its id, kind, rect, and focus state.

- [x] Toggle with F12. Lives in `game/game_test/debug_overlay.odin` until a second game needs it. `Stats`, `Events`, and `Inspector` tabs keep the panel short.
- [x] Engine side: `UI_Widget_Kind` plus `UI_Context.inspect_id`, `inspect_kind`, and `inspect_rect`. `_ui_update_control` records the hovered widget, and `_ui_begin` clears the record each frame.
- [x] Hover selects the widget. The panel keeps the last widget seen, so moving onto the panel keeps the details. No click, so inspecting does not activate the widget.
- [x] A draggable title bar lets the panel move off the window being inspected.
- [x] The panel says `Inspector (UI only)`. Labels, images, separators, and groupbox borders have no id and never appear.
- [x] Highlight outline around the hovered widget and color role display. `UI_Context.inspect_role` records the base role from `_ui_draw_control_frame`, and the overlay draws a bright outline around the last inspected rect. Covered by `ui_update_control_when_hovered_records_the_inspected_widget`.

### UI performance

- [ ] **Large stack buffers** — `ui_widgets.odin:513` and `:555`: `text_buf: [4096]byte` on stack in `ui_slider` and `ui_number` each frame. Reduce to a reasonable size or use the arena.
- [ ] **Per-frame ID formatting** — `ui_widgets.odin:870` `ui_listbox` and `:966` `ui_tab_bar` call `fmt.bprintf` every frame for IDs. Cache the id string or hash the label directly.
- [~] **`UI_Real` vs `i32` casting** — `ui_types.odin:187` defines `UI_Real :: f32` as a plain alias, so the `distinct` type that forced constant casting is gone. UI layout still uses `i32`, so casts remain in layout math (for example in `ui_slider` and `ui_number`).

### UI feature gaps

- [x] **Dropdown scrolling** — A dropdown popup caps its height at `_UI_DROPDOWN_MAX_HEIGHT` and the space below the button. The item list scrolls, and the selected row is scrolled into view when the popup opens. Covered by `ui_dropdown_long_list_scrolls_the_selected_item_into_view`.
- [x] **Tab bar fixed width** — `ui_tab_bar` takes optional widths. An entry of `0` or less sizes the tab to its label plus padding. Callers that pass no widths still get even tabs. Covered by `ui_tab_bar_when_widths_are_zero_sizes_each_tab_to_its_label`.
- [x] **`_ui_default_draw_frame` `#partial switch`** — The switch is now exhaustive, so a new `UI_Color_Role` value fails the build until it is handled.

### Core UI

- [ ] **Theme hot-reload** — Themes are structs set at init. `ui_set_theme` already swaps a theme at run time. Open: a theme file format is a game decision, so the engine keeps file IO in the game.
- [ ] **UI animation / transitions** — No hover animations, smooth color transitions, or animated show/hide.
- [x] **Toast memory leak** — Toast texts and the `toasts` dynamic array were never freed on shutdown. `ui_destroy` (`ui_engine.odin`) now deletes each toast's text, frees the array, and destroys the text-input builder; called from game shutdown.
- [ ] **Layout width truncation** — `ui_layout.odin:238` silently clamps extra widths to `UI_MAX_WIDTHS` (16). `ui_layout_grid` now clamps its column count, so the slice overrun is fixed.
- [ ] **Container pool stale data** — `ui_layout.odin:47-70` FIFO eviction may silently overwrite active containers.

### Builder / factory patterns

- [ ] **No factory for `UI_Context`** — `ui_init` takes a pointer instead of returning a new `UI`.

---

## Low priority

### Widget shadows

Drop shadow behind widgets for visual depth. No built-in blur support, so implementation depends on approach:

- **Hard shadow** (easy): draw a semi-transparent dark rect offset by `(2, 2)` px behind widget. Style flag: `SHADOW` on any widget.
- **Shadow color** (easy): new role `SHADOW` — defaults to `rgba(0,0,0,100)` in dark theme.
- **Soft shadow** (harder): requires a 9-patch texture or shader blur. Skip for now unless needed.

- [x] Add `UI_Style.shadow_offset: i32` (0 = disabled)
- [x] Add `UI_Style.shadow_color: UI_Color_Role` (maps to `.SHADOW`)
- [x] In `_ui_draw_control_frame`: if `shadow_offset > 0`, draw the shadow rect before the fill rect. The Settings tab has a Shadows toggle. Covered by `ui_draw_control_frame_draws_the_widget_shadow_before_the_frame`.

### Text shadow

Drop shadow behind text for readability over noisy backgrounds (bullets, particles, explosions). Essential for "YOU WON", score popups, wave announcements rendered over gameplay.

Implementation: in `_ui_draw_control_text`, draw the text string twice — first offset by `text_shadow_offset` in `text_shadow_color`, then at origin in the actual text color.

- [x] Add `UI_Style.text_shadow_offset: i32` (0 = disabled)
- [x] Add `UI_Style.text_shadow_color: UI_Color_Role` (uses the `.SHADOW` role)
- [x] In `_ui_draw_control_text`: if `text_shadow_offset > 0`, draw text at `pos + offset` in the shadow color before the actual text. Covered by `ui_draw_control_text_draws_the_text_shadow_first`.
- [x] Pairs with `.NO_FRAME` windows: overlay text over gameplay without an opaque background box
