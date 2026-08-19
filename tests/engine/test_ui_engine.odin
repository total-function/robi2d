package tests_engine

import "core:math"
import "core:strings"
import "core:sync"
import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"
import k2_fake "../k2_fake"

//==============================================================================
// _ui_keyboard_key_to_char
//==============================================================================

@(test)
test_ui_keyboard_key_to_char_when_letters_lowercase :: proc(t: ^testing.T) {
	//Given
	letters := "abcdefghijklmnopqrstuvwxyz"

	for i in 0 ..< 26 {
		key := under_test.Keyboard_Key(u32(under_test.Keyboard_Key.A) + u32(i))

		//When
		result := under_test._ui_keyboard_key_to_char(key, false)

		//Then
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
test_ui_keyboard_key_to_char_when_letters_uppercase :: proc(t: ^testing.T) {
	//Given
	letters := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

	for i in 0 ..< 26 {
		key := under_test.Keyboard_Key(u32(under_test.Keyboard_Key.A) + u32(i))

		//When
		result := under_test._ui_keyboard_key_to_char(key, true)

		//Then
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
test_ui_keyboard_key_to_char_when_digits :: proc(t: ^testing.T) {
	//Given
	digits := "0123456789"

	for i in 0 ..< 10 {
		key := under_test.Keyboard_Key(u32(under_test.Keyboard_Key.N0) + u32(i))

		//When
		result := under_test._ui_keyboard_key_to_char(key, false)

		//Then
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
test_ui_keyboard_key_to_char_when_digits_shifted :: proc(t: ^testing.T) {
	//Given
	shifted := ")!@#$%^&*("

	for i in 0 ..< 10 {
		key := under_test.Keyboard_Key(u32(under_test.Keyboard_Key.N0) + u32(i))

		//When
		result := under_test._ui_keyboard_key_to_char(key, true)

		//Then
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
test_ui_keyboard_key_to_char_when_space :: proc(t: ^testing.T) {
	//Given//When//Then
	testing.expectf(
		t,
		under_test._ui_keyboard_key_to_char(.Space, false) == " ",
		"expected space without shift",
	)
	testing.expectf(
		t,
		under_test._ui_keyboard_key_to_char(.Space, true) == " ",
		"expected space with shift",
	)
}

Punctuation_Char_Test_Case :: struct {
	key:           under_test.Keyboard_Key,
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
test_ui_keyboard_key_to_char_when_punctuation :: proc(t: ^testing.T) {
	for test_case in punctuation_char_test_cases {
		//When
		result_without_shift := under_test._ui_keyboard_key_to_char(test_case.key, false)
		result_with_shift := under_test._ui_keyboard_key_to_char(test_case.key, true)

		//Then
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

@(test)
test_ui_keyboard_key_to_char_when_unknown_key_returns_empty :: proc(t: ^testing.T) {
	for key in under_test.Keyboard_Key {
		if keyboard_key_is_character(key) {
			continue
		}

		//When
		result_without_shift := under_test._ui_keyboard_key_to_char(key, false)
		result_with_shift := under_test._ui_keyboard_key_to_char(key, true)

		//Then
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

keyboard_key_is_character :: proc(key: under_test.Keyboard_Key) -> bool {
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

//==============================================================================
// _ui_color_to_engine
//==============================================================================

@(test)
test_ui_color_to_engine_preserves_channels :: proc(t: ^testing.T) {
	//Given
	color := under_test.UI_Color{16, 32, 48, 64}

	//When
	result := under_test._ui_color_to_engine(color)

	//Then
	testing.expect(
		t,
		result == under_test.Color{16, 32, 48, 64},
		"expected channels to be preserved",
	)
}

@(test)
test_ui_color_to_engine_transparent_black :: proc(t: ^testing.T) {
	//Given//When
	result := under_test._ui_color_to_engine(under_test.UI_Color{0, 0, 0, 0})

	//Then
	testing.expect(t, result == under_test.Color{0, 0, 0, 0}, "expected transparent black color")
}

@(test)
test_ui_color_to_engine_opaque_white :: proc(t: ^testing.T) {
	//Given//When
	result := under_test._ui_color_to_engine(under_test.UI_Color{255, 255, 255, 255})

	//Then
	testing.expect(
		t,
		result == under_test.Color{255, 255, 255, 255},
		"expected opaque white color",
	)
}

//==============================================================================
// _ui_rect_to_engine
//==============================================================================

Rect_To_Engine_Test_Case :: struct {
	rect:     under_test.UI_Rect,
	scale:    f32,
	expected: under_test.Rect,
}

rect_to_engine_test_cases := []Rect_To_Engine_Test_Case {
	{rect = {2, 3, 4, 5}, scale = 1, expected = {2, 3, 4, 5}},
	{rect = {2, 3, 4, 5}, scale = 2, expected = {4, 6, 8, 10}},
	{rect = {2, 3, 4, 5}, scale = 0.5, expected = {1, 1.5, 2, 2.5}},
	{rect = {2, 3, 4, 5}, scale = 0, expected = {0, 0, 0, 0}},
	{rect = {-2, -3, 4, 5}, scale = 2, expected = {-4, -6, 8, 10}},
}

@(test)
test_ui_rect_to_engine_scales_rect :: proc(t: ^testing.T) {
	for test_case in rect_to_engine_test_cases {
		//When
		result := under_test._ui_rect_to_engine(test_case.rect, test_case.scale)

		//Then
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

//==============================================================================
// _ui_keyboard_to_ui_key
//==============================================================================

Keyboard_Key_To_UI_Key_Test_Case :: struct {
	key:    under_test.Keyboard_Key,
	ui_key: under_test.UI_Key,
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
}

@(test)
test_ui_keyboard_to_ui_key_maps_supported_keys :: proc(t: ^testing.T) {
	for test_case in keyboard_key_to_ui_key_test_cases {
		//When
		result := under_test._ui_keyboard_to_ui_key(test_case.key)

		//Then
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

keyboard_key_is_ui_key_mapped :: proc(key: under_test.Keyboard_Key) -> bool {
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
	     .Right_Alt:
		return true
	}
	return false
}

@(test)
test_ui_keyboard_to_ui_key_when_unsupported_key_returns_none :: proc(t: ^testing.T) {
	for key in under_test.Keyboard_Key {
		if keyboard_key_is_ui_key_mapped(key) {
			continue
		}

		//When
		result := under_test._ui_keyboard_to_ui_key(key)

		//Then
		testing.expectf(t, result == nil, "expected unsupported key %v to map to none", key)
	}
}

//==============================================================================
// _ui_mouse_button_to_ui
//==============================================================================

Mouse_Button_To_UI_Button :: struct {
	button:   under_test.Mouse_Button,
	ui_mouse: under_test.UI_Mouse,
}

@(test)
test_ui_mouse_button_to_ui_maps_supported_buttons :: proc(t: ^testing.T) {
	cases := []Mouse_Button_To_UI_Button {
		{button = .Left, ui_mouse = .LEFT},
		{button = .Right, ui_mouse = .RIGHT},
		{button = .Middle, ui_mouse = .MIDDLE},
	}

	for test_case in cases {
		//When
		result := under_test._ui_mouse_button_to_ui(test_case.button)

		//Then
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
test_ui_mouse_button_to_ui_when_unsupported_button_returns_none :: proc(t: ^testing.T) {
	for button in under_test.Mouse_Button {
		if button == .Left || button == .Right || button == .Middle {
			continue
		}

		//When
		result := under_test._ui_mouse_button_to_ui(button)

		//Then
		testing.expect(t, result == nil, "expected unsupported button to map to none")
	}

	//Given an out-of-range button
	//When
	result := under_test._ui_mouse_button_to_ui(under_test.Mouse_Button(200))

	//Then
	testing.expect(t, result == nil, "expected out-of-range button to map to none")
}

//==============================================================================
// UI LIFECYCLE
//==============================================================================

@(test)
test_ui_init_sets_default_font_and_context :: proc(t: ^testing.T) {
	//Given
	ui := new(under_test.UI)
	defer free(ui)

	//When
	under_test.ui_init(ui)

	//Then
	testing.expect(
		t,
		ui.font == under_test.TEXT_FONT_DEFAULT,
		"expected default font to be assigned",
	)
	expected_font := under_test.UI_Font(rawptr(uintptr(under_test.TEXT_FONT_DEFAULT)))
	testing.expect(t, ui.ctx.font == expected_font, "expected context font to match ui font")
	testing.expect(t, ui.ctx.text_width != nil, "expected text width callback to be set")
	testing.expect(t, ui.ctx.text_height != nil, "expected text height callback to be set")
	testing.expect(t, ui.ctx.draw_frame != nil, "expected draw frame callback to be set")
	testing.expect(
		t,
		ui.ctx.style == under_test.DARK_THEME,
		"expected dark theme to be applied by default",
	)
}

@(test)
test_ui_init_applies_custom_font :: proc(t: ^testing.T) {
	//Given
	ui := new(under_test.UI)
	defer free(ui)
	custom_font := under_test.Text_Font(7)

	//When
	under_test.ui_init(ui, custom_font, 24)

	//Then
	testing.expect(t, ui.font == custom_font, "expected custom font to be assigned")
	expected_font := under_test.UI_Font(rawptr(uintptr(custom_font)))
	testing.expect(t, ui.ctx.font == expected_font, "expected context font to match custom font")
	testing.expect(t, ui.ctx.text_width != nil, "expected text width callback to be set")
	testing.expect(t, ui.ctx.text_height != nil, "expected text height callback to be set")
	testing.expect(t, ui.ctx.draw_frame != nil, "expected draw frame callback to be set")
}

@(test)
test_ui_set_theme_applies_light_theme :: proc(t: ^testing.T) {
	//Given
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)

	//When
	under_test.ui_set_theme(ui, under_test.LIGHT_THEME)

	//Then
	testing.expect(t, ui.ctx.style == under_test.LIGHT_THEME, "expected light theme to be applied")
}

@(test)
test_ui_set_theme_applies_custom_style :: proc(t: ^testing.T) {
	//Given
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	custom_style := under_test.UI_Style {
		size    = {10, 20},
		padding = 3,
	}
	custom_style.roles[.ACCENT] = {1, 2, 3, 4}
	custom_style.roles[.ERROR] = {255, 0, 255, 255}

	//When
	under_test.ui_set_theme(ui, custom_style)

	//Then
	testing.expect(t, ui.ctx.style == custom_style, "expected custom style to be applied")
}

@(test)
test_ui_end_without_begin_does_not_crash :: proc(t: ^testing.T) {
	//Given
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)

	//When
	under_test.ui_end(ui)
}

//==============================================================================
// _ui_icon_lines
//==============================================================================

@(private)
_ui_check_icon_segments :: proc(
	t: ^testing.T,
	icon_name: string,
	segments: [8]under_test.Vec2,
	count: int,
	expected: []under_test.Vec2,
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
test_ui_icon_lines_none_has_no_segments :: proc(t: ^testing.T) {
	//Given//When
	_, line_count := under_test._ui_icon_lines(.NONE, under_test.Rect{10, 20, 100, 50})

	//Then
	testing.expect(t, line_count == 0, "expected NONE icon to have no segments")
}

@(test)
test_ui_icon_lines_close :: proc(t: ^testing.T) {
	//Given
	expected := []under_test.Vec2{{30, 40}, {90, 50}, {90, 40}, {30, 50}}

	//When
	line_points, line_count := under_test._ui_icon_lines(.CLOSE, under_test.Rect{10, 20, 100, 50})

	//Then
	_ui_check_icon_segments(t, "CLOSE", line_points, line_count, expected)
}

@(test)
test_ui_icon_lines_check :: proc(t: ^testing.T) {
	//Given
	expected := []under_test.Vec2{{40, 45}, {60, 60}, {60, 60}, {90, 40}}

	//When
	line_points, line_count := under_test._ui_icon_lines(.CHECK, under_test.Rect{10, 20, 100, 50})

	//Then
	_ui_check_icon_segments(t, "CHECK", line_points, line_count, expected)
}

@(test)
test_ui_icon_lines_collapsed :: proc(t: ^testing.T) {
	//Given
	expected := []under_test.Vec2{{30, 40}, {90, 45}, {90, 45}, {30, 50}}

	//When
	line_points, line_count := under_test._ui_icon_lines(.COLLAPSED, under_test.Rect{10, 20, 100, 50})

	//Then
	_ui_check_icon_segments(t, "COLLAPSED", line_points, line_count, expected)
}

@(test)
test_ui_icon_lines_expanded :: proc(t: ^testing.T) {
	//Given
	expected := []under_test.Vec2{{30, 40}, {60, 50}, {60, 50}, {90, 40}}

	//When
	line_points, line_count := under_test._ui_icon_lines(.EXPANDED, under_test.Rect{10, 20, 100, 50})

	//Then
	_ui_check_icon_segments(t, "EXPANDED", line_points, line_count, expected)
}

@(test)
test_ui_icon_lines_resize :: proc(t: ^testing.T) {
	//Given
	expected := []under_test.Vec2{{90, 50}, {90, 50}, {75, 50}, {90, 35}, {60, 50}, {90, 20}}

	//When
	line_points, line_count := under_test._ui_icon_lines(.RESIZE, under_test.Rect{10, 20, 100, 50})

	//Then
	_ui_check_icon_segments(t, "RESIZE", line_points, line_count, expected)
}

//==============================================================================
// ui_begin
//==============================================================================

@(test)
test_ui_begin_updates_mouse_position_and_frame :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(2, {40, 20})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	im: under_test.Input_Manager

	//When
	under_test.ui_begin(ui, &im)

	//Then
	testing.expect_value(t, ui.ctx.mouse_pos, under_test.UI_Vec2{20, 10})
	testing.expect_value(t, ui.ctx.mouse_delta, under_test.UI_Vec2{20, 10})
	testing.expect(t, ui.ctx.frame == 1, "expected frame to increment")
	testing.expect(t, ui.ctx.command_list.idx == 0, "expected command list to reset")
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(im, .Gameplay),
		"expected gameplay layer to stay active without focus",
	)
}

@(test)
test_ui_begin_dispatches_input_events :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(2, {40, 20})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	im: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Mouse_Wheel{delta = 3},
		under_test.Event_Mouse_Button_Went_Down{button = .Left},
		under_test.Event_Mouse_Button_Went_Up{button = .Right},
		under_test.Event_Key_Went_Down{key = .Backspace},
		under_test.Event_Key_Went_Up{key = .Backspace},
		under_test.Event_Key_Went_Down{key = .A},
	}
	under_test.input_manager_begin_from_events(&im, events)

	//When
	under_test.ui_begin(ui, &im)

	//Then
	testing.expect_value(t, ui.ctx.scroll_delta, under_test.UI_Vec2{0, 3})
	testing.expect(
		t,
		under_test.UI_Mouse.LEFT in ui.ctx.mouse_down_bits,
		"expected left mouse button to be down",
	)
	testing.expect(
		t,
		under_test.UI_Mouse.LEFT in ui.ctx.mouse_pressed_bits,
		"expected left mouse button to be pressed",
	)
	testing.expect(
		t,
		under_test.UI_Mouse.RIGHT in ui.ctx.mouse_released_bits,
		"expected right mouse button to be released",
	)
	testing.expect(
		t,
		under_test.UI_Key.BACKSPACE not_in ui.ctx.key_down_bits,
		"expected backspace to be lifted after key up",
	)
	testing.expect(t, under_test.UI_Key.A in ui.ctx.key_down_bits, "expected A to be down")
	testing.expect(
		t,
		under_test.UI_Key.BACKSPACE in ui.ctx.key_pressed_bits,
		"expected backspace to be pressed",
	)
	testing.expect(t, under_test.UI_Key.A in ui.ctx.key_pressed_bits, "expected A to be pressed")
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "a")
}

@(test)
test_ui_begin_text_input_respects_shift :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(1, {0, 0}, shift_held = true)
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	im: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Key_Went_Down{key = .A},
		under_test.Event_Key_Went_Down{key = .N1},
	}
	under_test.input_manager_begin_from_events(&im, events)

	//When
	under_test.ui_begin(ui, &im)

	//Then
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "A!")
}

@(test)
test_ui_begin_ignores_events_when_ui_layer_blocked :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(2, {40, 20})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	im: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Mouse_Wheel{delta = 3},
		under_test.Event_Key_Went_Down{key = .A},
	}
	under_test.input_manager_begin_from_events(&im, events)
	under_test.input_manager_block_layers(&im, {.UI})

	//When
	under_test.ui_begin(ui, &im)

	//Then
	testing.expect_value(t, ui.ctx.scroll_delta, under_test.UI_Vec2{0, 0})
	testing.expect(
		t,
		under_test.UI_Key.A not_in ui.ctx.key_down_bits,
		"expected key events to be ignored when UI layer is blocked",
	)
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
	testing.expect_value(t, ui.ctx.mouse_pos, under_test.UI_Vec2{20, 10})
	testing.expect(t, ui.ctx.frame == 1, "expected frame to increment even when blocked")
}

@(test)
test_ui_begin_consumes_input_and_blocks_gameplay_when_hovered_and_focused :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	im: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Mouse_Button_Went_Down{button = .Left},
		under_test.Event_Key_Went_Down{key = .A},
	}
	under_test.input_manager_begin_from_events(&im, events)
	container: under_test.UI_Container
	ui.ctx.next_hover_root = &container
	ui.ctx.focus_id = 42

	//When
	under_test.ui_begin(ui, &im)

	//Then
	testing.expect(
		t,
		under_test.Input_Peripheral_Event.Mouse not_in im.peripheral_events_to_process,
		"expected mouse events to be consumed when hovered",
	)
	testing.expect(
		t,
		under_test.Input_Peripheral_Event.Keyboard not_in im.peripheral_events_to_process,
		"expected keyboard events to be consumed when focused",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(im, .Gameplay),
		"expected gameplay layer to be blocked when focused",
	)
}

//==============================================================================
// ui_end
//==============================================================================

@(test)
test_ui_begin_and_end_reset_input_state :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	im: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Mouse_Wheel{delta = 5},
		under_test.Event_Mouse_Button_Went_Down{button = .Left},
		under_test.Event_Key_Went_Down{key = .A},
	}
	under_test.input_manager_begin_from_events(&im, events)

	//When
	under_test.ui_begin(ui, &im)
	under_test.ui_end(ui)

	//Then
	testing.expect_value(t, ui.ctx.scroll_delta, under_test.UI_Vec2{0, 0})
	testing.expect(
		t,
		under_test.UI_Mouse.LEFT not_in ui.ctx.mouse_pressed_bits,
		"expected pressed bits to reset after end",
	)
	testing.expect(
		t,
		under_test.UI_Mouse.LEFT not_in ui.ctx.mouse_released_bits,
		"expected released bits to reset after end",
	)
	testing.expect_value(t, strings.to_string(ui.ctx.text_input), "")
}

//==============================================================================
// ui_render
//==============================================================================

@(test)
test_ui_render_empty_frame_does_not_crash :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	k2_fake.fake_state.batch_scissor = k2.Rect{1, 2, 3, 4}

	//When
	under_test.ui_render(ui)

	//Then
	testing.expect(t, k2_fake.fake_state.batch_scissor == nil, "expected scissor rect to be disabled")
}

//==============================================================================
// TEXT MEASUREMENT CALLBACKS
//==============================================================================

@(test)
test_ui_text_width_and_height_without_loaded_fonts :: proc(t: ^testing.T) {
	//Given
	sync.mutex_lock(&k2_fake.fake_state_mutex)
	defer sync.mutex_unlock(&k2_fake.fake_state_mutex)
	k2_fake.setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)

	//When
	width := ui.ctx.text_width(ui.ctx.font, "hello world")
	height := ui.ctx.text_height(ui.ctx.font)

	//Then
	testing.expect_value(t, width, 0)
	testing.expect_value(t, height, 0)
}
