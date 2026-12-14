# Keyboard and gamepad UI navigation

Goal: drive a UI panel with a keyboard or gamepad while mouse behavior stays the
same.

The engine keeps two focus states on `UI_Context`. `focus_id` holds mouse
capture and text edit focus. `nav_id` and `nav_active` hold keyboard and gamepad
navigation focus. A mouse move clears navigation focus. The selected widget
gets a focus ring and survives across frames while it draws.

## Input

| Action | Keyboard | Gamepad |
|---|---|---|
| Move focus | Arrow keys | D-pad or left stick |
| Next or previous widget | Tab or Shift+Tab | Right shoulder or left shoulder |
| Confirm | Enter or Space | South face button (A or Cross) |
| Back or cancel | Escape | East face button (B or Circle) |
| Adjust a slider, number, or toggle | Left or Right | D-pad left/right or left stick |

Held directions use `UI_NAV_REPEAT_DELAY` and `UI_NAV_REPEAT_RATE`. The left
stick uses `UI_NAV_STICK_DEADZONE`. The engine reads navigation input only while
the `UI` input layer is active. While a navigation widget is selected, a
textbox is editing, or a back press is waiting for game code, the UI consumes
keyboard and gamepad events and blocks the `Gameplay` layer. The window unfocus
event clears navigation focus even when the `UI` layer is blocked.

## Widgets

Buttons, menu items, checkboxes, toggles, radios, sliders, numbers, textboxes,
listbox rows, dropdowns, tab bars, headers, and treenodes support navigation.
Window title bars, window close buttons, resize grips, and scrollbars stay
mouse-only.

Use `UI_Options{.NO_NAV}` to remove a widget from navigation. Use
`UI_Options{.DEFAULT_FOCUS}` to pick the first focused widget when its window or
popup opens, or when navigation starts with no selection. These flags apply to
widgets whose API takes `UI_Options`: `ui_button`, `ui_textbox`, `ui_slider`,
`ui_number`, `ui_toggle`, `ui_radio`, `ui_header`, and `ui_treenode`. Widgets
without an options argument (checkbox, listbox, dropdown, tab bar, and menu item)
cannot carry these flags. Options passed to `ui_window` or `ui_modal` control the
window frame, not the widgets inside it.

Widgets need unique ids within a scope. If two widgets draw with the same id in
one frame, only the first is kept as a navigation stop. Both still show focus
when that id is focused, because focus is stored by id.

The navigation list holds `UI_NAV_ITEM_CAPACITY` widgets per frame. Extra widgets
are skipped and counted in `UI_Context.dropped_nav_items`. The previous frame
count is kept in `UI_Context.last_dropped_nav_items`.

A textbox enters edit mode on Confirm. While editing, arrows move the caret,
typing edits the text, and Enter confirms. Escape or the gamepad back button
leaves edit mode without reverting text that was already typed. A slider or
number inline edit also starts on Confirm. Escape or the gamepad back button
cancels that edit without applying the typed value. Pressing Escape or the
gamepad back button closes an active popup before game code sees the back press.
Back does not close a background popup while a modal is open.

## Game code

Read back or cancel in `scene_update`, after `ui_begin`:

```odin
ctx := &engine_state.ui.ctx
if engine.ui_nav_back_pressed(ctx) {
	panel_open = false
}
```

The proc `ui_nav_focus(ctx, id)` selects a widget by id. The proc
`ui_nav_clear(ctx)` clears navigation focus. `ui_nav_is_active(ctx)` reports
whether navigation focus is visible.

The menu, settings, and pause panels in `game/_template` mark their first
control with `.DEFAULT_FOCUS` and close their panel on Escape or the gamepad
back button before the Quit action runs. While the pause panel has focus, the UI
consumes the Pause key and gamepad start button. Resume with Confirm or Back;
the Pause action works again after the panel closes.

Source: `engine/ui_nav.odin`, `game/_template/menu_scene.odin`,
`game/_template/play_scene.odin`, `game/_template/settings_ui.odin`.
