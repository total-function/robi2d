#+build !js
package engine

import "core:fmt"
import "core:testing"

@(private)
_UI_Nav_Test_Gamepad :: struct {
	connected:  bool,
	has_events: bool,
	went_down:  [Gamepad_Button]bool,
	held:       [Gamepad_Button]bool,
	axis_x:     f32,
	axis_y:     f32,
}

// Thread-local state isolates each parallel test thread from the fake backend.
@(private, thread_local)
_ui_nav_test_gamepad: _UI_Nav_Test_Gamepad

@(private)
_ui_nav_test_gamepad_is_connected :: proc(gamepad: Gamepad_Index) -> bool {
	return gamepad == 0 && _ui_nav_test_gamepad.connected
}

@(private)
_ui_nav_test_gamepad_has_events :: proc() -> bool {
	return _ui_nav_test_gamepad.has_events
}

@(private)
_ui_nav_test_gamepad_button_went_down :: proc(
	gamepad: Gamepad_Index,
	button: Gamepad_Button,
) -> bool {
	return gamepad == 0 && _ui_nav_test_gamepad.went_down[button]
}

@(private)
_ui_nav_test_gamepad_button_is_held :: proc(
	gamepad: Gamepad_Index,
	button: Gamepad_Button,
) -> bool {
	return gamepad == 0 && _ui_nav_test_gamepad.held[button]
}

@(private)
_ui_nav_test_gamepad_get_axis :: proc(gamepad: Gamepad_Index, axis: Gamepad_Axis) -> f32 {
	if gamepad != 0 {
		return 0
	}
	#partial switch axis {
	case .Left_Stick_X:
		return _ui_nav_test_gamepad.axis_x
	case .Left_Stick_Y:
		return _ui_nav_test_gamepad.axis_y
	}
	return 0
}

@(private)
_ui_nav_test_clear_gamepad :: proc() {
	_ui_nav_test_gamepad.has_events = false
	_ui_nav_test_gamepad.went_down = {}
	_ui_nav_test_gamepad.held = {}
	_ui_nav_test_gamepad.axis_x = 0
	_ui_nav_test_gamepad.axis_y = 0
}

when ODIN_TEST {
	@(private)
	@(init)
	_ui_nav_test_init_gamepad :: proc "contextless" () {
		// Install the fake backend once before the test threads start, so tests
		// never swap global function pointers while another test reads them.
		_gamepad_backend = Gamepad_Backend {
			is_connected     = _ui_nav_test_gamepad_is_connected,
			has_events       = _ui_nav_test_gamepad_has_events,
			button_went_down = _ui_nav_test_gamepad_button_went_down,
			button_is_held   = _ui_nav_test_gamepad_button_is_held,
			get_axis         = _ui_nav_test_gamepad_get_axis,
		}
	}
}

@(private)
_ui_nav_test_begin :: proc(
	ui: ^UI,
	input_manager: ^Input_Manager,
	events: []Event = nil,
	time: f64 = 0,
	mouse: Vec2 = {0, 0},
	modifiers: bit_set[Keyboard_Modifier] = {},
) {
	_input_begin(input_manager, events)
	_ui_begin(
		ui,
		input_manager,
		UI_Input_State {
			mouse_position = mouse,
			modifiers = modifiers,
			screen_size = Vec2{800, 600},
			time = time,
		},
	)
}

@(private)
_ui_nav_test_begin_event :: proc(
	ui: ^UI,
	input_manager: ^Input_Manager,
	event: Event,
	time: f64 = 0,
	modifiers: bit_set[Keyboard_Modifier] = {},
) {
	events: [2]Event
	event_count := 1
	events[0] = event
	// Release the key in the same frame so a pressed edge does not leave a
	// held key behind for later frames.
	if key_event, is_key_down := event.(Event_Key_Went_Down); is_key_down {
		events[1] = Event_Key_Went_Up {
			key = key_event.key,
		}
		event_count = 2
	}
	_input_begin(input_manager, events[:event_count])
	_ui_begin(
		ui,
		input_manager,
		UI_Input_State {
			mouse_position = {0, 0},
			modifiers = modifiers,
			screen_size = Vec2{800, 600},
			time = time,
		},
	)
	input_manager.events = nil
}

@(private)
_ui_nav_test_draw_buttons :: proc(
	ctx: ^UI_Context,
	title: string,
	rect: UI_Rect,
	labels: []string,
	default_index: int = -1,
) {
	if ui_window(ctx, title, rect, {.NO_RESIZE}) {
		for label, index in labels {
			ui_layout_row(ctx, {-1}, 24)
			options := UI_Options{.ALIGN_CENTER}
			if index == default_index {
				options += {.DEFAULT_FOCUS}
			}
			ui_button(ctx, label, options = options)
		}
	}
}

@(private)
_ui_nav_test_open_popup :: proc(ctx: ^UI_Context) -> ^UI_Container {
	for index in 0 ..< int(ctx.root_list.idx) {
		container := ctx.root_list.items[index]
		if container != nil && container.is_popup && bool(container.open) {
			return container
		}
	}
	return nil
}

@(test)
ui_nav_directional_moves_by_geometry_from_the_first_item :: proc(t: ^testing.T) {
	// Given a 2x2 grid of buttons with no initial focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	window_rect := UI_Rect{40, 40, 320, 180}

	draw_grid :: proc(ctx: ^UI_Context, rect: UI_Rect) {
		if ui_window(ctx, "Grid", rect, {.NO_RESIZE}) {
			ui_layout_row(ctx, {120, 120}, 24)
			ui_button(ctx, "A", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
			ui_button(ctx, "B")
			ui_layout_row(ctx, {120, 120}, 24)
			ui_button(ctx, "C")
			ui_button(ctx, "D")
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_grid(ctx, window_rect)
	ui_end(ui)
	// Then the default focus item is selected before navigation starts
	first_id := ctx.nav_items[0].id
	testing.expect_value(t, ctx.nav_id, first_id)
	testing.expect(t, ctx.nav_active, "expected the first item to be active")

	// When Right is pressed
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Right})
	draw_grid(ctx, window_rect)
	ui_end(ui)
	// Then focus moves to the neighbour in the same row
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)

	// And Down moves to the item below it, not the one under the first column
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_grid(ctx, window_rect)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[3].id)

	// And Left moves back across the row
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Left})
	draw_grid(ctx, window_rect)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[2].id)

	// And Down on the last row stays put
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_grid(ctx, window_rect)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[2].id)
}

@(test)
ui_nav_tab_wraps_inside_the_focused_scope :: proc(t: ^testing.T) {
	// Given two windows, where the left window owns the focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	left_labels := []string{"L1", "L2"}
	right_labels := []string{"R1", "R2"}

	draw_both :: proc(ctx: ^UI_Context, left, right: []string) {
		_ui_nav_test_draw_buttons(ctx, "Left", {20, 20, 160, 120}, left, 0)
		_ui_nav_test_draw_buttons(ctx, "Right", {400, 20, 160, 120}, right, -1)
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_both(ctx, left_labels, right_labels)
	ui_end(ui)
	left_ids: [2]UI_Id
	left_ids[0] = ctx.nav_items[0].id
	left_ids[1] = ctx.nav_items[1].id
	ui_nav_focus(ctx, left_ids[0])
	_ui_nav_test_begin(ui, &input_manager)
	draw_both(ctx, left_labels, right_labels)
	ui_end(ui)
	left_first := ctx.nav_id
	// Then the left item owns the focus
	testing.expect_value(t, left_first, left_ids[0])

	// When Tab moves forward
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Tab})
	draw_both(ctx, left_labels, right_labels)
	ui_end(ui)
	// Then it moves to the next item in the same window
	testing.expect_value(t, ctx.nav_id, left_ids[1])

	// And Tab wraps to the first item of the same window
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Tab})
	draw_both(ctx, left_labels, right_labels)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, left_ids[0])

	// And Shift+Tab wraps backward to the last item of the same window
	_ui_nav_test_begin_event(
		ui,
		&input_manager,
		Event_Key_Went_Down{key = .Tab},
		modifiers = {.Shift},
	)
	draw_both(ctx, left_labels, right_labels)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, left_ids[1])
}

@(test)
ui_nav_modal_traps_focus_and_activates_with_confirm :: proc(t: ^testing.T) {
	// Given a background window and a modal dialog
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	buttons := []string{"Yes", "No"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", {20, 20, 160, 120}, []string{"A", "B"})
	ui_modal(ctx, "Confirm", "Continue?", buttons, {240, 160, 300, 160})
	ui_end(ui)
	modal, found := _ui_container_test_find(ctx, "Confirm")
	// Then the modal takes initial focus
	testing.expect(t, found, "expected the modal container")
	if !found {
		return
	}
	testing.expect(t, ctx.nav_id != 0, "expected modal initial focus")
	first_modal_id := ctx.nav_id

	// When Tab moves through the modal
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Tab})
	_ui_nav_test_draw_buttons(ctx, "Background", {20, 20, 160, 120}, []string{"A", "B"})
	ui_modal(ctx, "Confirm", "Continue?", buttons, {240, 160, 300, 160})
	ui_end(ui)
	// Then Tab moves inside the modal and keeps focus there
	testing.expect(t, ctx.nav_id != first_modal_id, "expected Tab to move inside the modal")
	focused := false
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].id == ctx.nav_id {
			focused = ctx.nav_items[index].root == modal
		}
	}
	testing.expect(t, focused, "expected focus to stay in the modal root")

	// And Tab wraps to the first modal button
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Tab})
	_ui_nav_test_draw_buttons(ctx, "Background", {20, 20, 160, 120}, []string{"A", "B"})
	ui_modal(ctx, "Confirm", "Continue?", buttons, {240, 160, 300, 160})
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, first_modal_id)

	// When Confirm is pressed, the first modal button returns index 0
	result := -1
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	_ui_nav_test_draw_buttons(ctx, "Background", {20, 20, 160, 120}, []string{"A", "B"})
	result = ui_modal(ctx, "Confirm", "Continue?", buttons, {240, 160, 300, 160})
	ui_end(ui)
	// Then the first modal button returns index 0
	testing.expect_value(t, result, 0)
}

@(test)
ui_nav_default_focus_wins_initial_selection :: proc(t: ^testing.T) {
	// Given a new window whose second button has DEFAULT_FOCUS
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two", "Three"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 240, 160}, labels, 1)
	ui_end(ui)

	// Then the default item is selected when the window opens
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)
	testing.expect(t, ctx.nav_active, "expected default focus to be active")

	// And a later frame keeps the selection
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 240, 160}, labels, 1)
	ui_end(ui)
	// Then the selection survives the next frame
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)
}

@(test)
ui_nav_button_checkbox_radio_and_toggle_respond :: proc(t: ^testing.T) {
	// Given a window with a button, checkbox, radio, and toggle
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	button_result: UI_Result_Set
	checkbox_result: UI_Result_Set
	radio_result: UI_Result_Set
	toggle_result: UI_Result_Set
	checked := false
	radio_value := _UI_Test_Mode.Low
	toggled := false

	draw_controls :: proc(
		ctx: ^UI_Context,
		button_result: ^UI_Result_Set,
		checkbox_result: ^UI_Result_Set,
		radio_result: ^UI_Result_Set,
		toggle_result: ^UI_Result_Set,
		checked: ^bool,
		radio_value: ^_UI_Test_Mode,
		toggled: ^bool,
	) {
		if ui_window(ctx, "Controls", {40, 40, 320, 240}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			button_result^ = ui_button(ctx, "Go", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
			ui_layout_row(ctx, {-1}, 24)
			checkbox_result^ = ui_checkbox(ctx, "Check", checked)
			ui_layout_row(ctx, {-1}, 24)
			radio_result^ = ui_radio(ctx, "High", radio_value, .High)
			ui_layout_row(ctx, {-1}, 24)
			toggle_result^ = ui_toggle(ctx, "Mute", toggled)
		}
	}

	// When the first item gets focus and Confirm is pressed
	_ui_nav_test_begin(ui, &input_manager)
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	button_result = {}
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	// Then the button submits
	testing.expect(t, .SUBMIT in button_result, "expected the button to submit")

	// And moving to the checkbox and confirming toggles it
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	checkbox_result = {}
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	// Then confirming the checkbox toggles it
	testing.expect(t, .CHANGE in checkbox_result, "expected the checkbox to change")
	testing.expect_value(t, checked, true)

	// And confirming the radio selects it
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	radio_result = {}
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	// Then confirming the radio selects it
	testing.expect(t, .CHANGE in radio_result, "expected the radio to change")
	testing.expect_value(t, radio_value, _UI_Test_Mode.High)

	// And Right and Left adjust the toggle value
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Right})
	toggle_result = {}
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	// Then Right turns the toggle on
	testing.expect(t, .CHANGE in toggle_result, "expected Right to change the toggle")
	testing.expect_value(t, toggled, true)

	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Left})
	toggle_result = {}
	draw_controls(
		ctx,
		&button_result,
		&checkbox_result,
		&radio_result,
		&toggle_result,
		&checked,
		&radio_value,
		&toggled,
	)
	ui_end(ui)
	// Then Left turns the toggle off
	testing.expect(t, .CHANGE in toggle_result, "expected Left to change the toggle")
	testing.expect_value(t, toggled, false)
}

@(test)
ui_nav_slider_and_number_adjust_with_horizontal_keys :: proc(t: ^testing.T) {
	// Given a slider and a number field
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	slider_value := UI_Real(50)
	number_value := UI_Real(1)
	slider_result: UI_Result_Set
	number_result: UI_Result_Set

	draw_values :: proc(
		ctx: ^UI_Context,
		slider_value: ^UI_Real,
		number_value: ^UI_Real,
		slider_result: ^UI_Result_Set,
		number_result: ^UI_Result_Set,
	) {
		if ui_window(ctx, "Values", {40, 40, 320, 180}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			slider_result^ = ui_slider(
				ctx,
				slider_value,
				0,
				100,
				25,
				options = {.ALIGN_CENTER, .DEFAULT_FOCUS},
			)
			ui_layout_row(ctx, {-1}, 24)
			number_result^ = ui_number(ctx, number_value, 0.5)
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_values(ctx, &slider_value, &number_value, &slider_result, &number_result)
	ui_end(ui)

	// When Right is pressed on the focused slider
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Right})
	slider_result = {}
	draw_values(ctx, &slider_value, &number_value, &slider_result, &number_result)
	ui_end(ui)
	// Then Right increases the slider by its step
	testing.expect(t, .CHANGE in slider_result, "expected the slider to change")
	testing.expect_value(t, slider_value, UI_Real(75))

	// And Down moves to the number field and Right adjusts it by the step
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_values(ctx, &slider_value, &number_value, &slider_result, &number_result)
	ui_end(ui)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Right})
	number_result = {}
	draw_values(ctx, &slider_value, &number_value, &slider_result, &number_result)
	ui_end(ui)
	// Then Right increases the number by its step
	testing.expect(t, .CHANGE in number_result, "expected the number to change")
	testing.expect_value(t, number_value, UI_Real(1.5))

	// And Left adjusts it back
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Left})
	draw_values(ctx, &slider_value, &number_value, &slider_result, &number_result)
	ui_end(ui)
	// Then Left decreases the number back to its starting value
	testing.expect_value(t, number_value, UI_Real(1.0))
}

@(test)
ui_nav_listbox_tabs_dropdown_header_and_treenode_respond :: proc(t: ^testing.T) {
	// Given a listbox with two rows
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	items := []string{"Low", "High"}
	selected := 0
	list_result: UI_Result_Set

	draw_list :: proc(ctx: ^UI_Context, items: []string, selected: ^int, result: ^UI_Result_Set) {
		if ui_window(ctx, "List", {40, 40, 240, 160}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 100)
			result^ = ui_listbox(ctx, items, selected, 20)
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_list(ctx, items, &selected, &list_result)
	ui_end(ui)
	first_row_id := ctx.nav_items[0].id
	ui_nav_focus(ctx, first_row_id)
	_ui_nav_test_begin(ui, &input_manager)
	draw_list(ctx, items, &selected, &list_result)
	ui_end(ui)
	// When Down moves from the focused first row
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_list(ctx, items, &selected, &list_result)
	ui_end(ui)
	// Then the second row is selected
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	list_result = {}
	draw_list(ctx, items, &selected, &list_result)
	ui_end(ui)
	// Then Confirm changes the selected row
	testing.expect(t, .CHANGE in list_result, "expected the list selection to change")
	testing.expect_value(t, selected, 1)

	// Given a tab bar
	tabs := []string{"One", "Two"}
	active := 0
	draw_tabs :: proc(ctx: ^UI_Context, tabs: []string, active: ^int) {
		if ui_window(ctx, "Tabs", {40, 40, 280, 120}, {.NO_RESIZE}) {
			ui_tab_bar(ctx, tabs, active)
		}
	}
	_ui_nav_test_begin(ui, &input_manager)
	draw_tabs(ctx, tabs, &active)
	ui_end(ui)
	ui_nav_focus(ctx, ctx.nav_items[0].id)
	_ui_nav_test_begin(ui, &input_manager)
	draw_tabs(ctx, tabs, &active)
	ui_end(ui)
	// When Right and Confirm choose the second tab
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Right})
	draw_tabs(ctx, tabs, &active)
	ui_end(ui)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_tabs(ctx, tabs, &active)
	ui_end(ui)
	// Then the second tab becomes active
	testing.expect_value(t, active, 1)

	// Given a header and a treenode
	header_result: UI_Result_Set
	draw_headers :: proc(ctx: ^UI_Context, result: ^UI_Result_Set) {
		if ui_window(ctx, "Headers", {40, 40, 300, 180}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			result^ = ui_header(ctx, "Audio", {.DEFAULT_FOCUS})
			if ui_treenode(ctx, "Node") != nil {
				ui_layout_row(ctx, {-1}, 24)
				ui_label(ctx, "Child")
			}
		}
	}
	_ui_nav_test_begin(ui, &input_manager)
	draw_headers(ctx, &header_result)
	ui_end(ui)
	// When Confirm toggles the focused header
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	header_result = {}
	draw_headers(ctx, &header_result)
	ui_end(ui)
	_ui_nav_test_begin(ui, &input_manager)
	draw_headers(ctx, &header_result)
	ui_end(ui)
	// Then the next frame reports the header open
	testing.expect(t, .ACTIVE in header_result, "expected the header to open")

	// Given a dropdown
	drop_items := []string{"Low", "High"}
	drop_selected := 0
	draw_dropdown :: proc(ctx: ^UI_Context, items: []string, selected: ^int) {
		if ui_window(ctx, "Drop", {40, 40, 320, 160}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1})
			ui_dropdown(ctx, items, selected, "Quality")
		}
	}
	_ui_nav_test_begin(ui, &input_manager)
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	ui_nav_focus(ctx, ctx.nav_items[0].id)
	_ui_nav_test_begin(ui, &input_manager)
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	dropdown_id := ctx.nav_id
	// When Confirm opens the popup
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	popup := _ui_nav_test_open_popup(ctx)
	// Then the popup opens and focuses its first item
	testing.expect(t, popup != nil, "expected the dropdown popup")
	if popup == nil {
		return
	}
	testing.expect(t, bool(popup.open), "expected the popup to open")
	testing.expect(t, ctx.nav_id != dropdown_id, "expected the popup to take focus")
	popup_first_id := ctx.nav_id
	// When Down moves to the second item and Confirm selects it
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	testing.expect(t, ctx.nav_id != popup_first_id, "expected Down to move in the popup")
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	// Then the selection changes, the popup closes, and focus returns to the button
	testing.expect_value(t, drop_selected, 1)
	testing.expect(t, !bool(popup.open), "expected the popup to close after selection")
	testing.expect_value(t, ctx.nav_id, dropdown_id)

	// And the next frame keeps focus on the button even though its label changed
	_ui_nav_test_begin(ui, &input_manager)
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, dropdown_id)
	testing.expect(t, ctx.nav_active, "expected the dropdown button focus to survive")
}

@(test)
ui_nav_textbox_edit_mode_keeps_arrows_in_the_caret :: proc(t: ^testing.T) {
	// Given a focused text box next to a button
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	text_buf: [32]u8
	text_len := copy(text_buf[:], "hello")
	text_result: UI_Result_Set
	button_result: UI_Result_Set

	draw_text :: proc(
		ctx: ^UI_Context,
		text_buf: []u8,
		text_len: ^int,
		text_result: ^UI_Result_Set,
		button_result: ^UI_Result_Set,
	) {
		if ui_window(ctx, "Edit", {40, 40, 320, 140}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			text_result^ = ui_textbox(ctx, text_buf, text_len)
			ui_layout_row(ctx, {-1}, 24)
			button_result^ = ui_button(ctx, "Other")
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	ui_nav_focus(ctx, ctx.nav_items[0].id)
	_ui_nav_test_begin(ui, &input_manager)
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	textbox_id := ctx.nav_id
	// Then the textbox takes nav focus
	testing.expect(t, textbox_id != 0, "expected the textbox to take nav focus")

	// When Enter starts editing
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	// Then the textbox enters edit mode and keeps nav focus
	testing.expect_value(t, ctx.focus_id, textbox_id)
	testing.expect_value(t, ctx.nav_id, textbox_id)

	// Then typing changes the buffer
	_ui_nav_test_begin_event(ui, &input_manager, Event_Text_Input{typed = '!'})
	text_result = {}
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	testing.expect(t, .CHANGE in text_result, "expected typing to change the text")
	testing.expect_value(t, string(text_buf[:text_len]), "hello!")

	// And arrows move the caret, not the navigation selection
	selection_before := ctx.textbox_state.selection[0]
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Left})
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, textbox_id)
	testing.expect(
		t,
		ctx.textbox_state.selection[0] != selection_before,
		"expected the caret to move",
	)

	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, textbox_id)

	// When Enter confirms the edit and then Escape cancels the next edit
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	text_result = {}
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	// Then Enter submits and leaves edit mode
	testing.expect(t, .SUBMIT in text_result, "expected Enter to submit the edit")
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, ctx.nav_id, textbox_id)

	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	testing.expect_value(t, ctx.focus_id, textbox_id)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Escape})
	text_result = {}
	draw_text(ctx, text_buf[:], &text_len, &text_result, &button_result)
	ui_end(ui)
	// Then Escape leaves edit mode and is consumed by the textbox
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect(t, .SUBMIT not_in text_result, "expected Escape not to submit")
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected the textbox to consume back")
}

@(test)
ui_nav_mouse_move_hides_navigation_and_unfocus_clears_it :: proc(t: ^testing.T) {
	// Given a window with an active navigation focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	menu_id := ctx.nav_id
	second_id := ctx.nav_items[1].id
	testing.expect(t, menu_id != 0, "expected default focus")
	testing.expect(t, ui_nav_is_active(ctx), "expected active nav focus")

	// When the mouse moves
	mouse_events := [1]Event{Event_Mouse_Move{position = {100, 100}}}
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {100, 100})
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	// Then focus is hidden, nav_id is remembered, and Gameplay is not blocked
	testing.expect_value(t, ctx.nav_id, menu_id)
	testing.expect(t, !ctx.nav_active, "expected mouse movement to hide nav focus")
	testing.expect(t, !ui_nav_is_active(ctx), "expected nav focus to be hidden")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay active with hidden focus",
	)
	_, ring_found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.FOCUS_RING])
	testing.expect(t, !ring_found, "expected hidden focus to draw no focus ring")

	// When a direction key arrives after mouse movement
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	// Then focus is shown again and moves from the remembered selection
	testing.expect_value(t, ctx.nav_id, second_id)
	testing.expect(t, ctx.nav_active, "expected the next navigation key to show focus")

	// When the window loses focus
	_ui_nav_test_begin_event(ui, &input_manager, Event_Window_Unfocused{})
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	// Then window unfocus clears both visible and remembered focus
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
	testing.expect(t, !ctx.nav_active, "expected window unfocus to clear nav focus")
}

@(test)
ui_nav_mouse_move_while_direction_is_held_keeps_focus_hidden :: proc(t: ^testing.T) {
	// Given a window with an active navigation focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	first_id := ctx.nav_id
	second_id := ctx.nav_items[1].id

	// When Down is pressed and held
	hold_events := [1]Event{Event_Key_Went_Down{key = .Down}}
	_ui_nav_test_begin(ui, &input_manager, hold_events[:])
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, second_id)
	testing.expect(t, ctx.nav_active, "expected held Down to show focus")

	// When the mouse moves while Down is still held
	mouse_events := [1]Event{Event_Mouse_Move{position = {100, 100}}}
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {100, 100})
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	// Then the held direction does not reactivate focus or block gameplay
	testing.expect_value(t, ctx.nav_id, second_id)
	testing.expect(t, !ctx.nav_active, "expected held direction to keep focus hidden")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay active with hidden focus",
	)
	_, ring_found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.FOCUS_RING])
	testing.expect(t, !ring_found, "expected hidden focus to draw no focus ring")

	// When Down is released and a fresh Up key arrives
	release_events := [1]Event{Event_Key_Went_Up{key = .Down}}
	_ui_nav_test_begin(ui, &input_manager, release_events[:])
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	testing.expect(t, !ctx.nav_active, "expected focus to stay hidden after release")
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Up})
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	// Then the fresh key shows focus again and moves from the remembered item
	testing.expect_value(t, ctx.nav_id, first_id)
	testing.expect(t, ctx.nav_active, "expected fresh direction to show hidden focus")
}

@(test)
ui_nav_scrolls_the_focused_widget_into_view :: proc(t: ^testing.T) {
	// Given a short window with ten stacked buttons
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"0", "1", "2", "3", "4", "5", "6", "7", "8", "9"}
	window_rect := UI_Rect{40, 40, 260, 120}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "List", window_rect, labels)
	ui_end(ui)
	last_id := ctx.nav_items[len(labels) - 1].id
	ui_nav_focus(ctx, last_id)

	// When the last button draws as focused
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "List", window_rect, labels)
	ui_end(ui)
	// Then the window scrolls down
	container, found := _ui_container_test_find(ctx, "List")
	testing.expect(t, found, "expected the window container")
	if !found {
		return
	}
	testing.expect(t, container.scroll.y > 0, "expected the window to scroll down")

	// Then the next frame places the focused button inside the body
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "List", window_rect, labels)
	ui_end(ui)
	last := ctx.nav_items[len(labels) - 1]
	testing.expect(
		t,
		last.rect.y >= container.body.y &&
		last.rect.y + last.rect.h <= container.body.y + container.body.h,
		"expected the focused button inside the visible body",
	)
}

@(test)
ui_nav_clears_when_the_focused_widget_disappears :: proc(t: ^testing.T) {
	// Given a window with a focused button
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager

	_ui_nav_test_begin(ui, &input_manager)
	if ui_window(ctx, "Gone", {40, 40, 220, 120}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 24)
		ui_button(ctx, "Here", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
	}
	ui_end(ui)
	testing.expect(t, ctx.nav_id != 0, "expected the button to be focused")

	// When the button is not drawn on the next frame
	_ui_nav_test_begin(ui, &input_manager)
	if ui_window(ctx, "Gone", {40, 40, 220, 120}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 24)
		ui_label(ctx, "No button")
	}
	ui_end(ui)

	// Then focus clears
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
	testing.expect(t, !ctx.nav_active, "expected missing widget focus to clear")
}

@(test)
ui_nav_back_and_popup_close_are_handled :: proc(t: ^testing.T) {
	// Given a window with a focused button
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"Run"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Back", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)

	// When Escape is pressed with no consumer
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Escape})
	_ui_nav_test_draw_buttons(ctx, "Back", {40, 40, 220, 120}, labels, 0)
	// Then back reaches game code
	testing.expect(t, ui_nav_back_pressed(ctx), "expected back to reach game code")
	ui_end(ui)

	// Given an open dropdown popup
	drop_items := []string{"Low", "High"}
	drop_selected := 0
	draw_dropdown :: proc(ctx: ^UI_Context, items: []string, selected: ^int) {
		if ui_window(ctx, "DropBack", {40, 40, 320, 160}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1})
			ui_dropdown(ctx, items, selected, "Quality")
		}
	}
	_ui_nav_test_begin(ui, &input_manager)
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	ui_nav_focus(ctx, ctx.nav_items[0].id)
	_ui_nav_test_begin(ui, &input_manager)
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	dropdown_id := ctx.nav_id
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	popup := _ui_nav_test_open_popup(ctx)
	// Then the dropdown popup opens
	testing.expect(t, popup != nil && bool(popup.open), "expected the popup to open")

	// When Escape is pressed
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Escape})
	draw_dropdown(ctx, drop_items, &drop_selected)
	ui_end(ui)
	// Then Escape closes the popup, consumes back, and restores the button focus
	testing.expect(t, popup != nil && !bool(popup.open), "expected Escape to close the popup")
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected the popup to consume back")
	testing.expect_value(t, ctx.nav_id, dropdown_id)
}

@(test)
ui_nav_ignores_input_when_the_ui_layer_is_blocked :: proc(t: ^testing.T) {
	// Given a focused button and a blocked UI layer
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)
	focus_before := ctx.nav_id
	testing.expect(t, focus_before != 0, "expected default focus")

	// When the UI layer is blocked and Down and Escape arrive
	input_block_layers(&input_manager, {.UI})
	blocked_events := [2]Event {
		Event_Key_Went_Down{key = .Down},
		Event_Key_Went_Down{key = .Escape},
	}
	_ui_nav_test_begin(ui, &input_manager, blocked_events[:])
	_ui_nav_test_draw_buttons(ctx, "Menu", {40, 40, 220, 140}, labels, 0)
	ui_end(ui)

	// Then nav input is ignored
	testing.expect_value(t, ctx.nav_id, focus_before)
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected no back press while blocked")
}

@(test)
ui_nav_held_direction_waits_for_the_repeat_delay :: proc(t: ^testing.T) {
	// Given three stacked buttons and a held Down key
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two", "Three"}
	window_rect := UI_Rect{40, 40, 220, 180}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Repeat", window_rect, labels, 0)
	ui_end(ui)
	first_id := ctx.nav_id
	second_id := ctx.nav_items[1].id
	third_id := ctx.nav_items[2].id
	// Then the default focus item is selected
	testing.expect_value(t, ctx.nav_id, first_id)

	// When Down goes down and stays held
	down_events := [1]Event{Event_Key_Went_Down{key = .Down}}
	_ui_nav_test_begin(ui, &input_manager, down_events[:], time = 0)
	_ui_nav_test_draw_buttons(ctx, "Repeat", window_rect, labels, 0)
	ui_end(ui)
	// Then the first press moves to the second item
	testing.expect_value(t, ctx.nav_id, second_id)

	// When less than the delay has passed
	_ui_nav_test_begin(ui, &input_manager, time = 0.1)
	_ui_nav_test_draw_buttons(ctx, "Repeat", window_rect, labels, 0)
	ui_end(ui)
	// Then the selection stays put
	testing.expect_value(t, ctx.nav_id, second_id)

	// And the hold passes the delay
	_ui_nav_test_begin(ui, &input_manager, time = 0.6)
	_ui_nav_test_draw_buttons(ctx, "Repeat", window_rect, labels, 0)
	ui_end(ui)
	// Then the held direction repeats to the third item
	testing.expect_value(t, ctx.nav_id, third_id)

	// And the key release clears the held state
	release_events := [1]Event{Event_Key_Went_Up{key = .Down}}
	_ui_nav_test_begin(ui, &input_manager, release_events[:], time = 0.6)
	_ui_nav_test_draw_buttons(ctx, "Repeat", window_rect, labels, 0)
	ui_end(ui)
	testing.expect_value(t, ctx.key_down_bits, UI_Key_Set{})
}

@(test)
ui_nav_gamepad_dpad_stick_shoulders_confirm_and_back :: proc(t: ^testing.T) {
	// Given a fake gamepad and two stacked buttons with default focus
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.connected = true
	defer {
		_ui_nav_test_clear_gamepad()
		_ui_nav_test_gamepad.connected = false
	}
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two"}
	window_rect := UI_Rect{40, 40, 220, 140}
	button_results: [2]UI_Result_Set

	draw_buttons :: proc(
		ctx: ^UI_Context,
		rect: UI_Rect,
		labels: []string,
		results: ^[2]UI_Result_Set,
	) {
		if ui_window(ctx, "Pad", rect, {.NO_RESIZE}) {
			for label, index in labels {
				ui_layout_row(ctx, {-1}, 24)
				options := UI_Options{.ALIGN_CENTER}
				if index == 0 {
					options += {.DEFAULT_FOCUS}
				}
				results[index] = ui_button(ctx, label, options = options)
			}
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	first_id := ctx.nav_id
	// Then the default focus item is selected
	testing.expect(t, first_id != 0, "expected default gamepad focus")

	// When the D-pad goes down
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Left_Face_Down] = true
	_ui_nav_test_gamepad.held[.Left_Face_Down] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	// Then focus moves to the second button
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)

	// When South confirms the focused button
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Down] = true
	button_results = {}
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	// Then South submits the focused button
	testing.expect(t, .SUBMIT in button_results[1], "expected South to submit")

	// When the left stick stays below the deadzone
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.axis_y = UI_NAV_STICK_DEADZONE - 0.05
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	// Then the stick below the deadzone does not move focus
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)

	// When the left stick moves above the deadzone
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.axis_y = -(UI_NAV_STICK_DEADZONE + 0.25)
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	// Then the stick moves focus to the first item
	testing.expect_value(t, ctx.nav_id, first_id)

	// When the right shoulder is pressed
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Shoulder] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	// Then linear navigation moves to the second item
	testing.expect_value(t, ctx.nav_id, ctx.nav_items[1].id)

	// When the left shoulder is pressed
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Left_Shoulder] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	ui_end(ui)
	// Then linear navigation moves back to the first item
	testing.expect_value(t, ctx.nav_id, first_id)

	// When East is pressed
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Right] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_buttons(ctx, window_rect, labels, &button_results)
	// Then East reaches game code as back
	testing.expect(t, ui_nav_back_pressed(ctx), "expected East to send back")
	ui_end(ui)
}

@(test)
ui_nav_focus_draws_a_focus_ring_distinct_from_hover :: proc(t: ^testing.T) {
	// Given a window with a button and no initial focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One"}
	window_rect := UI_Rect{40, 40, 220, 120}

	_ui_nav_test_begin(ui, &input_manager, mouse = {120, 80})
	_ui_nav_test_draw_buttons(ctx, "Look", window_rect, labels)
	ui_end(ui)
	button_rect := ctx.nav_items[0].rect
	button_id := ctx.nav_items[0].id
	center := Vec2{f32(button_rect.x + button_rect.w / 2), f32(button_rect.y + button_rect.h / 2)}

	// When the button draws only with the mouse hovered
	_ui_nav_test_begin(ui, &input_manager, mouse = center)
	_ui_nav_test_draw_buttons(ctx, "Look", window_rect, labels)
	ui_end(ui)
	hover_rect, hover_found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.ACCENT_HOVER])
	_, hover_ring_found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.FOCUS_RING])
	// Then hover uses the hover role and draws no focus ring
	testing.expect_value(t, ctx.hover_id, button_id)
	testing.expect(t, hover_found, "expected the hover frame")
	testing.expect(t, !hover_ring_found, "expected hover to draw no focus ring")

	// When the button draws with nav focus
	ui_nav_focus(ctx, button_id)
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Look", window_rect, labels)
	ui_end(ui)
	ring, ring_found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.FOCUS_RING])
	focus_rect, focus_found := _ui_test_last_rect_with_color(ctx, ctx.style.roles[.ACCENT_FOCUS])
	// Then nav focus uses the focus role and draws a ring around the widget
	testing.expect(t, ring_found, "expected a focus ring")
	testing.expect(t, ring.rect.w > button_rect.w, "expected the ring around the widget")
	testing.expect(t, focus_found, "expected the focus frame")
	testing.expect(
		t,
		hover_rect.color != focus_rect.color,
		"expected hover and focus colors to differ",
	)
}

@(test)
ui_nav_works_in_a_panel_inside_a_modal :: proc(t: ^testing.T) {
	// Given a modal window with a button inside a panel
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	submitted: UI_Result_Set
	window_rect := UI_Rect{40, 40, 320, 180}

	draw_modal_panel :: proc(ctx: ^UI_Context, rect: UI_Rect, submitted: ^UI_Result_Set) {
		if ui_window(ctx, "ModalPanel", rect, {.NO_RESIZE}) {
			ui_begin_panel(ctx, "Body")
			ui_layout_row(ctx, {-1}, 24)
			submitted^ = ui_button(ctx, "Inside", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
			ui_end_panel(ctx)
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_modal_panel(ctx, window_rect, &submitted)
	ui_end(ui)
	modal, found := _ui_container_test_find(ctx, "ModalPanel")
	inside_id := ctx.nav_id
	// Then the panel button takes default focus
	testing.expect(t, found, "expected the modal container")
	testing.expect(t, inside_id != 0, "expected the panel button to take nav focus")
	if !found {
		return
	}

	// When Confirm is pressed while its root is the modal container
	ctx.modal_active = true
	ctx.modal_container = modal
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	ctx.modal_active = true
	ctx.modal_container = modal
	submitted = {}
	draw_modal_panel(ctx, window_rect, &submitted)
	ui_end(ui)
	// Then the button submits and keeps nav focus
	testing.expect(t, .SUBMIT in submitted, "expected the panel button to submit")
	testing.expect_value(t, ctx.nav_id, inside_id)
}

@(test)
ui_nav_back_under_modal_does_not_close_a_background_popup :: proc(t: ^testing.T) {
	// Given a background popup and a modal dialog open at the same time
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager

	draw_popup_and_modal :: proc(ctx: ^UI_Context) {
		if ui_popup(ctx, "BackgroundMenu") {
			ui_layout_row(ctx, {-1}, 24)
			ui_menuitem(ctx, "Copy")
		}
		ui_modal(ctx, "Confirm", "Continue?", []string{"Yes"}, {240, 160, 300, 160})
	}

	_ui_nav_test_begin(ui, &input_manager)
	ui_open_popup(ctx, "BackgroundMenu")
	draw_popup_and_modal(ctx)
	ui_end(ui)
	popup, found := _ui_container_test_find(ctx, "BackgroundMenu")
	// Then both roots are open and the modal owns focus
	testing.expect(t, found, "expected the background popup container")
	if !found {
		return
	}
	testing.expect(t, bool(popup.open), "expected the background popup to open")

	// When Escape is pressed under the modal
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Escape})
	draw_popup_and_modal(ctx)
	ui_end(ui)
	// Then the background popup stays open and back reaches game code
	testing.expect(t, bool(popup.open), "expected the background popup to stay open")
	testing.expect(t, ui_nav_back_pressed(ctx), "expected back to reach game code")
}

@(test)
ui_nav_unfocus_clears_focus_when_the_ui_layer_is_blocked :: proc(t: ^testing.T) {
	// Given a focused button and a blocked UI layer
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Blocked", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)
	testing.expect(t, ctx.nav_id != 0, "expected default focus")

	// When the UI layer is blocked and the window loses focus
	input_block_layers(&input_manager, {.UI})
	_ui_nav_test_begin_event(ui, &input_manager, Event_Window_Unfocused{})
	_ui_nav_test_draw_buttons(ctx, "Blocked", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)

	// Then navigation focus clears
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
	testing.expect(t, !ctx.nav_active, "expected unfocus to clear nav focus")
	testing.expect_value(t, ctx.key_down_bits, UI_Key_Set{})
}

@(test)
ui_nav_blocks_gameplay_and_consumes_only_navigation_input :: proc(t: ^testing.T) {
	// Given a focused navigation button and a fake gamepad
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.connected = true
	defer {
		_ui_nav_test_clear_gamepad()
		_ui_nav_test_gamepad.connected = false
	}
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Grab", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)

	// When unrelated P and Start events arrive while nav focus is active
	unused_events := [3]Event {
		Event_Key_Went_Down{key = .P},
		Event_Key_Went_Up{key = .P},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Middle_Face_Right},
	}
	_ui_nav_test_begin(ui, &input_manager, unused_events[:])
	// Then Gameplay is blocked but the peripherals stay available for game actions
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to be blocked",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected unrelated keyboard input to stay unconsumed",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected unrelated gamepad input to stay unconsumed",
	)
	_ui_nav_test_draw_buttons(ctx, "Grab", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)

	// When Down and gamepad South arrive
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Down] = true
	used_events := [2]Event{Event_Key_Went_Down{key = .Down}, Event_Key_Went_Up{key = .Down}}
	_ui_nav_test_begin(ui, &input_manager, used_events[:])
	// Then both peripherals are consumed and Gameplay stays blocked
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay blocked",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected navigation keyboard input to be consumed",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected navigation gamepad input to be consumed",
	)
	_ui_nav_test_draw_buttons(ctx, "Grab", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)

	// Given no navigation selection or modal
	ui_nav_clear(ctx)
	back_events := [3]Event {
		Event_Key_Went_Down{key = .Escape},
		Event_Key_Went_Up{key = .Escape},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Left_Face_Down},
	}
	// When back is pressed with no UI scope
	_ui_nav_test_begin(ui, &input_manager, back_events[:])
	// Then back is left to game actions and does not block or consume input
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected no UI back press")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay active",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected keyboard events to stay unconsumed",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected gamepad events to stay unconsumed",
	)
	ui_end(ui)
}

@(test)
ui_nav_modal_close_restores_background_focus :: proc(t: ^testing.T) {
	// Given a background window with focused button and an open modal
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	background_rect := UI_Rect{20, 20, 180, 120}
	background_labels := []string{"A", "B"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	background_id := ctx.nav_id
	testing.expect(t, background_id != 0, "expected background focus")

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_modal(ctx, "Confirm", "Continue?", []string{"Yes"}, {240, 160, 300, 160})
	ui_end(ui)
	modal_id := ctx.nav_id
	// Then the modal takes focus from the background button
	testing.expect(t, modal_id != background_id, "expected modal focus")

	// When the modal is closed on the next frame
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	// Then focus returns to the background button
	testing.expect_value(t, ctx.nav_id, background_id)
	testing.expect(t, ctx.nav_active, "expected restored background focus")

	// And the next frame still has the restored focus
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, background_id)
}

@(test)
ui_nav_window_opened_while_a_modal_closes_claims_focus_on_the_next_frame :: proc(t: ^testing.T) {
	// Given a modal open with focus on one of its buttons
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	modal_labels := []string{"Retry", "Launcher"}
	launcher_labels := []string{"Play", "Quit"}

	_ui_nav_test_begin(ui, &input_manager)
	ui_modal(ctx, "Result", "You won.", modal_labels, {240, 160, 300, 160})
	ui_end(ui)
	testing.expect(t, ctx.nav_id != 0, "expected modal focus")

	// When the next scene draws a new window while the old modal closes
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Launcher", {200, 120, 320, 180}, launcher_labels, 0)
	ui_end(ui)
	// Then the modal is closed, and the window could not register its items yet
	testing.expect(t, !ctx.modal_active, "expected the old modal to close")
	testing.expect_value(t, ctx.nav_id, 0)

	// When the window draws again on the next frame
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Launcher", {200, 120, 320, 180}, launcher_labels, 0)
	ui_end(ui)
	// Then its DEFAULT_FOCUS button takes the focus
	launcher_id: UI_Id
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].default_focus {
			launcher_id = ctx.nav_items[index].id
		}
	}
	testing.expect(t, launcher_id != 0, "expected a DEFAULT_FOCUS launcher button")
	testing.expect_value(t, ctx.nav_id, launcher_id)
	testing.expect(t, ctx.nav_active, "expected the launcher focus to be visible")
}

@(test)
ui_nav_menuitem_submits_and_closes_its_popup :: proc(t: ^testing.T) {
	// Given an open popup with one menu item
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	submitted: UI_Result_Set

	draw_menu :: proc(ctx: ^UI_Context, submitted: ^UI_Result_Set) {
		if ui_popup(ctx, "Menu") {
			ui_layout_row(ctx, {-1}, 24)
			submitted^ = ui_menuitem(ctx, "Copy")
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	ui_open_popup(ctx, "Menu")
	draw_menu(ctx, &submitted)
	ui_end(ui)
	container, found := _ui_container_test_find(ctx, "Menu")
	testing.expect(t, found, "expected the menu popup container")
	if !found {
		return
	}
	testing.expect(t, ctx.nav_id != 0, "expected the menu item to take initial focus")

	// When Confirm is pressed
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	submitted = {}
	draw_menu(ctx, &submitted)
	ui_end(ui)
	// Then the menu item submits and closes its popup
	testing.expect(t, .SUBMIT in submitted, "expected the menu item to submit")
	testing.expect(t, !bool(container.open), "expected the popup to close")
}

@(test)
ui_nav_treenode_is_selected_and_toggled :: proc(t: ^testing.T) {
	// Given a window with a treenode
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	tree_result: UI_Result_Set
	child_visible := false

	draw_tree :: proc(ctx: ^UI_Context, result: ^UI_Result_Set, child_visible: ^bool) {
		if ui_window(ctx, "Tree", {40, 40, 300, 180}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			result^ = ui_treenode(ctx, "Node", {.DEFAULT_FOCUS})
			if .ACTIVE in result^ {
				ui_layout_row(ctx, {-1}, 24)
				ui_label(ctx, "Child")
				child_visible^ = true
			}
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_tree(ctx, &tree_result, &child_visible)
	ui_end(ui)
	node_id := ctx.nav_id
	// Then the treenode has default nav focus
	testing.expect(t, node_id != 0, "expected the treenode to take nav focus")

	// When Confirm toggles it
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_tree(ctx, &tree_result, &child_visible)
	ui_end(ui)

	// Then the next frame reports the treenode open with its child visible
	_ui_nav_test_begin(ui, &input_manager)
	draw_tree(ctx, &tree_result, &child_visible)
	ui_end(ui)
	testing.expect(t, .ACTIVE in tree_result, "expected the treenode to open")
	testing.expect(t, child_visible, "expected the treenode child to draw")
	testing.expect_value(t, ctx.nav_id, node_id)
}

@(test)
ui_nav_skips_disabled_no_nav_no_interact_and_duplicate_stops :: proc(t: ^testing.T) {
	// Given a window with skipped widgets and two buttons with the same id
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager

	draw_filtered :: proc(ctx: ^UI_Context) {
		if ui_window(ctx, "Filter", {40, 40, 320, 260}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			ui_button(ctx, "Normal", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
			ui_layout_row(ctx, {-1}, 24)
			ui_button(ctx, "NoNav", options = {.ALIGN_CENTER, .NO_NAV})
			ui_layout_row(ctx, {-1}, 24)
			ui_button(ctx, "NoInteract", options = {.ALIGN_CENTER, .NO_INTERACT})
			ui_layout_row(ctx, {-1}, 24)
			ui_begin_disabled(ctx)
			ui_button(ctx, "Disabled")
			ui_end_disabled(ctx)
			ui_layout_row(ctx, {-1}, 24)
			ui_button(ctx, "Dup")
			ui_layout_row(ctx, {-1}, 24)
			ui_button(ctx, "Dup")
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_filtered(ctx)
	ui_end(ui)
	// Then only Normal and the first Dup are navigation stops
	testing.expect_value(t, ctx.nav_item_count, i32(2))
	normal_id := ctx.nav_items[0].id
	dup_id := ctx.nav_items[1].id
	testing.expect(t, normal_id != dup_id, "expected distinct navigation stops")
	testing.expect_value(t, ctx.nav_id, normal_id)

	// When Tab walks the stops
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Tab})
	draw_filtered(ctx)
	ui_end(ui)
	// Then it selects Dup and wraps to Normal
	testing.expect_value(t, ctx.nav_id, dup_id)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Tab})
	draw_filtered(ctx)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, normal_id)
}

@(test)
ui_nav_clears_focus_when_the_focused_widget_becomes_disabled :: proc(t: ^testing.T) {
	// Given a window with a focused button
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager

	_ui_nav_test_begin(ui, &input_manager)
	if ui_window(ctx, "Disabled", {40, 40, 220, 120}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 24)
		ui_button(ctx, "Action", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
	}
	ui_end(ui)
	testing.expect(t, ctx.nav_id != 0, "expected default focus")

	// When the same button draws in a disabled block
	_ui_nav_test_begin(ui, &input_manager)
	if ui_window(ctx, "Disabled", {40, 40, 220, 120}, {.NO_RESIZE}) {
		ui_layout_row(ctx, {-1}, 24)
		ui_begin_disabled(ctx)
		ui_button(ctx, "Action", options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
		ui_end_disabled(ctx)
	}
	ui_end(ui)
	// Then focus clears
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
	testing.expect(t, !ctx.nav_active, "expected disabled focus to clear")
}

@(test)
ui_nav_number_inline_edit_confirm_and_cancel_with_keyboard :: proc(t: ^testing.T) {
	// Given a focused number field
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	value := UI_Real(1)
	result: UI_Result_Set

	draw_number :: proc(ctx: ^UI_Context, value: ^UI_Real, result: ^UI_Result_Set) {
		if ui_window(ctx, "NumberEdit", {40, 40, 300, 140}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			result^ = ui_number(ctx, value, 0.5, options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_number(ctx, &value, &result)
	ui_end(ui)
	number_id := ctx.nav_id
	testing.expect(t, number_id != 0, "expected number focus")

	// When Confirm enters inline edit
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	result = {}
	draw_number(ctx, &value, &result)
	ui_end(ui)
	// Then the textbox state is ready on the entry frame with the caret at the end
	testing.expect_value(t, ctx.focus_id, number_id)
	testing.expect_value(t, ctx.number_edit_id, number_id)
	testing.expect_value(t, ctx.textbox_state.id, u64(number_id))
	testing.expect_value(
		t,
		ctx.textbox_state.selection,
		[2]int{ctx.number_edit_len, ctx.number_edit_len},
	)
	testing.expect(t, .SUBMIT not_in result, "expected the entry frame not to submit")

	// When Confirm is pressed in edit mode
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_number(ctx, &value, &result)
	ui_end(ui)
	// Then edit mode ends and does not reopen
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, ctx.number_edit_id, UI_Id(0))
	testing.expect_value(t, ctx.nav_id, number_id)

	// When Confirm enters edit again and Escape is pressed
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Enter})
	draw_number(ctx, &value, &result)
	ui_end(ui)
	testing.expect_value(t, ctx.focus_id, number_id)
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Escape})
	draw_number(ctx, &value, &result)
	ui_end(ui)
	// Then Escape leaves edit without applying or leaking back
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, ctx.number_edit_id, UI_Id(0))
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected edit cancel not to leak back")
	testing.expect_value(t, value, UI_Real(1))

	// When Right is pressed after leaving edit
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Right})
	draw_number(ctx, &value, &result)
	ui_end(ui)
	// Then the number adjusts instead of treating the widget as a textbox
	testing.expect_value(t, value, UI_Real(1.5))
	testing.expect_value(t, ctx.nav_id, number_id)
}

@(test)
ui_nav_slider_inline_edit_confirm_and_cancel_with_gamepad :: proc(t: ^testing.T) {
	// Given a focused slider and fake gamepad
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.connected = true
	defer {
		_ui_nav_test_clear_gamepad()
		_ui_nav_test_gamepad.connected = false
	}
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	value := UI_Real(50)
	result: UI_Result_Set

	draw_slider :: proc(ctx: ^UI_Context, value: ^UI_Real, result: ^UI_Result_Set) {
		if ui_window(ctx, "SliderEdit", {40, 40, 300, 140}, {.NO_RESIZE}) {
			ui_layout_row(ctx, {-1}, 24)
			result^ = ui_slider(ctx, value, 0, 100, 25, options = {.ALIGN_CENTER, .DEFAULT_FOCUS})
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	draw_slider(ctx, &value, &result)
	ui_end(ui)
	slider_id := ctx.nav_id
	testing.expect(t, slider_id != 0, "expected slider focus")

	// When gamepad South enters inline edit
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Down] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_slider(ctx, &value, &result)
	ui_end(ui)
	// Then the textbox state is ready on the entry frame with the caret at the end
	testing.expect_value(t, ctx.focus_id, slider_id)
	testing.expect_value(t, ctx.number_edit_id, slider_id)
	testing.expect_value(t, ctx.textbox_state.id, u64(slider_id))
	testing.expect_value(
		t,
		ctx.textbox_state.selection,
		[2]int{ctx.number_edit_len, ctx.number_edit_len},
	)

	// When gamepad South confirms the edit
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Down] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_slider(ctx, &value, &result)
	ui_end(ui)
	// Then edit mode ends
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, ctx.number_edit_id, UI_Id(0))

	// When gamepad South enters edit again and East is pressed
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Down] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_slider(ctx, &value, &result)
	ui_end(ui)
	testing.expect_value(t, ctx.focus_id, slider_id)
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Right] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_slider(ctx, &value, &result)
	ui_end(ui)
	// Then East leaves edit without applying or leaking back
	testing.expect_value(t, ctx.focus_id, UI_Id(0))
	testing.expect_value(t, ctx.number_edit_id, UI_Id(0))
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected East cancel not to leak back")
	testing.expect_value(t, value, UI_Real(50))

	// When D-pad Right is pressed after leaving edit
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Left_Face_Right] = true
	_ui_nav_test_begin(ui, &input_manager)
	draw_slider(ctx, &value, &result)
	ui_end(ui)
	// Then the slider adjusts instead of moving focus
	testing.expect_value(t, value, UI_Real(75))
	testing.expect_value(t, ctx.nav_id, slider_id)
}

@(test)
ui_nav_capacity_counts_dropped_items :: proc(t: ^testing.T) {
	// Given a window with more focusable buttons than the navigation list holds
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	label_storage: [UI_NAV_ITEM_CAPACITY + 2][16]u8
	labels: [UI_NAV_ITEM_CAPACITY + 2]string
	for index in 0 ..< len(labels) {
		labels[index] = fmt.bprintf(label_storage[index][:], "B%d", index)
	}
	window_rect := UI_Rect{20, 20, 240, 300}

	draw_many :: proc(ctx: ^UI_Context, rect: UI_Rect, labels: []string) {
		if ui_window(ctx, "Many", rect, {.NO_RESIZE}) {
			for label in labels {
				ui_layout_row(ctx, {-1}, 20)
				ui_button(ctx, label)
			}
		}
	}

	// When the frame draws every button
	_ui_nav_test_begin(ui, &input_manager)
	draw_many(ctx, window_rect, labels[:])
	ui_end(ui)

	// Then the list stops at capacity and counts the dropped items
	testing.expect_value(t, ctx.nav_item_count, i32(UI_NAV_ITEM_CAPACITY))
	testing.expect_value(t, ctx.dropped_nav_items, i32(2))
	testing.expect_value(t, ctx.last_dropped_nav_items, i32(2))
}

@(test)
ui_nav_handled_popup_back_consumes_input_without_focus :: proc(t: ^testing.T) {
	// Given an open popup with a menu item
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager

	draw_menu :: proc(ctx: ^UI_Context) {
		if ui_popup(ctx, "MouseMenu") {
			ui_layout_row(ctx, {-1}, 24)
			ui_menuitem(ctx, "Copy")
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	ui_open_popup(ctx, "MouseMenu")
	draw_menu(ctx)
	ui_end(ui)
	popup, found := _ui_container_test_find(ctx, "MouseMenu")
	testing.expect(t, found, "expected the popup container")
	if !found {
		return
	}

	// When a mouse move hides navigation focus while the popup stays open
	mouse_events := [1]Event{Event_Mouse_Move{position = {50, 50}}}
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {50, 50})
	draw_menu(ctx)
	ui_end(ui)
	testing.expect(t, ctx.nav_id != 0, "expected hidden focus to keep nav_id")
	testing.expect(t, !ctx.nav_active, "expected mouse movement to hide nav focus")

	// When Escape and a gamepad event arrive
	back_events := [3]Event {
		Event_Key_Went_Down{key = .Escape},
		Event_Key_Went_Up{key = .Escape},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Left_Face_Down},
	}
	_ui_nav_test_begin(ui, &input_manager, back_events[:])
	// Then the popup closes and its handled back press consumes input
	testing.expect(t, !bool(popup.open), "expected the popup to close")
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected the popup to consume back")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay blocked",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected keyboard events to be consumed",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected gamepad events to be consumed",
	)
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
	draw_menu(ctx)
	ui_end(ui)
}

@(test)
ui_nav_back_closes_topmost_popup_with_empty_body_or_background_focus :: proc(t: ^testing.T) {
	// Given a background window with focus and an empty popup above it
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	background_labels := []string{"A"}

	draw_scene :: proc(ctx: ^UI_Context, labels: []string) {
		_ui_nav_test_draw_buttons(ctx, "Background", {20, 20, 180, 120}, labels, 0)
		if ui_popup(ctx, "Empty") {
			ui_label(ctx, "No focusable widgets")
		}
	}

	_ui_nav_test_begin(ui, &input_manager)
	ui_open_popup(ctx, "Empty")
	draw_scene(ctx, background_labels)
	ui_end(ui)
	popup, found := _ui_container_test_find(ctx, "Empty")
	background_id := ctx.nav_id
	// Then the popup is open and focus stays on the background button
	testing.expect(t, found, "expected the empty popup container")
	if !found {
		return
	}
	testing.expect(t, bool(popup.open), "expected the popup to open")
	testing.expect(t, background_id != 0, "expected background focus")

	// When Escape is pressed
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Escape})
	draw_scene(ctx, background_labels)
	ui_end(ui)
	// Then the popup closes, consumes back, and keeps background focus
	testing.expect(t, !bool(popup.open), "expected the popup to close")
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected the popup to consume back")
	testing.expect_value(t, ctx.nav_id, background_id)
}

@(test)
ui_nav_does_not_start_from_unfocused_input :: proc(t: ^testing.T) {
	// Given a window with buttons and no initial focus and a fake gamepad
	_ui_nav_test_clear_gamepad()
	_ui_nav_test_gamepad.connected = true
	defer {
		_ui_nav_test_clear_gamepad()
		_ui_nav_test_gamepad.connected = false
	}
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One", "Two"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "NoStart", {40, 40, 220, 140}, labels)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, UI_Id(0))

	// When direction, confirm, Tab, stick, and gamepad buttons arrive
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.axis_y = UI_NAV_STICK_DEADZONE + 0.3
	_ui_nav_test_gamepad.held[.Left_Face_Down] = true
	_ui_nav_test_gamepad.went_down[.Left_Face_Down] = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Down] = true
	unfocused_events := [7]Event {
		Event_Key_Went_Down{key = .Down},
		Event_Key_Went_Up{key = .Down},
		Event_Key_Went_Down{key = .Tab},
		Event_Key_Went_Up{key = .Tab},
		Event_Key_Went_Down{key = .Enter},
		Event_Key_Went_Up{key = .Enter},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Left_Face_Down},
	}
	_ui_nav_test_begin(ui, &input_manager, unfocused_events[:])
	// Then no navigation focus starts, Gameplay stays active, and input is untouched
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
	testing.expect(t, !ctx.nav_active, "expected no nav focus to start")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay active",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected keyboard events to stay unconsumed",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected gamepad events to stay unconsumed",
	)
	_ui_nav_test_draw_buttons(ctx, "NoStart", {40, 40, 220, 140}, labels)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, UI_Id(0))
}

@(test)
ui_nav_new_window_steals_focus_and_closing_restores_previous_widget :: proc(t: ^testing.T) {
	// Given a menu window with default focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	menu_rect := UI_Rect{20, 20, 200, 140}
	settings_rect := UI_Rect{360, 20, 220, 140}
	menu_labels := []string{"Play", "Quit"}
	settings_labels := []string{"Mute", "Close"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	ui_end(ui)
	menu_id := ctx.nav_id
	testing.expect(t, menu_id != 0, "expected menu focus")

	// When a new window without DEFAULT_FOCUS opens over the menu
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	_ui_nav_test_draw_buttons(ctx, "Settings", settings_rect, settings_labels)
	ui_end(ui)
	settings_id := ctx.nav_id
	settings, found := _ui_container_test_find(ctx, "Settings")
	// Then the new window steals focus and remembers the previous widget
	testing.expect(t, settings_id != 0 && settings_id != menu_id, "expected settings focus")
	testing.expect(t, found, "expected the settings container")
	if found {
		testing.expect_value(t, settings.nav_return_id, menu_id)
	}
	focused_settings := false
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].id == settings_id && ctx.nav_items[index].root == settings {
			focused_settings = true
		}
	}
	testing.expect(t, focused_settings, "expected focus in the new window")

	// When the new window stops being drawn
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	ui_end(ui)
	// Then focus returns to the previous menu widget
	testing.expect_value(t, ctx.nav_id, menu_id)
	testing.expect(t, ctx.nav_active, "expected restored menu focus")

	// And the next frame keeps the restored focus
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, menu_id)
}

@(test)
ui_nav_new_window_prefers_default_focus_item :: proc(t: ^testing.T) {
	// Given a focused menu window
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {20, 20, 200, 140}, []string{"Play"}, 0)
	ui_end(ui)

	// When a new window opens with DEFAULT_FOCUS on its second button
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", {20, 20, 200, 140}, []string{"Play"}, 0)
	_ui_nav_test_draw_buttons(
		ctx,
		"Settings",
		{360, 20, 220, 140},
		[]string{"First", "Preferred"},
		1,
	)
	ui_end(ui)
	settings, found := _ui_container_test_find(ctx, "Settings")
	testing.expect(t, found, "expected the settings container")
	if !found {
		return
	}
	// Then the DEFAULT_FOCUS item wins over the first item
	first_id: UI_Id
	preferred_id: UI_Id
	for index in 0 ..< int(ctx.nav_item_count) {
		item := &ctx.nav_items[index]
		if item.root != settings {
			continue
		}
		if first_id == 0 {
			first_id = item.id
		}
		if item.default_focus {
			preferred_id = item.id
		}
	}
	testing.expect(t, preferred_id != 0, "expected a preferred settings item")
	testing.expect_value(t, ctx.nav_id, preferred_id)
	testing.expect(t, ctx.nav_id != first_id, "expected DEFAULT_FOCUS to win over first item")
}

@(test)
ui_nav_back_without_focus_leaves_gameplay_and_input_alone :: proc(t: ^testing.T) {
	// Given a UI frame with no focused widget, modal, popup, or text edit
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Back", {40, 40, 220, 120}, labels)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, UI_Id(0))

	// When Escape and gamepad East events arrive
	back_events := [4]Event {
		Event_Key_Went_Down{key = .Escape},
		Event_Key_Went_Up{key = .Escape},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Right_Face_Right},
		Event_Gamepad_Button_Went_Up{gamepad = 0, button = .Right_Face_Right},
	}
	_ui_nav_test_begin(ui, &input_manager, back_events[:])
	// Then UI back is not reported, Gameplay stays active, and peripherals stay
	testing.expect(t, !ui_nav_back_pressed(ctx), "expected no UI back press")
	testing.expect(t, !ctx.nav_back_pressed, "expected no raw UI back flag")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"expected Gameplay to stay active",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected keyboard events to stay unconsumed",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected gamepad events to stay unconsumed",
	)
	_ui_nav_test_draw_buttons(ctx, "Back", {40, 40, 220, 120}, labels)
	ui_end(ui)
}

@(test)
ui_nav_two_new_windows_same_frame_restore_focus_in_order :: proc(t: ^testing.T) {
	// Given two windows that both appear with DEFAULT_FOCUS in one frame
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	first_rect := UI_Rect{20, 20, 200, 120}
	second_rect := UI_Rect{360, 20, 200, 120}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "First", first_rect, []string{"A"}, 0)
	_ui_nav_test_draw_buttons(ctx, "Second", second_rect, []string{"B"}, 0)
	ui_end(ui)
	first, first_found := _ui_container_test_find(ctx, "First")
	second, second_found := _ui_container_test_find(ctx, "Second")
	first_id: UI_Id
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].root == first {
			first_id = ctx.nav_items[index].id
		}
	}
	// Then the second window owns focus and stores the first as its return target
	testing.expect(t, first_found && second_found, "expected both containers")
	testing.expect(t, first_id != 0, "expected first window focus id")
	testing.expect(t, ctx.nav_id != first_id, "expected second window to take focus")
	if second_found {
		testing.expect_value(t, second.nav_return_id, first_id)
	}

	// When the second window stops being drawn
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "First", first_rect, []string{"A"}, 0)
	ui_end(ui)
	// Then focus returns to the first window
	testing.expect_value(t, ctx.nav_id, first_id)
	testing.expect(t, ctx.nav_active, "expected first window focus restored")
}

@(test)
ui_nav_back_with_hidden_focus_reports_and_consumes_input :: proc(t: ^testing.T) {
	// Given a focused window and a mouse move that hides its focus
	_ui_nav_test_clear_gamepad()
	defer _ui_nav_test_clear_gamepad()
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"Run", "Back"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Panel", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)
	menu_id := ctx.nav_id

	mouse_events := [1]Event{Event_Mouse_Move{position = {50, 50}}}
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {50, 50})
	_ui_nav_test_draw_buttons(ctx, "Panel", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)
	testing.expect_value(t, ctx.nav_id, menu_id)
	testing.expect(t, !ctx.nav_active, "expected hidden focus")

	// When Escape arrives while focus is hidden
	back_events := [2]Event {
		Event_Key_Went_Down{key = .Escape},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Middle_Face_Right},
	}
	_ui_nav_test_begin(ui, &input_manager, back_events[:])
	// Then back reaches game code, consumes input, and blocks Gameplay
	testing.expect(t, ui_nav_back_pressed(ctx), "expected hidden focus to report back")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected back to block Gameplay",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected back to consume keyboard events",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected back to consume gamepad events",
	)
	_ui_nav_test_draw_buttons(ctx, "Panel", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)

	// Given the mouse hides focus again and gamepad East arrives
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {50, 50})
	_ui_nav_test_draw_buttons(ctx, "Panel", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)
	_ui_nav_test_gamepad.has_events = true
	_ui_nav_test_gamepad.went_down[.Right_Face_Right] = true
	_ui_nav_test_begin(
		ui,
		&input_manager,
		[]Event{Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Right_Face_Right}},
	)
	// Then gamepad East also reports back and consumes input
	testing.expect(t, ui_nav_back_pressed(ctx), "expected hidden focus East to report back")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected East back to block Gameplay",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected East back to consume gamepad events",
	)
	_ui_nav_test_draw_buttons(ctx, "Panel", {40, 40, 220, 120}, labels, 0)
	ui_end(ui)
}

@(test)
ui_nav_back_with_active_focus_or_modal_blocks_and_consumes_input :: proc(t: ^testing.T) {
	// Given a focused navigation window
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	labels := []string{"One"}
	window_rect := UI_Rect{40, 40, 220, 120}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Focus", window_rect, labels, 0)
	ui_end(ui)
	testing.expect(t, ui_nav_is_active(ctx), "expected active nav focus")

	// When Escape and a gamepad event arrive with active nav focus
	back_events := [2]Event {
		Event_Key_Went_Down{key = .Escape},
		Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Left_Face_Down},
	}
	_ui_nav_test_begin(ui, &input_manager, back_events[:])
	// Then back is reported, Gameplay is blocked, and both peripherals are consumed
	testing.expect(t, ui_nav_back_pressed(ctx), "expected active focus to report back")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected active focus back to block Gameplay",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected active focus back to consume keyboard events",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected active focus back to consume gamepad events",
	)
	_ui_nav_test_draw_buttons(ctx, "Focus", window_rect, labels, 0)
	ui_end(ui)

	// Given an open modal with no remembered navigation focus
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Focus", window_rect, labels, 0)
	ui_modal(ctx, "Confirm", "Continue?", []string{"Yes"}, {240, 160, 300, 160})
	ui_end(ui)
	ui_nav_clear(ctx)
	testing.expect(t, ctx.modal_active, "expected an active modal")

	// When Escape and a gamepad event arrive with only the modal active
	_ui_nav_test_begin(ui, &input_manager, back_events[:])
	// Then back is reported, Gameplay is blocked, and both peripherals are consumed
	testing.expect(t, ui_nav_back_pressed(ctx), "expected modal to report back")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected modal back to block Gameplay",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"expected modal back to consume keyboard events",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"expected modal back to consume gamepad events",
	)
	_ui_nav_test_draw_buttons(ctx, "Focus", window_rect, labels, 0)
	ui_end(ui)
}

@(test)
ui_nav_hidden_focus_restores_hidden_when_a_modal_closes :: proc(t: ^testing.T) {
	// Given a focused background window and an open modal
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	background_rect := UI_Rect{20, 20, 180, 120}
	background_labels := []string{"A", "B"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	background_id := ctx.nav_id
	second_background_id := ctx.nav_items[1].id

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_modal(ctx, "Confirm", "Continue?", []string{"Yes"}, {240, 160, 300, 160})
	ui_end(ui)
	testing.expect(t, ctx.nav_id != background_id, "expected modal focus")

	// When the mouse moves while the modal is open
	mouse_events := [1]Event{Event_Mouse_Move{position = {50, 50}}}
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {50, 50})
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_modal(ctx, "Confirm", "Continue?", []string{"Yes"}, {240, 160, 300, 160})
	ui_end(ui)
	testing.expect(t, !ctx.nav_active, "expected modal focus hidden")

	// When the modal closes on the next frame
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	// Then the remembered background focus returns but stays hidden
	testing.expect_value(t, ctx.nav_id, background_id)
	testing.expect(t, !ctx.nav_active, "expected restored focus to stay hidden")

	// When a direction key arrives
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	// Then focus is shown again at the restored selection
	testing.expect_value(t, ctx.nav_id, background_id)
	testing.expect(t, ctx.nav_active, "expected restored hidden focus to show on navigation")

	// When another direction key arrives
	_ui_nav_test_begin_event(ui, &input_manager, Event_Key_Went_Down{key = .Down})
	_ui_nav_test_draw_buttons(ctx, "Background", background_rect, background_labels, 0)
	ui_end(ui)
	// Then focus moves from the restored selection
	testing.expect_value(t, ctx.nav_id, second_background_id)
	testing.expect(t, ctx.nav_active, "expected focus to move after it is shown")
}

@(test)
ui_nav_hidden_focus_restores_hidden_when_a_window_closes :: proc(t: ^testing.T) {
	// Given a focused menu window and a new settings window that stole focus
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	_ui_test_set_deterministic_text(ui)
	ctx := &ui.ctx
	input_manager: Input_Manager
	menu_rect := UI_Rect{20, 20, 200, 140}
	settings_rect := UI_Rect{360, 20, 220, 140}
	menu_labels := []string{"Play", "Quit"}
	settings_labels := []string{"Mute"}

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	ui_end(ui)
	menu_id := ctx.nav_id

	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	_ui_nav_test_draw_buttons(ctx, "Settings", settings_rect, settings_labels, 0)
	ui_end(ui)
	testing.expect(t, ctx.nav_id != menu_id, "expected settings focus")

	// When the mouse moves while the settings window is open
	mouse_events := [1]Event{Event_Mouse_Move{position = {50, 50}}}
	_ui_nav_test_begin(ui, &input_manager, mouse_events[:], mouse = {50, 50})
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	_ui_nav_test_draw_buttons(ctx, "Settings", settings_rect, settings_labels, 0)
	ui_end(ui)
	testing.expect(t, !ctx.nav_active, "expected settings focus hidden")

	// When the settings window stops drawing
	_ui_nav_test_begin(ui, &input_manager)
	_ui_nav_test_draw_buttons(ctx, "Menu", menu_rect, menu_labels, 0)
	ui_end(ui)
	// Then the remembered menu focus returns hidden
	testing.expect_value(t, ctx.nav_id, menu_id)
	testing.expect(t, !ctx.nav_active, "expected restored menu focus to stay hidden")
	testing.expect(t, !ui_nav_is_active(ctx), "expected restored focus to be hidden")
}
