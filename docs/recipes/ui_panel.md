# UI panel recipe

Goal: draw a window and put widgets inside it.

Call `ui_window` inside the UI frame, between `ui_begin` and `ui_end`. The proc
is deferred: it draws the window while its body runs, then closes it. The call
returns false when the window is closed, so guard the body.

```odin
if engine.ui_window(ctx, "Robi2D Test", panel_rect, {.NO_RESIZE, .NO_CLOSE, .RESPONSIVE}) {
	engine.ui_tab_bar(ctx, test_panel_tabs, &test_panel_tab)
}
```

`ctx` is `&engine_state.ui.ctx`. A `.RESPONSIVE` window fills its rect and
cannot be dragged or resized. Call `ui_layout_row` before a row of widgets.

Source: `game/game_test/test_ui.odin` (`test_ui_draw`).
