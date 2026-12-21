# Keyboard and gamepad UI navigation

Goal: drive a UI panel with a keyboard or gamepad while mouse behavior stays the
same.

The engine keeps two focus states on `UI_Context`. `focus_id` holds mouse
capture and text edit focus. `nav_id` and `nav_active` hold keyboard and gamepad
navigation focus. `nav_id` remembers the selected widget, and `nav_active` shows
its focus ring. A mouse move hides focus by clearing `nav_active` and keeps
`nav_id` remembered. Back still finds the panel, and the next navigation key
shows focus at the remembered widget. Window unfocus clears both. The selected
widget survives across frames while it draws.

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
the `UI` input layer is active. While navigation focus is visible, text is
editing, or a back press is waiting for game code, the UI blocks the `Gameplay`
layer. A remembered hidden selection after a mouse move does not block
`Gameplay`. Keyboard and gamepad events are consumed only when the UI used them
on that frame: navigation movement, confirm, adjust, Tab, shoulders, text edit,
mouse focus, or back. Unrelated keys and buttons pass through so `Global` actions
such as Pause or Quit still work. The window unfocus event clears visible and
remembered navigation focus even when the `UI` layer is blocked.

## Widgets

Buttons, menu items, checkboxes, toggles, radios, sliders, numbers, textboxes,
listbox rows, dropdowns, tab bars, headers, and treenodes support navigation.
Window title bars, window close buttons, resize grips, and scrollbars stay
mouse-only.

Use `UI_Options{.NO_NAV}` to remove a widget from navigation. Use
`UI_Options{.DEFAULT_FOCUS}` to pick the first focused widget when its window or
popup opens. These flags apply to widgets whose API takes `UI_Options`:
`ui_button`, `ui_textbox`, `ui_slider`, `ui_number`, `ui_toggle`, `ui_radio`,
`ui_header`, and `ui_treenode`. Widgets without an options argument (checkbox,
listbox, dropdown, tab bar, and menu item) cannot carry these flags. Options
passed to `ui_window` or `ui_modal` control the window frame, not the widgets
inside it.

Navigation never starts from a stray direction, Tab, confirm, stick, or button
press when no widget is focused. A window meant for keyboard or gamepad
navigation needs a `.DEFAULT_FOCUS` control or a `ui_nav_focus` call. A popup or
modal focuses its first focusable item when it opens. A new window opened while
another root already has navigation focus takes focus too, using its
`.DEFAULT_FOCUS` item or its first focusable item. That lets a settings window
take focus from a focused menu. Windows that appear during mouse play without
visible navigation focus do not grab it. When a window that took focus closes or
stops being drawn, focus returns to the previous widget. If mouse movement hid
the focus, the remembered selection returns hidden, and the next navigation key
shows it again.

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

Back is reported to game code only while a UI scope owns input: a navigation
widget with visible or remembered hidden focus, an open modal, or a text edit.
A popup that Back closes consumes the press itself, so game code does not see
it. With no UI scope, Escape and gamepad East stay available to the game's input
actions and do not block `Gameplay`. A hidden remembered selection still reports
and consumes Back.

## Game code

Read back or cancel in `scene_update`, after `ui_begin`:

```odin
ctx := &engine_state.ui.ctx
if engine.ui_nav_back_pressed(ctx) {
	panel_open = false
}
```

The proc `ui_nav_focus(ctx, id)` selects a widget by id and shows its focus.
The proc `ui_nav_clear(ctx)` clears visible and remembered navigation focus.
`ui_nav_is_active(ctx)` reports whether the focus ring is visible.

The menu, settings, and pause panels in `game/_template` mark their first
control with `.DEFAULT_FOCUS` and close their panel on Escape or the gamepad
back button before the Quit action runs. The launcher, example shell pause and
settings panels, and standalone scene menus (including the placeholder and
example scene results) mark their first control with `.DEFAULT_FOCUS`.
Standalone scene menus are driven with Confirm and pointer buttons; only the
template panels and example shell settings and pause panels handle Back for
themselves. Scene result modals and result menus keep their own UI, and the
shell pause panel does not open over them. Persistent gameplay HUD panels do not
set `.DEFAULT_FOCUS`, so they do not take input during play.

While the pause panel has focus, the UI consumes only navigation input. The
Pause action still fires, so P or Start can resume the game, and Confirm or Back
work too. A mouse move hides the focus ring but keeps the pause panel
remembered, so Back still resumes it. The examples read shell actions after
`ui_begin` and handle `ui_nav_back_pressed` before closing or resuming shell
panels. They suppress the Pause action while a scene modal is active or another
scene UI root owns navigation focus.

Source: `engine/ui_nav.odin`, `game/_template/menu_scene.odin`,
`game/_template/play_scene.odin`, `game/_template/settings_ui.odin`.
