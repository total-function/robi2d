package engine

import "core:strings"
import textedit "core:text/edit"

//==============================================================================
// CONFIGURATION CONSTANTS
//==============================================================================

UI_COMMAND_LIST_SIZE :: #config(UI_COMMAND_LIST_SIZE, 256 * 1024)
UI_ROOT_LIST_SIZE :: #config(UI_ROOT_LIST_SIZE, 32)
UI_CONTAINER_STACK_SIZE :: #config(UI_CONTAINER_STACK_SIZE, 32)
UI_CLIP_STACK_SIZE :: #config(UI_CLIP_STACK_SIZE, 32)
UI_ID_STACK_SIZE :: #config(UI_ID_STACK_SIZE, 32)
UI_LAYOUT_STACK_SIZE :: #config(UI_LAYOUT_STACK_SIZE, 16)
UI_CONTAINER_POOL_SIZE :: #config(UI_CONTAINER_POOL_SIZE, 48)
UI_TREENODE_POOL_SIZE :: #config(UI_TREENODE_POOL_SIZE, 48)
UI_GROUPBOX_STACK_SIZE :: #config(UI_GROUPBOX_STACK_SIZE, 8)
UI_MAX_WIDTHS :: #config(UI_MAX_WIDTHS, 16)
UI_SLIDER_FMT :: #config(UI_SLIDER_FMT, "%.2f")
UI_MAX_FMT :: #config(UI_MAX_FMT, 127)
UI_MAX_TEXT_STORE :: #config(UI_MAX_TEXT_STORE, 1024)
UI_MAX_TOASTS :: #config(UI_MAX_TOASTS, 4)

//==============================================================================
// ENUMS
//==============================================================================

UI_Clip :: enum u32 {
	NONE,
	PART,
	ALL,
}

UI_Color_Role :: enum u32 {
	ACCENT,
	ACCENT_HOVER,
	ACCENT_FOCUS,
	ACCENT_ACTIVE,
	SURFACE,
	SURFACE_HOVER,
	SURFACE_FOCUS,
	SURFACE_ACTIVE,
	SURFACE_TITLE,
	SURFACE_TITLE_HOVER,
	SURFACE_TITLE_ACTIVE,
	SCROLL_TRACK,
	SCROLL_THUMB,
	BACKGROUND,
	ERROR,
	OUTLINE,
	SELECTION,
	ON_ACCENT,
	ON_SURFACE,
	ON_SURFACE_TITLE,
	ON_BACKGROUND,
	ON_ERROR,
}

// Identifies a widget for the debug inspector. Only widgets that call
// `_ui_update_control` are reported.
UI_Widget_Kind :: enum u8 {
	Unknown,
	Window_Title,
	Window_Close,
	Window_Resize,
	Scrollbar,
	Button,
	Checkbox,
	Textbox,
	Slider,
	Number,
	Toggle,
	Radio,
	Listbox,
	Tab,
	Header,
	Treenode,
}

UI_Icon :: enum u32 {
	NONE,
	CLOSE,
	CHECK,
	COLLAPSED,
	EXPANDED,
	RESIZE,
}

UI_Result :: enum u32 {
	ACTIVE,
	SUBMIT,
	CHANGE,
}
UI_Result_Set :: bit_set[UI_Result;u32]

UI_Opt :: enum u32 {
	ALIGN_CENTER,
	ALIGN_RIGHT,
	NO_INTERACT,
	NO_FRAME,
	NO_RESIZE,
	NO_SCROLL,
	NO_CLOSE,
	NO_TITLE,
	HOLD_FOCUS,
	AUTO_SIZE,
	POPUP,
	CLOSED,
	EXPANDED,
}
UI_Options :: distinct bit_set[UI_Opt;u32]

UI_Button_Trigger :: enum {
	PRESS,
	RELEASE,
}

UI_Mouse :: enum u32 {
	LEFT,
	RIGHT,
	MIDDLE,
}
UI_Mouse_Set :: distinct bit_set[UI_Mouse;u32]

UI_Key :: enum u32 {
	SHIFT,
	CTRL,
	ALT,
	BACKSPACE,
	DELETE,
	RETURN,
	LEFT,
	RIGHT,
	HOME,
	END,
	A,
	X,
	C,
	V,
}
UI_Key_Set :: distinct bit_set[UI_Key;u32]

//==============================================================================
// BASIC TYPES
//==============================================================================

UI_Id :: distinct u32
UI_Real :: f32
UI_Font :: distinct rawptr
UI_Vec2 :: distinct [2]i32

UI_Rect :: struct {
	x, y, w, h: i32,
}

UI_Color :: struct {
	r, g, b, a: u8,
}

UI_Frame_Index :: distinct i32

UI_Pool_Item :: struct {
	id:          UI_Id,
	last_update: UI_Frame_Index,
}

//==============================================================================
// TOAST
//==============================================================================

UI_Toast :: struct {
	text:     string,
	icon:     UI_Icon,
	duration: i32,
	lifetime: i32,
	rect:     UI_Rect,
	spacing:  i32,
}

//==============================================================================
// COMMAND STRUCTURES
//==============================================================================

UI_Command_Variant :: union {
	^UI_Command_Jump,
	^UI_Command_Clip,
	^UI_Command_Rect,
	^UI_Command_Text,
	^UI_Command_Icon,
	^UI_Command_Image,
}

UI_Command :: struct {
	variant: UI_Command_Variant,
	size:    i32,
}

UI_Command_Jump :: struct {
	using command: UI_Command,
	dst:           rawptr,
}

UI_Command_Clip :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
}

UI_Command_Rect :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	color:         UI_Color,
}

UI_Command_Text :: struct {
	using command: UI_Command,
	font:          UI_Font,
	pos:           UI_Vec2,
	color:         UI_Color,
	str:           string,
}

UI_Command_Icon :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	id:            UI_Icon,
	color:         UI_Color,
}

UI_Command_Image :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	texture:       Texture,
	source:        Rect,
	tint:          UI_Color,
}

//==============================================================================
// LAYOUT
//==============================================================================

UI_Layout_Type :: enum {
	NONE     = 0,
	RELATIVE = 1,
	ABSOLUTE = 2,
}

UI_Layout :: struct {
	body, next:                  UI_Rect,
	position, size, max:         UI_Vec2,
	widths:                      [UI_MAX_WIDTHS]i32,
	items, item_index, next_row: i32,
	row_y:                       i32,
	next_type:                   UI_Layout_Type,
	indent:                      i32,
}

//==============================================================================
// CONTAINER
//==============================================================================

UI_Container :: struct {
	head, tail:   ^UI_Command,
	rect, body:   UI_Rect,
	content_size: UI_Vec2,
	scroll:       UI_Vec2,
	zindex:       i32,
	open:         b32,
}

// A groupbox in progress. The begin call records the parent layout so the end
// call can restore it and draw the frame around the content.
UI_Groupbox :: struct {
	outer:       UI_Rect,
	title_width: i32,
	body:        UI_Rect,
	indent:      i32,
}

//==============================================================================
// STYLE
//==============================================================================

UI_Style :: struct {
	size:           UI_Vec2,
	padding:        i32,
	spacing:        i32,
	indent:         i32,
	title_height:   i32,
	footer_height:  i32,
	scrollbar_size: i32,
	thumb_size:     i32,
	border_width:   i32,
	roles:          [UI_Color_Role]UI_Color,
}

//==============================================================================
// CONTEXT
//==============================================================================

UI_Context :: struct {
	text_width:                      proc(font: UI_Font, str: string) -> i32,
	text_height:                     proc(font: UI_Font) -> i32,
	draw_frame:                      proc(ctx: ^UI_Context, rect: UI_Rect, role: UI_Color_Role),
	font:                            UI_Font,
	style:                           UI_Style,
	hover_id, focus_id, last_id:     UI_Id,
	last_rect:                       UI_Rect,
	inspect_id:                      UI_Id,
	inspect_kind:                    UI_Widget_Kind,
	inspect_rect:                    UI_Rect,
	last_zindex:                     i32,
	updated_focus:                   b32,
	frame:                           UI_Frame_Index,
	dropped_commands:                i32,
	last_dropped_commands:           i32,
	hover_root, next_hover_root:     ^UI_Container,
	scroll_target:                   ^UI_Container,
	number_edit_buf:                 [UI_MAX_FMT]u8,
	number_edit_len:                 int,
	number_edit_id:                  UI_Id,
	command_list:                    UI_Stack(u8, UI_COMMAND_LIST_SIZE),
	root_list:                       UI_Stack(^UI_Container, UI_ROOT_LIST_SIZE),
	container_stack:                 UI_Stack(^UI_Container, UI_CONTAINER_STACK_SIZE),
	clip_stack:                      UI_Stack(UI_Rect, UI_CLIP_STACK_SIZE),
	id_stack:                        UI_Stack(UI_Id, UI_ID_STACK_SIZE),
	layout_stack:                    UI_Stack(UI_Layout, UI_LAYOUT_STACK_SIZE),
	groupbox_stack:                  UI_Stack(UI_Groupbox, UI_GROUPBOX_STACK_SIZE),
	disabled_depth:                  i32,
	container_pool:                  [UI_CONTAINER_POOL_SIZE]UI_Pool_Item,
	containers:                      [UI_CONTAINER_POOL_SIZE]UI_Container,
	treenode_pool:                   [UI_TREENODE_POOL_SIZE]UI_Pool_Item,
	mouse_pos, last_mouse_pos:       UI_Vec2,
	mouse_delta, scroll_delta:       UI_Vec2,
	mouse_down_bits:                 UI_Mouse_Set,
	mouse_pressed_bits:              UI_Mouse_Set,
	mouse_released_bits:             UI_Mouse_Set,
	key_down_bits, key_pressed_bits: UI_Key_Set,
	_text_store:                     [UI_MAX_TEXT_STORE]u8,
	text_input:                      strings.Builder,
	textbox_state:                   textedit.State,
	textbox_offset:                  i32,
	toasts:                          [dynamic]UI_Toast,
}

//==============================================================================
// STACK TEMPLATE
//==============================================================================

UI_Stack :: struct($Type: typeid, $Count: int) {
	idx:   i32,
	items: [Count]Type,
}

@(private)
_ui_push :: #force_inline proc(stack: ^$Type/UI_Stack($Value, $Count), value: Value) {
	assert(stack.idx < len(stack.items))
	stack.items[stack.idx] = value
	stack.idx += 1
}

@(private)
_ui_pop :: #force_inline proc(stack: ^$Type/UI_Stack($Value, $Count)) {
	assert(stack.idx > 0)
	stack.idx -= 1
}
