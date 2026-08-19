package tests_engine

import "core:testing"

import under_test "../../engine"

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
		testing.expectf(t, result_with_shift == "", "expected empty string for key %v with shift", key)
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
