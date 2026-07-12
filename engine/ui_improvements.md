# UI Improvements

> Status tracking for planned UI system enhancements.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Completed

- [x] **Progress bar** — `ui_progressbar(ctx, current, max, overlay)`. Non-interactive filled bar. Background uses `SURFACE`, fill uses `PRIMARY`.
- [x] **Color role system** — Replaced `UI_Color_Type` with `UI_Color_Role` (semantic roles: `PRIMARY`, `SURFACE`, `ERROR`, `ON_SURFACE`, etc.). Enables clean theme swapping via `ctx.style.roles = THEME`.

---

## High Priority (HUD/gameplay)

### Toggle button

`ui_toggle(ctx, label, &state, options) -> UI_Result_Set`

Pressed/unpressed state button. Visually: entire button changes appearance when toggled on (lit/accent), vs checkbox which has a separate indicator. Used for settings toggles (fullscreen, mute, show hitboxes).

- [ ] Create `ui_toggle` in `ui_widgets.odin`
- [ ] On click: flip `state`, return `.CHANGE`
- [ ] When `state^ == true`: fill rect with `PRIMARY` before drawing frame
- [ ] Otherwise: normal `PRIMARY`/`SURFACE` frame depending on design

### Radio buttons

`ui_radio(ctx, label, &enum_value, option, options) -> UI_Result_Set`

Mutually exclusive options within an enum group. Type-safe — uses `$E: enum` polymorphic parameter.

```odin
Difficulty :: enum { Easy, Normal, Hard }
diff: Difficulty = .Normal
ui_radio(ctx, "Easy",   &diff, .Easy)
ui_radio(ctx, "Normal", &diff, .Normal)
ui_radio(ctx, "Hard",   &diff, .Hard)
```

- [ ] Create `ui_radio` in `ui_widgets.odin`
- [ ] ID = `uintptr(selected) ^ label` for unique per-group identification
- [ ] Draw indicator circle (`.SURFACE` frame, filled with `ON_SURFACE` when selected)
- [ ] On click: only flip if `selected^ != value`

### Toast / notification

Fade-in, auto-dismiss message popup for transient game events ("Wave 5!", "+1000 pts", "Achievement Unlocked!").

- [ ] `ui_toast(ctx, text, icon, duration_frames)` — draw overlay message with fade-in/fade-out based on remaining lifetime
- [ ] Lifetime tracked via `ctx.toasts: [dynamic]UI_Toast`
- [ ] Default position: center or top-center
- [ ] Optional animation: slide in from top, fade out
- [ ] Icon support if image rendering exists

---

## Medium Priority (menus/settings)

### ListBox

Scrollable list of items with single/multi selection. Different from dropdown: shows multiple items at once in a fixed scrollable area.

Used for: level select, high scores, save slots.

- [ ] `ui_listbox(ctx, items: []string, selected: ^int, item_height: i32)` — returns CHANGE on selection
- [ ] Manages its own scroll internally
- [ ] Each item rendered as a row: `SURFACE` bg, highlighted with `PRIMARY` when selected
- [ ] Click to select, keyboard nav (up/down)

### Dropdown / ComboBox

Compact single-item selector. Shows currently selected item; clicking expands a popup overlay to pick from options.

Used for: resolution, quality, control scheme settings.

- [ ] `ui_dropdown(ctx, items: []string, selected: ^int, label: string)`
- [ ] Button-like display of current selection
- [ ] On click: open popup with items as clickable rows
- [ ] Selection closes the popup

### Context menu

Right-click popup with menu items. Can be built from existing `ui_popup` + right-click support.

- [ ] `ui_menuitem(ctx, label) -> UI_Result_Set` — styled button, returns SUBMIT on click, auto-closes parent popup
- [ ] Pattern: check right-click on widget, open popup, render menu items
- [ ] Optional: nested submenus via hover-triggered additional popups

### Tooltip

Hover tooltip with optional delay. Small popup that appears near the cursor when hovering over a widget.

- [ ] Helper: `ui_tooltip(ctx, text, hover_id)` — if `hover_id == ctx.hover_id`, draw a small popup with text at cursor position + offset
- [ ] Optional frame delay before showing (to avoid flicker when moving cursor)

### Grid layout

`ui_layout_grid(ctx, columns, item_size, spacing)` — arranges children in a fixed-column grid. Each cell gets an auto-incrementing ID. Eliminates manual row/col calculation.

Used for: level select, inventory, power-up grids, save slots.

- [ ] `item_size: i32` — uniform cell size (width = height)
- [ ] `spacing: i32` — gap between cells
- [ ] Internally calls `ui_layout_push` with auto-calculated row positions
- [ ] Returns index on click for callback-free item selection

---

## Future / Nice-to-have

### Tab control

For settings panels (Audio / Video / Controls).

- [ ] `ui_tab_bar(ctx, tabs: []string, active: ^int)` — row of tab headers
- [ ] Content area visibility tied to active tab
- [ ] Active tab styled with `PRIMARY`, inactive with `SURFACE`

### Modal dialog

Pause confirmations, quit prompts, error dialogs. Mostly already doable with `ui_window` + input blocking via the input manager.

- [ ] Create `ui_modal(ctx, title, message, buttons: []string) -> int`
- [ ] Blocks input to other layers
- [ ] Darkened overlay behind dialog

### Image rendering in UI

Draw textures/sprites within the UI layout. Currently the UI only supports solid rects, text, and line-based icons. For HUD sprites (lives icons, bomb icons, power-ups, portraits).

- [ ] Add `UI_Command_Image` struct to `ui_types.odin`
- [ ] Add `^UI_Command_Image` to `UI_Command_Variant`
- [ ] Handle in `ui_render` (`ui_engine.odin`), call `texture_draw_fit`
- [ ] Expose `ui_image(ctx, texture, source, tint)`

### UI inspector overlay

Dev debug tool. Click to inspect any rendered widget — shows ID, type, rect, hover/active state, color role overlaid on screen.

- [ ] Toggle with a keybind (e.g. F12)
- [ ] Hovered widget gets a highlighted outline + info popup near cursor
- [ ] Shows: widget rect, type tag (button/slider/etc.), interaction state, computed size
- [ ] Optionally log to console on click

### `ui_hud_window`

Wrapper around `ui_window` that applies `.NO_TITLE, .NO_RESIZE, .NO_SCROLL, .AUTO_SIZE` by default — the common HUD pattern used everywhere in game code. Reduces repetitive flag combos.

- [ ] `ui_hud_window(ctx, id, rect) -> UI_Result_Set`
- [ ] Internally calls `ui_window` with the four flags above
- [ ] Optional `opts: UI_Window_Opts` vararg for any overrides (e.g. `.BACKGROUND`)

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

---

## Theming

### Named theme constants

Package-level `UI_Style` constants for one-line theme swaps.

- [ ] `DARK_THEME` — current default (dark surfaces, light text)
- [ ] `LIGHT_THEME` — light surfaces, dark text
- [ ] Usage: `game_state.ui.ctx.style^ = LIGHT_THEME`
