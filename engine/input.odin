package engine

import "base:runtime"
import "core:math"

Input_Layer :: enum {
	Cinematic,
	UI,
	Dialog,
	Gameplay,
	Global,
}

Input_Peripheral_Event :: enum {
	Mouse,
	Keyboard,
	Gamepad,
}

Input_Manager :: struct {
	events:                       []Event,
	held_modifiers:               bit_set[Keyboard_Modifier],
	input_layer_block_set:        bit_set[Input_Layer],
	peripheral_events_to_process: bit_set[Input_Peripheral_Event],
}

input_begin :: proc(input_manager: ^Input_Manager) {
	input_manager.held_modifiers = keyboard_get_held_modifiers()
	_input_begin(input_manager, event_get_events())
}

@(private)
_input_begin :: proc(input_manager: ^Input_Manager, events: []Event) {
	input_manager.events = events
	input_manager.peripheral_events_to_process = {}

	for event in events {
		#partial switch _ in event {
		case Event_Key_Went_Down, Event_Key_Went_Up, Event_Key_Repeat, Event_Text_Input:
			input_manager.peripheral_events_to_process += {Input_Peripheral_Event.Keyboard}
		case Event_Mouse_Button_Went_Down,
		     Event_Mouse_Button_Went_Up,
		     Event_Mouse_Move,
		     Event_Mouse_Wheel:
			input_manager.peripheral_events_to_process += {Input_Peripheral_Event.Mouse}
		case Event_Gamepad_Button_Went_Down, Event_Gamepad_Button_Went_Up:
			input_manager.peripheral_events_to_process += {Input_Peripheral_Event.Gamepad}
		}
	}
}

input_block_layers :: proc(input_manager: ^Input_Manager, input_layers: bit_set[Input_Layer]) {
	input_manager.input_layer_block_set += input_layers
}

input_unblock_layers :: proc(input_manager: ^Input_Manager, input_layers: bit_set[Input_Layer]) {
	input_manager.input_layer_block_set -= input_layers
}

input_block_other_layers :: proc(input_manager: ^Input_Manager, input_layer: Input_Layer) {
	input_manager.input_layer_block_set = ~{input_layer}
}

input_clear_layer_blocks :: proc(input_manager: ^Input_Manager) {
	input_manager.input_layer_block_set = {}
}

input_is_layer_active :: proc(input_manager: Input_Manager, input_layer: Input_Layer) -> bool {
	return !(input_layer in input_manager.input_layer_block_set)
}

input_consume_peripheral_event :: proc(
	input_manager: ^Input_Manager,
	input_peripheral_event: Input_Peripheral_Event,
) {
	input_manager.peripheral_events_to_process -= {input_peripheral_event}
}

input_has_peripheral_event_to_process :: proc(
	input_manager: Input_Manager,
	input_peripheral_event: Input_Peripheral_Event,
) -> bool {
	return input_peripheral_event in input_manager.peripheral_events_to_process
}

Input_Keyboard_Binding :: struct {
	key:                Keyboard_Key,
	required_modifiers: bit_set[Keyboard_Modifier],
	direction:          f32,
}

Input_Mouse_Binding :: struct {
	button:             Mouse_Button,
	required_modifiers: bit_set[Keyboard_Modifier],
	direction:          f32,
}

Input_Gamepad_Button_Binding :: struct {
	gamepad: Gamepad_Index,
	button:  Gamepad_Button,
}

Input_Gamepad_Axis_Binding :: struct {
	gamepad:   Gamepad_Index,
	axis:      Gamepad_Axis,
	direction: f32,
}

Input_Binding :: union {
	Input_Keyboard_Binding,
	Input_Mouse_Binding,
	Input_Gamepad_Button_Binding,
	Input_Gamepad_Axis_Binding,
}

input_keyboard_binding :: proc(
	key: Keyboard_Key,
	required_modifiers: bit_set[Keyboard_Modifier] = {},
	direction: f32 = 1,
) -> Input_Binding {
	return Input_Keyboard_Binding{key, required_modifiers, direction}
}

input_mouse_binding :: proc(
	button: Mouse_Button,
	required_modifiers: bit_set[Keyboard_Modifier] = {},
	direction: f32 = 1,
) -> Input_Binding {
	return Input_Mouse_Binding{button, required_modifiers, direction}
}

input_gamepad_button_binding :: proc(
	gamepad: Gamepad_Index,
	button: Gamepad_Button,
) -> Input_Binding {
	return Input_Gamepad_Button_Binding{gamepad, button}
}

input_gamepad_axis_binding :: proc(
	gamepad: Gamepad_Index,
	axis: Gamepad_Axis,
	direction: f32 = 1,
) -> Input_Binding {
	return Input_Gamepad_Axis_Binding{gamepad, axis, direction}
}

input_bindings_conflict :: proc(binding_a, binding_b: Input_Binding) -> bool {
	#partial switch source_a in binding_a {
	case Input_Keyboard_Binding:
		source_b, ok := binding_b.(Input_Keyboard_Binding)
		if !ok {
			return false
		}
		return(
			source_a.key == source_b.key &&
			_input_modifiers_conflict(source_a.required_modifiers, source_b.required_modifiers) \
		)
	case Input_Mouse_Binding:
		source_b, ok := binding_b.(Input_Mouse_Binding)
		if !ok {
			return false
		}
		return(
			source_a.button == source_b.button &&
			_input_modifiers_conflict(source_a.required_modifiers, source_b.required_modifiers) \
		)
	case Input_Gamepad_Button_Binding:
		source_b, ok := binding_b.(Input_Gamepad_Button_Binding)
		if !ok {
			return false
		}
		return source_a.gamepad == source_b.gamepad && source_a.button == source_b.button
	case Input_Gamepad_Axis_Binding:
		source_b, ok := binding_b.(Input_Gamepad_Axis_Binding)
		if !ok {
			return false
		}
		return(
			source_a.gamepad == source_b.gamepad &&
			source_a.axis == source_b.axis &&
			(source_a.direction >= 0) == (source_b.direction >= 0) \
		)
	}
	return false
}

Input_Capture_Options :: struct {
	deadzone:             f32,
	capture_gamepad_axes: bool,
}

input_capture_binding :: proc(
	input_manager: ^Input_Manager,
	options := Input_Capture_Options {
		deadzone = GAMEPAD_DEFAULT_DEADZONE,
		capture_gamepad_axes = true,
	},
) -> (
	binding: Input_Binding,
	captured: bool,
) {
	for event in input_manager.events {
		#partial switch event_variant in event {
		case Event_Key_Went_Down:
			if event_variant.key == .None || _input_key_is_modifier(event_variant.key) {
				continue
			}
			input_consume_peripheral_event(input_manager, .Keyboard)
			return Input_Keyboard_Binding {
					key = event_variant.key,
					required_modifiers = input_manager.held_modifiers,
					direction = 1,
				},
				true
		case Event_Mouse_Button_Went_Down:
			input_consume_peripheral_event(input_manager, .Mouse)
			return Input_Mouse_Binding {
					button = event_variant.button,
					required_modifiers = input_manager.held_modifiers,
					direction = 1,
				},
				true
		case Event_Gamepad_Button_Went_Down:
			if event_variant.button == .None {
				continue
			}
			input_consume_peripheral_event(input_manager, .Gamepad)
			return Input_Gamepad_Button_Binding {
					gamepad = event_variant.gamepad,
					button = event_variant.button,
				},
				true
		}
	}

	if !options.capture_gamepad_axes {
		return {}, false
	}

	best_binding: Input_Gamepad_Axis_Binding
	best_magnitude: f32
	axes := [6]Gamepad_Axis {
		.Left_Stick_X,
		.Left_Stick_Y,
		.Right_Stick_X,
		.Right_Stick_Y,
		.Left_Trigger,
		.Right_Trigger,
	}
	for gamepad in 0 ..< GAMEPAD_MAX_COUNT {
		if !gamepad_is_active(gamepad) {
			continue
		}
		for axis in axes {
			value := gamepad_get_axis(input_manager, .Global, gamepad, axis, options.deadzone)
			magnitude := abs(value)
			if magnitude > best_magnitude {
				best_magnitude = magnitude
				best_binding = {
					gamepad   = gamepad,
					axis      = axis,
					direction = value >= 0 ? 1 : -1,
				}
			}
		}
	}
	if best_magnitude > 0 {
		input_consume_peripheral_event(input_manager, .Gamepad)
		return best_binding, true
	}
	return {}, false
}

Input_Action_Bindings :: struct($Action: typeid) {
	action:   Action,
	bindings: [dynamic]Input_Binding,
}

Input_Action_Map :: struct($Action: typeid) {
	actions:   [dynamic]Input_Action_Bindings(Action),
	deadzone:  f32,
	allocator: runtime.Allocator,
}

input_map_init :: proc(
	input_action_map: ^Input_Action_Map($Action),
	deadzone: f32 = GAMEPAD_DEFAULT_DEADZONE,
	allocator := context.allocator,
) {
	input_action_map.actions = make([dynamic]Input_Action_Bindings(Action), 0, 8, allocator)
	input_action_map.deadzone = deadzone
	input_action_map.allocator = allocator
}

input_map_destroy :: proc(input_action_map: ^Input_Action_Map($Action)) {
	for &entry in input_action_map.actions {
		delete(entry.bindings)
	}
	delete(input_action_map.actions)
}

input_bind :: proc(
	input_action_map: ^Input_Action_Map($Action),
	action: Action,
	binding: Input_Binding,
) {
	entry := _input_action_find(input_action_map, action)
	if entry == nil {
		new_entry := Input_Action_Bindings(Action) {
			action = action,
		}
		new_entry.bindings = make([dynamic]Input_Binding, 0, 4, input_action_map.allocator)
		append(&new_entry.bindings, binding)
		append(&input_action_map.actions, new_entry)
		return
	}
	append(&entry.bindings, binding)
}

input_unbind :: proc(
	input_action_map: ^Input_Action_Map($Action),
	action: Action,
	binding: Input_Binding,
) -> bool {
	entry := _input_action_find(input_action_map, action)
	if entry == nil {
		return false
	}

	for existing, index in entry.bindings {
		if existing == binding {
			ordered_remove(&entry.bindings, index)
			return true
		}
	}
	return false
}

input_clear_bindings :: proc(input_action_map: ^Input_Action_Map($Action), action: Action) {
	entry := _input_action_find(input_action_map, action)
	if entry != nil {
		clear(&entry.bindings)
	}
}

input_get_bindings :: proc(
	input_action_map: Input_Action_Map($Action),
	action: Action,
) -> []Input_Binding {
	for entry in input_action_map.actions {
		if entry.action == action {
			return entry.bindings[:]
		}
	}
	return nil
}

input_action_has_conflict :: proc(
	input_action_map: ^Input_Action_Map($Action),
	action: Action,
	binding: Input_Binding,
) -> (
	other_action: Action,
	found: bool,
) {
	for entry in input_action_map.actions {
		if entry.action == action {
			continue
		}
		for existing in entry.bindings {
			if input_bindings_conflict(binding, existing) {
				return entry.action, true
			}
		}
	}
	return {}, false
}

input_action_is_held :: proc(
	input_action_map: Input_Action_Map($Action),
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	action: Action,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}

	for entry in input_action_map.actions {
		if entry.action != action {
			continue
		}

		for binding in entry.bindings {
			#partial switch source in binding {
			case Input_Keyboard_Binding:
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   keyboard_key_is_held(input_manager, input_layer, source.key) {
					return true
				}
			case Input_Mouse_Binding:
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   mouse_button_is_held(input_manager, input_layer, source.button) {
					return true
				}
			case Input_Gamepad_Button_Binding:
				if gamepad_button_is_held(
					input_manager,
					input_layer,
					source.gamepad,
					source.button,
				) {
					return true
				}
			case Input_Gamepad_Axis_Binding:
				if gamepad_get_axis(
					   input_manager,
					   input_layer,
					   source.gamepad,
					   source.axis,
					   input_action_map.deadzone,
				   ) !=
				   0 {
					return true
				}
			}
		}
	}
	return false
}

input_action_went_down :: proc(
	input_action_map: Input_Action_Map($Action),
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	action: Action,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}

	for entry in input_action_map.actions {
		if entry.action != action {
			continue
		}

		for binding in entry.bindings {
			#partial switch source in binding {
			case Input_Keyboard_Binding:
				if !input_has_peripheral_event_to_process(input_manager^, .Keyboard) {
					continue
				}
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   keyboard_key_went_down(input_manager, input_layer, source.key) {
					return true
				}
			case Input_Mouse_Binding:
				if !input_has_peripheral_event_to_process(input_manager^, .Mouse) {
					continue
				}
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   mouse_button_went_down(input_manager, input_layer, source.button) {
					return true
				}
			case Input_Gamepad_Button_Binding:
				if !input_has_peripheral_event_to_process(input_manager^, .Gamepad) {
					continue
				}
				if gamepad_button_went_down(
					input_manager,
					input_layer,
					source.gamepad,
					source.button,
				) {
					return true
				}
			case Input_Gamepad_Axis_Binding:
			}
		}
	}
	return false
}

input_action_went_up :: proc(
	input_action_map: Input_Action_Map($Action),
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	action: Action,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}

	for entry in input_action_map.actions {
		if entry.action != action {
			continue
		}

		for binding in entry.bindings {
			#partial switch source in binding {
			case Input_Keyboard_Binding:
				if !input_has_peripheral_event_to_process(input_manager^, .Keyboard) {
					continue
				}
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   keyboard_key_went_up(input_manager, input_layer, source.key) {
					return true
				}
			case Input_Mouse_Binding:
				if !input_has_peripheral_event_to_process(input_manager^, .Mouse) {
					continue
				}
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   mouse_button_went_up(input_manager, input_layer, source.button) {
					return true
				}
			case Input_Gamepad_Button_Binding:
				if !input_has_peripheral_event_to_process(input_manager^, .Gamepad) {
					continue
				}
				if gamepad_button_went_up(
					input_manager,
					input_layer,
					source.gamepad,
					source.button,
				) {
					return true
				}
			case Input_Gamepad_Axis_Binding:
			}
		}
	}
	return false
}

input_action_axis :: proc(
	input_action_map: Input_Action_Map($Action),
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	action: Action,
) -> f32 {
	if !input_is_layer_active(input_manager^, input_layer) {
		return 0
	}

	axis_value: f32 = 0
	for entry in input_action_map.actions {
		if entry.action != action {
			continue
		}

		for binding in entry.bindings {
			#partial switch source in binding {
			case Input_Keyboard_Binding:
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   keyboard_key_is_held(input_manager, input_layer, source.key) {
					axis_value = _input_max_magnitude(axis_value, source.direction)
				}
			case Input_Mouse_Binding:
				if _input_modifiers_satisfied(
					   keyboard_get_held_modifiers(),
					   source.required_modifiers,
				   ) &&
				   mouse_button_is_held(input_manager, input_layer, source.button) {
					axis_value = _input_max_magnitude(axis_value, source.direction)
				}
			case Input_Gamepad_Button_Binding:
				if gamepad_button_is_held(
					input_manager,
					input_layer,
					source.gamepad,
					source.button,
				) {
					axis_value = _input_max_magnitude(axis_value, 1)
				}
			case Input_Gamepad_Axis_Binding:
				value := gamepad_get_axis(
					input_manager,
					input_layer,
					source.gamepad,
					source.axis,
					input_action_map.deadzone,
				)
				axis_value = _input_max_magnitude(axis_value, value * source.direction)
			}
		}
	}
	return axis_value
}

Input_Camera_Action :: enum {
	Move_X,
	Move_Y,
	Rotate,
	Zoom_In,
	Zoom_Out,
	Reset,
}

input_camera_map_init :: proc(
	camera_action_map: ^Input_Action_Map(Input_Camera_Action),
	allocator := context.allocator,
) {
	input_map_init(camera_action_map, allocator = allocator)
	input_camera_map_bind_defaults(camera_action_map)
}

input_camera_map_bind_defaults :: proc(camera_action_map: ^Input_Action_Map(Input_Camera_Action)) {
	input_bind(camera_action_map, Input_Camera_Action.Move_X, input_keyboard_binding(.D))
	input_bind(camera_action_map, Input_Camera_Action.Move_X, input_keyboard_binding(.Right))
	input_bind(
		camera_action_map,
		Input_Camera_Action.Move_X,
		input_keyboard_binding(.A, direction = -1),
	)
	input_bind(
		camera_action_map,
		Input_Camera_Action.Move_X,
		input_keyboard_binding(.Left, direction = -1),
	)
	input_bind(
		camera_action_map,
		Input_Camera_Action.Move_X,
		input_gamepad_axis_binding(0, .Left_Stick_X),
	)

	input_bind(camera_action_map, Input_Camera_Action.Move_Y, input_keyboard_binding(.S))
	input_bind(camera_action_map, Input_Camera_Action.Move_Y, input_keyboard_binding(.Down))
	input_bind(
		camera_action_map,
		Input_Camera_Action.Move_Y,
		input_keyboard_binding(.W, direction = -1),
	)
	input_bind(
		camera_action_map,
		Input_Camera_Action.Move_Y,
		input_keyboard_binding(.Up, direction = -1),
	)
	input_bind(
		camera_action_map,
		Input_Camera_Action.Move_Y,
		input_gamepad_axis_binding(0, .Left_Stick_Y),
	)

	input_bind(camera_action_map, Input_Camera_Action.Rotate, input_keyboard_binding(.Z))
	input_bind(
		camera_action_map,
		Input_Camera_Action.Rotate,
		input_keyboard_binding(.X, direction = -1),
	)
	input_bind(
		camera_action_map,
		Input_Camera_Action.Rotate,
		input_gamepad_axis_binding(0, .Right_Stick_X, direction = -1),
	)

	input_bind(camera_action_map, Input_Camera_Action.Zoom_In, input_keyboard_binding(.NP_Add))
	input_bind(camera_action_map, Input_Camera_Action.Zoom_In, input_keyboard_binding(.Equal))
	input_bind(
		camera_action_map,
		Input_Camera_Action.Zoom_In,
		input_gamepad_button_binding(0, .Right_Shoulder),
	)

	input_bind(
		camera_action_map,
		Input_Camera_Action.Zoom_Out,
		input_keyboard_binding(.NP_Subtract),
	)
	input_bind(camera_action_map, Input_Camera_Action.Zoom_Out, input_keyboard_binding(.Minus))
	input_bind(
		camera_action_map,
		Input_Camera_Action.Zoom_Out,
		input_gamepad_button_binding(0, .Left_Shoulder),
	)

	input_bind(camera_action_map, Input_Camera_Action.Reset, input_keyboard_binding(.R))
	input_bind(
		camera_action_map,
		Input_Camera_Action.Reset,
		input_gamepad_button_binding(0, .Middle_Face_Left),
	)
}

@(private)
_input_action_find :: proc(
	input_action_map: ^Input_Action_Map($Action),
	action: Action,
) -> ^Input_Action_Bindings(Action) {
	for &entry in input_action_map.actions {
		if entry.action == action {
			return &entry
		}
	}
	return nil
}

@(private)
_input_modifiers_satisfied :: proc(
	held: bit_set[Keyboard_Modifier],
	required: bit_set[Keyboard_Modifier],
) -> bool {
	return (held & required) == required
}

@(private)
_input_modifiers_conflict :: proc(
	modifiers_a: bit_set[Keyboard_Modifier],
	modifiers_b: bit_set[Keyboard_Modifier],
) -> bool {
	shared := modifiers_a & modifiers_b
	return shared == modifiers_a || shared == modifiers_b
}

@(private)
_input_key_is_modifier :: proc(key: Keyboard_Key) -> bool {
	#partial switch key {
	case .Left_Shift,
	     .Left_Control,
	     .Left_Alt,
	     .Left_Super,
	     .Right_Shift,
	     .Right_Control,
	     .Right_Alt,
	     .Right_Super:
		return true
	}
	return false
}

@(private)
_input_max_magnitude :: proc(a: f32, b: f32) -> f32 {
	if math.abs(a) >= math.abs(b) {
		return a
	}
	return b
}
