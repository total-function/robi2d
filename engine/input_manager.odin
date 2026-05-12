package engine

//TODO eneric type
Input_Layer :: enum {}

Input_Manager :: struct {
	input_layer_priority:      []Input_Layer,
	event_block_list:          []Event,
	layer_block_list:          []Input_Layer,
	layer_to_event_block_list: [Input_Layer]Event,
}

input_manager_init :: proc(input_manager: ^Input_Manager, input_layer_priority: []Input_Layer) {}

input_manager_destroy :: proc(input_manager: ^Input_Manager) {}

input_manager_block_events :: proc(input_manager: ^Input_Manager, events: []Event) {}

input_manager_block_layers :: proc(input_manager: ^Input_Manager, layers: []Input_Layer) {}

input_manager_block_layers_to_events :: proc(
	input_manager: ^Input_Manager,
	layers_to_events: [Input_Layer]Event,
) {}
