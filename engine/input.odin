package engine

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:reflect"
import "core:strconv"
import "core:strings"

// An input context. A blocked layer ignores its input.
//
// `Custom_1` to `Custom_4` are free slots. Call `input_layer_add` to claim one.
// The engine never claims a custom slot on its own.
Input_Layer :: enum {
	Cinematic,
	UI,
	Dialog,
	Gameplay,
	Global,
	Custom_1,
	Custom_2,
	Custom_3,
	Custom_4,
}

// INPUT_CUSTOM_LAYER_COUNT is the number of custom input layer slots.
INPUT_CUSTOM_LAYER_COUNT :: 4

// INPUT_CUSTOM_LAYER_NAME_MAX is the longest custom layer name that
// `input_layer_add` stores. A longer name is rejected.
INPUT_CUSTOM_LAYER_NAME_MAX :: 32

// A device that produced input events in the current frame.
Input_Peripheral_Event :: enum {
	Mouse,
	Keyboard,
	Gamepad,
}

// The per-frame input state. A zero value is ready to use.
//
// Call `input_begin` once per frame before you read input.
Input_Manager :: struct {
	// Event list for this frame.
	events:                       []Event,
	// Modifiers held when `input_begin` ran.
	held_modifiers:               bit_set[Keyboard_Modifier],
	// Layers that ignore input.
	input_layer_block_set:        bit_set[Input_Layer],
	// Peripherals with an unread event this frame.
	peripheral_events_to_process: bit_set[Input_Peripheral_Event],
	// Scripted keyboard keys held down. See `input_script_apply`.
	scripted_keys_held:           Keyboard_Key_Set,
	// Scripted keyboard keys that went down this frame.
	scripted_keys_pressed:        Keyboard_Key_Set,
	// Scripted keyboard keys that went up this frame.
	scripted_keys_released:       Keyboard_Key_Set,
	// True while `input_script_apply` overrides the keyboard.
	scripted_input_active:        bool,
	// Names of the claimed custom layers. Slot 0 is `Custom_1`.
	custom_layer_names:           [INPUT_CUSTOM_LAYER_COUNT][INPUT_CUSTOM_LAYER_NAME_MAX]u8,
	// Length of each stored custom layer name, in bytes.
	custom_layer_name_lengths:    [INPUT_CUSTOM_LAYER_COUNT]int,
	// Which custom slots `input_layer_add` handed out.
	custom_layer_used:            [INPUT_CUSTOM_LAYER_COUNT]bool,
}

// Starts a frame. It copies the held modifiers and the open event list into the
// manager, then notes which peripherals have events.
//
// Call it once per frame before you read input.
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
	if gamepad_has_events() {
		input_manager.peripheral_events_to_process += {Input_Peripheral_Event.Gamepad}
	}
}

// Blocks the given layers. Input reads for a blocked layer return false or 0.
// Blocks add to the existing set, so two calls block both sets.
input_block_layers :: proc(input_manager: ^Input_Manager, input_layers: bit_set[Input_Layer]) {
	input_manager.input_layer_block_set += input_layers
}

// Unblocks the given layers. Other layers keep their current state.
input_unblock_layers :: proc(input_manager: ^Input_Manager, input_layers: bit_set[Input_Layer]) {
	input_manager.input_layer_block_set -= input_layers
}

// Blocks every layer except `input_layer`. It replaces the current block set.
input_block_other_layers :: proc(input_manager: ^Input_Manager, input_layer: Input_Layer) {
	input_manager.input_layer_block_set = ~{input_layer}
}

// Unblocks every layer.
input_clear_layer_blocks :: proc(input_manager: ^Input_Manager) {
	input_manager.input_layer_block_set = {}
}

// Returns true when `input_layer` is not blocked.
input_is_layer_active :: proc(input_manager: Input_Manager, input_layer: Input_Layer) -> bool {
	return !(input_layer in input_manager.input_layer_block_set)
}

// input_layer_add claims one free custom layer slot and stores `name`. It
// returns the layer and true. It returns false when all four custom slots are
// taken or when the name is longer than `INPUT_CUSTOM_LAYER_NAME_MAX`.
//
// The name is copied into the manager, so the caller's string can be freed. A
// zero `Input_Manager` has every custom slot free. The engine never claims a
// custom slot on its own.
input_layer_add :: proc(
	input_manager: ^Input_Manager,
	name: string,
) -> (
	layer: Input_Layer,
	added: bool,
) {
	if len(name) > INPUT_CUSTOM_LAYER_NAME_MAX {
		return {}, false
	}

	for slot in 0 ..< INPUT_CUSTOM_LAYER_COUNT {
		if input_manager.custom_layer_used[slot] {
			continue
		}
		input_manager.custom_layer_used[slot] = true
		input_manager.custom_layer_name_lengths[slot] = len(name)
		copy(input_manager.custom_layer_names[slot][:], name)
		return Input_Layer(int(Input_Layer.Custom_1) + slot), true
	}
	return {}, false
}

// input_layer_name returns the name of one layer. A built-in layer uses its enum
// name, for example `Gameplay`. A claimed custom layer returns the name passed to
// `input_layer_add`. It returns false for a custom slot that is still free. The
// returned string points into the manager, so do not store it past the manager's
// lifetime.
input_layer_name :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
) -> (
	name: string,
	found: bool,
) {
	if int(input_layer) < int(Input_Layer.Custom_1) {
		return reflect.enum_name_from_value(input_layer)
	}

	slot := int(input_layer) - int(Input_Layer.Custom_1)
	if slot < 0 || slot >= INPUT_CUSTOM_LAYER_COUNT {
		return "", false
	}
	if !input_manager.custom_layer_used[slot] {
		return "", false
	}

	length := input_manager.custom_layer_name_lengths[slot]
	return string(input_manager.custom_layer_names[slot][:length]), true
}

// Marks a peripheral as handled for this frame. Event reads for that peripheral
// then return false until the next frame. Held checks still work.
input_consume_peripheral_event :: proc(
	input_manager: ^Input_Manager,
	input_peripheral_event: Input_Peripheral_Event,
) {
	input_manager.peripheral_events_to_process -= {input_peripheral_event}
}

// Returns true when the peripheral has an event that no caller consumed yet.
input_has_peripheral_event_to_process :: proc(
	input_manager: Input_Manager,
	input_peripheral_event: Input_Peripheral_Event,
) -> bool {
	return input_peripheral_event in input_manager.peripheral_events_to_process
}

// input_gamepad_connected reports whether one gamepad slot is connected. It
// uses the installed Gamepad_Backend, or karl2d when there is none.
input_gamepad_connected :: proc(gamepad: Gamepad_Index) -> bool {
	return gamepad_is_active(gamepad)
}

// input_gamepad_count returns how many gamepad slots are connected.
input_gamepad_count :: proc() -> int {
	count := 0
	for gamepad in 0 ..< GAMEPAD_MAX_COUNT {
		if gamepad_is_active(gamepad) {
			count += 1
		}
	}
	return count
}

// A keyboard key binding. The key can require modifiers and can give an axis
// direction.
Input_Keyboard_Binding :: struct {
	key:                Keyboard_Key,
	// Every listed modifier must be held for the binding to match.
	required_modifiers: bit_set[Keyboard_Modifier],
	// Scales the value that `input_action_axis` returns. Use 1 or -1.
	direction:          f32,
}

// A mouse button binding. The button can require keyboard modifiers and can give
// an axis direction.
Input_Mouse_Binding :: struct {
	button:             Mouse_Button,
	// Every listed modifier must be held for the binding to match.
	required_modifiers: bit_set[Keyboard_Modifier],
	// Scales the value that `input_action_axis` returns. Use 1 or -1.
	direction:          f32,
}

// A gamepad button on one gamepad.
Input_Gamepad_Button_Binding :: struct {
	gamepad: Gamepad_Index,
	button:  Gamepad_Button,
}

// A gamepad axis on one gamepad, read in one direction.
Input_Gamepad_Axis_Binding :: struct {
	gamepad:   Gamepad_Index,
	axis:      Gamepad_Axis,
	// Multiplies the axis value. Use 1 or -1.
	direction: f32,
}

// INPUT_CHORD_MAX_KEYS is the largest number of keys in one chord. The fixed
// array keeps a chord copyable and free of allocations.
INPUT_CHORD_MAX_KEYS :: 4

// A chord binding. Every key must be held for the binding to match.
//
// Create it with `input_chord_binding`. `key_count` is the number of used keys.
Input_Chord_Binding :: struct {
	keys:      [INPUT_CHORD_MAX_KEYS]Keyboard_Key,
	key_count: int,
}

// One input source. The union holds exactly one binding kind.
Input_Binding :: union {
	Input_Keyboard_Binding,
	Input_Mouse_Binding,
	Input_Gamepad_Button_Binding,
	Input_Gamepad_Axis_Binding,
	Input_Chord_Binding,
}

// Creates a keyboard binding. `required_modifiers` must all be held.
// `direction` is the axis value, usually 1 or -1.
input_keyboard_binding :: proc(
	key: Keyboard_Key,
	required_modifiers: bit_set[Keyboard_Modifier] = {},
	direction: f32 = 1,
) -> Input_Binding {
	return Input_Keyboard_Binding{key, required_modifiers, direction}
}

// Creates a mouse button binding. `required_modifiers` must all be held.
// `direction` is the axis value, usually 1 or -1.
input_mouse_binding :: proc(
	button: Mouse_Button,
	required_modifiers: bit_set[Keyboard_Modifier] = {},
	direction: f32 = 1,
) -> Input_Binding {
	return Input_Mouse_Binding{button, required_modifiers, direction}
}

// Creates a gamepad button binding for one gamepad.
input_gamepad_button_binding :: proc(
	gamepad: Gamepad_Index,
	button: Gamepad_Button,
) -> Input_Binding {
	return Input_Gamepad_Button_Binding{gamepad, button}
}

// Creates a gamepad axis binding. `direction` picks the sign: 1 or -1.
input_gamepad_axis_binding :: proc(
	gamepad: Gamepad_Index,
	axis: Gamepad_Axis,
	direction: f32 = 1,
) -> Input_Binding {
	return Input_Gamepad_Axis_Binding{gamepad, axis, direction}
}

// Creates a chord binding from `keys`. The engine copies the keys, so the caller
// keeps the slice. It returns ok = false for an empty list or more than
// `INPUT_CHORD_MAX_KEYS` keys.
//
// Example:
//
//	input_chord_binding([]Keyboard_Key{.Left_Control, .S})
input_chord_binding :: proc(keys: []Keyboard_Key) -> (binding: Input_Binding, ok: bool) {
	if len(keys) == 0 || len(keys) > INPUT_CHORD_MAX_KEYS {
		return {}, false
	}

	chord := Input_Chord_Binding {
		key_count = len(keys),
	}
	copy(chord.keys[:], keys)
	return chord, true
}

// Returns true when two bindings can fire from the same input.
//
// Keyboard and mouse bindings conflict when the key or button matches and one
// modifier set contains the other. Axis bindings also need the same gamepad,
// axis, and sign. Chords conflict when they hold the same key set, whatever the
// order. A chord and a single keyboard or mouse binding do not conflict, so a
// chord can reuse a key that another action binds alone. Bindings of different
// kinds never conflict.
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
	case Input_Chord_Binding:
		source_b, ok := binding_b.(Input_Chord_Binding)
		if !ok {
			return false
		}
		return _input_chords_match(source_a, source_b)
	}
	return false
}

// Options for `input_capture_binding`.
Input_Capture_Options :: struct {
	// Axis values below this magnitude do not count as input.
	deadzone:             f32,
	// When true, the capture can return a gamepad axis.
	capture_gamepad_axes: bool,
}

// Returns the first key down, mouse button down, or gamepad button down event as
// a binding. Modifier keys and `None` keys are skipped.
//
// Keyboard and mouse bindings store the modifiers held at capture time. If no
// event matched and `options.capture_gamepad_axes` is true, it returns the
// strongest gamepad axis above the deadzone. Axis capture reads the `Global`
// layer.
//
// Returns `captured = false` when nothing was found. A capture marks its
// peripheral as handled.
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

	if _gamepad_backend.capture_button != nil {
		gamepad, button, found := _gamepad_backend.capture_button()
		if found {
			input_consume_peripheral_event(input_manager, .Gamepad)
			return Input_Gamepad_Button_Binding{gamepad = gamepad, button = button}, true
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

// The bindings for one action.
Input_Action_Bindings :: struct($Action: typeid) {
	action:   Action,
	bindings: [dynamic]Input_Binding,
}

// Maps actions of type `Action` to their bindings.
//
// Set it up with `input_map_init` and free it with `input_map_destroy`.
Input_Action_Map :: struct($Action: typeid) {
	actions:   [dynamic]Input_Action_Bindings(Action),
	// Axis values below this magnitude read as 0.
	deadzone:  f32,
	// Owns the action list and every binding list.
	allocator: runtime.Allocator,
}

// Sets up an empty action map. It stores the axis deadzone and the allocator.
// Call `input_map_destroy` when you are done.
input_map_init :: proc(
	input_action_map: ^Input_Action_Map($Action),
	deadzone: f32 = GAMEPAD_DEFAULT_DEADZONE,
	allocator := context.allocator,
) {
	input_action_map.actions = make([dynamic]Input_Action_Bindings(Action), 0, 8, allocator)
	input_action_map.deadzone = deadzone
	input_action_map.allocator = allocator
}

// Frees every binding list and the action list.
input_map_destroy :: proc(input_action_map: ^Input_Action_Map($Action)) {
	for &entry in input_action_map.actions {
		delete(entry.bindings)
	}
	delete(input_action_map.actions)
}

// Exchanges the contents of two action maps. A game can prebuild two maps and
// swap them at run time instead of rebinding. The caller keeps ownership of both
// maps and must destroy both as usual.
//
// Both maps must use compatible allocators and outlive the bindings they hold.
// The swap moves the allocator field too, so each map keeps the allocator that
// built its lists.
input_map_swap :: proc(map_a, map_b: ^Input_Action_Map($Action)) {
	previous := map_a^
	map_a^ = map_b^
	map_b^ = previous
}

// Adds a binding to an action and creates the action entry when it is missing.
// The map owns the binding list, so do not free it yourself.
//
// Example:
//
//	input_bind(&action_map, Game_Action.Fire, input_keyboard_binding(.Space))
//
// See docs/recipes/input_action.md for the map and the read call.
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

// Removes one binding that equals `binding` from the action. Returns true when a
// binding was removed. Returns false when the action or binding is missing.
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

// Removes every binding from an action and keeps the action entry.
// Does nothing when the action is missing.
input_clear_bindings :: proc(input_action_map: ^Input_Action_Map($Action), action: Action) {
	entry := _input_action_find(input_action_map, action)
	if entry != nil {
		clear(&entry.bindings)
	}
}

// Returns the bindings for an action, or nil when the action is missing.
// The slice points into the map. A later bind or unbind can move or free it.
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

// Checks whether `binding` conflicts with a binding of another action.
// It skips `action` itself. Returns the other action and true on a match.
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

// Writes `+Control+Shift` and so on into the builder. The modifier order is
// fixed, so the encoded text is stable.
@(private)
_input_write_modifiers :: proc(
	builder: ^strings.Builder,
	modifiers: bit_set[Keyboard_Modifier],
) -> bool {
	for modifier in ([4]Keyboard_Modifier{.Control, .Alt, .Shift, .Super}) {
		if modifier not_in modifiers {
			continue
		}
		modifier_name, modifier_ok := reflect.enum_name_from_value(modifier)
		if !modifier_ok {
			return false
		}
		strings.write_byte(builder, '+')
		strings.write_string(builder, modifier_name)
	}
	return true
}

// Splits an optional `:-1` direction suffix from the binding body. A missing
// suffix means direction 1. A zero direction is rejected.
@(private)
_input_split_direction :: proc(text: string) -> (body: string, direction: int, ok: bool) {
	body = text
	direction = 1
	if colon := strings.last_index(text, ":"); colon >= 0 {
		parsed, parsed_ok := strconv.parse_int(text[colon + 1:])
		if !parsed_ok || parsed == 0 {
			return text, 1, false
		}
		direction = parsed < 0 ? -1 : 1
		body = text[:colon]
	}
	return body, direction, true
}

// Splits `Space+Control` into the name and the modifier text.
@(private)
_input_split_modifiers :: proc(text: string) -> (name, modifier_text: string) {
	name = text
	if plus := strings.index(text, "+"); plus >= 0 {
		name = text[:plus]
		modifier_text = text[plus + 1:]
	}
	return name, modifier_text
}

@(private)
_input_parse_modifiers :: proc(text: string) -> (modifiers: bit_set[Keyboard_Modifier], ok: bool) {
	modifier_list := text
	for modifier_name in strings.split_iterator(&modifier_list, "+") {
		modifier, modifier_ok := reflect.enum_from_name(Keyboard_Modifier, modifier_name)
		if !modifier_ok {
			return {}, false
		}
		modifiers += {modifier}
	}
	return modifiers, true
}

// Encodes a binding as text, for example `keyboard:Space+Control`,
// `mouse:Right`, `gamepad_button:1:Right_Face_Down`,
// `gamepad_axis:0:Left_Stick_X:-1`, or `chord:Left_Control+S`.
//
// A keyboard or mouse binding adds `:-1` when its direction is negative, and a
// mouse binding adds its required modifiers after a `+`. A chord lists its keys
// in the stored order, separated by `+`.
//
// Returns false when the key, button, or axis has no enum name. The caller owns
// the returned string.
//
// See docs/recipes/save_file.md for the demo's plain file save pattern.
input_binding_to_string :: proc(
	binding: Input_Binding,
	allocator := context.allocator,
) -> (
	text: string,
	ok: bool,
) {
	#partial switch source in binding {
	case Input_Keyboard_Binding:
		key_name, key_ok := reflect.enum_name_from_value(source.key)
		if !key_ok {
			return "", false
		}
		modifier_builder := strings.builder_make(allocator)
		defer strings.builder_destroy(&modifier_builder)
		if !_input_write_modifiers(&modifier_builder, source.required_modifiers) {
			return "", false
		}
		direction_suffix := source.direction < 0 ? ":-1" : ""
		return fmt.aprintf(
				"keyboard:%s%s%s",
				key_name,
				strings.to_string(modifier_builder),
				direction_suffix,
				allocator = allocator,
			),
			true
	case Input_Mouse_Binding:
		button_name, button_ok := reflect.enum_name_from_value(source.button)
		if !button_ok {
			return "", false
		}
		modifier_builder := strings.builder_make(allocator)
		defer strings.builder_destroy(&modifier_builder)
		if !_input_write_modifiers(&modifier_builder, source.required_modifiers) {
			return "", false
		}
		direction_suffix := source.direction < 0 ? ":-1" : ""
		return fmt.aprintf(
				"mouse:%s%s%s",
				button_name,
				strings.to_string(modifier_builder),
				direction_suffix,
				allocator = allocator,
			),
			true
	case Input_Gamepad_Button_Binding:
		button_name, button_ok := reflect.enum_name_from_value(source.button)
		if !button_ok {
			return "", false
		}
		return fmt.aprintf(
				"gamepad_button:%d:%s",
				source.gamepad,
				button_name,
				allocator = allocator,
			),
			true
	case Input_Gamepad_Axis_Binding:
		axis_name, axis_ok := reflect.enum_name_from_value(source.axis)
		if !axis_ok {
			return "", false
		}
		direction := 1
		if source.direction < 0 {
			direction = -1
		}
		return fmt.aprintf(
				"gamepad_axis:%d:%s:%d",
				source.gamepad,
				axis_name,
				direction,
				allocator = allocator,
			),
			true
	case Input_Chord_Binding:
		key_count := _input_chord_key_count(source)
		if key_count == 0 {
			return "", false
		}
		chord_builder := strings.builder_make(allocator)
		defer strings.builder_destroy(&chord_builder)
		strings.write_string(&chord_builder, "chord:")
		for index in 0 ..< key_count {
			key := source.keys[index]
			key_name, key_ok := reflect.enum_name_from_value(key)
			if !key_ok {
				return "", false
			}
			if index > 0 {
				strings.write_byte(&chord_builder, '+')
			}
			strings.write_string(&chord_builder, key_name)
		}
		return fmt.aprintf("%s", strings.to_string(chord_builder), allocator = allocator), true
	}
	return "", false
}

// Parses text written by `input_binding_to_string`. Returns false on an unknown
// prefix, an unknown enum name, an empty chord, or a chord with more than
// `INPUT_CHORD_MAX_KEYS` keys. A zero axis direction is also rejected. Text
// without a direction suffix parses as direction 1, so older binding files still
// load.
input_binding_from_string :: proc(text: string) -> (binding: Input_Binding, ok: bool) {
	if strings.has_prefix(text, "keyboard:") {
		body, direction, direction_ok := _input_split_direction(text[len("keyboard:"):])
		if !direction_ok {
			return {}, false
		}
		key_text, modifier_text := _input_split_modifiers(body)
		key, key_ok := reflect.enum_from_name(Keyboard_Key, key_text)
		if !key_ok {
			return {}, false
		}
		modifiers, modifiers_ok := _input_parse_modifiers(modifier_text)
		if !modifiers_ok {
			return {}, false
		}
		return Input_Keyboard_Binding {
				key = key,
				required_modifiers = modifiers,
				direction = f32(direction),
			},
			true
	}

	if strings.has_prefix(text, "mouse:") {
		body, direction, direction_ok := _input_split_direction(text[len("mouse:"):])
		if !direction_ok {
			return {}, false
		}
		button_text, modifier_text := _input_split_modifiers(body)
		button, button_ok := reflect.enum_from_name(Mouse_Button, button_text)
		if !button_ok {
			return {}, false
		}
		modifiers, modifiers_ok := _input_parse_modifiers(modifier_text)
		if !modifiers_ok {
			return {}, false
		}
		return Input_Mouse_Binding {
				button = button,
				required_modifiers = modifiers,
				direction = f32(direction),
			},
			true
	}

	if strings.has_prefix(text, "gamepad_button:") {
		rest := text[len("gamepad_button:"):]
		separator := strings.index(rest, ":")
		if separator < 0 {
			return {}, false
		}
		gamepad, gamepad_ok := strconv.parse_int(rest[:separator])
		if !gamepad_ok {
			return {}, false
		}
		button, button_ok := reflect.enum_from_name(Gamepad_Button, rest[separator + 1:])
		if !button_ok {
			return {}, false
		}
		return Input_Gamepad_Button_Binding{gamepad = gamepad, button = button}, true
	}

	if strings.has_prefix(text, "gamepad_axis:") {
		rest := text[len("gamepad_axis:"):]
		first_separator := strings.index(rest, ":")
		if first_separator < 0 {
			return {}, false
		}
		second_separator := strings.index(rest[first_separator + 1:], ":")
		if second_separator < 0 {
			return {}, false
		}
		second_separator += first_separator + 1
		gamepad, gamepad_ok := strconv.parse_int(rest[:first_separator])
		if !gamepad_ok {
			return {}, false
		}
		axis, axis_ok := reflect.enum_from_name(
			Gamepad_Axis,
			rest[first_separator + 1:second_separator],
		)
		if !axis_ok {
			return {}, false
		}
		direction, direction_ok := strconv.parse_int(rest[second_separator + 1:])
		if !direction_ok || direction == 0 {
			return {}, false
		}
		return Input_Gamepad_Axis_Binding {
				gamepad = gamepad,
				axis = axis,
				direction = f32(direction),
			},
			true
	}

	if strings.has_prefix(text, "chord:") {
		rest := text[len("chord:"):]
		keys: [INPUT_CHORD_MAX_KEYS]Keyboard_Key
		key_count := 0
		key_text := rest
		for key_name in strings.split_iterator(&key_text, "+") {
			if key_count >= INPUT_CHORD_MAX_KEYS {
				return {}, false
			}
			key, key_ok := reflect.enum_from_name(Keyboard_Key, key_name)
			if !key_ok {
				return {}, false
			}
			keys[key_count] = key
			key_count += 1
		}
		if key_count == 0 {
			return {}, false
		}
		return Input_Chord_Binding{keys = keys, key_count = key_count}, true
	}

	return {}, false
}

// Returns true when any binding for the action is held. A keyboard or mouse
// binding also needs its modifiers. A chord binding needs every chord key held.
// A blocked layer returns false.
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
			case Input_Chord_Binding:
				if _input_chord_is_held(input_manager, input_layer, source) {
					return true
				}
			}
		}
	}
	return false
}

// Returns true when any binding for the action went down this frame.
// A blocked layer, a consumed peripheral, or no matching event returns false.
// A chord went down when every key is held and at least one key went down this
// frame, in any press order. Gamepad axis bindings are ignored because an axis
// has no down event.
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
			case Input_Chord_Binding:
				if _input_chord_went_down(input_manager, input_layer, source) {
					return true
				}
			}
		}
	}
	return false
}

// Returns true when any binding for the action went up this frame.
// A blocked layer, a consumed peripheral, or no matching event returns false.
// A chord went up when at least one chord key went up and every other chord key
// is still held. This fires once when the chord breaks, whatever the release
// order. Gamepad axis bindings are ignored because an axis has no up event.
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
			case Input_Chord_Binding:
				if _input_chord_went_up(input_manager, input_layer, source) {
					return true
				}
			}
		}
	}
	return false
}

// Returns the strongest value from the action's bindings, or 0 when none match.
// Keyboard and mouse bindings give `direction` and gamepad buttons give 1.
// Gamepad axes give the axis value times `direction` after the deadzone.
// A chord contributes 0 because it has no axis direction. Use `is_held` or
// `went_down` for a chord action. A blocked layer returns 0.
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
			case Input_Chord_Binding:
			}
		}
	}
	return axis_value
}

// A built-in camera action. `input_camera_map_init` binds default inputs for it.
Input_Camera_Action :: enum {
	Move_X,
	Move_Y,
	Rotate,
	Zoom_In,
	Zoom_Out,
	Reset,
}

// Sets up a camera action map with the default bindings and the default gamepad
// deadzone. Call `input_map_destroy` when done.
input_camera_map_init :: proc(
	camera_action_map: ^Input_Action_Map(Input_Camera_Action),
	allocator := context.allocator,
) {
	input_map_init(camera_action_map, allocator = allocator)
	input_camera_map_bind_defaults(camera_action_map)
}

// Adds the default camera bindings to the map. It does not clear existing
// bindings.
//
// Move: WASD, arrow keys, and the left stick. Rotate: Z, X, and the right stick
// X axis. Zoom in: plus, Equal, and the right shoulder. Zoom out: minus and the
// left shoulder. Reset: R and the middle face left button.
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
_input_chord_key_count :: proc(chord: Input_Chord_Binding) -> int {
	if chord.key_count <= 0 || chord.key_count > INPUT_CHORD_MAX_KEYS {
		return 0
	}
	return chord.key_count
}

@(private)
_input_chord_has_key :: proc(chord: Input_Chord_Binding, key: Keyboard_Key) -> bool {
	for index in 0 ..< _input_chord_key_count(chord) {
		chord_key := chord.keys[index]
		if chord_key == key {
			return true
		}
	}
	return false
}

// Two chords match when they hold the same key set. Key order and repeated keys
// do not change the set.
@(private)
_input_chords_match :: proc(chord_a, chord_b: Input_Chord_Binding) -> bool {
	count_a := _input_chord_key_count(chord_a)
	count_b := _input_chord_key_count(chord_b)
	if count_a == 0 || count_b == 0 {
		return false
	}

	for index in 0 ..< count_a {
		if !_input_chord_has_key(chord_b, chord_a.keys[index]) {
			return false
		}
	}
	for index in 0 ..< count_b {
		if !_input_chord_has_key(chord_a, chord_b.keys[index]) {
			return false
		}
	}
	return true
}

@(private)
_input_chord_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	chord: Input_Chord_Binding,
) -> bool {
	key_count := _input_chord_key_count(chord)
	if key_count == 0 {
		return false
	}

	for index in 0 ..< key_count {
		if !keyboard_key_is_held(input_manager, input_layer, chord.keys[index]) {
			return false
		}
	}
	return true
}

@(private)
_input_chord_went_down :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	chord: Input_Chord_Binding,
) -> bool {
	if !_input_chord_is_held(input_manager, input_layer, chord) {
		return false
	}

	for index in 0 ..< _input_chord_key_count(chord) {
		if keyboard_key_went_down(input_manager, input_layer, chord.keys[index]) {
			return true
		}
	}
	return false
}

@(private)
_input_chord_went_up :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	chord: Input_Chord_Binding,
) -> bool {
	if !input_has_peripheral_event_to_process(input_manager^, .Keyboard) {
		return false
	}

	key_went_up := false
	for index in 0 ..< _input_chord_key_count(chord) {
		key := chord.keys[index]
		if keyboard_key_went_up(input_manager, input_layer, key) {
			key_went_up = true
		} else if !keyboard_key_is_held(input_manager, input_layer, key) {
			// The chord was already broken before this frame.
			return false
		}
	}
	return key_went_up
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
