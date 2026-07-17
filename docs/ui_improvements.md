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
- [x] **Named theme constants** — `DARK_THEME` and `LIGHT_THEME` package-level `UI_Style` constants. Usage: `ctx.style^ = LIGHT_THEME`. Defined in `ui_core.odin`.
- [x] **Dropdown / ComboBox** — `ui_dropdown(ctx, items: []string, selected: ^int, label: string)`. Button-like display of current selection; click opens popup with clickable rows. Defined in `ui_widgets.odin`.
- [x] **Tab control** — `ui_tab_bar(ctx, tabs: []string, active: ^int)`. Row of tab headers; content area visibility tied to active tab; active styled with `ACCENT`. Defined in `ui_widgets.odin`.
- [x] **Tooltip** — `ui_tooltip(ctx, text, hover_id)`. Small popup near cursor when hovered widget matches. Optional frame delay. Defined in `ui_widgets.odin`.
- [x] **Image rendering in UI** — `ui_image(ctx, texture, source, tint)` via `UI_Command_Image` struct. Renders textures within UI layout. Defined in `ui_widgets.odin`.

---

## Future / Nice-to-have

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
