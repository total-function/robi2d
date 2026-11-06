#+build !js
package engine

import "core:testing"

@(test)
ui_layout_row_splits_negative_widths :: proc(t: ^testing.T) {
	// Given a 100 pixel row with two fill buttons
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	_ui_push_layout(&ui.ctx, {0, 0, 100, 100}, {})
	defer _ui_pop(&ui.ctx.layout_stack)
	ui_layout_row(&ui.ctx, {-1, -1}, 20)

	// When
	first := _ui_layout_next(&ui.ctx)
	second := _ui_layout_next(&ui.ctx)

	// Then both fill buttons share the row and the gap
	testing.expect_value(t, first.w, i32(48))
	testing.expect_value(t, second.w, i32(48))
	testing.expect_value(t, second.x, i32(52))
}

@(test)
ui_layout_row_reserves_fixed_widths_before_fill :: proc(t: ^testing.T) {
	// Given a row with a fixed button before two fill buttons
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	_ui_push_layout(&ui.ctx, {0, 0, 100, 100}, {})
	defer _ui_pop(&ui.ctx.layout_stack)
	ui_layout_row(&ui.ctx, {20, -1, -1}, 20)

	// When
	first := _ui_layout_next(&ui.ctx)
	second := _ui_layout_next(&ui.ctx)
	third := _ui_layout_next(&ui.ctx)

	// Then the fill buttons split the space after the fixed one
	testing.expect_value(t, first.w, i32(20))
	testing.expect_value(t, second.w, i32(36))
	testing.expect_value(t, third.w, i32(36))
	testing.expect_value(t, third.x, i32(64))
}
