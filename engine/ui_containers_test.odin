#+build !js
package engine

import "core:testing"

// Starts one UI frame with the pointer at `mouse` and a fixed logical screen.
// Containers keep their state across frames, so a test can drive a window over
// several calls.
@(private)
_ui_container_test_begin :: proc(ui: ^UI, mouse: UI_Vec2) {
	input_manager: Input_Manager
	_ui_begin(
		ui,
		&input_manager,
		UI_Input_State {
			mouse_position = Vec2{f32(mouse.x), f32(mouse.y)},
			screen_size = Vec2{800, 600},
		},
	)
}

// Returns the pooled container for `title`.
@(private)
_ui_container_test_find :: proc(
	ctx: ^UI_Context,
	title: string,
) -> (
	container: ^UI_Container,
	found: bool,
) {
	index, ok := _ui_pool_get(ctx, ctx.container_pool[:], _ui_get_id(ctx, title))
	if !ok {
		return nil, false
	}
	return &ctx.containers[index], true
}

@(test)
ui_window_draws_and_closes_through_the_close_button :: proc(t: ^testing.T) {
	// Given a window with the pointer over its close button
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {198, 22})
	if ui_window(ctx, "Panel", {10, 10, 200, 150}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 20)
		ui_label(ctx, "Body")
	}
	ui_end(ui)

	container, found := _ui_container_test_find(ctx, "Panel")
	testing.expect(t, found, "expected the window container to exist")
	if !found {
		return
	}
	testing.expect(t, bool(container.open), "expected the window to be open")
	testing.expect_value(t, container.rect, UI_Rect{10, 10, 200, 150})

	// When the pointer releases over the close button
	_ui_container_test_begin(ui, {198, 22})
	ctx.mouse_released_bits = {.LEFT}
	if ui_window(ctx, "Panel", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// Then the window closes
	testing.expect(t, !bool(container.open), "expected the close button to close the window")

	// When the next frame draws the window
	_ui_container_test_begin(ui, {0, 0})
	drawn := ui_window(ctx, "Panel", {10, 10, 200, 150}, {.NO_RESIZE})
	ui_end(ui)

	// Then the window body is skipped
	testing.expect(t, !drawn, "expected a closed window not to draw")
}

@(test)
ui_window_press_on_the_title_takes_focus :: proc(t: ^testing.T) {
	// Given a window with the pointer already over its title
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {30, 20})
	if ui_window(ctx, "Panel", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// When the pointer presses the title
	_ui_container_test_begin(ui, {30, 20})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	if ui_window(ctx, "Panel", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// Then the title holds focus
	testing.expect(t, ctx.focus_id != 0, "expected the title to take focus")
	testing.expect_value(t, ctx.inspect_kind, UI_Widget_Kind.Window_Title)
}

@(test)
ui_window_drag_moves_the_window_by_the_pointer_delta :: proc(t: ^testing.T) {
	// Given a window with the pointer over its title
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {30, 20})
	if ui_window(ctx, "Drag", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// And the pointer pressed the title
	_ui_container_test_begin(ui, {30, 20})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	if ui_window(ctx, "Drag", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// When the pointer moves 20 pixels right and down while held
	_ui_container_test_begin(ui, {50, 40})
	ctx.mouse_down_bits = {.LEFT}
	if ui_window(ctx, "Drag", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// Then the window follows the pointer in the same frame
	container, found := _ui_container_test_find(ctx, "Drag")
	testing.expect(t, found, "expected the window container to exist")
	if found {
		testing.expect_value(t, container.rect, UI_Rect{30, 30, 200, 150})
	}
}

@(test)
ui_window_resize_changes_the_size_by_the_pointer_delta :: proc(t: ^testing.T) {
	// Given a window with the pointer over its resize grip
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {200, 150})
	if ui_window(ctx, "Resize", {10, 10, 200, 150}) {}
	ui_end(ui)

	// And the pointer pressed the grip
	_ui_container_test_begin(ui, {200, 150})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	if ui_window(ctx, "Resize", {10, 10, 200, 150}) {}
	ui_end(ui)

	// When the pointer moves 20 pixels right and down while held
	_ui_container_test_begin(ui, {220, 170})
	ctx.mouse_down_bits = {.LEFT}
	if ui_window(ctx, "Resize", {10, 10, 200, 150}) {}
	ui_end(ui)

	// Then the window grows by the delta
	container, found := _ui_container_test_find(ctx, "Resize")
	testing.expect(t, found, "expected the window container to exist")
	if found {
		testing.expect_value(t, container.rect, UI_Rect{10, 10, 220, 170})
	}
}

@(test)
ui_modal_clears_focus_and_blocks_a_background_window :: proc(t: ^testing.T) {
	// Given a Settings window whose button is under the pointer, and a modal
	// opened on the same frame
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	buttons := []string{"Yes", "No"}
	_ui_container_test_begin(ui, {450, 45})
	alert_result: UI_Result_Set
	if ui_window(ctx, "Settings", {400, 10, 300, 200}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 20)
		alert_result = ui_button(ctx, "Alert")
	}
	ctx.focus_id = UI_Id(1234)
	modal_result := ui_modal(ctx, "Quit", "Quit now?", buttons, {10, 10, 300, 200})
	focus_after_modal := ctx.focus_id
	ui_end(ui)

	testing.expect(t, alert_result == {}, "expected no press before the modal")
	testing.expect_value(t, modal_result, -1)
	testing.expect_value(t, focus_after_modal, UI_Id(0))

	// When the pointer presses the background button while the modal is open
	_ui_container_test_begin(ui, {450, 45})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	if ui_window(ctx, "Settings", {400, 10, 300, 200}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 20)
		alert_result = ui_button(ctx, "Alert")
	}
	modal_result = ui_modal(ctx, "Quit", "Quit now?", buttons, {10, 10, 300, 200})
	ui_end(ui)

	// Then the background button does not hover, focus, or submit
	testing.expect(t, alert_result == {}, "expected the modal to block the background button")
	testing.expect_value(t, modal_result, -1)

	// And the dim layer covers the screen
	dim, found := _ui_test_last_rect_with_color(ctx, UI_Color{0, 0, 0, _UI_MODAL_DIM_ALPHA})
	testing.expect(t, found, "expected the modal to draw a dim layer")
	if found {
		testing.expect_value(t, dim.rect, UI_Rect{0, 0, 800, 600})
	}
}

@(test)
ui_modal_returns_the_pressed_button_index :: proc(t: ^testing.T) {
	// Given a modal with the pointer over its first button
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	buttons := []string{"Yes", "No"}
	_ui_container_test_begin(ui, {150, 159})
	result := ui_modal(ctx, "Quit", "Quit now?", buttons, {100, 100, 300, 200})
	ui_end(ui)

	// Then no button is pressed without a click
	testing.expect_value(t, result, -1)

	// When the pointer presses the first button
	_ui_container_test_begin(ui, {150, 159})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	result = ui_modal(ctx, "Quit", "Quit now?", buttons, {100, 100, 300, 200})
	ui_end(ui)

	// Then the first button index comes back
	testing.expect_value(t, result, 0)
}

@(test)
ui_popup_opens_and_closes_on_a_press_outside :: proc(t: ^testing.T) {
	// Given an open popup at a known rect
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {120, 120})
	ui_open_popup(ctx, "Menu")
	container, found := _ui_container_test_find(ctx, "Menu")
	testing.expect(t, found, "expected the popup container to exist")
	if !found {
		ui_end(ui)
		return
	}
	container.rect = {100, 100, 150, 80}
	drawn := false
	if ui_popup(ctx, "Menu") {
		drawn = true
	}
	ui_end(ui)

	testing.expect(t, drawn, "expected the popup to draw while open")
	testing.expect(t, bool(container.open), "expected the popup to stay open")

	// When the pointer presses outside the popup
	_ui_container_test_begin(ui, {400, 400})
	ctx.hover_root = nil
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	if ui_popup(ctx, "Menu") {}
	ui_end(ui)

	// Then the popup closes
	testing.expect(t, !bool(container.open), "expected the outside press to close the popup")

	// When the next frame draws the popup
	_ui_container_test_begin(ui, {400, 400})
	drawn = false
	if ui_popup(ctx, "Menu") {
		drawn = true
	}
	ui_end(ui)

	// Then nothing is drawn
	testing.expect(t, !drawn, "expected a closed popup not to draw")
}

@(test)
ui_menuitem_submits_and_closes_its_popup :: proc(t: ^testing.T) {
	// Given an open popup with one menu item under the pointer
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {110, 110})
	ui_open_popup(ctx, "Menu")
	container, found := _ui_container_test_find(ctx, "Menu")
	testing.expect(t, found, "expected the menu popup container to exist")
	if !found {
		ui_end(ui)
		return
	}
	container.rect = {100, 100, 150, 80}
	if ui_popup(ctx, "Menu") {
		ui_layout_row(ctx, {-1}, 20)
		ui_menuitem(ctx, "Copy")
	}
	ui_end(ui)

	// When the pointer presses the menu item
	_ui_container_test_begin(ui, {110, 110})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	submitted: UI_Result_Set
	if ui_popup(ctx, "Menu") {
		ui_layout_row(ctx, {-1}, 20)
		submitted = ui_menuitem(ctx, "Copy")
	}
	ui_end(ui)

	// Then the item submits and the popup closes
	testing.expect(t, .SUBMIT in submitted, "expected the menu item to submit")
	testing.expect(t, !bool(container.open), "expected the menu item to close the popup")
}

@(test)
ui_popup_click_on_an_item_stays_inside_the_popup :: proc(t: ^testing.T) {
	// Given an open popup with one button under the pointer
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {110, 110})
	ui_open_popup(ctx, "Menu")
	container, found := _ui_container_test_find(ctx, "Menu")
	testing.expect(t, found, "expected the popup container to exist")
	if !found {
		ui_end(ui)
		return
	}
	container.rect = {100, 100, 150, 80}
	if ui_popup(ctx, "Menu") {
		ui_layout_row(ctx, {-1}, 20)
		ui_button(ctx, "Copy")
	}
	ui_end(ui)

	// When the pointer clicks the item and the popup is drawn again
	_ui_container_test_begin(ui, {110, 110})
	ctx.mouse_pressed_bits = {.LEFT}
	ctx.mouse_down_bits = {.LEFT}
	submitted: UI_Result_Set
	if ui_popup(ctx, "Menu") {
		ui_layout_row(ctx, {-1}, 20)
		submitted = ui_button(ctx, "Copy")
	}
	ui_end(ui)

	// Then the item submits and the popup stays open
	testing.expect(t, .SUBMIT in submitted, "expected the popup item to submit")
	testing.expect(t, bool(container.open), "expected the popup to stay open")
}

@(test)
ui_tooltip_draws_above_a_later_window :: proc(t: ^testing.T) {
	// Given a window and a hovered widget
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {10, 10})
	ctx.hover_id = UI_Id(42)
	if ui_window(ctx, "First", {0, 0, 200, 100}) {}
	commands_before := ctx.command_list.idx

	// When the tooltip is recorded
	ui_tooltip(ctx, "tip", UI_Id(42))

	// Then it adds no command now and draws when the frame ends
	testing.expect_value(t, ctx.command_list.idx, commands_before)
	testing.expect(t, ctx.tooltip_active, "expected the tooltip to be deferred")
	ui_end(ui)
	testing.expect(
		t,
		ctx.command_list.idx > commands_before,
		"expected ui_end to draw the tooltip",
	)
}

@(test)
ui_toast_uses_the_rounded_frame :: proc(t: ^testing.T) {
	// Given a UI frame with one toast
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {0, 0})
	ui_toast(ctx, "Saved", rect = {10, 10, 200, 40})

	// When the frame ends
	ui_end(ui)

	// Then the toast frame carries the style radius
	toast, found := _ui_test_last_rect_with_color(ctx, DARK_THEME.roles[.SURFACE])
	testing.expect(t, found, "expected the toast frame to draw")
	testing.expect(t, toast.corner_radius > 0, "expected the toast frame to be rounded")
}

@(test)
ui_window_opened_after_another_is_last_and_on_top :: proc(t: ^testing.T) {
	// Given an existing window
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "First", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)
	first, found := _ui_container_test_find(ctx, "First")
	testing.expect(t, found, "expected the first window container")
	if !found {
		return
	}

	// When a new window opens in the next frame before the existing window draws
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "Second", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	if ui_window(ctx, "First", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// Then the new window has the higher z index and sorts last at ui_end
	second, second_found := _ui_container_test_find(ctx, "Second")
	testing.expect(t, second_found, "expected the second window container")
	if !second_found {
		return
	}
	testing.expect(
		t,
		second.zindex > first.zindex,
		"expected the new window to have a higher z index",
	)
	testing.expect_value(t, ctx.root_list.idx, i32(2))
	testing.expect(
		t,
		ctx.root_list.items[0] == first,
		"expected the first window before the new one",
	)
	testing.expect(t, ctx.root_list.items[1] == second, "expected the new window last")
}

@(test)
ui_window_hidden_for_a_frame_reopens_on_top :: proc(t: ^testing.T) {
	// Given two overlapping windows where the second is on top
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "First", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	if ui_window(ctx, "Second", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)
	first, first_found := _ui_container_test_find(ctx, "First")
	second, second_found := _ui_container_test_find(ctx, "Second")
	testing.expect(t, first_found && second_found, "expected both window containers")
	if !first_found || !second_found {
		return
	}

	// When the first window is hidden for a frame
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "Second", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// And shown again with the pointer over both windows
	_ui_container_test_begin(ui, {20, 20})
	if ui_window(ctx, "Second", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	if ui_window(ctx, "First", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)

	// Then the reopened window is back on top and owns hover
	testing.expect(
		t,
		first.zindex > second.zindex,
		"expected the reopened window to have a higher z index",
	)
	testing.expect_value(t, ctx.root_list.idx, i32(2))
	testing.expect(t, ctx.root_list.items[0] == second, "expected the other window first")
	testing.expect(t, ctx.root_list.items[1] == first, "expected the reopened window last")
	testing.expect(
		t,
		ctx.next_hover_root == first,
		"expected hover selection to use the reopened window z index",
	)
}

@(test)
ui_popup_opened_after_a_window_is_on_top :: proc(t: ^testing.T) {
	// Given an existing window
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "Panel", {10, 10, 300, 200}, {.NO_RESIZE}) {}
	ui_end(ui)
	panel, found := _ui_container_test_find(ctx, "Panel")
	testing.expect(t, found, "expected the panel container")
	if !found {
		return
	}

	// When a popup opens after the window and draws in the same frame
	_ui_container_test_begin(ui, {120, 120})
	if ui_window(ctx, "Panel", {10, 10, 300, 200}, {.NO_RESIZE}) {}
	ui_open_popup(ctx, "Menu")
	popup, popup_found := _ui_container_test_find(ctx, "Menu")
	testing.expect(t, popup_found, "expected the popup container")
	if !popup_found {
		ui_end(ui)
		return
	}
	popup.rect = {100, 100, 150, 80}
	if ui_popup(ctx, "Menu") {}
	ui_end(ui)

	// Then the popup has the highest z index and sorts last
	testing.expect(
		t,
		popup.zindex > panel.zindex,
		"expected the popup to have a higher z index than the window",
	)
	testing.expect_value(t, ctx.root_list.idx, i32(2))
	testing.expect(t, ctx.root_list.items[0] == panel, "expected the window first")
	testing.expect(t, ctx.root_list.items[1] == popup, "expected the popup last")
}

@(test)
ui_modal_draws_on_top_of_background_windows :: proc(t: ^testing.T) {
	// Given two background windows
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "First", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	if ui_window(ctx, "Second", {20, 20, 200, 150}, {.NO_RESIZE}) {}
	ui_end(ui)
	first, first_found := _ui_container_test_find(ctx, "First")
	second, second_found := _ui_container_test_find(ctx, "Second")
	testing.expect(t, first_found && second_found, "expected both background containers")
	if !first_found || !second_found {
		return
	}

	// When a modal opens over them
	_ui_container_test_begin(ui, {0, 0})
	if ui_window(ctx, "First", {10, 10, 200, 150}, {.NO_RESIZE}) {}
	if ui_window(ctx, "Second", {20, 20, 200, 150}, {.NO_RESIZE}) {}
	ui_modal(ctx, "Confirm", "Continue?", []string{"Yes"}, {100, 100, 300, 160})
	ui_end(ui)

	// Then the modal has the highest z index and draws last
	modal, found := _ui_container_test_find(ctx, "Confirm")
	testing.expect(t, found, "expected the modal container")
	if !found {
		return
	}
	testing.expect(
		t,
		modal.zindex > first.zindex && modal.zindex > second.zindex,
		"expected the modal to have the highest z index",
	)
	testing.expect_value(t, ctx.root_list.idx, i32(3))
	testing.expect(t, ctx.root_list.items[2] == modal, "expected the modal last")
}

@(test)
ui_container_pool_reuses_a_slot_that_is_not_on_the_stack :: proc(t: ^testing.T) {
	// Given every slot was used this frame and two are open ancestors
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	ctx := &ui.ctx
	ctx.frame = 7
	for _, index in ctx.container_pool {
		ctx.container_pool[index].last_update = 7
		ctx.container_pool[index].id = UI_Id(index + 1)
		ctx.containers[index].open = true
	}
	_ui_push(&ctx.container_stack, &ctx.containers[0])
	_ui_push(&ctx.container_stack, &ctx.containers[1])
	defer {
		_ui_pop(&ctx.container_stack)
		_ui_pop(&ctx.container_stack)
	}

	// When a new container asks for a slot
	container := _ui_internal_get_container(ctx, UI_Id(999), {})

	// Then it takes a free slot and leaves the ancestors alone
	testing.expect(t, container != nil)
	testing.expect(t, container != &ctx.containers[0])
	testing.expect(t, container != &ctx.containers[1])
	testing.expect_value(t, ctx.container_pool[0].id, UI_Id(1))
	testing.expect_value(t, ctx.container_pool[1].id, UI_Id(2))
	testing.expect_value(t, ctx.dropped_containers, i32(0))
}
