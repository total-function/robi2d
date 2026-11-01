package engine

import "core:testing"

@(private)
UI_WIDGET_TEST_TEXT_WIDTH :: 8
@(private)
UI_WIDGET_TEST_TEXT_HEIGHT :: 16

@(private)
_ui_widget_test_text_width :: proc(_: UI_Font, str: string) -> i32 {
	return i32(len(str)) * UI_WIDGET_TEST_TEXT_WIDTH
}

@(private)
_ui_widget_test_text_height :: proc(_: UI_Font) -> i32 {
	return UI_WIDGET_TEST_TEXT_HEIGHT
}

// Starts a UI frame with deterministic text metrics, one layout to draw in, and
// one hovered root container so widgets react to the mouse.
@(private)
_ui_widget_test_begin :: proc(ui: ^UI, width: i32 = 400, height: i32 = 400) {
	ui_init(ui)
	ui.ctx.text_width = _ui_widget_test_text_width
	ui.ctx.text_height = _ui_widget_test_text_height

	container := new(UI_Container)
	container.rect = UI_Rect{0, 0, width, height}
	_ui_push(&ui.ctx.container_stack, container)
	ui.ctx.hover_root = container
	ui.ctx.next_hover_root = container

	_ui_push(&ui.ctx.clip_stack, _ui_unclipped_rect)
	_ui_push_layout(&ui.ctx, UI_Rect{0, 0, width, height}, UI_Vec2{})
}

@(private)
_ui_widget_test_end :: proc(ui: ^UI) {
	_ui_pop(&ui.ctx.clip_stack)
	_ui_pop(&ui.ctx.layout_stack)
	container := ui.ctx.container_stack.items[ui.ctx.container_stack.idx - 1]
	_ui_pop(&ui.ctx.container_stack)
	free(container)
}

@(test)
ui_separator_draws_a_line_and_advances_the_row :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	commands_before := ctx.command_list.idx

	// When
	ui_separator(ctx)

	// Then
	testing.expect(t, ctx.command_list.idx > commands_before, "expected the separator to draw")
	testing.expect(t, _ui_get_layout(ctx).next_row > 0, "expected the row to advance")
}

@(test)
ui_separator_text_draws_two_lines_and_a_label :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	commands_before := ctx.command_list.idx

	// When
	ui_separator_text(ctx, "Audio")

	// Then
	command_count := int(ctx.command_list.idx - commands_before)
	testing.expectf(t, command_count >= 3, "expected at least 3 commands, got %d", command_count)
}

@(test)
ui_button_when_enabled_takes_focus_and_submits :: proc(t: ^testing.T) {
	// Given a button under the mouse and a fresh left press
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.mouse_pos = UI_Vec2{10, 10}
	ctx.mouse_pressed_bits = {.LEFT}
	ui_layout_row(ctx, {-1}, 20)

	// When
	result := ui_button(ctx, "Click")

	// Then
	testing.expect(t, .SUBMIT in result, "expected the button to submit")
	testing.expect(t, ctx.focus_id != 0, "expected the button to take focus")
}

@(test)
ui_button_when_disabled_ignores_the_press :: proc(t: ^testing.T) {
	// Given a button under the mouse and a fresh left press
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.mouse_pos = UI_Vec2{10, 10}
	ctx.mouse_pressed_bits = {.LEFT}
	ui_layout_row(ctx, {-1}, 20)

	// When the button is drawn inside a disabled block
	ui_begin_disabled(ctx)
	result := ui_button(ctx, "Click")
	ui_end_disabled(ctx)

	// Then no hover, no focus, and no submit
	testing.expect(t, result == {}, "expected the disabled button not to submit")
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, ctx.hover_id, UI_Id(0))
	testing.expect_value(t, ctx.disabled_depth, i32(0))
}

@(test)
ui_disabled_color_halves_the_alpha :: proc(t: ^testing.T) {
	// Given a context inside a disabled block
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.disabled_depth = 1

	// When
	color := _ui_disabled_color(ctx, UI_Color{10, 20, 30, 200})

	// Then the RGB values stay and the alpha is halved
	testing.expect_value(t, color.r, u8(10))
	testing.expect_value(t, color.g, u8(20))
	testing.expect_value(t, color.b, u8(30))
	testing.expect_value(t, color.a, u8(100))
}

@(test)
ui_disabled_color_when_enabled_keeps_the_color :: proc(t: ^testing.T) {
	// Given/When
	color := _ui_disabled_color(&UI_Context{}, UI_Color{10, 20, 30, 200})

	// Then
	testing.expect_value(t, color, UI_Color{10, 20, 30, 200})
}

@(test)
ui_same_line_puts_the_next_widget_on_the_same_row :: proc(t: ^testing.T) {
	// Given a row with room for one widget
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {100}, 20)
	first := _ui_layout_next(ctx)

	// When
	ui_same_line(ctx)
	second := _ui_layout_next(ctx)

	// Then
	testing.expect_value(t, second.y, first.y)
	testing.expect_value(t, second.x, first.x + first.w + ctx.style.spacing)
}

@(test)
ui_same_line_when_spacing_is_set_overrides_the_style_spacing :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {100}, 20)
	first := _ui_layout_next(ctx)

	// When
	ui_same_line(ctx, 2)
	second := _ui_layout_next(ctx)

	// Then
	testing.expect_value(t, second.x, first.x + first.w + 2)
}

@(test)
ui_same_line_when_y_offset_is_set_shifts_the_next_widget :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {100}, 20)
	first := _ui_layout_next(ctx)

	// When
	ui_same_line(ctx, y_offset = 3)
	second := _ui_layout_next(ctx)

	// Then
	testing.expect_value(t, second.y, first.y + 3)
}

@(test)
ui_layout_next_when_the_row_is_full_starts_a_new_row :: proc(t: ^testing.T) {
	// Given a row with one slot
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {100}, 20)
	first := _ui_layout_next(ctx)

	// When the next widget is placed without a same-line call
	second := _ui_layout_next(ctx)

	// Then it starts below the first
	testing.expect(t, second.y >= first.y + first.h, "expected the widget to wrap to a new row")
}

@(test)
ui_dummy_reserves_the_requested_height :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)
	first := _ui_layout_next(ctx)

	// When
	ui_dummy(ctx, 0, 30)
	ui_layout_row(ctx, {-1}, 20)
	next := _ui_layout_next(ctx)

	// Then the next row starts below the reserved space
	testing.expect(t, next.y >= first.y + first.h + 30, "expected the dummy to reserve 30 pixels")
}

@(test)
ui_dummy_reserves_the_requested_width :: proc(t: ^testing.T) {
	// Given a row with two slots
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {100, -1}, 20)

	// When the first slot becomes a 40 pixel spacer
	ui_dummy(ctx, 40, 0)
	next := _ui_layout_next(ctx)

	// Then the second slot starts after the spacer
	testing.expect_value(t, next.x, 40 + ctx.style.spacing)
}

@(test)
ui_groupbox_wraps_content_and_restores_the_layout :: proc(t: ^testing.T) {
	// Given a layout
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	layout := _ui_get_layout(ctx)
	body_before := layout.body
	indent_before := layout.indent
	next_row_before := layout.next_row

	// When a groupbox wraps one widget
	ui_begin_groupbox(ctx, "Audio")
	testing.expect_value(t, ctx.groupbox_stack.idx, i32(1))
	testing.expect_value(t, ctx.id_stack.idx, i32(1))
	ui_layout_row(ctx, {-1}, 20)
	_ui_layout_next(ctx)
	ui_end_groupbox(ctx)

	// Then the stacks balance and the parent layout comes back
	testing.expect_value(t, ctx.groupbox_stack.idx, i32(0))
	testing.expect_value(t, ctx.id_stack.idx, i32(0))
	testing.expect_value(t, layout.body, body_before)
	testing.expect_value(t, layout.indent, indent_before)
	testing.expect(t, layout.next_row > next_row_before, "expected the group to advance the row")
}

@(test)
ui_groupbox_when_nested_balances_both_boxes :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx

	// When
	ui_begin_groupbox(ctx, "Outer")
	ui_begin_groupbox(ctx, "Inner")
	testing.expect_value(t, ctx.groupbox_stack.idx, i32(2))
	ui_end_groupbox(ctx)
	ui_end_groupbox(ctx)

	// Then
	testing.expect_value(t, ctx.groupbox_stack.idx, i32(0))
	testing.expect_value(t, ctx.id_stack.idx, i32(0))
}

@(test)
ui_groupbox_draws_the_frame_and_the_title :: proc(t: ^testing.T) {
	// Given
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	commands_before := ctx.command_list.idx

	// When
	ui_begin_groupbox(ctx, "Window")
	ui_end_groupbox(ctx)

	// Then two top segments, the title, and three edges are drawn
	command_count := int(ctx.command_list.idx - commands_before)
	testing.expectf(t, command_count >= 6, "expected at least 6 commands, got %d", command_count)
}

@(test)
ui_update_control_when_hovered_records_the_inspected_widget :: proc(t: ^testing.T) {
	// Given a button under the mouse
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.mouse_pos = UI_Vec2{10, 10}
	ui_layout_row(ctx, {-1}, 20)

	// When
	ui_button(ctx, "Click")

	// Then
	testing.expect(t, ctx.inspect_id != 0, "expected the hovered button to be recorded")
	testing.expect_value(t, ctx.inspect_kind, UI_Widget_Kind.Button)
	testing.expect_value(t, ctx.inspect_rect.w, i32(400))
}

@(test)
ui_begin_when_a_new_frame_starts_clears_the_inspected_widget :: proc(t: ^testing.T) {
	// Given a context with an inspected widget from an earlier frame
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	ui.ctx.inspect_id = 42
	ui.ctx.inspect_kind = .Button
	input_manager: Input_Manager

	// When
	_ui_begin(ui, &input_manager, UI_Input_State{})

	// Then
	testing.expect_value(t, ui.ctx.inspect_id, UI_Id(0))
	testing.expect_value(t, ui.ctx.inspect_kind, UI_Widget_Kind.Unknown)
	testing.expect_value(t, ui.ctx.inspect_rect, UI_Rect{})
}

@(test)
ui_button_press_with_held_pointer_takes_focus :: proc(t: ^testing.T) {
	// Given a real press: both the pressed and the down bits are set
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.mouse_pos = UI_Vec2{10, 10}
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	ui_layout_row(ctx, {-1}, 20)

	// When
	result := ui_button(ctx, "Click")

	// Then the button submits, even though it was not hovered last frame
	testing.expect(t, .SUBMIT in result, "expected the pressed button to submit")
	testing.expect(t, ctx.focus_id != 0, "expected the pressed button to take focus")
}

@(test)
ui_button_ignores_a_stale_hover_id_away_from_the_mouse :: proc(t: ^testing.T) {
	// Given a stale hover id from the previous frame and a press elsewhere
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.mouse_pos = UI_Vec2{300, 300}
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	ctx.hover_id = _ui_get_id(ctx, "Click")
	ui_layout_row(ctx, {-1}, 20)

	// When
	result := ui_button(ctx, "Click")

	// Then the press does not reach the button
	testing.expect(t, result == {}, "expected the stale hover not to submit")
	testing.expect_value(t, ctx.hover_id, UI_Id(0))
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

@(test)
ui_layout_grid_keeps_its_spacing_on_its_own_row :: proc(t: ^testing.T) {
	// Given a theme spacing and a grid that overrides it
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.style.spacing = 2

	// When
	ui_layout_grid(ctx, 2, 10, 20)

	// Then the grid uses its own spacing
	testing.expect_value(t, _ui_layout_spacing(ctx), i32(20))
	first := _ui_layout_next(ctx)
	second := _ui_layout_next(ctx)
	testing.expect_value(t, second.x, first.x + 10 + 20)

	// When a normal row starts
	ui_layout_row(ctx, {-1})

	// Then the theme spacing is back
	testing.expect_value(t, _ui_layout_spacing(ctx), i32(2))
}

@(test)
ui_layout_grid_clamps_more_columns_than_the_width_array :: proc(t: ^testing.T) {
	// Given a grid with more columns than UI_MAX_WIDTHS
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx

	// When
	ui_layout_grid(ctx, UI_MAX_WIDTHS + 8, 10, 4)

	// Then the row is clamped instead of slicing past the array
	testing.expect_value(t, _ui_get_layout(ctx).items, i32(UI_MAX_WIDTHS))
}

@(test)
ui_modal_blocks_a_control_in_another_root :: proc(t: ^testing.T) {
	// Given an open modal and a press over a control in another root
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	modal := new(UI_Container)
	defer free(modal)
	ctx.modal_active = true
	ctx.modal_container = modal
	ctx.mouse_pos = UI_Vec2{10, 10}
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	ui_layout_row(ctx, {-1}, 20)

	// When
	result := ui_button(ctx, "Background")

	// Then the control does not hover, focus, or submit
	testing.expect(t, result == {}, "expected the modal to block the submit")
	testing.expect_value(t, ctx.hover_id, UI_Id(0))
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

@(test)
ui_number_keeps_the_value_when_the_edit_does_not_parse :: proc(t: ^testing.T) {
	// Given an open number edit with invalid text
	ui := new(UI)
	defer free(ui)
	_ui_widget_test_begin(ui)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real = 42
	id := UI_Id(9001)
	ctx.number_edit_id = id
	ctx.number_edit_len = copy(ctx.number_edit_buf[:], "abc")

	// When the edit ends because focus is elsewhere
	_ui_number_textbox(ctx, &value, UI_Rect{0, 0, 100, 20}, id, "%.2f")

	// Then the value is unchanged
	testing.expect_value(t, value, UI_Real(42))
}
