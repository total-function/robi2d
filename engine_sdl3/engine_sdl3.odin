package engine_sdl3

import "core:c"
import "core:os"
import "core:strings"

import sdl3 "vendor:sdl3"

import engine "../engine"

// `os` is only read in the Linux branch below. Keep the import used on every
// target so the cross-platform check stays clean.
_ :: os

@(private)
_GAMEPAD_BUTTON_COUNT :: int(engine.Gamepad_Button.Middle_Face_Right) + 1

@(private)
_gamepads: [engine.GAMEPAD_MAX_COUNT]^sdl3.Gamepad
@(private)
_instance_ids: [engine.GAMEPAD_MAX_COUNT]sdl3.JoystickID
@(private)
_button_previous: [engine.GAMEPAD_MAX_COUNT][_GAMEPAD_BUTTON_COUNT]bool
@(private)
_button_down: [engine.GAMEPAD_MAX_COUNT][_GAMEPAD_BUTTON_COUNT]bool
@(private)
_button_up: [engine.GAMEPAD_MAX_COUNT][_GAMEPAD_BUTTON_COUNT]bool
@(private)
_initialized: bool

// _sdl3_prefer_x11 reports whether SDL should use X11 for clipboard support.
// An explicit SDL_VIDEODRIVER wins, and X11 is only possible when DISPLAY is
// set.
@(private)
_sdl3_prefer_x11 :: proc(display, requested_driver: string) -> bool {
	return display != "" && requested_driver == ""
}

// sdl3_init starts the SDL event, gamepad, and video subsystems. SDL3 needs
// video for clipboard access. On Linux it prefers the X11 driver when DISPLAY
// is set, because the Wayland clipboard needs a focused SDL window. It then
// opens the gamepads that are already connected and installs the gamepad
// backend.
sdl3_init :: proc() -> bool {
	if _initialized {
		return true
	}

	prefer_x11 := false
	when ODIN_OS == .Linux {
		display := os.get_env("DISPLAY", context.temp_allocator)
		requested_driver := os.get_env("SDL_VIDEODRIVER", context.temp_allocator)
		if _sdl3_prefer_x11(display, requested_driver) {
			prefer_x11 = sdl3.SetHint(sdl3.HINT_VIDEO_DRIVER, "x11")
		}
	}

	initialized := sdl3.Init(sdl3.INIT_EVENTS + sdl3.INIT_GAMEPAD + sdl3.INIT_VIDEO)
	if !initialized && prefer_x11 {
		engine.logger_warnf(
			"SDL3 X11 video init failed, retrying the default driver: %s",
			string(sdl3.GetError()),
		)
		sdl3.Quit()
		sdl3.ResetHint(sdl3.HINT_VIDEO_DRIVER)
		initialized = sdl3.Init(sdl3.INIT_EVENTS + sdl3.INIT_GAMEPAD + sdl3.INIT_VIDEO)
	}
	if !initialized {
		engine.logger_errorf("SDL3 init failed: %s", string(sdl3.GetError()))
		return false
	}

	driver := sdl3.GetCurrentVideoDriver()
	if driver != nil {
		engine.logger_infof("SDL3 video driver: %s", string(driver))
	}

	_initialized = true
	engine.gamepad_set_backend(
		engine.Gamepad_Backend {
			is_connected = _gamepad_is_connected,
			has_events = _gamepad_has_events,
			button_went_down = _gamepad_button_went_down,
			button_went_up = _gamepad_button_went_up,
			button_is_held = _gamepad_button_is_held,
			get_axis = _gamepad_get_axis,
			capture_button = _gamepad_capture_button,
			set_vibration = _gamepad_set_vibration,
		},
	)
	_enumerate_gamepads()
	return true
}

// sdl3_shutdown closes every open gamepad and quits SDL. It removes the
// gamepad backend so later engine calls fall back to karl2d.
sdl3_shutdown :: proc() {
	if !_initialized {
		return
	}
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if _gamepads[gamepad] != nil {
			sdl3.CloseGamepad(_gamepads[gamepad])
		}
	}
	sdl3.Quit()
	_gamepads = {}
	_instance_ids = {}
	_button_previous = {}
	_button_down = {}
	_button_up = {}
	_initialized = false
	engine.gamepad_set_backend({})
}

// sdl3_update pumps SDL events for gamepad hotplug and refreshes the button
// edges. Call it once per frame before the game reads input.
sdl3_update :: proc(_: ^engine.Engine_State) {
	if !_initialized {
		return
	}
	_poll_events()
	_refresh_button_edges()
}

// sdl3_set_clipboard copies text to the OS clipboard. It matches the callback
// shape that ui_set_clipboard expects.
sdl3_set_clipboard :: proc(_: rawptr, text: string) -> bool {
	c_text, err := strings.clone_to_cstring(text, context.temp_allocator)
	if err != nil {
		return false
	}
	return sdl3.SetClipboardText(c_text)
}

// sdl3_get_clipboard reads the OS clipboard. The returned string lives in the
// frame allocator, so the UI can copy it during the same frame.
sdl3_get_clipboard :: proc(_: rawptr) -> (text: string, ok: bool) {
	raw := sdl3.GetClipboardText()
	if raw == nil {
		return "", false
	}
	defer sdl3.free(rawptr(raw))

	cloned, err := strings.clone_from_cstring(cstring(raw), context.temp_allocator)
	if err != nil {
		return "", false
	}
	return cloned, true
}

@(private)
_enumerate_gamepads :: proc() {
	count: c.int
	ids := sdl3.GetGamepads(&count)
	if ids == nil {
		return
	}
	for index in 0 ..< int(count) {
		_open_gamepad(ids[index])
	}
}

@(private)
_poll_events :: proc() {
	event: sdl3.Event
	for sdl3.PollEvent(&event) {
		#partial switch event.type {
		case .GAMEPAD_ADDED:
			_open_gamepad(event.gdevice.which)
		case .GAMEPAD_REMOVED:
			_close_gamepad(event.gdevice.which)
		}
	}
}

@(private)
_open_gamepad :: proc(instance_id: sdl3.JoystickID) {
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if _instance_ids[gamepad] == instance_id {
			return
		}
	}
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if _gamepads[gamepad] != nil {
			continue
		}
		handle := sdl3.OpenGamepad(instance_id)
		if handle == nil {
			return
		}
		_gamepads[gamepad] = handle
		_instance_ids[gamepad] = instance_id
		_clear_button_state(gamepad)
		return
	}
}

@(private)
_close_gamepad :: proc(instance_id: sdl3.JoystickID) {
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if _instance_ids[gamepad] != instance_id {
			continue
		}
		if _gamepads[gamepad] != nil {
			sdl3.CloseGamepad(_gamepads[gamepad])
		}
		_gamepads[gamepad] = nil
		_instance_ids[gamepad] = 0
		return
	}
}

@(private)
_clear_button_state :: proc(gamepad: int) {
	_button_previous[gamepad] = {}
	_button_down[gamepad] = {}
	_button_up[gamepad] = {}
}

@(private)
_refresh_button_edges :: proc() {
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		for button_index in 1 ..< _GAMEPAD_BUTTON_COUNT {
			button := engine.Gamepad_Button(button_index)
			held := _button_is_held(gamepad, button)
			_button_down[gamepad][button_index] = held && !_button_previous[gamepad][button_index]
			_button_up[gamepad][button_index] = !held && _button_previous[gamepad][button_index]
			_button_previous[gamepad][button_index] = held
		}
	}
}

@(private)
_gamepad_has_events :: proc() -> bool {
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		for button in 1 ..< _GAMEPAD_BUTTON_COUNT {
			if _button_down[gamepad][button] || _button_up[gamepad][button] {
				return true
			}
		}
	}
	return false
}

@(private)
_gamepad_capture_button :: proc(
) -> (
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
	found: bool,
) {
	for gamepad_index in 0 ..< engine.GAMEPAD_MAX_COUNT {
		for button_index in 1 ..< _GAMEPAD_BUTTON_COUNT {
			if _button_down[gamepad_index][button_index] {
				return gamepad_index, engine.Gamepad_Button(button_index), true
			}
		}
	}
	return 0, .None, false
}

@(private)
_gamepad_is_connected :: proc(gamepad: engine.Gamepad_Index) -> bool {
	if gamepad < 0 || gamepad >= engine.GAMEPAD_MAX_COUNT {
		return false
	}
	handle := _gamepads[gamepad]
	return handle != nil && sdl3.GamepadConnected(handle)
}

@(private)
_gamepad_button_went_down :: proc(
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
) -> bool {
	if gamepad < 0 || gamepad >= engine.GAMEPAD_MAX_COUNT {
		return false
	}
	index := int(button)
	if index < 0 || index >= _GAMEPAD_BUTTON_COUNT {
		return false
	}
	return _button_down[gamepad][index]
}

@(private)
_gamepad_button_went_up :: proc(
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
) -> bool {
	if gamepad < 0 || gamepad >= engine.GAMEPAD_MAX_COUNT {
		return false
	}
	index := int(button)
	if index < 0 || index >= _GAMEPAD_BUTTON_COUNT {
		return false
	}
	return _button_up[gamepad][index]
}

@(private)
_gamepad_button_is_held :: proc(
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
) -> bool {
	return _button_is_held(gamepad, button)
}

@(private)
_button_is_held :: proc(gamepad: engine.Gamepad_Index, button: engine.Gamepad_Button) -> bool {
	if !_gamepad_is_connected(gamepad) {
		return false
	}
	if button == .Left_Trigger {
		return _gamepad_get_axis(gamepad, .Left_Trigger) > 0.5
	}
	if button == .Right_Trigger {
		return _gamepad_get_axis(gamepad, .Right_Trigger) > 0.5
	}

	sdl_button, found := _sdl_button(button)
	if !found {
		return false
	}
	return sdl3.GetGamepadButton(_gamepads[gamepad], sdl_button)
}

@(private)
_gamepad_get_axis :: proc(gamepad: engine.Gamepad_Index, axis: engine.Gamepad_Axis) -> f32 {
	if !_gamepad_is_connected(gamepad) {
		return 0
	}
	sdl_axis, found := _sdl_axis(axis)
	if !found {
		return 0
	}
	raw := f32(sdl3.GetGamepadAxis(_gamepads[gamepad], sdl_axis))
	normalized := raw / 32767
	if axis == .Left_Trigger || axis == .Right_Trigger {
		return clamp(normalized, 0, 1)
	}
	return clamp(normalized, -1, 1)
}

@(private)
_axis_raw :: proc(gamepad: engine.Gamepad_Index, axis: engine.Gamepad_Axis) -> f32 {
	sdl_axis, found := _sdl_axis(axis)
	if !found {
		return 0
	}
	return f32(sdl3.GetGamepadAxis(_gamepads[gamepad], sdl_axis))
}

@(private)
_gamepad_set_vibration :: proc(gamepad: engine.Gamepad_Index, left: f32, right: f32) {
	if !_gamepad_is_connected(gamepad) {
		return
	}
	low := u16(clamp(left, 0, 1) * 65535)
	high := u16(clamp(right, 0, 1) * 65535)
	sdl3.RumbleGamepad(_gamepads[gamepad], low, high, 1000)
}

@(private)
_sdl_button :: proc(
	button: engine.Gamepad_Button,
) -> (
	sdl_button: sdl3.GamepadButton,
	found: bool,
) {
	switch button {
	case .Left_Face_Up:
		return .DPAD_UP, true
	case .Left_Face_Down:
		return .DPAD_DOWN, true
	case .Left_Face_Left:
		return .DPAD_LEFT, true
	case .Left_Face_Right:
		return .DPAD_RIGHT, true
	case .Right_Face_Up:
		return .NORTH, true
	case .Right_Face_Down:
		return .SOUTH, true
	case .Right_Face_Left:
		return .WEST, true
	case .Right_Face_Right:
		return .EAST, true
	case .Left_Shoulder:
		return .LEFT_SHOULDER, true
	case .Right_Shoulder:
		return .RIGHT_SHOULDER, true
	case .Left_Stick_Press:
		return .LEFT_STICK, true
	case .Right_Stick_Press:
		return .RIGHT_STICK, true
	case .Middle_Face_Left:
		return .BACK, true
	case .Middle_Face_Middle:
		return .GUIDE, true
	case .Middle_Face_Right:
		return .START, true
	case .None, .Left_Trigger, .Right_Trigger:
		return .INVALID, false
	}
	return .INVALID, false
}

@(private)
_sdl_axis :: proc(axis: engine.Gamepad_Axis) -> (sdl_axis: sdl3.GamepadAxis, found: bool) {
	switch axis {
	case .Left_Stick_X:
		return .LEFTX, true
	case .Left_Stick_Y:
		return .LEFTY, true
	case .Right_Stick_X:
		return .RIGHTX, true
	case .Right_Stick_Y:
		return .RIGHTY, true
	case .Left_Trigger:
		return .LEFT_TRIGGER, true
	case .Right_Trigger:
		return .RIGHT_TRIGGER, true
	case .None:
		return .INVALID, false
	}
	return .INVALID, false
}
