#+build !js
package engine

import "core:testing"

@(private)
_ui_fill_command_buffer :: proc(ctx: ^UI_Context) {
	for _ui_push_command(ctx, UI_Command_Rect) != nil {}
}

@(private)
_ui_push_container_state :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	_ui_push(&ctx.id_stack, UI_Id(1))
	_ui_push_layout(ctx, rect, UI_Vec2{})
}

@(test)
ui_push_command_when_buffer_full_returns_nil_and_counts_drop :: proc(t: ^testing.T) {
	// Given a UI with a full command buffer
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	_ui_fill_command_buffer(&ui.ctx)

	ctx := &ui.ctx
	index_before := ctx.command_list.idx
	dropped_before := ctx.dropped_commands
	remaining := int(UI_COMMAND_LIST_SIZE) - int(index_before)
	canary_len := min(remaining, 64)
	canary: [64]u8
	copy(canary[:canary_len], ctx.command_list.items[int(index_before):][:canary_len])

	// When
	command := _ui_push_command(ctx, UI_Command_Rect)

	// Then
	testing.expect(t, command == nil, "expected a full buffer to reject the command")
	testing.expect_value(t, ctx.command_list.idx, index_before)
	testing.expect_value(t, ctx.dropped_commands, dropped_before + 1)
	for index in 0 ..< canary_len {
		testing.expect_value(t, ctx.command_list.items[int(index_before) + index], canary[index])
	}
}

@(test)
ui_draw_rect_when_buffer_full_skips_draw_and_counts_drop :: proc(t: ^testing.T) {
	// Given a full command buffer and an active clip rect
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	_ui_fill_command_buffer(&ui.ctx)
	ui.ctx.dropped_commands = 0
	_ui_push(&ui.ctx.clip_stack, _ui_unclipped_rect)
	index_before := ui.ctx.command_list.idx

	// When
	_ui_draw_rect(&ui.ctx, UI_Rect{0, 0, 10, 10}, UI_Color{255, 255, 255, 255})

	// Then
	testing.expect_value(t, ui.ctx.command_list.idx, index_before)
	testing.expect_value(t, ui.ctx.dropped_commands, i32(1))
	testing.expect_value(t, ui.ctx.clip_stack.idx, i32(1))
	_ui_pop(&ui.ctx.clip_stack)
}

@(test)
ui_draw_rect_rounds_only_a_fully_visible_rect :: proc(t: ^testing.T) {
	// Given a UI with an unclipped stack
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	_ui_push(&ui.ctx.clip_stack, _ui_unclipped_rect)

	// When a fully visible rect is drawn with a radius
	first := ui.ctx.command_list.idx
	_ui_draw_rect(&ui.ctx, UI_Rect{0, 0, 10, 10}, UI_Color{255, 255, 255, 255}, 4)

	// Then the command keeps the radius
	rounded := (^UI_Command_Rect)(&ui.ctx.command_list.items[first])
	testing.expect_value(t, rounded.corner_radius, i32(4))
	_ui_pop(&ui.ctx.clip_stack)

	// When the same rect is clipped on one side
	_ui_push(&ui.ctx.clip_stack, UI_Rect{0, 0, 5, 20})
	defer _ui_pop(&ui.ctx.clip_stack)
	second := ui.ctx.command_list.idx
	_ui_draw_rect(&ui.ctx, UI_Rect{0, 0, 10, 10}, UI_Color{255, 255, 255, 255}, 4)

	// Then the clipped command drops the radius and keeps the clip
	clipped := (^UI_Command_Rect)(&ui.ctx.command_list.items[second])
	testing.expect_value(t, clipped.corner_radius, i32(0))
	testing.expect_value(t, clipped.rect.w, i32(5))
}

@(test)
ui_root_container_when_head_drops_skips_root :: proc(t: ^testing.T) {
	// Given a full command buffer
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	_ui_fill_command_buffer(&ui.ctx)
	ui.ctx.dropped_commands = 0

	container: UI_Container
	container.rect = UI_Rect{100, 100, 100, 100}

	// When
	_ui_begin_root_container(&ui.ctx, &container)
	_ui_push_container_state(&ui.ctx, container.rect)
	_ui_end_root_container(&ui.ctx)

	// Then
	testing.expect(t, container.head == nil, "expected the head jump to be dropped")
	testing.expect_value(t, ui.ctx.root_list.idx, i32(0))
	testing.expect_value(t, ui.ctx.container_stack.idx, i32(0))
	testing.expect_value(t, ui.ctx.clip_stack.idx, i32(0))
	testing.expect_value(t, ui.ctx.dropped_commands, i32(1))
}

@(test)
ui_root_container_when_tail_drops_removes_root :: proc(t: ^testing.T) {
	// Given a buffer with room for the head jump but not the tail jump
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	ui.ctx.command_list.idx = UI_COMMAND_LIST_SIZE - 1 - i32(size_of(UI_Command_Jump))
	ui.ctx.dropped_commands = 0

	container: UI_Container
	container.rect = UI_Rect{100, 100, 100, 100}

	// When
	_ui_begin_root_container(&ui.ctx, &container)
	head := container.head
	_ui_push_container_state(&ui.ctx, container.rect)
	_ui_end_root_container(&ui.ctx)

	// Then
	testing.expect(t, head != nil, "expected the head jump to fit")
	testing.expect_value(t, ui.ctx.root_list.idx, i32(0))
	testing.expect_value(t, ui.ctx.container_stack.idx, i32(0))
	testing.expect_value(t, ui.ctx.clip_stack.idx, i32(0))
	testing.expect_value(t, ui.ctx.dropped_commands, i32(1))
	testing.expect(
		t,
		head.variant.(^UI_Command_Jump).dst ==
		uintptr(&ui.ctx.command_list.items[ui.ctx.command_list.idx]),
		"expected the head jump to point at the buffer end",
	)
}

@(test)
ui_end_records_dropped_commands_and_begin_resets_them :: proc(t: ^testing.T) {
	// Given a UI that drops one command
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	input_manager: Input_Manager
	_ui_begin(ui, &input_manager, UI_Input_State{})
	_ui_fill_command_buffer(&ui.ctx)
	ui.ctx.dropped_commands = 0

	// When
	_ui_push_command(&ui.ctx, UI_Command_Rect)
	_ui_end(&ui.ctx)

	// Then
	testing.expect_value(t, ui.ctx.last_dropped_commands, i32(1))

	// When the next frame begins
	_ui_begin(ui, &input_manager, UI_Input_State{})

	// Then the current count resets and the previous count is kept
	testing.expect_value(t, ui.ctx.dropped_commands, i32(0))
	testing.expect_value(t, ui.ctx.last_dropped_commands, i32(1))
}

@(test)
ui_pool_init_when_every_slot_was_used_this_frame_reuses_slot_zero :: proc(t: ^testing.T) {
	// Given a pool where every entry was touched on the current frame
	ctx := new(UI_Context)
	defer free(ctx)
	ctx.frame = 7
	items: [2]UI_Pool_Item
	items[0].last_update = 7
	items[1].last_update = 7

	// When
	index := _ui_pool_init(ctx, items[:], 42)

	// Then it picks a valid index instead of writing before the array
	testing.expect_value(t, index, 0)
	testing.expect_value(t, items[0].id, UI_Id(42))
}

@(test)
ui_anchor_rect_places_and_clamps_a_panel :: proc(t: ^testing.T) {
	// Given a small screen and a panel that is wider than it
	screen := UI_Vec2{300, 200}

	// When the panel is anchored to the top left
	rect := ui_anchor_rect(screen, {380, 500}, .Top_Left, 10)

	// Then it fits inside the margins
	testing.expect_value(t, rect, UI_Rect{10, 10, 280, 180})
}

@(test)
ui_anchor_rect_centers_and_uses_the_right_edge :: proc(t: ^testing.T) {
	// Given a large screen and a small panel
	screen := UI_Vec2{1280, 720}
	size := UI_Vec2{400, 200}

	// When
	center := ui_anchor_rect(screen, size, .Middle_Center, 10)
	right := ui_anchor_rect(screen, size, .Top_Right, 10)

	// Then the center and right placements are exact
	testing.expect_value(t, center, UI_Rect{440, 260, 400, 200})
	testing.expect_value(t, right, UI_Rect{870, 10, 400, 200})
}

@(test)
ui_anchor_rect_places_every_anchor :: proc(t: ^testing.T) {
	// Given a 1000x600 screen, a 200x100 panel, and a 10 pixel margin
	screen := UI_Vec2{1000, 600}
	size := UI_Vec2{200, 100}

	// When each anchor places the panel
	expected := [UI_Anchor]UI_Rect {
		.Top_Left      = {10, 10, 200, 100},
		.Top_Center    = {400, 10, 200, 100},
		.Top_Right     = {790, 10, 200, 100},
		.Middle_Left   = {10, 250, 200, 100},
		.Middle_Center = {400, 250, 200, 100},
		.Middle_Right  = {790, 250, 200, 100},
		.Bottom_Left   = {10, 490, 200, 100},
		.Bottom_Center = {400, 490, 200, 100},
		.Bottom_Right  = {790, 490, 200, 100},
	}

	// Then every anchor lands on its edge or corner
	for anchor in UI_Anchor {
		rect := ui_anchor_rect(screen, size, anchor, 10)
		testing.expectf(
			t,
			rect == expected[anchor],
			"anchor %v: expected %v, got %v",
			anchor,
			expected[anchor],
			rect,
		)
	}
}

@(test)
ui_window_responsive_takes_the_new_rect_each_frame :: proc(t: ^testing.T) {
	// Given a responsive window on the first frame
	ui := new(UI)
	defer free(ui)
	ui_init(ui)
	input_manager: Input_Manager
	_ui_begin(ui, &input_manager, UI_Input_State{})
	panel_id := _ui_get_id(&ui.ctx, "Panel")
	if ui_window(&ui.ctx, "Panel", {10, 10, 100, 100}, {.RESPONSIVE, .NO_TITLE, .NO_RESIZE}) {}
	index, found := _ui_pool_get(&ui.ctx, ui.ctx.container_pool[:], panel_id)
	testing.expect_value(t, found, true)
	testing.expect_value(t, ui.ctx.containers[index].rect, UI_Rect{10, 10, 100, 100})
	_ui_end(&ui.ctx)

	// When the next frame passes a larger rect
	_ui_begin(ui, &input_manager, UI_Input_State{})
	if ui_window(&ui.ctx, "Panel", {20, 20, 300, 200}, {.RESPONSIVE, .NO_TITLE, .NO_RESIZE}) {}

	// Then the window follows it instead of keeping the first rect
	testing.expect_value(t, ui.ctx.containers[index].rect, UI_Rect{20, 20, 300, 200})
	_ui_end(&ui.ctx)
}
