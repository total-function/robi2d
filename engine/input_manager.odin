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
	// TODO: Do the mapping from Event to Input_Layer
	// event_get_events()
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
