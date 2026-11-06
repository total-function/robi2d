#+build !js
package engine

@(private)
UI_TEST_TEXT_WIDTH :: 8
@(private)
UI_TEST_TEXT_HEIGHT :: 16

@(private)
_ui_test_text_width :: proc(_: UI_Font, str: string, size: f32) -> i32 {
	return i32(f32(len(str)) * f32(UI_TEST_TEXT_WIDTH) * size / f32(_UI_FONT_SIZE_DEFAULT))
}

@(private)
_ui_test_text_height :: proc(_: UI_Font, size: f32) -> i32 {
	return i32(f32(UI_TEST_TEXT_HEIGHT) * size / f32(_UI_FONT_SIZE_DEFAULT))
}

// Creates a UI for a test. The caller frees it with `_ui_test_destroy`.
@(private)
_ui_test_create :: proc(
	font: Text_Font = TEXT_FONT_DEFAULT,
	font_size: f32 = _UI_FONT_SIZE_DEFAULT,
) -> ^UI {
	ui := new(UI)
	ui_init(ui, font, font_size)
	return ui
}

// Destroys a UI created by `_ui_test_create` and frees it.
@(private)
_ui_test_destroy :: proc(ui: ^UI) {
	ui_destroy(ui)
	free(ui)
}

// Replaces the text callbacks with fixed metrics, so a test needs no renderer
// or font backend.
@(private)
_ui_test_set_deterministic_text :: proc(ui: ^UI) {
	ui.ctx.text_width = _ui_test_text_width
	ui.ctx.text_height = _ui_test_text_height
}

// Creates a UI and starts a frame with deterministic text metrics, one layout
// to draw in, and one hovered root container so widgets react to the mouse.
// Pass the result to `_ui_widget_test_end` when the frame is done.
@(private)
_ui_widget_test_begin :: proc(width: i32 = 400, height: i32 = 400) -> ^UI {
	ui := _ui_test_create()
	_ui_test_set_deterministic_text(ui)

	container := new(UI_Container)
	container.rect = UI_Rect{0, 0, width, height}
	_ui_push(&ui.ctx.container_stack, container)
	ui.ctx.hover_root = container
	ui.ctx.next_hover_root = container

	_ui_push(&ui.ctx.clip_stack, _ui_unclipped_rect)
	_ui_push_layout(&ui.ctx, UI_Rect{0, 0, width, height}, UI_Vec2{})
	return ui
}

// Ends a widget test frame and frees the UI.
@(private)
_ui_widget_test_end :: proc(ui: ^UI) {
	_ui_pop(&ui.ctx.clip_stack)
	_ui_pop(&ui.ctx.layout_stack)
	container := ui.ctx.container_stack.items[ui.ctx.container_stack.idx - 1]
	_ui_pop(&ui.ctx.container_stack)
	free(container)
	_ui_test_destroy(ui)
}

// Moves the pointer into a known position without pressing a button.
@(private)
_ui_test_hover :: proc(ctx: ^UI_Context, position: UI_Vec2) {
	ctx.mouse_pos = position
}

// Sends a left press and hold at `position`.
@(private)
_ui_test_press :: proc(ctx: ^UI_Context, position: UI_Vec2) {
	ctx.mouse_pos = position
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
}

// Sends a left release at `position`.
@(private)
_ui_test_release :: proc(ctx: ^UI_Context, position: UI_Vec2) {
	ctx.mouse_pos = position
	ctx.mouse_released_bits = {.LEFT}
}

// Sends a fast left click at `position`: press and release in one frame.
@(private)
_ui_test_click :: proc(ctx: ^UI_Context, position: UI_Vec2) {
	ctx.mouse_pos = position
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_released_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
}

// Clears the left button state between two frames in one test.
@(private)
_ui_test_clear_mouse :: proc(ctx: ^UI_Context) {
	ctx.mouse_pressed_bits = {}
	ctx.mouse_released_bits = {}
	ctx.mouse_down_bits = {}
}

// Counts the draw commands of one kind in the command list.
@(private)
_ui_test_command_count :: proc(ctx: ^UI_Context, $Type: typeid) -> int {
	count: int
	command: ^UI_Command
	for _ui_next_command(ctx, &command) {
		if _, ok := command.variant.(^Type); ok {
			count += 1
		}
	}
	return count
}

// Returns the last text command in the command list.
@(private)
_ui_test_last_text :: proc(ctx: ^UI_Context) -> (result: UI_Command_Text, found: bool) {
	command: ^UI_Command
	for _ui_next_command(ctx, &command) {
		if text, ok := command.variant.(^UI_Command_Text); ok {
			result = text^
			found = true
		}
	}
	return result, found
}

// Returns the last arc command in the command list.
@(private)
_ui_test_last_arc :: proc(ctx: ^UI_Context) -> (result: UI_Command_Arc, found: bool) {
	command: ^UI_Command
	for _ui_next_command(ctx, &command) {
		if arc, ok := command.variant.(^UI_Command_Arc); ok {
			result = arc^
			found = true
		}
	}
	return result, found
}

// Returns the last filled rect command drawn with `color`.
@(private)
_ui_test_last_rect_with_color :: proc(
	ctx: ^UI_Context,
	color: UI_Color,
) -> (
	result: UI_Command_Rect,
	found: bool,
) {
	command: ^UI_Command
	for _ui_next_command(ctx, &command) {
		if rect, ok := command.variant.(^UI_Command_Rect); ok && rect.color == color {
			result = rect^
			found = true
		}
	}
	return result, found
}
