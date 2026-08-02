package engine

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
	input_layer_block_set:        bit_set[Input_Layer],
	peripheral_events_to_process: bit_set[Input_Peripheral_Event],
}

input_manager_begin :: proc {
	input_manager_begin_default,
	input_manager_begin_from_events,
}

input_manager_begin_default :: proc(input_manager: ^Input_Manager) {
	input_manager_begin_from_events(input_manager, event_get_events())
}

input_manager_begin_from_events :: proc(input_manager: ^Input_Manager, events: []Event) {
	input_manager.events = events
	input_manager.peripheral_events_to_process = {}

	for event in events {
		#partial switch _ in event {
		case Event_Key_Went_Down, Event_Key_Went_Up:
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

input_manager_block_layers :: proc(
	input_manager: ^Input_Manager,
	input_layers: bit_set[Input_Layer],
) {
	input_manager.input_layer_block_set += input_layers
}

input_manager_unblock_layers :: proc(
	input_manager: ^Input_Manager,
	input_layers: bit_set[Input_Layer],
) {
	input_manager.input_layer_block_set -= input_layers
}

input_manager_block_other_layers :: proc(input_manager: ^Input_Manager, input_layer: Input_Layer) {
	input_manager.input_layer_block_set = ~{input_layer}
}

input_manager_clear_layer_blocks :: proc(input_manager: ^Input_Manager) {
	input_manager.input_layer_block_set = {}
}

input_manager_is_layer_active :: proc(
	input_manager: Input_Manager,
	input_layer: Input_Layer,
) -> bool {
	return !(input_layer in input_manager.input_layer_block_set)
}

input_manager_consume_peripheral_event :: proc(
	input_manager: ^Input_Manager,
	input_peripheral_event: Input_Peripheral_Event,
) {
	input_manager.peripheral_events_to_process -= {input_peripheral_event}
}

input_manager_has_peripheral_event_to_process :: proc(
	input_manager: Input_Manager,
	input_peripheral_event: Input_Peripheral_Event,
) -> bool {
	return input_peripheral_event in input_manager.peripheral_events_to_process
}
