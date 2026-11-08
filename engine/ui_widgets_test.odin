#+build !js
package engine

import "core:fmt"
import "core:strings"
import "core:testing"

@(test)
ui_separator_draws_a_line_and_advances_the_row :: proc(t: ^testing.T) {
	// Given
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	commands_before := ctx.command_list.idx

	// When
	ui_separator_text(ctx, "Audio")

	// Then
	command_count := int(ctx.command_list.idx - commands_before)
	testing.expectf(t, command_count >= 3, "expected at least 3 commands, got %d", command_count)
}

//==============================================================================
// FONT SIZE STACK
//==============================================================================

@(test)
ui_push_font_sets_the_text_size_and_pop_restores_it :: proc(t: ^testing.T) {
	// Given a UI with the default font state
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	font_before := ctx.font
	size_before := ctx.font_size
	ui_layout_row(ctx, {-1}, 40)

	// When the font size grows for one label
	ui_push_font(ctx, ctx.font, 32)
	ui_label(ctx, "Big")

	// Then the text command carries the new size
	text, found := _ui_test_last_text(ctx)
	testing.expect(t, found, "expected the label to draw text")
	testing.expect_value(t, text.size, f32(32))
	testing.expect_value(t, ctx.font_size, f32(32))

	// When the pushed state is popped
	ui_pop_font(ctx)

	// Then the previous font and size come back
	testing.expect_value(t, ctx.font_size, size_before)
	testing.expect_value(t, ctx.font, font_before)
	testing.expect_value(t, ctx.font_stack.idx, i32(0))
}

@(test)
ui_text_width_grows_with_the_requested_size :: proc(t: ^testing.T) {
	// Given a context with deterministic text metrics
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx

	// When the same string is measured at two sizes
	small := ctx.text_width(ctx.font, "abcd", 16)
	large := ctx.text_width(ctx.font, "abcd", 32)

	// Then the larger size measures twice as wide
	testing.expect_value(t, large, small * 2)
}

//==============================================================================
// SHADOWS
//==============================================================================

@(test)
ui_draw_control_frame_draws_the_widget_shadow_before_the_frame :: proc(t: ^testing.T) {
	// Given a style with a three pixel shadow
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	shadow_color := UI_Color{1, 2, 3, 128}
	ctx.style.roles[.SHADOW] = shadow_color
	ctx.style.shadow_color = .SHADOW
	ctx.style.shadow_offset = 3
	ui_layout_row(ctx, {-1}, 20)

	// When
	ui_button(ctx, "Shadow")

	// Then the shadow rect sits behind and below the button frame
	shadow, found := _ui_test_last_rect_with_color(ctx, shadow_color)
	testing.expect(t, found, "expected a widget shadow")
	testing.expect_value(t, shadow.rect.x, ctx.last_rect.x + 3)
	testing.expect_value(t, shadow.rect.y, ctx.last_rect.y + 3)
}

@(test)
ui_draw_control_text_draws_the_text_shadow_first :: proc(t: ^testing.T) {
	// Given a style with a two pixel text shadow
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	shadow_color := UI_Color{4, 5, 6, 128}
	ctx.style.roles[.SHADOW] = shadow_color
	ctx.style.text_shadow_color = .SHADOW
	ctx.style.text_shadow_offset = 2
	ui_layout_row(ctx, {-1}, 20)
	texts_before := _ui_test_command_count(ctx, UI_Command_Text)

	// When
	ui_label(ctx, "Shadow")

	// Then the string is drawn twice, once in the shadow color
	testing.expect_value(t, _ui_test_command_count(ctx, UI_Command_Text), texts_before + 2)
	shadow_found: bool
	command: ^UI_Command
	for _ui_next_command(ctx, &command) {
		if text, ok := command.variant.(^UI_Command_Text); ok && text.color == shadow_color {
			shadow_found = true
		}
	}
	testing.expect(t, shadow_found, "expected one text command in the shadow color")
}

//==============================================================================
// MINIMAP
//==============================================================================

@(private)
_ui_minimap_test_make :: proc(width, height: int) -> Minimap {
	return Minimap{width = width, height = height, pixels = make([]Color, width * height)}
}

// _ui_minimap_test_image_count scans the raw command bytes. The normal
// command iterator follows window jumps, so it skips commands inside a window.
@(private)
_ui_minimap_test_image_count :: proc(ctx: ^UI_Context) -> int {
	count := 0
	offset := 0
	for offset < int(ctx.command_list.idx) {
		command := (^UI_Command)(&ctx.command_list.items[offset])
		if _, ok := command.variant.(^UI_Command_Image); ok {
			count += 1
		}
		offset += int(command.command_size)
	}
	return count
}

@(test)
ui_minimap_frame_and_viewport_follow_the_pixel_scale :: proc(t: ^testing.T) {
	// Given a 10x10 minimap at 10 UI pixels per tile
	ui := _ui_widget_test_begin(400, 400)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.screen_size = UI_Vec2{400, 400}
	minimap := _ui_minimap_test_make(10, 10)
	defer delete(minimap.pixels)
	options := UI_Minimap_Options {
		pixel_scale = 10,
		tile_size   = 40,
		anchor      = .Bottom_Right,
		margin      = 10,
	}

	// When the frame and viewport are measured
	frame := _ui_minimap_frame_rect(ctx, minimap, options)
	viewport := _ui_minimap_viewport_rect(ctx, frame, minimap, options)

	// Then the frame holds the padded map and the viewport sits inside it
	expected_size := i32(100 + ctx.style.padding * 2)
	testing.expect_value(t, frame.w, expected_size)
	testing.expect_value(t, frame.h, expected_size)
	testing.expect_value(t, frame.x, 400 - expected_size - 10)
	testing.expect_value(t, frame.y, 400 - expected_size - 10)
	testing.expect_value(t, viewport.x, frame.x + ctx.style.padding)
	testing.expect_value(t, viewport.y, frame.y + ctx.style.padding)
	testing.expect_value(t, viewport.w, i32(100))
	testing.expect_value(t, viewport.h, i32(100))
}

@(test)
ui_minimap_maps_a_click_to_world_and_ignores_a_click_outside :: proc(t: ^testing.T) {
	// Given a scaled minimap with a non-zero tile origin
	ui := _ui_widget_test_begin(400, 400)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.screen_size = UI_Vec2{400, 400}
	minimap := _ui_minimap_test_make(10, 10)
	defer delete(minimap.pixels)
	minimap.origin = {2, 3}
	options := UI_Minimap_Options {
		id          = "test minimap",
		pixel_scale = 10,
		tile_size   = 40,
		anchor      = .Top_Left,
		margin      = 10,
	}
	frame := _ui_minimap_frame_rect(ctx, minimap, options)
	viewport := _ui_minimap_viewport_rect(ctx, frame, minimap, options)
	images_before := _ui_minimap_test_image_count(ctx)

	// When the pointer presses the center of the viewport
	_ui_test_press(ctx, {viewport.x + viewport.w / 2, viewport.y + viewport.h / 2})
	world, clicked := ui_minimap(ctx, &minimap, {0, 0, 400, 400}, options)

	// Then the widget drew the texture and mapped the click to world space
	testing.expect(t, clicked, "a press inside the map must click")
	testing.expectf(t, abs(world.x - 280) < 0.01, "world x: %v", world.x)
	testing.expectf(t, abs(world.y - 320) < 0.01, "world y: %v", world.y)
	testing.expectf(
		t,
		_ui_minimap_test_image_count(ctx) > images_before,
		"the widget must draw the minimap texture",
	)

	// When the pointer presses the frame padding outside the map
	_ui_test_clear_mouse(ctx)
	_ui_test_press(ctx, {frame.x + 1, frame.y + 1})
	_, clicked = ui_minimap(ctx, &minimap, {0, 0, 400, 400}, options)

	// Then the widget does not report a click
	testing.expect(t, !clicked, "a press outside the map must not click")
}

@(test)
ui_minimap_ignores_a_zero_minimap :: proc(t: ^testing.T) {
	// Given a UI and no minimap texture
	ui := _ui_widget_test_begin(400, 400)
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.screen_size = UI_Vec2{400, 400}
	minimap := Minimap{}
	_ui_test_press(ctx, {50, 50})

	// When the widget is drawn
	_, clicked := ui_minimap(ctx, &minimap, {0, 0, 400, 400})

	// Then it draws nothing and reports no click
	testing.expect(t, !clicked)
	testing.expect_value(t, _ui_minimap_test_image_count(ctx), 0)
}

@(test)
ui_button_when_enabled_takes_focus_and_submits :: proc(t: ^testing.T) {
	// Given a button under the mouse and a fresh left press
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	testing.expect_value(t, ctx.inspect_role, UI_Color_Role.ACCENT)
}

@(test)
ui_begin_when_a_new_frame_starts_clears_the_inspected_widget :: proc(t: ^testing.T) {
	// Given a context with an inspected widget from an earlier frame
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	ui.ctx.inspect_id = 42
	ui.ctx.inspect_kind = .Button
	ui.ctx.inspect_role = .ERROR
	input_manager: Input_Manager

	// When
	_ui_begin(ui, &input_manager, UI_Input_State{})

	// Then
	testing.expect_value(t, ui.ctx.inspect_id, UI_Id(0))
	testing.expect_value(t, ui.ctx.inspect_kind, UI_Widget_Kind.Unknown)
	testing.expect_value(t, ui.ctx.inspect_rect, UI_Rect{})
	testing.expect_value(t, ui.ctx.inspect_role, UI_Color_Role.SURFACE)
}

@(test)
ui_button_press_with_held_pointer_takes_focus :: proc(t: ^testing.T) {
	// Given a real press: both the pressed and the down bits are set
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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
	ui := _ui_widget_test_begin()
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

//==============================================================================
// TEXTBOX
//==============================================================================

@(test)
ui_textbox_press_takes_focus :: proc(t: ^testing.T) {
	// Given a text box under the pointer and a fresh press
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	text_buf: [16]u8
	text_len: int
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_press(ctx, {10, 10})

	// When
	result := ui_textbox(ctx, text_buf[:], &text_len)

	// Then the box holds focus and the press is not a submit
	testing.expect(t, ctx.focus_id != 0, "expected the text box to take focus")
	testing.expect(t, .SUBMIT not_in result, "expected a press not to submit")
	testing.expect_value(t, ctx.inspect_kind, UI_Widget_Kind.Textbox)
}

@(test)
ui_textbox_typing_changes_the_buffer :: proc(t: ^testing.T) {
	// Given a focused text box
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	text_buf: [16]u8
	text_len: int
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_press(ctx, {10, 10})
	ui_textbox(ctx, text_buf[:], &text_len)
	_ui_test_clear_mouse(ctx)
	ui_layout_row(ctx, {-1}, 20)
	strings.write_string(&ctx.text_input, "hi")

	// When
	result := ui_textbox(ctx, text_buf[:], &text_len)

	// Then the typed text reaches the buffer
	testing.expect(t, .CHANGE in result, "expected typing to change the text")
	testing.expect_value(t, text_len, 2)
	testing.expect_value(t, string(text_buf[:text_len]), "hi")
}

@(test)
ui_textbox_return_submits_and_clears_focus :: proc(t: ^testing.T) {
	// Given a focused text box with text
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	text_buf: [16]u8
	text_len := copy(text_buf[:], "ok")
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_press(ctx, {10, 10})
	ui_textbox(ctx, text_buf[:], &text_len)
	_ui_test_clear_mouse(ctx)
	ui_layout_row(ctx, {-1}, 20)
	ctx.key_pressed_bits = {.RETURN}

	// When
	result := ui_textbox(ctx, text_buf[:], &text_len)

	// Then the text box submits and gives up focus
	testing.expect(t, .SUBMIT in result, "expected Return to submit")
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

@(test)
ui_textbox_when_disabled_ignores_press_and_typing :: proc(t: ^testing.T) {
	// Given a disabled text box and a click with typed text
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	text_buf: [16]u8
	text_len: int
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_press(ctx, {10, 10})
	strings.write_string(&ctx.text_input, "x")

	// When
	ui_begin_disabled(ctx)
	result := ui_textbox(ctx, text_buf[:], &text_len)
	ui_end_disabled(ctx)

	// Then nothing is focused or changed
	testing.expect(t, result == {}, "expected the disabled text box to do nothing")
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, text_len, 0)
}

//==============================================================================
// LISTBOX
//==============================================================================

@(test)
ui_listbox_click_selects_an_item :: proc(t: ^testing.T) {
	// Given a list with the second item under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items := []string{"Low", "High"}
	selected := 0
	ui_layout_row(ctx, {200}, 100)
	_ui_test_click(ctx, {10, 35})

	// When
	result := ui_listbox(ctx, items, &selected, 20)

	// Then the clicked item is selected
	testing.expect(t, .CHANGE in result, "expected the click to change the selection")
	testing.expect_value(t, selected, 1)
}

@(test)
ui_listbox_click_on_the_selected_item_reports_no_change :: proc(t: ^testing.T) {
	// Given a list whose clicked item is already selected
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items := []string{"Low", "High"}
	selected := 1
	ui_layout_row(ctx, {200}, 100)
	_ui_test_click(ctx, {10, 35})

	// When
	result := ui_listbox(ctx, items, &selected, 20)

	// Then the selection does not change
	testing.expect(t, result == {}, "expected no change for the selected item")
	testing.expect_value(t, selected, 1)
}

@(test)
ui_listbox_when_disabled_ignores_the_click :: proc(t: ^testing.T) {
	// Given a disabled list under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items := []string{"Low", "High"}
	selected := 0
	ui_layout_row(ctx, {200}, 100)
	_ui_test_click(ctx, {10, 35})

	// When
	ui_begin_disabled(ctx)
	result := ui_listbox(ctx, items, &selected, 20)
	ui_end_disabled(ctx)

	// Then the selection stays
	testing.expect(t, result == {}, "expected the disabled list to ignore the click")
	testing.expect_value(t, selected, 0)
}

//==============================================================================
// DROPDOWN
//==============================================================================

@(test)
ui_dropdown_press_opens_the_popup :: proc(t: ^testing.T) {
	// Given a dropdown under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items := []string{"Low", "High"}
	selected := -1
	_ui_test_press(ctx, {10, 10})

	// When
	ui_dropdown(ctx, items, &selected, "Quality")

	// Then the popup is open
	commands_before := ctx.command_list.idx
	container := _ui_internal_get_container(ctx, _ui_get_id(ctx, "dropdown_Quality"), {})
	testing.expect(t, container != nil, "expected the dropdown popup to exist")
	testing.expect(t, container != nil && bool(container.open), "expected the popup to be open")
	testing.expect(t, ctx.command_list.idx >= commands_before, "expected the button to draw")
}

@(test)
ui_dropdown_click_on_an_item_closes_the_popup :: proc(t: ^testing.T) {
	// Given an open dropdown popup with an item under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items := []string{"Low", "High"}
	selected := -1
	_ui_test_press(ctx, {10, 10})
	ui_dropdown(ctx, items, &selected, "Quality")
	container := _ui_internal_get_container(ctx, _ui_get_id(ctx, "dropdown_Quality"), {})
	testing.expect(t, container != nil, "expected the dropdown popup to exist")
	if container == nil {
		return
	}
	container.rect = {100, 100, 200, 200}
	ctx.hover_root = container
	ctx.next_hover_root = container
	_ui_test_release(ctx, {110, 110})

	// When
	ui_dropdown(ctx, items, &selected, "Quality")

	// Then the first item is selected and the popup closes
	testing.expect_value(t, selected, 0)
	testing.expect(t, !bool(container.open), "expected the popup to close after the click")
}

@(test)
ui_dropdown_long_list_scrolls_the_selected_item_into_view :: proc(t: ^testing.T) {
	// Given a long list whose selected item is far down
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items: [40]string
	for index in 0 ..< len(items) {
		items[index] = fmt.tprintf("Item %d", index)
	}
	selected := 30
	_ui_test_press(ctx, {10, 10})

	// When the dropdown opens
	ui_dropdown(ctx, items[:], &selected, "Long")

	// Then the popup is capped in height and scrolled to the selected row
	container := _ui_internal_get_container(ctx, _ui_get_id(ctx, "dropdown_Long"), {})
	testing.expect(t, container != nil, "expected the dropdown popup to exist")
	if container == nil {
		return
	}
	testing.expect(
		t,
		container.rect.h <= i32(_UI_DROPDOWN_MAX_HEIGHT),
		"expected the popup height to be capped",
	)
	item_height := _ui_dropdown_item_height(ctx)
	view_height := container.rect.h - ctx.style.padding * 2
	item_top := i32(selected) * item_height
	item_bottom := item_top + item_height
	testing.expect(t, container.scroll.y > 0, "expected the list to scroll")
	testing.expect(
		t,
		item_top >= container.scroll.y,
		"expected the selected row below the view top",
	)
	testing.expect(
		t,
		item_bottom <= container.scroll.y + view_height,
		"expected the selected row above the view bottom",
	)
}

@(test)
ui_dropdown_when_disabled_does_not_open :: proc(t: ^testing.T) {
	// Given a disabled dropdown under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	items := []string{"Low", "High"}
	selected := -1
	_ui_test_press(ctx, {10, 10})

	// When
	ui_begin_disabled(ctx)
	ui_dropdown(ctx, items, &selected, "Quality")
	ui_end_disabled(ctx)

	// Then no popup is open
	index, found := _ui_pool_get(ctx, ctx.container_pool[:], _ui_get_id(ctx, "dropdown_Quality"))
	testing.expect(
		t,
		!found || !bool(ctx.containers[index].open),
		"expected the popup to stay closed",
	)
}

//==============================================================================
// SLIDER
//==============================================================================

@(test)
ui_slider_press_sets_the_value_under_the_pointer :: proc(t: ^testing.T) {
	// Given a slider under the pointer with the left button held
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {200, 10})

	// When
	result := ui_slider(ctx, &value, 0, 100)

	// Then the value follows the pointer and the slider takes focus
	testing.expect(t, .CHANGE in result, "expected the slider to change")
	testing.expect_value(t, value, UI_Real(50))
	testing.expect(t, ctx.focus_id != 0, "expected the slider to take focus")
}

@(test)
ui_slider_rounds_the_value_to_the_step :: proc(t: ^testing.T) {
	// Given a slider with a 25 unit step and the pointer at 53
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {213, 10})

	// When
	ui_slider(ctx, &value, 0, 100, 25)

	// Then the value lands on the step below
	testing.expect_value(t, value, UI_Real(50))
}

@(test)
ui_slider_clamps_the_value_to_the_range :: proc(t: ^testing.T) {
	// Given a value above the range
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real = 500
	ui_layout_row(ctx, {-1}, 20)

	// When
	result := ui_slider(ctx, &value, 0, 100)

	// Then the value is clamped and reported as a change
	testing.expect_value(t, value, UI_Real(100))
	testing.expect(t, .CHANGE in result, "expected the clamp to report a change")
}

@(test)
ui_slider_when_disabled_ignores_the_pointer :: proc(t: ^testing.T) {
	// Given a disabled slider under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {200, 10})

	// When
	ui_begin_disabled(ctx)
	result := ui_slider(ctx, &value, 0, 100)
	ui_end_disabled(ctx)

	// Then the value and focus stay
	testing.expect(t, result == {}, "expected the disabled slider to do nothing")
	testing.expect_value(t, value, UI_Real(0))
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

//==============================================================================
// NUMBER
//==============================================================================

@(test)
ui_number_drag_changes_the_value_by_the_step :: proc(t: ^testing.T) {
	// Given a number field focused with the pointer moving right
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})
	ctx.mouse_delta = UI_Vec2{2, 0}

	// When
	result := ui_number(ctx, &value, 0.5)

	// Then the value follows the drag
	testing.expect(t, .CHANGE in result, "expected the drag to change the value")
	testing.expect_value(t, value, UI_Real(1))
	testing.expect(t, ctx.focus_id != 0, "expected the number field to take focus")
}

@(test)
ui_number_hover_does_not_change_the_value :: proc(t: ^testing.T) {
	// Given a number field under the pointer without a press
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_hover(ctx, {10, 10})
	ctx.mouse_delta = UI_Vec2{5, 0}

	// When
	result := ui_number(ctx, &value, 0.5)

	// Then nothing changes
	testing.expect(t, result == {}, "expected hover not to change the value")
	testing.expect_value(t, value, UI_Real(0))
}

@(test)
ui_number_when_disabled_ignores_the_drag :: proc(t: ^testing.T) {
	// Given a disabled number field with the pointer held
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	value: UI_Real
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})
	ctx.mouse_delta = UI_Vec2{2, 0}

	// When
	ui_begin_disabled(ctx)
	result := ui_number(ctx, &value, 0.5)
	ui_end_disabled(ctx)

	// Then the value stays
	testing.expect(t, result == {}, "expected the disabled field to do nothing")
	testing.expect_value(t, value, UI_Real(0))
}

//==============================================================================
// CHECKBOX
//==============================================================================

@(test)
ui_checkbox_click_toggles_the_state :: proc(t: ^testing.T) {
	// Given an unchecked box under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	state: bool
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	result := ui_checkbox(ctx, "Enabled", &state)

	// Then the box is checked and it took focus
	testing.expect(t, .CHANGE in result, "expected the click to change the box")
	testing.expect_value(t, state, true)
	testing.expect(t, ctx.focus_id != 0, "expected the checkbox to take focus")
}

@(test)
ui_checkbox_when_disabled_ignores_the_click :: proc(t: ^testing.T) {
	// Given a disabled box under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	state: bool
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	ui_begin_disabled(ctx)
	result := ui_checkbox(ctx, "Enabled", &state)
	ui_end_disabled(ctx)

	// Then the state and focus stay
	testing.expect(t, result == {}, "expected the disabled box to do nothing")
	testing.expect_value(t, state, false)
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

//==============================================================================
// TOGGLE
//==============================================================================

@(test)
ui_toggle_click_flips_the_state :: proc(t: ^testing.T) {
	// Given a toggle in the off state under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	state: bool
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	result := ui_toggle(ctx, "Mute", &state)

	// Then the toggle is on and it took focus
	testing.expect(t, .CHANGE in result, "expected the click to change the toggle")
	testing.expect_value(t, state, true)
	testing.expect(t, ctx.focus_id != 0, "expected the toggle to take focus")
}

@(test)
ui_toggle_when_disabled_ignores_the_click :: proc(t: ^testing.T) {
	// Given a disabled toggle under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	state: bool
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	ui_begin_disabled(ctx)
	result := ui_toggle(ctx, "Mute", &state)
	ui_end_disabled(ctx)

	// Then the state and focus stay
	testing.expect(t, result == {}, "expected the disabled toggle to do nothing")
	testing.expect_value(t, state, false)
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

//==============================================================================
// RADIO
//==============================================================================

@(private)
_UI_Test_Mode :: enum {
	Low,
	High,
}

@(test)
ui_radio_click_selects_another_option :: proc(t: ^testing.T) {
	// Given a radio group on Low with the High option under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	mode := _UI_Test_Mode.Low
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	result := ui_radio(ctx, "High", &mode, .High)

	// Then High is selected and the radio took focus
	testing.expect(t, .CHANGE in result, "expected the click to change the option")
	testing.expect_value(t, mode, _UI_Test_Mode.High)
	testing.expect(t, ctx.focus_id != 0, "expected the radio to take focus")
}

@(test)
ui_radio_click_on_the_selected_option_reports_no_change :: proc(t: ^testing.T) {
	// Given a radio group already on High
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	mode := _UI_Test_Mode.High
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	result := ui_radio(ctx, "High", &mode, .High)

	// Then the option is unchanged
	testing.expect(t, result == {}, "expected no change for the selected option")
	testing.expect_value(t, mode, _UI_Test_Mode.High)
}

@(test)
ui_radio_when_disabled_ignores_the_click :: proc(t: ^testing.T) {
	// Given a disabled radio group under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	mode := _UI_Test_Mode.Low
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When
	ui_begin_disabled(ctx)
	result := ui_radio(ctx, "High", &mode, .High)
	ui_end_disabled(ctx)

	// Then the option and focus stay
	testing.expect(t, result == {}, "expected the disabled radio to do nothing")
	testing.expect_value(t, mode, _UI_Test_Mode.Low)
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
}

//==============================================================================
// PROGRESS BAR
//==============================================================================

@(test)
ui_progressbar_draws_a_fill_for_the_value :: proc(t: ^testing.T) {
	// Given an empty command list and a half full bar
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)

	// When
	ui_progressbar(ctx, 50, 100)

	// Then one accent rect covers half the bar
	fill, found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.ACCENT])
	testing.expect(t, found, "expected the bar to draw a fill")
	testing.expect_value(t, fill.rect.w, i32(200))
}

@(test)
ui_progressbar_when_empty_draws_no_fill :: proc(t: ^testing.T) {
	// Given a bar at zero
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)

	// When
	ui_progressbar(ctx, 0, 100)

	// Then no accent rect is drawn
	_, found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.ACCENT])
	testing.expect(t, !found, "expected no fill at zero")
}

@(test)
ui_progressbar_when_over_max_clamps_the_fill :: proc(t: ^testing.T) {
	// Given a value above the maximum
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)

	// When
	ui_progressbar(ctx, 200, 100)

	// Then the fill stays inside the bar
	fill, found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.ACCENT])
	testing.expect(t, found, "expected a clamped fill")
	testing.expect_value(t, fill.rect.w, i32(400))
}

@(test)
ui_progressbar_draws_the_overlay_text :: proc(t: ^testing.T) {
	// Given a bar with an overlay
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)
	texts_before := _ui_test_command_count(ctx, UI_Command_Text)

	// When
	ui_progressbar(ctx, 25, 100, "25%")

	// Then one more text command is drawn
	testing.expect_value(t, _ui_test_command_count(ctx, UI_Command_Text), texts_before + 1)
}

//==============================================================================
// SPINNER
//==============================================================================

@(test)
ui_spinner_draws_an_accent_arc_and_a_label :: proc(t: ^testing.T) {
	// Given a spinner slot and a fixed frame time
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.time = 0.25
	ui_layout_row(ctx, {-1}, 20)
	texts_before := _ui_test_command_count(ctx, UI_Command_Text)

	// When
	ui_spinner(ctx, "Loading")

	// Then one accent arc and one label are drawn
	arc, found := _ui_test_last_arc(ctx)
	testing.expect(t, found, "expected the spinner to draw an arc")
	testing.expect_value(t, arc.color, ctx.style.roles[.ACCENT])
	testing.expect_value(t, _ui_test_command_count(ctx, UI_Command_Text), texts_before + 1)
}

@(test)
ui_spinner_advances_the_arc_start_angle_with_elapsed_time :: proc(t: ^testing.T) {
	// Given a spinner drawn at time zero
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.time = 0
	ui_layout_row(ctx, {-1}, 20)
	ui_spinner(ctx, "")
	first, found := _ui_test_last_arc(ctx)
	testing.expect(t, found, "expected the first arc to draw")

	// When the frame time advances
	ctx.command_list.idx = 0
	ctx.time = 0.5
	ui_layout_row(ctx, {-1}, 20)
	ui_spinner(ctx, "")
	second: UI_Command_Arc
	second, found = _ui_test_last_arc(ctx)

	// Then the arc turns
	testing.expect(t, found, "expected the second arc to draw")
	testing.expect(
		t,
		second.start_angle > first.start_angle,
		"expected the arc to turn with elapsed time",
	)
}

//==============================================================================
// TAB BAR
//==============================================================================

@(test)
ui_tab_bar_click_switches_the_active_tab :: proc(t: ^testing.T) {
	// Given a tab bar with the second tab under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	tabs := []string{"One", "Two"}
	active := 0
	_ui_test_click(ctx, {250, 10})

	// When
	ui_tab_bar(ctx, tabs, &active)

	// Then the second tab is active
	testing.expect_value(t, active, 1)
}

@(test)
ui_tab_bar_when_widths_are_zero_sizes_each_tab_to_its_label :: proc(t: ^testing.T) {
	// Given a tab bar with text-sized tabs and the first tab active
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	tabs := []string{"One", "Two"}
	widths := []i32{0, 0}
	active := 0
	ctx.mouse_pos = UI_Vec2{300, 300}

	// When
	ui_tab_bar(ctx, tabs, &active, widths)

	// Then the active frame is as wide as its label plus padding
	frame, found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.ACCENT])
	testing.expect(t, found, "expected the active tab frame")
	expected_width := i32(len(tabs[0])) * UI_TEST_TEXT_WIDTH + ctx.style.padding * 2
	testing.expect_value(t, frame.rect.w, expected_width)

	// And the second tab starts after the first
	text, text_found := _ui_test_last_text(ctx)
	testing.expect(t, text_found, "expected the second tab label")
	testing.expect_value(t, text.pos.x, expected_width + ctx.style.spacing + ctx.style.padding)
}

@(test)
ui_tab_bar_when_disabled_keeps_the_active_tab :: proc(t: ^testing.T) {
	// Given a disabled tab bar with the second tab under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	tabs := []string{"One", "Two"}
	active := 0
	_ui_test_click(ctx, {250, 10})

	// When
	ui_begin_disabled(ctx)
	ui_tab_bar(ctx, tabs, &active)
	ui_end_disabled(ctx)

	// Then the active tab stays
	testing.expect_value(t, active, 0)
}

//==============================================================================
// TOOLTIP
//==============================================================================

@(test)
ui_tooltip_defers_when_the_widget_is_hovered :: proc(t: ^testing.T) {
	// Given a hovered widget
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.mouse_pos = UI_Vec2{40, 50}
	ctx.hover_id = 77
	commands_before := ctx.command_list.idx

	// When
	ui_tooltip(ctx, "Tip", 77)

	// Then the tooltip is recorded for ui_end and adds no command now
	testing.expect_value(t, ctx.command_list.idx, commands_before)
	testing.expect(t, ctx.tooltip_active, "expected the tooltip to be deferred")
}

@(test)
ui_tooltip_draws_nothing_for_another_widget :: proc(t: ^testing.T) {
	// Given a hovered widget with a different id
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.hover_id = 77
	commands_before := ctx.command_list.idx

	// When
	ui_tooltip(ctx, "Tip", 78)

	// Then no command is added
	testing.expect_value(t, ctx.command_list.idx, commands_before)
}

//==============================================================================
// TOAST
//==============================================================================

@(test)
ui_toast_copies_the_text_and_counts_down :: proc(t: ^testing.T) {
	// Given an empty toast list
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx

	// When
	ui_toast(ctx, "Saved", duration_frames = 2)

	// Then the toast is live
	testing.expect_value(t, len(ctx.toasts), 1)
	testing.expect_value(t, ctx.toasts[0].text, "Saved")
	testing.expect_value(t, ctx.toasts[0].lifetime, i32(2))

	// When the toast is drawn
	_ui_draw_toasts(ctx)

	// Then one frame was used
	testing.expect_value(t, ctx.toasts[0].lifetime, i32(1))

	// When the last frame is drawn
	_ui_draw_toasts(ctx)

	// Then the toast is gone
	testing.expect_value(t, len(ctx.toasts), 0)
}

@(test)
ui_toast_when_full_drops_the_oldest :: proc(t: ^testing.T) {
	// Given a full toast list
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	texts := [UI_MAX_TOASTS + 1]string{"one", "two", "three", "four", "five"}
	for text in texts {
		ui_toast(ctx, text, duration_frames = 10)
	}

	// Then the oldest toast was dropped
	testing.expect_value(t, len(ctx.toasts), int(UI_MAX_TOASTS))
	testing.expect_value(t, ctx.toasts[0].text, "two")
}

@(test)
ui_toast_centers_the_default_rect_on_the_screen :: proc(t: ^testing.T) {
	// Given a screen and a toast with the default rect
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ctx.screen_size = UI_Vec2{800, 600}
	ui_toast(ctx, "Top", duration_frames = 10)

	// When
	_ui_draw_toasts(ctx)

	// Then the toast is centered at the top
	rect, found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.SURFACE])
	testing.expect(t, found, "expected the toast frame to draw")
	testing.expect_value(t, rect.rect.x, i32(240))
	testing.expect_value(t, rect.rect.y, i32(16))
}

//==============================================================================
// IMAGE
//==============================================================================

@(test)
ui_image_draws_the_texture_in_the_layout_slot :: proc(t: ^testing.T) {
	// Given an image in the next layout slot
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 40)
	images_before := _ui_test_command_count(ctx, UI_Command_Image)

	// When
	ui_image(ctx, Texture{}, Rect{0, 0, 16, 16})

	// Then one image command is added
	testing.expect_value(t, _ui_test_command_count(ctx, UI_Command_Image), images_before + 1)
}

@(test)
ui_image_when_disabled_halves_the_tint_alpha :: proc(t: ^testing.T) {
	// Given a disabled image block
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 40)

	// When
	ui_begin_disabled(ctx)
	ui_image(ctx, Texture{}, Rect{0, 0, 16, 16})
	ui_end_disabled(ctx)

	// Then the tint alpha is halved
	command: ^UI_Command
	image_command: ^UI_Command_Image
	for _ui_next_command(ctx, &command) {
		if image, ok := command.variant.(^UI_Command_Image); ok {
			image_command = image
		}
	}
	testing.expect(t, image_command != nil, "expected the image command to draw")
	if image_command != nil {
		testing.expect_value(t, image_command.tint, UI_Color{255, 255, 255, 128})
	}
}

//==============================================================================
// HEADER AND TREENODE
//==============================================================================

@(test)
ui_header_click_toggles_the_open_state :: proc(t: ^testing.T) {
	// Given a header under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When the header is clicked
	first := ui_header(ctx, "Audio")

	// Then the click is stored and the next frame reports it open
	testing.expect(t, .ACTIVE not_in first, "expected the click frame to report the old state")
	_ui_test_clear_mouse(ctx)
	ui_layout_row(ctx, {-1}, 20)
	second := ui_header(ctx, "Audio")
	testing.expect(t, .ACTIVE in second, "expected the header to open")

	// When the header is clicked again
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 54})
	third := ui_header(ctx, "Audio")

	// Then the next frame reports it closed
	testing.expect(t, .ACTIVE in third, "expected the open header to report its old state")
	_ui_test_clear_mouse(ctx)
	ui_layout_row(ctx, {-1}, 20)
	fourth := ui_header(ctx, "Audio")
	testing.expect(t, .ACTIVE not_in fourth, "expected the second click to close the header")
}

@(test)
ui_treenode_indents_its_content_while_open :: proc(t: ^testing.T) {
	// Given a treenode under the pointer
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	ui_layout_row(ctx, {-1}, 20)
	_ui_test_click(ctx, {10, 10})

	// When the treenode opens
	if ui_treenode(ctx, "Node") != nil {
		// Then the content is indented and the id scope is pushed
		testing.expect_value(t, _ui_get_layout(ctx).indent, ctx.style.indent)
		testing.expect_value(t, ctx.id_stack.idx, i32(1))
	}

	// And the deferred end restores both
	testing.expect_value(t, _ui_get_layout(ctx).indent, i32(0))
	testing.expect_value(t, ctx.id_stack.idx, i32(0))
}

//==============================================================================
// HUD WINDOW
//==============================================================================

@(test)
ui_hud_window_draws_its_content_without_a_title :: proc(t: ^testing.T) {
	// Given a HUD window
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	commands_before := ctx.command_list.idx

	// When
	drawn: bool
	if ui_hud_window(ctx, "HUD", {0, 0, 200, 100}) {
		drawn = true
		ui_label(ctx, "Body")
	}

	// Then the window stays open and draws its body
	testing.expect(t, drawn, "expected the HUD window to draw")
	testing.expect(t, ctx.command_list.idx > commands_before, "expected the HUD body to draw")
}

@(test)
ui_radio_inner_marker_uses_the_style_radius :: proc(t: ^testing.T) {
	// Given a selected radio button
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	mode: int = 0
	ui_radio(ctx, "One", &mode, 0)

	// Then the inner marker keeps the rounded style
	inner, found := _ui_test_last_rect_with_color(ctx, DARK_THEME.roles[.ON_SURFACE])
	testing.expect(t, found, "expected the radio marker to draw")
	testing.expect_value(t, inner.corner_radius, i32(2))
}
