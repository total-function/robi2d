package engine

Input_Layer :: enum {
	Cinamatic,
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
	input_layer_block_set:        bit_set[Input_Layer],
	peripheral_events_to_process: bit_set[Input_Peripheral_Event],
}

input_manager_begin :: proc(input_manager: ^Input_Manager) {
	events := event_get_events()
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

input_manager_end :: proc(input_manager: ^Input_Manager) {
	logger_warnf(
		"input_manager_end unprocessed events: %v",
		input_manager.peripheral_events_to_process,
	)
	input_manager.peripheral_events_to_process = {}
}

input_manager_block_layers :: proc(
	input_manager: ^Input_Manager,
	input_layers: bit_set[Input_Layer],
) {
	input_manager.input_layer_block_set = input_layers
}

input_manager_block_other_layers :: proc(input_manager: ^Input_Manager, input_layer: Input_Layer) {
	input_manager.input_layer_block_set = ~{input_layer}
}

input_manager_clear_layer_blocks :: proc(input_manager: ^Input_Manager) {
	input_manager.input_layer_block_set = {}
}

input_manager_is_layer_blocked :: proc(
	input_manager: Input_Manager,
	input_layer: Input_Layer,
) -> bool {
	return input_layer in input_manager.input_layer_block_set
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
