#+build !js
package engine

import "base:runtime"

// Compile-only checks for the public UI API. `make test` builds this file, so a
// renamed or reshaped export fails the build before any test runs.

@(private)
UI_API_Test_Mode :: enum {
	Low,
	High,
}

// One field per exported type that is not fully described by a proc signature.
@(private)
_UI_API_Types :: struct {
	ctx:         UI_Context,
	style:       UI_Style,
	container:   UI_Container,
	layout:      UI_Layout,
	groupbox:    UI_Groupbox,
	toast:       UI_Toast,
	font_state:  UI_Font_State,
	pool_item:   UI_Pool_Item,
	input_state: UI_Input_State,
	command:     UI_Command,
	jump:        UI_Command_Jump,
	clip:        UI_Command_Clip,
	rect:        UI_Command_Rect,
	text:        UI_Command_Text,
	icon:        UI_Command_Icon,
	image:       UI_Command_Image,
	arc:         UI_Command_Arc,
	stack:       UI_Stack(UI_Pool_Item, 4),
	minimap:     UI_Minimap_Options,
	nav_item:    UI_Nav_Item,
}

@(private)
_ui_api_types: _UI_API_Types

// One field per exported proc. The field type is the exact signature.
@(private)
_UI_API_Procs :: struct {
	init:             proc(_: ^UI, _: Text_Font, _: f32, _: runtime.Allocator),
	destroy:          proc(_: ^UI),
	new:              proc(_: Text_Font, _: f32, _: runtime.Allocator) -> ^UI,
	free:             proc(_: ^UI, _: runtime.Allocator),
	screen_size:      proc() -> UI_Vec2,
	begin:            proc(_: ^UI, _: ^Input_Manager),
	end:              proc(_: ^UI),
	set_theme:        proc(_: ^UI, _: UI_Style),
	nav_focus:        proc(_: ^UI_Context, _: UI_Id),
	nav_clear:        proc(_: ^UI_Context),
	nav_is_active:    proc(_: ^UI_Context) -> bool,
	nav_back_pressed: proc(_: ^UI_Context) -> bool,
	push_font:        proc(_: ^UI_Context, _: UI_Font, _: f32),
	pop_font:         proc(_: ^UI_Context),
	set_clipboard:    proc(
		_: ^UI,
		_: proc(_: rawptr, _: string) -> bool,
		_: proc(_: rawptr) -> (string, bool),
		_: rawptr,
	),
	render:           proc(_: ^UI),
	layout_row:       proc(_: ^UI_Context, _: []i32, _: i32),
	layout_grid:      proc(_: ^UI_Context, _: i32, _: i32, _: i32),
	same_line:        proc(_: ^UI_Context, _: i32, _: i32),
	dummy:            proc(_: ^UI_Context, _: i32, _: i32),
	anchor_rect:      proc(_: UI_Vec2, _: UI_Vec2, _: UI_Anchor, _: i32) -> UI_Rect,
	text:             proc(_: ^UI_Context, _: string),
	label:            proc(_: ^UI_Context, _: string),
	button:           proc(
		_: ^UI_Context,
		_: string,
		_: UI_Icon,
		_: UI_Options,
		_: UI_Button_Trigger,
	) -> UI_Result_Set,
	checkbox:         proc(_: ^UI_Context, _: string, _: ^bool) -> UI_Result_Set,
	menuitem:         proc(_: ^UI_Context, _: string) -> UI_Result_Set,
	textbox:          proc(_: ^UI_Context, _: []u8, _: ^int, _: UI_Options) -> UI_Result_Set,
	slider:           proc(
		_: ^UI_Context,
		_: ^UI_Real,
		_: UI_Real,
		_: UI_Real,
		_: UI_Real,
		_: string,
		_: UI_Options,
	) -> UI_Result_Set,
	number:           proc(
		_: ^UI_Context,
		_: ^UI_Real,
		_: UI_Real,
		_: string,
		_: UI_Options,
	) -> UI_Result_Set,
	toggle:           proc(_: ^UI_Context, _: string, _: ^bool, _: UI_Options) -> UI_Result_Set,
	progressbar:      proc(_: ^UI_Context, _: f32, _: f32, _: string),
	separator:        proc(_: ^UI_Context),
	separator_text:   proc(_: ^UI_Context, _: string),
	begin_disabled:   proc(_: ^UI_Context),
	end_disabled:     proc(_: ^UI_Context),
	toast:            proc(_: ^UI_Context, _: string, _: UI_Icon, _: i32, _: UI_Rect, _: i32),
	spinner:          proc(_: ^UI_Context, _: string, _: i32),
	image:            proc(_: ^UI_Context, _: Texture, _: Rect, _: UI_Color),
	minimap:          proc(
		_: ^UI_Context,
		_: ^Minimap,
		_: Rect,
		_: UI_Minimap_Options,
	) -> (
		Vec2,
		bool,
	),
	listbox:          proc(_: ^UI_Context, _: []string, _: ^int, _: i32) -> UI_Result_Set,
	dropdown:         proc(_: ^UI_Context, _: []string, _: ^int, _: string),
	tab_bar:          proc(_: ^UI_Context, _: []string, _: ^int, _: []i32),
	tooltip:          proc(_: ^UI_Context, _: string, _: UI_Id),
	header:           proc(_: ^UI_Context, _: string, _: UI_Options) -> UI_Result_Set,
	modal:            proc(
		_: ^UI_Context,
		_: string,
		_: string,
		_: []string,
		_: UI_Rect,
		_: UI_Options,
	) -> int,
	open_popup:       proc(_: ^UI_Context, _: string),
	begin_groupbox:   proc(_: ^UI_Context, _: string),
	end_groupbox:     proc(_: ^UI_Context),
	begin_panel:      proc(_: ^UI_Context, _: string, _: UI_Options),
	end_panel:        proc(_: ^UI_Context),
}

@(private)
_ui_api_procs := _UI_API_Procs {
	init             = ui_init,
	destroy          = ui_destroy,
	screen_size      = ui_screen_size,
	begin            = ui_begin,
	end              = ui_end,
	set_theme        = ui_set_theme,
	nav_focus        = ui_nav_focus,
	nav_clear        = ui_nav_clear,
	nav_is_active    = ui_nav_is_active,
	nav_back_pressed = ui_nav_back_pressed,
	push_font        = ui_push_font,
	pop_font         = ui_pop_font,
	set_clipboard    = ui_set_clipboard,
	render           = ui_render,
	layout_row       = ui_layout_row,
	layout_grid      = ui_layout_grid,
	same_line        = ui_same_line,
	dummy            = ui_dummy,
	anchor_rect      = ui_anchor_rect,
	text             = ui_text,
	label            = ui_label,
	button           = ui_button,
	checkbox         = ui_checkbox,
	menuitem         = ui_menuitem,
	textbox          = ui_textbox,
	slider           = ui_slider,
	number           = ui_number,
	toggle           = ui_toggle,
	progressbar      = ui_progressbar,
	separator        = ui_separator,
	separator_text   = ui_separator_text,
	begin_disabled   = ui_begin_disabled,
	end_disabled     = ui_end_disabled,
	toast            = ui_toast,
	spinner          = ui_spinner,
	image            = ui_image,
	minimap          = ui_minimap,
	listbox          = ui_listbox,
	dropdown         = ui_dropdown,
	tab_bar          = ui_tab_bar,
	tooltip          = ui_tooltip,
	header           = ui_header,
	modal            = ui_modal,
	open_popup       = ui_open_popup,
	begin_groupbox   = ui_begin_groupbox,
	end_groupbox     = ui_end_groupbox,
	begin_panel      = ui_begin_panel,
	end_panel        = ui_end_panel,
}

// The deferred procs and the generic radio proc cannot sit in the struct, so
// they are called here. Nothing calls this proc: it only has to compile.
@(private)
_ui_api_check_deferred_and_generic :: proc(ctx: ^UI_Context) {
	mode: UI_API_Test_Mode
	ui_radio(ctx, "", &mode, .Low)

	if ui_layout_column(ctx) {}
	if ui_window(ctx, "", {}, {}) {}
	if ui_hud_window(ctx, "", {}, {}) {}
	if ui_popup(ctx, "") {}
	if ui_treenode(ctx, "") != nil {}
}
