package engine

UI_Layout_Style :: enum {
	Primitive,
	Texture,
	Nine_Slice,
}

UI_Layout_Mode :: enum {
	Row,
	Collumn,
	Container,
}

UI_Layout_Cursor :: struct {
	anchor:                     [2]int,
	container_width:            int,
	container_height:           int,
	remaining_container_width:  int,
	remaining_container_heigth: int,
	style:                      UI_Layout_Style,
	mode:                       UI_Layout_Mode,
}

ui_layout_container :: proc(ui_layout_cursor: ^UI_Layout_Cursor, ui_state: ^UI_State) {}

ui_layout_deferred_container :: proc(ui_layout_cursor: ^UI_Layout_Cursor, ui_state: ^UI_State) {}

ui_layout_row :: proc(ui_layout_cursor: ^UI_Layout_Cursor, ui_state: ^UI_State) {}

ui_layout_collumn :: proc(ui_layout_cursor: ^UI_Layout_Cursor, ui_state: ^UI_State) {}

//margin :: proc(ui_layout_cursor: ^UI_Layout_Cursor, ui_state: ^UI_State) {} // TODO: Do we even need this?

padding :: proc(ui_layout_cursor: ^UI_Layout_Cursor, ui_state: ^UI_State) {}
