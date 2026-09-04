# UI Improvements

> Status tracking for planned UI system enhancements.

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
- [x] **Grid layout** — `ui_layout_grid(ctx, columns, item_size, spacing)`. Arranges children in a fixed-column grid. Each cell gets an auto-incrementing ID. Calls `ui_layout_push` internally; returns index on click. Defined in `ui_layout.odin`.
- [x] **ListBox** — `ui_listbox(ctx, items: []string, selected: ^int, item_height: i32)`. Scrollable list with single selection. Manages internal scroll; `SURFACE` bg rows, `SELECTION` highlight; click + keyboard nav. Defined in `ui_widgets.odin`.
- [x] **Modal dialog** — `ui_modal(ctx, title, message, buttons: []string) -> int`. Blocks input to other layers with darkened overlay. Defined in `ui_containers.odin`.
- [x] **Named theme constants** — `DARK_THEME` and `LIGHT_THEME` package-level `UI_Style` constants. Usage: `ui_set_theme(ui, LIGHT_THEME)`. Defined in `ui_core.odin`.
- [x] **Dropdown / ComboBox** — `ui_dropdown(ctx, items: []string, selected: ^int, label: string)`. Button-like display of current selection; click opens popup with clickable rows. Defined in `ui_widgets.odin`.
- [x] **Tab control** — `ui_tab_bar(ctx, tabs: []string, active: ^int)`. Row of tab headers; content area visibility tied to active tab; active styled with `ACCENT`. Defined in `ui_widgets.odin`.
- [x] **Tooltip** — `ui_tooltip(ctx, text, hover_id)`. Small popup near cursor when hovered widget matches. Optional frame delay. Defined in `ui_widgets.odin`.
- [x] **Image rendering in UI** — `ui_image(ctx, texture, source, tint)` via `UI_Command_Image` struct. Renders textures within UI layout. Defined in `ui_widgets.odin`.
- [x] **Style simplification** — Removed `_style`/`style` pointer indirection from `UI_Context`. `ctx.style` is now a direct `UI_Style` value instead of `^UI_Style`. Eliminated redundant 8-byte pointer field.
- [x] **DPI scaling** — UI renders in logical units scaled by `window_get_scale()` at draw time (`ui_engine.odin:106-138`, `_ui_rect_to_engine:168-170`); mouse input is converted to logical pixels (`ui_engine.odin:43-45`, `:61`). Hardcoded theme sizes (e.g. `DARK_THEME` in `ui_core.odin`) are logical pixels and auto-scale on HiDPI.

---

## Critical bugs

- [ ] **UI command list overflow in release builds** — `ui_core.odin:463-471` asserts on overflow, but asserts are stripped in release builds, leading to silent command buffer corruption.

---

## High priority

### Separator

Horizontal divider line to visually separate sections within a window. Pure cosmetic, one rect draw.

- [ ] `ui_separator(ctx)` — draws a horizontal line using `OUTLINE` color across the current layout width
- [ ] Optional: `ui_separator_text(ctx, label)` — separator with a text label in the middle

### Begin disabled / End disabled

Grey out an entire block of widgets so they don't respond to input. Essential for settings panels where one toggle gates a group of options (e.g. mute → volume slider).

- [ ] `ui_begin_disabled(ctx)` / `ui_end_disabled(ctx)` — pushes/pops a disabled state, widgets check a `disabled` depth counter on `UI_Context`
- [ ] Disabled widgets render with reduced opacity / greyed-out accent color and skip input handling

### Group box

Framed titled box grouping related widgets together. Title rendered in the top border.

- [ ] `ui_begin_groupbox(ctx, label)` / `ui_end_groupbox(ctx)` — draws a bordered rect with `OUTLINE`, title text sits on the top border line
- [ ] Body area uses standard layout so any widgets can be placed inside

### Minimap widget

Display a scaled-down view of the game world as a texture within a UI panel. Since Karl2D lacks render targets, the minimap texture is composed via CPU pixel buffer → `texture_load_from_bytes_raw`.

- [ ] `ui_minimap(ctx, texture, camera_world_rect) -> (world_pos: Vec2, clicked: bool)` — draws a framed minimap with a camera viewport indicator overlay.
  - Frame: uses `ui_hud_window` internally (no title, no resize, no scroll)
  - Texture: pre-rendered at 1px-per-tile, uploaded once, redrawn only on map changes
  - Viewport indicator: outlined rect showing what the camera currently sees, computed from `camera_world_rect`
  - Click: converts click position within the minimap to world coordinates
  - Filter: sets texture filter to `.Point` for crisp pixel-art scaling

### Clipboard support

- [~] **Copy/paste in text fields** — Ctrl+C/V/X key handling works via `textedit.copy` / `paste` / `cut` (`ui_widgets.odin:263-283`), and `_ui_init` accepts `set_clipboard` / `get_clipboard` / `clipboard_user_data` callbacks (`ui_engine.odin:136-151`). But `ui_init` (`ui_engine.odin:111-123`) never passes them, so nothing connects to a real OS clipboard; `//TODO: Add copyboard support` remains (`ui_engine.odin:136`).

## Medium priority

### Same-line layout

Place multiple small widgets on one row without manual row sizing.

- [ ] `ui_same_line(ctx, spacing)` — advances to the next horizontal position on the same row, with optional spacing override
- [ ] Works by adjusting the layout `next` position instead of advancing to a new row

### Spinner / indeterminate progress

Animated loading indicator for asset loading screens. No specific value, just spins.

- [ ] `ui_spinner(ctx, label, radius)` — draws a rotating arc using elapsed time; uses `ACCENT` color
- [ ] Optional: text label next to spinner

### Dummy / spacer

Explicit blank space for layout control. Useful for pushing widgets apart or reserving space.

- [ ] `ui_dummy(ctx, size: UI_Vec2)` — adds an invisible rect of the given size to the layout, advancing the cursor

### Font size stack

Per-widget font and font size overrides. Add a font state stack to `UI_Context` so nested widgets can push/pop custom fonts and sizes.

- [ ] Add `UI_Font_State` struct (`font: UI_Font, size: f32`) and stack to `UI_Context`
- [ ] Add `ui_push_font(ctx, font, size)` / `ui_pop_font(ctx)` API
- [ ] Add `size: f32` field to `UI_Command_Text` so each draw command carries its own size
- [ ] Update `_ui_draw_text` to accept and store `size` in command
- [ ] Update `_ui_text_width`/`_ui_text_height` signatures to accept `size` param
- [ ] Update `ui_render` to read `size` from command instead of global `_ui_font_size`
- [ ] Update `test_ui.odin` direct `text_width` call to pass size
- [ ] Remove global `_ui_font_size`, store current size on context

### Context menu

Right-click popup with menu items. Can be built from existing `ui_popup` + right-click support.

- [ ] `ui_menuitem(ctx, label) -> UI_Result_Set` — styled button, returns SUBMIT on click, auto-closes parent popup
- [ ] Pattern: check right-click on widget, open popup, render menu items
- [ ] Optional: nested submenus via hover-triggered additional popups

### UI inspector overlay

Dev debug tool. Click to inspect any rendered widget — shows ID, type, rect, hover/active state, color role overlaid on screen.

- [ ] Toggle with a keybind (e.g. F12)
- [ ] Hovered widget gets a highlighted outline + info popup near cursor
- [ ] Shows: widget rect, type tag (button/slider/etc.), interaction state, computed size
- [ ] Optionally log to console on click

### UI performance

- [ ] **Large stack buffers** — `ui_widgets.odin:465` and `:504`: `text_buf: [4096]byte` on stack in `ui_slider` and `ui_number` each frame. Reduce to reasonable size or use arena.
- [ ] **`ui_listbox` per-frame ID allocation** — `ui_widgets.odin:737` `fmt.bprintf` called every frame on a `[64]byte` buffer.
- [~] **`UI_Real` vs `i32` casting** — `ui_types.odin:127` now defines `UI_Real :: f32` (plain alias — the `distinct` that forced constant casting was removed), but UI layout still uses `i32`, so casts remain in layout math (e.g. `ui_widgets.odin:467`).

### UI feature gaps

- [ ] **Dropdown scrolling** — `ui_widgets.odin:767-802` dropdown popup does not scroll; long lists overflow the screen.
- [ ] **Tab bar fixed width** — `ui_widgets.odin:808-841` tabs always auto-distribute evenly. No text-sized or scrollable tabs.
- [ ] **`_ui_default_draw_frame` `#partial switch`** — `ui_core.odin:111` silently ignores new `UI_Color_Role` values.

### Core UI

- [ ] **Theme hot-reload** — Themes are structs set at init. No runtime file reload.
- [ ] **UI animation / transitions** — No hover animations, smooth color transitions, or animated show/hide.
- [x] **Toast memory leak** — Toast texts and the `toasts` dynamic array were never freed on shutdown. `ui_destroy` (`ui_engine.odin`) now deletes each toast's text, frees the array, and destroys the text-input builder; called from game shutdown.
- [ ] **Layout width truncation** — `ui_layout.odin:108-118` `UI_MAX_WIDTHS` (16) silently truncates extra widths.
- [ ] **Container pool stale data** — `ui_layout.odin:39-58` FIFO eviction may silently overwrite active containers.

### Builder / factory patterns

- [ ] **No factory for `UI_Context`** — `ui_init` takes a pointer instead of returning a new `UI`.

---

## Low priority

### Widget shadows

Drop shadow behind widgets for visual depth. No built-in blur support, so implementation depends on approach:

- **Hard shadow** (easy): draw a semi-transparent dark rect offset by `(2, 2)` px behind widget. Style flag: `SHADOW` on any widget.
- **Shadow color** (easy): new role `SHADOW` — defaults to `rgba(0,0,0,100)` in dark theme.
- **Soft shadow** (harder): requires a 9-patch texture or shader blur. Skip for now unless needed.

- [ ] Add `UI_Style.shadow_offset: i32` (0 = disabled)
- [ ] Add `UI_Style.shadow_color: UI_Color_Role` (maps to `.SHADOW`)
- [ ] In `_ui_draw_control_frame`: if `shadow_offset > 0`, draw shadow rect before fill rect

### Text shadow

Drop shadow behind text for readability over noisy backgrounds (bullets, particles, explosions). Essential for "YOU WON", score popups, wave announcements rendered over gameplay.

Implementation: in `_ui_draw_control_text`, draw the text string twice — first offset by `text_shadow_offset` in `text_shadow_color`, then at origin in the actual text color.

- [ ] Add `UI_Style.text_shadow_offset: i32` (0 = disabled)
- [ ] Add `UI_Style.text_shadow_color: UI_Color_Role` (maps to same `.SHADOW` role, or separate `.TEXT_SHADOW`)
- [ ] In `_ui_draw_control_text`: if `text_shadow_offset > 0`, draw text at `pos + offset` in shadow color before actual text
- [ ] Pairs with `.NO_FRAME` windows: overlay text over gameplay without an opaque background box
