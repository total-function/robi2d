package engine

Input_Layer :: enum {
	Cinamatic,
	UI,
	Dialog,
	Gameplay,
	Global,
}

Input_Manager :: struct {
	input_layer_block_set: bit_set[Input_Layer],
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
