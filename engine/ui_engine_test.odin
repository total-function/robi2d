package engine

import "core:math"
import "core:strings"
import "core:testing"

@(test)
ui_keyboard_key_to_char_when_letters_lowercase :: proc(t: ^testing.T) {
	// Given
	letters := "abcdefghijklmnopqrstuvwxyz"

	for i in 0 ..< 26 {
		key := Keyboard_Key(u32(Keyboard_Key.A) + u32(i))

		// When
		result := _ui_keyboard_key_to_char(key, false)

		// Then
		testing.expectf(
			t,
			result == letters[i:i + 1],
			"expected lowercase letter for key %v to be %q but got %q",
			key,
			letters[i:i + 1],
			result,
		)
	}
}

@(test)
ui_keyboard_key_to_char_when_letters_uppercase :: proc(t: ^testing.T) {
	// Given
	letters := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

	for i in 0 ..< 26 {
		key := Keyboard_Key(u32(Keyboard_Key.A) + u32(i))

		// When
		result := _ui_keyboard_key_to_char(key, true)

		// Then
		testing.expectf(
			t,
			result == letters[i:i + 1],
			"expected uppercase letter for key %v to be %q but got %q",
			key,
			letters[i:i + 1],
			result,
		)
	}
}

@(test)
ui_keyboard_key_to_char_when_digits :: proc(t: ^testing.T) {
	// Given
	digits := "0123456789"

	for i in 0 ..< 10 {
		key := Keyboard_Key(u32(Keyboard_Key.N0) + u32(i))

		// When
		result := _ui_keyboard_key_to_char(key, false)

		// Then
		testing.expectf(
			t,
			result == digits[i:i + 1],
			"expected digit for key %v to be %q but got %q",
			key,
			digits[i:i + 1],
			result,
		)
	}
}

@(test)
ui_keyboard_key_to_char_when_digits_shifted :: proc(t: ^testing.T) {
	// Given
	shifted := ")!@#$%^&*("

	for i in 0 ..< 10 {
		key := Keyboard_Key(u32(Keyboard_Key.N0) + u32(i))

		// When
		result := _ui_keyboard_key_to_char(key, true)

		// Then
		testing.expectf(
			t,
			result == shifted[i:i + 1],
			"expected shifted digit for key %v to be %q but got %q",
			key,
			shifted[i:i + 1],
			result,
		)
	}
}

@(test)
ui_keyboard_key_to_char_when_space :: proc(t: ^testing.T) {
	// Given/When/Then
	testing.expectf(
		t,
		_ui_keyboard_key_to_char(.Space, false) == " ",
		"expected space without shift",
	)
	testing.expectf(t, _ui_keyboard_key_to_char(.Space, true) == " ", "expected space with shift")
}

Punctuation_Char_Test_Case :: struct {
	key:           Keyboard_Key,
	without_shift: string,
	with_shift:    string,
}

punctuation_char_test_cases := []Punctuation_Char_Test_Case {
	{key = .Apostrophe, without_shift = "'", with_shift = "\""},
	{key = .Comma, without_shift = ",", with_shift = "<"},
	{key = .Minus, without_shift = "-", with_shift = "_"},
	{key = .Period, without_shift = ".", with_shift = ">"},
	{key = .Slash, without_shift = "/", with_shift = "?"},
	{key = .Semicolon, without_shift = ";", with_shift = ":"},
	{key = .Equal, without_shift = "=", with_shift = "+"},
	{key = .Left_Bracket, without_shift = "[", with_shift = "{"},
	{key = .Backslash, without_shift = "\\", with_shift = "|"},
	{key = .Right_Bracket, without_shift = "]", with_shift = "}"},
	{key = .Backtick, without_shift = "`", with_shift = "~"},
}

@(test)
ui_keyboard_key_to_char_when_punctuation :: proc(t: ^testing.T) {
	for test_case in punctuation_char_test_cases {
		// When
		result_without_shift := _ui_keyboard_key_to_char(test_case.key, false)
		result_with_shift := _ui_keyboard_key_to_char(test_case.key, true)

		// Then
		testing.expectf(
			t,
			result_without_shift == test_case.without_shift,
			"expected %q for key %v without shift but got %q",
			test_case.without_shift,
			test_case.key,
			result_without_shift,
		)
		testing.expectf(
			t,
			result_with_shift == test_case.with_shift,
			"expected %q for key %v with shift but got %q",
			test_case.with_shift,
			test_case.key,
			result_with_shift,
		)
	}
}

keyboard_key_is_character :: proc(key: Keyboard_Key) -> bool {
	#partial switch key {
	case .Space:
		return true
	case .A ..= .Z:
		return true
	case .N0 ..= .N9:
		return true
	case .Apostrophe,
	     .Comma,
	     .Minus,
	     .Period,
	     .Slash,
	     .Semicolon,
	     .Equal,
	     .Left_Bracket,
	     .Backslash,
	     .Right_Bracket,
	     .Backtick:
		return true
	}
	return false
}

@(test)
ui_keyboard_key_to_char_when_unknown_key_returns_empty :: proc(t: ^testing.T) {
	for key in Keyboard_Key {
		if keyboard_key_is_character(key) {
			continue
		}

		// When
		result_without_shift := _ui_keyboard_key_to_char(key, false)
		result_with_shift := _ui_keyboard_key_to_char(key, true)

		// Then
		testing.expectf(
			t,
			result_without_shift == "",
			"expected empty string for key %v without shift",
			key,
		)
		testing.expectf(
			t,
			result_with_shift == "",
			"expected empty string for key %v with shift",
			key,
		)
	}
}

@(test)
ui_color_to_engine_preserves_channels :: proc(t: ^testing.T) {
	// Given
	color := UI_Color{16, 32, 48, 64}

	// When
	result := _ui_color_to_engine(color)

	// Then
	testing.expect(t, result == Color{16, 32, 48, 64}, "expected channels to be preserved")
}

@(test)
ui_color_to_engine_transparent_black :: proc(t: ^testing.T) {
	// Given/When
	result := _ui_color_to_engine(UI_Color{0, 0, 0, 0})

	// Then
	testing.expect(t, result == Color{0, 0, 0, 0}, "expected transparent black color")
}

@(test)
ui_color_to_engine_opaque_white :: proc(t: ^testing.T) {
	// Given/When
	result := _ui_color_to_engine(UI_Color{255, 255, 255, 255})

	// Then
	testing.expect(t, result == Color{255, 255, 255, 255}, "expected opaque white color")
}

Rect_To_Engine_Test_Case :: struct {
	rect:     UI_Rect,
	scale:    f32,
	expected: Rect,
}

rect_to_engine_test_cases := []Rect_To_Engine_Test_Case {
	{rect = {2, 3, 4, 5}, scale = 1, expected = {2, 3, 4, 5}},
	{rect = {2, 3, 4, 5}, scale = 2, expected = {4, 6, 8, 10}},
	{rect = {2, 3, 4, 5}, scale = 0.5, expected = {1, 1.5, 2, 2.5}},
	{rect = {2, 3, 4, 5}, scale = 0, expected = {0, 0, 0, 0}},
	{rect = {-2, -3, 4, 5}, scale = 2, expected = {-4, -6, 8, 10}},
}

@(test)
ui_rect_to_engine_scales_rect :: proc(t: ^testing.T) {
	for test_case in rect_to_engine_test_cases {
		// When
		result := _ui_rect_to_engine(test_case.rect, test_case.scale)

		// Then
		testing.expectf(
			t,
			result == test_case.expected,
			"expected rect %v at scale %v to become %v but got %v",
			test_case.rect,
			test_case.scale,
			test_case.expected,
			result,
		)
	}
}

Keyboard_Key_To_UI_Key_Test_Case :: struct {
	key:    Keyboard_Key,
	ui_key: UI_Key,
}

keyboard_key_to_ui_key_test_cases := []Keyboard_Key_To_UI_Key_Test_Case {
	{key = .Backspace, ui_key = .BACKSPACE},
	{key = .Delete, ui_key = .DELETE},
	{key = .Enter, ui_key = .RETURN},
	{key = .Left, ui_key = .LEFT},
	{key = .Right, ui_key = .RIGHT},
	{key = .Home, ui_key = .HOME},
	{key = .End, ui_key = .END},
	{key = .A, ui_key = .A},
	{key = .X, ui_key = .X},
	{key = .C, ui_key = .C},
	{key = .V, ui_key = .V},
	{key = .Left_Shift, ui_key = .SHIFT},
	{key = .Right_Shift, ui_key = .SHIFT},
	{key = .Left_Control, ui_key = .CTRL},
	{key = .Right_Control, ui_key = .CTRL},
	{key = .Left_Alt, ui_key = .ALT},
	{key = .Right_Alt, ui_key = .ALT},
	{key = .Left_Super, ui_key = .SUPER},
	{key = .Right_Super, ui_key = .SUPER},
}

@(test)
ui_keyboard_to_ui_key_maps_supported_keys :: proc(t: ^testing.T) {
	for test_case in keyboard_key_to_ui_key_test_cases {
		// When
		result := _ui_keyboard_to_ui_key(test_case.key)

		// Then
		value, ok := result.?
		testing.expectf(
			t,
			ok && value == test_case.ui_key,
			"expected key %v to map to %v but got %v",
			test_case.key,
			test_case.ui_key,
			result,
		)
	}
}

keyboard_key_is_ui_key_mapped :: proc(key: Keyboard_Key) -> bool {
	#partial switch key {
	case .Backspace,
	     .Delete,
	     .Enter,
	     .Left,
	     .Right,
	     .Home,
	     .End,
	     .A,
	     .X,
	     .C,
	     .V,
	     .Left_Shift,
	     .Right_Shift,
	     .Left_Control,
	     .Right_Control,
	     .Left_Alt,
	     .Right_Alt,
	     .Left_Super,
	     .Right_Super:
		return true
	}
	return false
}

@(test)
ui_keyboard_to_ui_key_when_unsupported_key_returns_none :: proc(t: ^testing.T) {
	for key in Keyboard_Key {
		if keyboard_key_is_ui_key_mapped(key) {
			continue
		}

		// When
		result := _ui_keyboard_to_ui_key(key)

		// Then
		testing.expectf(t, result == nil, "expected unsupported key %v to map to none", key)
	}
}

Mouse_Button_To_UI_Button :: struct {
	button:   Mouse_Button,
	ui_mouse: UI_Mouse,
}

@(test)
ui_mouse_button_to_ui_maps_supported_buttons :: proc(t: ^testing.T) {
	cases := []Mouse_Button_To_UI_Button {
		{button = .Left, ui_mouse = .LEFT},
		{button = .Right, ui_mouse = .RIGHT},
		{button = .Middle, ui_mouse = .MIDDLE},
	}

	for test_case in cases {
		// When
		result := _ui_mouse_button_to_ui(test_case.button)

		// Then
		value, ok := result.?
		testing.expectf(
			t,
			ok && value == test_case.ui_mouse,
			"expected button %v to map to %v but got %v",
			test_case.button,
			test_case.ui_mouse,
			result,
		)
	}
}

@(test)
ui_mouse_button_to_ui_when_unsupported_button_returns_none :: proc(t: ^testing.T) {
	for button in Mouse_Button {
		if button == .Left || button == .Right || button == .Middle {
			continue
		}

		// When
		result := _ui_mouse_button_to_ui(button)

		// Then
		testing.expect(t, result == nil, "expected unsupported button to map to none")
	}

	// Given an out-of-range button
	// When
	result := _ui_mouse_button_to_ui(Mouse_Button(200))

	// Then
	testing.expect(t, result == nil, "expected out-of-range button to map to none")
}

@(test)
ui_init_sets_default_font_and_context :: proc(t: ^testing.T) {
	// Given a UI created with the default font
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)

	// Then
	testing.expect(t, ui.font == TEXT_FONT_DEFAULT, "expected default font to be assigned")
	expected_font := UI_Font(rawptr(uintptr(TEXT_FONT_DEFAULT)))
	testing.expect(t, ui.ctx.font == expected_font, "expected context font to match ui font")
	testing.expect(t, ui.ctx.text_width != nil, "expected text width callback to be set")
	testing.expect(t, ui.ctx.text_height != nil, "expected text height callback to be set")
	testing.expect(t, ui.ctx.draw_frame != nil, "expected draw frame callback to be set")
	testing.expect(t, ui.ctx.style == DARK_THEME, "expected dark theme to be applied by default")
}

@(test)
ui_init_applies_custom_font :: proc(t: ^testing.T) {
	// Given a UI created with a custom font
	custom_font := Text_Font(7)
	ui := _ui_test_create(custom_font, 24)
	defer _ui_test_destroy(ui)

	// Then
	testing.expect(t, ui.font == custom_font, "expected custom font to be assigned")
	expected_font := UI_Font(rawptr(uintptr(custom_font)))
	testing.expect(t, ui.ctx.font == expected_font, "expected context font to match custom font")
	testing.expect(t, ui.ctx.text_width != nil, "expected text width callback to be set")
	testing.expect(t, ui.ctx.text_height != nil, "expected text height callback to be set")
	testing.expect(t, ui.ctx.draw_frame != nil, "expected draw frame callback to be set")
}

@(test)
ui_set_theme_applies_light_theme :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)

	// When
	ui_set_theme(ui, LIGHT_THEME)

	// Then
	testing.expect(t, ui.ctx.style == LIGHT_THEME, "expected light theme to be applied")
}

@(test)
ui_set_theme_applies_custom_style :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	custom_style := UI_Style {
		size    = {10, 20},
		padding = 3,
	}
	custom_style.roles[.ACCENT] = {1, 2, 3, 4}
	custom_style.roles[.ERROR] = {255, 0, 255, 255}

	// When
	ui_set_theme(ui, custom_style)

	// Then
	testing.expect(t, ui.ctx.style == custom_style, "expected custom style to be applied")
}

@(test)
ui_end_without_begin_does_not_crash :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)

	// When
	ui_end(ui)
}

@(private)
_ui_check_icon_segments :: proc(
	t: ^testing.T,
	icon_name: string,
	segments: [8]Vec2,
	count: int,
	expected: []Vec2,
) {
	testing.expectf(
		t,
		count * 2 == len(expected),
		"expected %v icon to use %v coordinates but got %v",
		icon_name,
		len(expected),
		count * 2,
	)
	for index in 0 ..< count * 2 {
		expected_value := expected[index]
		actual_value := segments[index]
		testing.expectf(
			t,
			math.abs(actual_value.x - expected_value.x) < 0.001 &&
			math.abs(actual_value.y - expected_value.y) < 0.001,
			"expected coordinate %v of %v icon to be %v but got %v",
			index,
			icon_name,
			expected_value,
			actual_value,
		)
	}
}

@(test)
ui_icon_lines_none_has_no_segments :: proc(t: ^testing.T) {
	// Given/When
	_, line_count := _ui_icon_lines(.NONE, Rect{10, 20, 100, 50})

	// Then
	testing.expect(t, line_count == 0, "expected NONE icon to have no segments")
}

@(test)
ui_icon_lines_close :: proc(t: ^testing.T) {
	// Given
	expected := []Vec2{{30, 40}, {90, 50}, {90, 40}, {30, 50}}

	// When
	line_points, line_count := _ui_icon_lines(.CLOSE, Rect{10, 20, 100, 50})

	// Then
	_ui_check_icon_segments(t, "CLOSE", line_points, line_count, expected)
}

@(test)
ui_icon_lines_check :: proc(t: ^testing.T) {
	// Given
	expected := []Vec2{{40, 45}, {60, 60}, {60, 60}, {90, 40}}

	// When
	line_points, line_count := _ui_icon_lines(.CHECK, Rect{10, 20, 100, 50})

	// Then
	_ui_check_icon_segments(t, "CHECK", line_points, line_count, expected)
}

@(test)
ui_icon_lines_collapsed :: proc(t: ^testing.T) {
	// Given
	expected := []Vec2{{30, 40}, {90, 45}, {90, 45}, {30, 50}}

	// When
	line_points, line_count := _ui_icon_lines(.COLLAPSED, Rect{10, 20, 100, 50})

	// Then
	_ui_check_icon_segments(t, "COLLAPSED", line_points, line_count, expected)
}

@(test)
ui_icon_lines_expanded :: proc(t: ^testing.T) {
	// Given
	expected := []Vec2{{30, 40}, {60, 50}, {60, 50}, {90, 40}}

	// When
	line_points, line_count := _ui_icon_lines(.EXPANDED, Rect{10, 20, 100, 50})

	// Then
	_ui_check_icon_segments(t, "EXPANDED", line_points, line_count, expected)
}

@(test)
ui_icon_lines_resize :: proc(t: ^testing.T) {
	// Given
	expected := []Vec2{{90, 50}, {90, 50}, {75, 50}, {90, 35}, {60, 50}, {90, 20}}

	// When
	line_points, line_count := _ui_icon_lines(.RESIZE, Rect{10, 20, 100, 50})

	// Then
	_ui_check_icon_segments(t, "RESIZE", line_points, line_count, expected)
}

@(test)
ui_begin_updates_mouse_position_and_frame :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	input_state := UI_Input_State {
		mouse_position = {20, 10},
		window_scale   = 2,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, ui.ctx.mouse_pos, UI_Vec2{20, 10})
	testing.expect_value(t, ui.ctx.mouse_delta, UI_Vec2{20, 10})
	testing.expect(t, ui.ctx.frame == 1, "expected frame to increment")
	testing.expect(t, ui.ctx.command_list.idx == 0, "expected command list to reset")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"expected gameplay layer to stay active without focus",
	)
}

@(test)
ui_begin_dispatches_input_events :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event {
		Event_Mouse_Wheel{delta = 3},
		Event_Mouse_Button_Went_Down{button = .Left},
		Event_Mouse_Button_Went_Up{button = .Right},
		Event_Key_Went_Down{key = .Backspace},
		Event_Key_Went_Up{key = .Backspace},
		Event_Key_Went_Down{key = .A},
	}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, ui.ctx.scroll_delta, UI_Vec2{0, 3 * UI_WHEEL_SCROLL})
	testing.expect(
		t,
		UI_Mouse.LEFT in ui.ctx.mouse_down_bits,
		"expected left mouse button to be down",
	)
	testing.expect(
		t,
		UI_Mouse.LEFT in ui.ctx.mouse_pressed_bits,
		"expected left mouse button to be pressed",
	)
	testing.expect(
		t,
		UI_Mouse.RIGHT in ui.ctx.mouse_released_bits,
		"expected right mouse button to be released",
	)
	testing.expect(
		t,
		UI_Key.BACKSPACE not_in ui.ctx.key_down_bits,
		"expected backspace to be lifted after key up",
	)
	testing.expect(t, UI_Key.A in ui.ctx.key_down_bits, "expected A to be down")
	testing.expect(
		t,
		UI_Key.BACKSPACE in ui.ctx.key_pressed_bits,
		"expected backspace to be pressed",
	)
	testing.expect(t, UI_Key.A in ui.ctx.key_pressed_bits, "expected A to be pressed")
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "a")
}

@(test)
ui_begin_text_input_respects_shift :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Key_Went_Down{key = .A}, Event_Key_Went_Down{key = .N1}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
		modifiers      = {.Shift},
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "A!")
}

@(test)
ui_begin_ignores_events_when_ui_layer_blocked :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Mouse_Wheel{delta = 3}, Event_Key_Went_Down{key = .A}}
	_input_begin(&input_manager, events)
	input_block_layers(&input_manager, {.UI})
	input_state := UI_Input_State {
		mouse_position = {20, 10},
		window_scale   = 2,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, ui.ctx.scroll_delta, UI_Vec2{0, 0})
	testing.expect(
		t,
		UI_Key.A not_in ui.ctx.key_down_bits,
		"expected key events to be ignored when UI layer is blocked",
	)
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
	testing.expect_value(t, ui.ctx.mouse_pos, UI_Vec2{20, 10})
	testing.expect(t, ui.ctx.frame == 1, "expected frame to increment even when blocked")
}

@(test)
ui_begin_consumes_input_and_blocks_gameplay_when_hovered_and_focused :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Mouse_Button_Went_Down{button = .Left}, Event_Key_Went_Down{key = .A}}
	_input_begin(&input_manager, events)
	container: UI_Container
	ui.ctx.next_hover_root = &container
	ui.ctx.focus_id = 42
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect(
		t,
		Input_Peripheral_Event.Mouse not_in input_manager.peripheral_events_to_process,
		"expected mouse events to be consumed when hovered",
	)
	testing.expect(
		t,
		Input_Peripheral_Event.Keyboard not_in input_manager.peripheral_events_to_process,
		"expected keyboard events to be consumed when focused",
	)
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"expected gameplay layer to be blocked when focused",
	)
}

@(test)
ui_begin_and_end_reset_input_state :: proc(t: ^testing.T) {
	// Given
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event {
		Event_Mouse_Wheel{delta = 5},
		Event_Mouse_Button_Went_Down{button = .Left},
		Event_Key_Went_Down{key = .A},
	}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)
	ui_end(ui)

	// Then
	testing.expect_value(t, ui.ctx.scroll_delta, UI_Vec2{0, 0})
	testing.expect(
		t,
		UI_Mouse.LEFT not_in ui.ctx.mouse_pressed_bits,
		"expected pressed bits to reset after end",
	)
	testing.expect(
		t,
		UI_Mouse.LEFT not_in ui.ctx.mouse_released_bits,
		"expected released bits to reset after end",
	)
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
}

when ODIN_OS == .Darwin {
	@(private)
	_UI_TEST_SHORTCUT :: UI_Key.SUPER
	@(private)
	_UI_TEST_SHORTCUT_KEY :: Keyboard_Key.Left_Super
	@(private)
	_UI_TEST_SHORTCUT_MODIFIERS :: bit_set[Keyboard_Modifier]{.Super}
} else {
	@(private)
	_UI_TEST_SHORTCUT :: UI_Key.CTRL
	@(private)
	_UI_TEST_SHORTCUT_KEY :: Keyboard_Key.Left_Control
	@(private)
	_UI_TEST_SHORTCUT_MODIFIERS :: bit_set[Keyboard_Modifier]{.Control}
}

@(private)
_UI_Test_Clipboard :: struct {
	text:      string,
	reject:    bool,
	set_calls: int,
	get_calls: int,
}

@(private)
_ui_test_clipboard_set :: proc(user_data: rawptr, text: string) -> (ok: bool) {
	state := (^_UI_Test_Clipboard)(user_data)
	state.set_calls += 1
	if state.reject {
		return false
	}
	state.text = strings.clone(text, context.temp_allocator)
	return true
}

@(private)
_ui_test_clipboard_get :: proc(user_data: rawptr) -> (text: string, ok: bool) {
	state := (^_UI_Test_Clipboard)(user_data)
	state.get_calls += 1
	return state.text, len(state.text) > 0
}

@(test)
ui_begin_text_input_uses_typed_runes :: proc(t: ^testing.T) {
	// Given a frame with typed runes from the keyboard layout
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Text_Input{typed = 'é'}, Event_Text_Input{typed = 'A'}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "éA")
}

@(test)
ui_begin_text_input_ignores_typed_runes_while_control_is_held :: proc(t: ^testing.T) {
	// Given Ctrl is held and the backend sends the shortcut as a typed rune
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Text_Input{typed = 'c'}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
		modifiers      = {.Control},
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then the shortcut did not become text
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
}

@(test)
ui_begin_text_input_ignores_typed_runes_while_super_is_held :: proc(t: ^testing.T) {
	// Given Command is held on macOS
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Text_Input{typed = 'v'}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
		modifiers      = {.Super},
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
}

@(test)
ui_begin_text_input_allows_alt_gr_runes :: proc(t: ^testing.T) {
	// Given AltGr, which some layouts report as Ctrl plus Alt
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Text_Input{typed = 'é'}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
		modifiers      = {.Control, .Alt},
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "é")
}

@(test)
ui_begin_text_input_ignores_key_code_fallback_while_shortcut_is_held :: proc(t: ^testing.T) {
	// Given a backend without typed runes and Ctrl held
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Key_Went_Down{key = .C}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
		modifiers      = {.Control},
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
}

@(test)
ui_textbox_shortcut_copies_without_inserting_the_key :: proc(t: ^testing.T) {
	// Given a focused textbox and a real Ctrl+C frame
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	input_manager: Input_Manager
	events := []Event {
		Event_Key_Went_Down{key = _UI_TEST_SHORTCUT_KEY},
		Event_Key_Went_Down{key = .C},
		Event_Text_Input{typed = 'c'},
	}
	_input_begin(&input_manager, events)
	_ui_begin(
		ui,
		&input_manager,
		UI_Input_State {
			mouse_position = {0, 0},
			window_scale = 1,
			modifiers = _UI_TEST_SHORTCUT_MODIFIERS,
		},
	)

	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, 0}

	// When
	_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then the selection was copied and the text did not gain a "c"
	testing.expect_value(t, clipboard.text, "hello")
	testing.expect_value(t, string(text_buf[:text_len]), "hello")
	testing.expect_value(t, strings.to_string(ctx.text_input), "")
}

@(test)
ui_textbox_shortcut_pastes_without_inserting_the_key :: proc(t: ^testing.T) {
	// Given a focused textbox, clipboard text, and a real Ctrl+V frame
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	clipboard.text = "abc"
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	input_manager: Input_Manager
	events := []Event {
		Event_Key_Went_Down{key = _UI_TEST_SHORTCUT_KEY},
		Event_Key_Went_Down{key = .V},
		Event_Text_Input{typed = 'v'},
	}
	_input_begin(&input_manager, events)
	_ui_begin(
		ui,
		&input_manager,
		UI_Input_State {
			mouse_position = {0, 0},
			window_scale = 1,
			modifiers = _UI_TEST_SHORTCUT_MODIFIERS,
		},
	)

	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, text_len}

	// When
	_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then the clipboard text replaced the typed "v"
	testing.expect_value(t, clipboard.get_calls, 1)
	testing.expect_value(t, string(text_buf[:text_len]), "helloabc")
	testing.expect_value(t, strings.to_string(ctx.text_input), "")
}

@(test)
ui_begin_text_input_typed_runes_win_over_key_codes :: proc(t: ^testing.T) {
	// Given a frame with both a typed rune and a key code for another letter
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Text_Input{typed = 'q'}, Event_Key_Went_Down{key = .A}}
	_input_begin(&input_manager, events)
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then only the typed rune reaches the text input
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "q")
}

@(test)
ui_begin_text_input_ignores_typed_runes_when_ui_layer_blocked :: proc(t: ^testing.T) {
	// Given a blocked UI layer and a typed rune
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Text_Input{typed = 'q'}}
	_input_begin(&input_manager, events)
	input_block_layers(&input_manager, {.UI})
	input_state := UI_Input_State {
		mouse_position = {0, 0},
		window_scale   = 1,
	}

	// When
	_ui_begin(ui, &input_manager, input_state)

	// Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
}

@(test)
ui_set_clipboard_stores_the_callbacks :: proc(t: ^testing.T) {
	// Given a UI and a clipboard state
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	clipboard: _UI_Test_Clipboard

	// When
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	// Then the platform callbacks are stored behind the in-process wrapper
	testing.expect(
		t,
		ui.ctx._clipboard_set == _ui_test_clipboard_set,
		"expected the platform set callback to be stored",
	)
	testing.expect(
		t,
		ui.ctx._clipboard_get == _ui_test_clipboard_get,
		"expected the platform get callback to be stored",
	)
	testing.expect(
		t,
		ui.ctx._clipboard_user_data == rawptr(&clipboard),
		"expected the user data to be stored",
	)
	testing.expect(
		t,
		ui.ctx.textbox_state.set_clipboard == _ui_clipboard_set,
		"expected the textbox to use the in-process set wrapper",
	)
	testing.expect(
		t,
		ui.ctx.textbox_state.get_clipboard == _ui_clipboard_get,
		"expected the textbox to use the in-process get wrapper",
	)
	testing.expect(
		t,
		ui.ctx.textbox_state.clipboard_user_data == rawptr(&ui.ctx),
		"expected the textbox user data to point at the context",
	)
}

@(test)
ui_clipboard_uses_the_platform_text_before_a_local_copy :: proc(t: ^testing.T) {
	// Given a platform clipboard with text and no local copy
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	clipboard: _UI_Test_Clipboard
	clipboard.text = "from the OS"
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	// When
	text, ok := _ui_clipboard_get(rawptr(&ui.ctx))

	// Then
	testing.expect_value(t, ok, true)
	testing.expect_value(t, text, "from the OS")
	testing.expect_value(t, clipboard.get_calls, 1)
}

@(test)
ui_clipboard_falls_back_when_the_platform_set_rejects :: proc(t: ^testing.T) {
	// Given a platform clipboard that refuses writes
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	clipboard := _UI_Test_Clipboard {
		reject = true,
	}
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	// When
	wrote := _ui_clipboard_set(rawptr(&ui.ctx), "hello")
	text, ok := _ui_clipboard_get(rawptr(&ui.ctx))

	// Then the in-process copy is still readable
	testing.expect_value(t, wrote, true)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, text, "hello")
	testing.expect_value(t, clipboard.set_calls, 1)
	testing.expect_value(t, clipboard.get_calls, 0)
}

@(test)
ui_clipboard_falls_back_when_the_platform_read_is_empty :: proc(t: ^testing.T) {
	// Given a platform write that succeeds but reads back empty
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	clipboard: _UI_Test_Clipboard
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)
	_ui_clipboard_set(rawptr(&ui.ctx), "hello")
	clipboard.text = ""

	// When
	text, ok := _ui_clipboard_get(rawptr(&ui.ctx))

	// Then the in-process copy answers
	testing.expect_value(t, ok, true)
	testing.expect_value(t, text, "hello")
}

@(test)
ui_textbox_copy_sends_the_selection_to_the_clipboard :: proc(t: ^testing.T) {
	// Given a focused textbox with all text selected
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, 0}
	ctx.key_down_bits = {_UI_TEST_SHORTCUT}
	ctx.key_pressed_bits = {.C}

	// When
	_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then
	testing.expect_value(t, clipboard.set_calls, 1)
	testing.expect_value(t, clipboard.text, "hello")
}

@(test)
ui_textbox_paste_inserts_the_clipboard_text :: proc(t: ^testing.T) {
	// Given a focused textbox and clipboard text
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	clipboard.text = "abc"
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, text_len}
	ctx.key_down_bits = {_UI_TEST_SHORTCUT}
	ctx.key_pressed_bits = {.V}

	// When
	result := _ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then
	testing.expect_value(t, clipboard.get_calls, 1)
	testing.expect(t, .CHANGE in result, "expected the paste to change the text")
	testing.expect_value(t, string(text_buf[:text_len]), "helloabc")
}

@(test)
ui_textbox_super_copies_the_selection :: proc(t: ^testing.T) {
	// Given Command is held on macOS
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, 0}
	ctx.key_down_bits = {_UI_TEST_SHORTCUT}
	ctx.key_pressed_bits = {.C}

	// When
	_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then
	testing.expect_value(t, clipboard.set_calls, 1)
	testing.expect_value(t, clipboard.text, "hello")
}

@(test)
ui_textbox_super_pastes_the_clipboard_text :: proc(t: ^testing.T) {
	// Given a focused textbox and clipboard text, with Command held
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	clipboard.text = "abc"
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, text_len}
	ctx.key_down_bits = {_UI_TEST_SHORTCUT}
	ctx.key_pressed_bits = {.V}

	// When
	result := _ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then
	testing.expect_value(t, clipboard.get_calls, 1)
	testing.expect(t, .CHANGE in result, "expected the paste to change the text")
	testing.expect_value(t, string(text_buf[:text_len]), "helloabc")
}

@(test)
ui_textbox_cut_removes_the_selection_and_copies_it :: proc(t: ^testing.T) {
	// Given a focused textbox with the first two characters selected
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard: _UI_Test_Clipboard
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {2, 0}
	ctx.key_down_bits = {_UI_TEST_SHORTCUT}
	ctx.key_pressed_bits = {.X}

	// When
	_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then the selected text moved to the clipboard
	testing.expect_value(t, clipboard.text, "he")
	testing.expect_value(t, string(text_buf[:text_len]), "llo")
}

@(test)
ui_textbox_copy_when_the_clipboard_rejects_keeps_the_text :: proc(t: ^testing.T) {
	// Given a clipboard that refuses writes
	ui := _ui_widget_test_begin()
	defer _ui_widget_test_end(ui)
	ctx := &ui.ctx
	clipboard := _UI_Test_Clipboard {
		reject = true,
	}
	ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

	text_buf: [16]u8
	text_len := copy(text_buf[:], "hello")
	id := _ui_get_id(ctx, uintptr(&text_buf[0]))
	ctx.focus_id = id
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {text_len, 0}
	ctx.key_down_bits = {_UI_TEST_SHORTCUT}
	ctx.key_pressed_bits = {.C}

	// When
	_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

	// Then the rejected write leaves the text alone
	testing.expect_value(t, clipboard.set_calls, 1)
	testing.expect_value(t, clipboard.text, "")
	testing.expect_value(t, string(text_buf[:text_len]), "hello")
}

when ODIN_OS == .Darwin {
	@(test)
	ui_textbox_control_does_not_copy_on_macos :: proc(t: ^testing.T) {
		// Given Ctrl is held on macOS
		ui := _ui_widget_test_begin()
		defer _ui_widget_test_end(ui)
		ctx := &ui.ctx
		clipboard: _UI_Test_Clipboard
		ui_set_clipboard(ui, _ui_test_clipboard_set, _ui_test_clipboard_get, &clipboard)

		text_buf: [16]u8
		text_len := copy(text_buf[:], "hello")
		id := _ui_get_id(ctx, uintptr(&text_buf[0]))
		ctx.focus_id = id
		ctx.textbox_state.id = u64(id)
		ctx.textbox_state.selection = {text_len, 0}
		ctx.key_down_bits = {.CTRL}
		ctx.key_pressed_bits = {.C}

		// When
		_ui_textbox_raw(ctx, text_buf[:], &text_len, id, UI_Rect{0, 0, 200, 20})

		// Then only Command is a text shortcut
		testing.expect_value(t, clipboard.set_calls, 0)
		testing.expect_value(t, string(text_buf[:text_len]), "hello")
	}
}

@(test)
ui_begin_clears_held_input_when_the_window_loses_focus :: proc(t: ^testing.T) {
	// Given held input and then an unfocus event
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event {
		Event_Key_Went_Down{key = .Left},
		Event_Mouse_Button_Went_Down{button = .Left},
		Event_Window_Unfocused{},
	}
	_input_begin(&input_manager, events)

	// When
	_ui_begin(ui, &input_manager, UI_Input_State{})

	// Then no held bit survives
	testing.expect_value(t, ui.ctx.key_down_bits, UI_Key_Set{})
	testing.expect_value(t, ui.ctx.mouse_down_bits, UI_Mouse_Set{})
	testing.expect_value(t, ui.ctx.mouse_pressed_bits, UI_Mouse_Set{})
}

@(test)
ui_begin_keeps_fractional_wheel_deltas_across_frames :: proc(t: ^testing.T) {
	// Given a trackpad delta that is smaller than one pixel per frame
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	events := []Event{Event_Mouse_Wheel{delta = 0.01}}
	_input_begin(&input_manager, events)

	// When three frames pass
	for _ in 0 ..< 3 {
		_ui_begin(ui, &input_manager, UI_Input_State{})
	}

	// Then the fractions add up instead of being dropped
	testing.expect_value(t, ui.ctx.scroll_delta, UI_Vec2{0, 1})
}

@(test)
ui_end_copies_the_modal_state_for_the_next_frame :: proc(t: ^testing.T) {
	// Given a frame that drew a modal
	ui := _ui_test_create()
	defer _ui_test_destroy(ui)
	input_manager: Input_Manager
	_ui_begin(ui, &input_manager, UI_Input_State{})
	ui.ctx.next_modal_active = true
	ui.ctx.next_modal_rect = UI_Rect{10, 20, 30, 40}

	// When the frame ends
	ui_end(ui)

	// Then the modal state is live for the next frame
	testing.expect(t, ui.ctx.modal_active, "expected the modal state to carry over")
	testing.expect_value(t, ui.ctx.modal_rect, UI_Rect{10, 20, 30, 40})

	// When the next frame draws no modal
	_ui_begin(ui, &input_manager, UI_Input_State{})
	ui_end(ui)

	// Then the modal state is cleared
	testing.expect(t, !ui.ctx.modal_active, "expected the missing modal to clear the state")
	testing.expect(t, ui.ctx.modal_container == nil, "expected the modal container to clear")
}
