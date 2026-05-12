package engine

UI_State :: struct {
	hovered_widget_id:    string,
	clicked_widget_id:    string,
	focused_widget_id:    string,
	deffered_widget_id:   string,
	deffered_widget_proc: string, //TODO: this needs to be a widget proc reference
	widget_id_stack:      []string,
}
