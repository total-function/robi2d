package engine

import "core:strings"
import textedit "core:text/edit"

//==============================================================================
// CONFIGURATION CONSTANTS
//==============================================================================

// Capacity of the per-frame command list, in bytes.
UI_COMMAND_LIST_SIZE :: #config(UI_COMMAND_LIST_SIZE, 256 * 1024)
// Capacity of the stack that holds open root containers.
UI_ROOT_LIST_SIZE :: #config(UI_ROOT_LIST_SIZE, 32)
// Depth of the container stack.
UI_CONTAINER_STACK_SIZE :: #config(UI_CONTAINER_STACK_SIZE, 32)
// Depth of the clip rect stack.
UI_CLIP_STACK_SIZE :: #config(UI_CLIP_STACK_SIZE, 32)
// Depth of the widget id stack.
UI_ID_STACK_SIZE :: #config(UI_ID_STACK_SIZE, 32)
// Depth of the layout stack, one entry per nested layout.
UI_LAYOUT_STACK_SIZE :: #config(UI_LAYOUT_STACK_SIZE, 16)
// Number of pooled containers. Each window, panel, popup, and listbox uses one.
UI_CONTAINER_POOL_SIZE :: #config(UI_CONTAINER_POOL_SIZE, 48)
// Number of pooled headers and treenodes that track open state.
UI_TREENODE_POOL_SIZE :: #config(UI_TREENODE_POOL_SIZE, 48)
// Depth of the groupbox stack.
UI_GROUPBOX_STACK_SIZE :: #config(UI_GROUPBOX_STACK_SIZE, 8)
// Depth of the font state stack.
UI_FONT_STACK_SIZE :: #config(UI_FONT_STACK_SIZE, 8)
// Maximum widths in one layout row.
UI_MAX_WIDTHS :: #config(UI_MAX_WIDTHS, 16)
// Default format string for slider and number text.
UI_SLIDER_FMT :: #config(UI_SLIDER_FMT, "%.2f")
// Size of the buffer used to format inline edit values.
UI_MAX_FMT :: #config(UI_MAX_FMT, 127)
// Size of the byte store that backs the text input builder.
UI_MAX_TEXT_STORE :: #config(UI_MAX_TEXT_STORE, 1024)
// Size of the in-process clipboard fallback.
UI_CLIPBOARD_SIZE :: #config(UI_CLIPBOARD_SIZE, 4096)
// How far one wheel notch scrolls a UI list, in pixels. A trackpad sends
// fractional deltas, so the value is multiplied and kept as a float.
UI_WHEEL_SCROLL :: #config(UI_WHEEL_SCROLL, 40)
// Maximum live toasts. A new toast past this drops the oldest.
UI_MAX_TOASTS :: #config(UI_MAX_TOASTS, 4)
// Maximum tooltip text length. Longer text is truncated.
UI_TOOLTIP_SIZE :: #config(UI_TOOLTIP_SIZE, 256)
// Capacity of the per-frame focusable widget list used for keyboard and
// gamepad navigation. Widgets past this count are skipped and counted in
// `UI_Context.dropped_nav_items`.
UI_NAV_ITEM_CAPACITY :: #config(UI_NAV_ITEM_CAPACITY, 128)
// Seconds a held navigation direction waits before it repeats.
UI_NAV_REPEAT_DELAY :: #config(UI_NAV_REPEAT_DELAY, 0.4)
// Seconds between repeated navigation steps while a direction is held.
UI_NAV_REPEAT_RATE :: #config(UI_NAV_REPEAT_RATE, 0.08)
// Deadzone of the left stick for UI navigation, from 0 to 1.
UI_NAV_STICK_DEADZONE :: #config(UI_NAV_STICK_DEADZONE, 0.35)

//==============================================================================
// ENUMS
//==============================================================================

// How much of a rect lies inside the current clip rect.
UI_Clip :: enum u32 {
	NONE,
	PART,
	ALL,
}

// Names a color slot in `UI_Style.roles`.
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
	// SHADOW backs widget and text drop shadows.
	SHADOW,
	// FOCUS_RING marks the widget with keyboard or gamepad focus.
	FOCUS_RING,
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

// Built-in vector icons drawn by the engine.
UI_Icon :: enum u32 {
	NONE,
	CLOSE,
	CHECK,
	COLLAPSED,
	EXPANDED,
	RESIZE,
}

// Outcome flags a widget reports for the current frame.
UI_Result :: enum u32 {
	ACTIVE,
	SUBMIT,
	CHANGE,
}
// Set of `UI_Result` flags.
UI_Result_Set :: bit_set[UI_Result;u32]

// Options that change widget or window behavior.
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
	// RESPONSIVE makes the window use the rect passed to `ui_window` every
	// frame. Use it for a rect computed from the screen size. The window is not
	// dragged or resized by the user.
	RESPONSIVE,
	// NO_NAV removes the widget from keyboard and gamepad navigation. Mouse
	// interaction still works.
	NO_NAV,
	// DEFAULT_FOCUS marks the preferred first focus for its window or popup.
	DEFAULT_FOCUS,
}
// Set of `UI_Opt` flags.
UI_Options :: distinct bit_set[UI_Opt;u32]

// Mouse event that fires a button.
UI_Button_Trigger :: enum {
	PRESS,
	RELEASE,
}

// Mouse buttons tracked by the UI.
UI_Mouse :: enum u32 {
	LEFT,
	RIGHT,
	MIDDLE,
}
// Set of `UI_Mouse` buttons.
UI_Mouse_Set :: distinct bit_set[UI_Mouse;u32]

// Keys the UI tracks for text editing and shortcuts.
UI_Key :: enum u32 {
	SHIFT,
	CTRL,
	ALT,
	SUPER,
	BACKSPACE,
	DELETE,
	RETURN,
	LEFT,
	RIGHT,
	UP,
	DOWN,
	TAB,
	ESCAPE,
	SPACE,
	HOME,
	END,
	A,
	X,
	C,
	V,
}
// Set of `UI_Key` keys.
UI_Key_Set :: distinct bit_set[UI_Key;u32]

//==============================================================================
// BASIC TYPES
//==============================================================================

// Hashed widget id. The value `0` means no id.
UI_Id :: distinct u32
// Float type used by slider and number widgets.
UI_Real :: f32
// Opaque handle to a `Text_Font`. The value is an address, never dereferenced
// through this type.
UI_Font :: distinct uintptr

// A saved font and size. `ui_push_font` stores it so `ui_pop_font` can restore
// it. `size` is in UI pixels.
UI_Font_State :: struct {
	font: UI_Font,
	size: f32,
}
// Integer 2D vector for positions and sizes.
UI_Vec2 :: distinct [2]i32

// Rectangle with an origin and size, in pixels.
UI_Rect :: struct {
	x, y, w, h: i32,
}

// RGBA color with 8 bits per channel.
UI_Color :: struct {
	r, g, b, a: u8,
}

// UI_Anchor names the screen edge or corner for `ui_anchor_rect`.
UI_Anchor :: enum {
	Top_Left,
	Top_Center,
	Top_Right,
	Middle_Left,
	Middle_Center,
	Middle_Right,
	Bottom_Left,
	Bottom_Center,
	Bottom_Right,
}

// Frame counter used to age pooled items.
UI_Frame_Index :: distinct i32

// Pool entry: the owner id and the last frame it was used.
UI_Pool_Item :: struct {
	id:          UI_Id,
	last_update: UI_Frame_Index,
}

//==============================================================================
// TOAST
//==============================================================================

// One notification in `UI_Context.toasts`.
UI_Toast :: struct {
	text:     string,
	icon:     UI_Icon,
	// Frames the toast stays visible.
	duration: i32,
	// Frames left before the toast is removed.
	lifetime: i32,
	rect:     UI_Rect,
	spacing:  i32,
}

//==============================================================================
// COMMAND STRUCTURES
//==============================================================================

// Tagged pointer to one command payload type.
UI_Command_Variant :: union {
	^UI_Command_Jump,
	^UI_Command_Clip,
	^UI_Command_Rect,
	^UI_Command_Text,
	^UI_Command_Icon,
	^UI_Command_Image,
	^UI_Command_Arc,
}

// Header shared by every command. `command_size` is the full size in bytes.
UI_Command :: struct {
	variant:      UI_Command_Variant,
	command_size: i32,
}

// Skips to `dst` and continues reading there. `dst` is a byte address in the
// command buffer, stored as an integer so no pointer type is implied.
UI_Command_Jump :: struct {
	using command: UI_Command,
	dst:           uintptr,
}

// Sets the scissor rect for the commands that follow.
UI_Command_Clip :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
}

// Filled rectangle. A `corner_radius` of zero draws square corners.
UI_Command_Rect :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	color:         UI_Color,
	corner_radius: i32,
}

// Text run. `str` points into the bytes after the command. `size` is the text
// size in UI pixels.
UI_Command_Text :: struct {
	using command: UI_Command,
	font:          UI_Font,
	size:          f32,
	pos:           UI_Vec2,
	color:         UI_Color,
	str:           string,
}

// Built-in icon.
UI_Command_Icon :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	id:            UI_Icon,
	color:         UI_Color,
}

// Line along a circular arc. Angles are in radians and `thickness` is in UI
// pixels. `radius` is also in UI pixels.
UI_Command_Arc :: struct {
	using command: UI_Command,
	center:        UI_Vec2,
	radius:        i32,
	start_angle:   f32,
	end_angle:     f32,
	thickness:     i32,
	color:         UI_Color,
}

// Texture image, cropped to `source` and tinted.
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

// How the next widget gets its rect.
UI_Layout_Type :: enum {
	NONE     = 0,
	RELATIVE = 1,
	ABSOLUTE = 2,
}

// Cursor and row state for one layout level.
UI_Layout :: struct {
	// `body` is the content rect. `next` holds a rect set for the next widget.
	body, next:                  UI_Rect,
	// Cursor position, current item size, and the farthest extent drawn so far.
	position, size, max:         UI_Vec2,
	// Column widths for the current row.
	widths:                      [UI_MAX_WIDTHS]i32,
	// Gap after each item in the current row. A value below 0 uses the style
	// spacing. `ui_layout_grid` sets it for its own rows.
	spacing:                     i32,
	// Item count, current item index, and the y of the next row.
	items, item_index, next_row: i32,
	// y position of the current row.
	row_y:                       i32,
	// Set by `_ui_layout_set_next` and consumed by `_ui_layout_next`.
	next_type:                   UI_Layout_Type,
	// Left indent added to each row.
	indent:                      i32,
}

//==============================================================================
// CONTAINER
//==============================================================================

// A window, panel, popup, or listbox with its own scroll and draw order.
UI_Container :: struct {
	// Command range for root containers. `head` and `tail` are jump commands.
	head, tail:           ^UI_Command,
	// Outer rect and content body rect.
	rect, body:           UI_Rect,
	// Size the content needs. Used for scrollbars and auto size.
	content_size:         UI_Vec2,
	// Current scroll offset.
	scroll:               UI_Vec2,
	// Draw order. A higher value draws later.
	zindex:               i32,
	// Whether the container is open.
	open:                 b32,
	// Parent container in the current nesting, or nil for a root.
	parent:               ^UI_Container,
	// Last frame this container drew. Zero means it has not drawn yet.
	last_frame:           UI_Frame_Index,
	// True when scrollbars and scroll input are disabled for the container.
	no_scroll:            bool,
	// True when the root is a popup.
	is_popup:             bool,
	// True when the window opened this frame and may claim initial nav focus.
	nav_initial_pending:  bool,
	// True when the open scope must focus its first item without DEFAULT_FOCUS.
	nav_initial_required: bool,
	// Nav id to restore when the popup or modal closes.
	nav_return_id:        UI_Id,
}

// One focusable widget recorded while it draws. Navigation reads the previous
// frame list at `ui_begin` and the current list at `ui_end`.
UI_Nav_Item :: struct {
	id:            UI_Id,
	rect:          UI_Rect,
	kind:          UI_Widget_Kind,
	// Root container that scopes navigation for this widget.
	root:          ^UI_Container,
	// Innermost container that holds the widget, used for scrolling it into view.
	container:     ^UI_Container,
	// True when the widget carries `.DEFAULT_FOCUS`.
	default_focus: bool,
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

// Sizes and colors used to draw widgets.
UI_Style :: struct {
	// Default widget size.
	size:               UI_Vec2,
	// Space between the widget edge and its content.
	padding:            i32,
	// Space between widgets.
	spacing:            i32,
	// Left indent for nested rows.
	indent:             i32,
	// Height of a window title bar.
	title_height:       i32,
	// Height of the window resize footer.
	footer_height:      i32,
	// Width of a scrollbar.
	scrollbar_size:     i32,
	// Minimum thumb size for scrollbars and sliders.
	thumb_size:         i32,
	// Width of the outline drawn around frames.
	border_width:       i32,
	// Radius of a frame corner in UI pixels. `0` draws square corners. Title
	// bars, scrollbars, separators, and the modal dim stay square.
	corner_radius:      i32,
	// Offset of the widget drop shadow in UI pixels. `0` disables it.
	shadow_offset:      i32,
	// Color role of the widget drop shadow.
	shadow_color:       UI_Color_Role,
	// Offset of the text drop shadow in UI pixels. `0` disables it.
	text_shadow_offset: i32,
	// Color role of the text drop shadow.
	text_shadow_color:  UI_Color_Role,
	// Colors by role. An outline alpha of `0` disables outlines.
	roles:              [UI_Color_Role]UI_Color,
}

//==============================================================================
// CONTEXT
//==============================================================================

// Per-frame UI state: input, layout stacks, pools, and the command list.
UI_Context :: struct {
	// Measures a string at `size` and returns its width in UI pixels.
	text_width:                      proc(font: UI_Font, str: string, size: f32) -> i32,
	// Returns the line height at `size` in UI pixels.
	text_height:                     proc(font: UI_Font, size: f32) -> i32,
	// Draws a frame for a role. Defaults to `_ui_default_draw_frame`.
	draw_frame:                      proc(ctx: ^UI_Context, rect: UI_Rect, role: UI_Color_Role),
	// Current font and its size in UI pixels. Change them with
	// `ui_push_font` and `ui_pop_font`.
	font:                            UI_Font,
	font_size:                       f32,
	// Saved font states. `ui_push_font` adds one and `ui_pop_font` restores it.
	font_stack:                      UI_Stack(UI_Font_State, UI_FONT_STACK_SIZE),
	style:                           UI_Style,
	// `hover_id` is the widget under the mouse. `focus_id` holds mouse capture
	// and text edit focus. `last_id` is the last id returned by `_ui_get_id`.
	hover_id, focus_id, last_id:     UI_Id,
	// Keyboard and gamepad navigation focus. `nav_id` is the selected widget and
	// `nav_active` is true while its focus style is shown. Mouse movement clears
	// `nav_active` and keeps `nav_id` as a remembered hidden selection, so Back
	// still finds the panel and the next navigation key shows focus again. Window
	// unfocus clears both. `nav_claimed` is true when the widget with `nav_id`
	// draws this frame.
	nav_id:                          UI_Id,
	nav_active:                      bool,
	nav_claimed:                     bool,
	// Pending navigation actions for the selected widget this frame.
	nav_confirm_pressed:             bool,
	nav_adjust_pressed:              i32,
	// Back or cancel was pressed this frame. `nav_back_handled` is set when
	// editing or a popup consumed it.
	nav_back_pressed:                bool,
	nav_back_handled:                bool,
	// Escape cancelled an inline number edit this frame.
	nav_edit_cancelled:              bool,
	// Widget id of an inline edit entered this frame. The textbox skips input
	// for that frame, then clears the field.
	textbox_entered_id:              UI_Id,
	// Last held navigation direction and the time until it repeats.
	nav_repeat_dx:                   i32,
	nav_repeat_dy:                   i32,
	nav_repeat_timer:                f32,
	// Focusable widgets drawn this frame, and the previous frame list used to
	// resolve directional navigation at `ui_begin`.
	nav_items:                       [UI_NAV_ITEM_CAPACITY]UI_Nav_Item,
	nav_item_count:                  i32,
	nav_previous_items:              [UI_NAV_ITEM_CAPACITY]UI_Nav_Item,
	nav_previous_count:              i32,
	// Index in `nav_items` of the focused widget, or -1 when there is none.
	nav_focused_index:               i32,
	// Rect of the last layout slot.
	last_rect:                       UI_Rect,
	// Widget under the mouse, recorded for the debug inspector.
	inspect_id:                      UI_Id,
	inspect_kind:                    UI_Widget_Kind,
	inspect_rect:                    UI_Rect,
	// Base color role the inspected widget drew its frame with. Reset to
	// `.SURFACE` at the start of each frame.
	inspect_role:                    UI_Color_Role,
	// Highest z index handed out so far.
	last_zindex:                     i32,
	// Set when focus changes this frame. Focus clears without it.
	updated_focus:                   b32,
	// Frame counter, increased at the start of each frame.
	frame:                           UI_Frame_Index,
	// Commands dropped this frame because the command list was full.
	dropped_commands:                i32,
	// Dropped count from the previous frame.
	last_dropped_commands:           i32,
	// Containers dropped this frame because every pool slot was on the stack.
	dropped_containers:              i32,
	// Dropped container count from the previous frame.
	last_dropped_containers:         i32,
	// Focusable widgets skipped this frame because the navigation list was
	// full.
	dropped_nav_items:               i32,
	// Dropped navigation item count from the previous frame.
	last_dropped_nav_items:          i32,
	// `hover_root` is the root container under the mouse. `next_hover_root` is
	// the one found while building this frame.
	hover_root, next_hover_root:     ^UI_Container,
	// Container that receives scroll input this frame.
	scroll_target:                   ^UI_Container,
	// Active modal. Other roots ignore input while `modal_active` is set, and
	// `modal_rect` keeps the dimmed area from scrolling. The `next_*` fields are
	// copied at `_ui_end`, so the state is known before the modal is drawn.
	modal_container:                 ^UI_Container,
	modal_rect:                      UI_Rect,
	modal_active:                    bool,
	next_modal_rect:                 UI_Rect,
	next_modal_active:               bool,
	// Set by `ui_modal` so the window draws the dim layer behind itself, inside
	// its own command chain.
	draw_modal_dim:                  bool,
	// Logical screen size, set by `ui_begin`. Used to center toasts.
	screen_size:                     UI_Vec2,
	// Seconds since engine start, set by `ui_begin`. Animated widgets read it
	// instead of calling the clock themselves.
	time:                            f64,
	// Buffer for inline editing of slider and number values.
	number_edit_buf:                 [UI_MAX_FMT]u8,
	number_edit_len:                 int,
	number_edit_id:                  UI_Id,
	// Byte buffer of render commands.
	command_list:                    UI_Stack(u8, UI_COMMAND_LIST_SIZE),
	// Open root containers. Sorted by z index at the end of the frame.
	root_list:                       UI_Stack(^UI_Container, UI_ROOT_LIST_SIZE),
	container_stack:                 UI_Stack(^UI_Container, UI_CONTAINER_STACK_SIZE),
	clip_stack:                      UI_Stack(UI_Rect, UI_CLIP_STACK_SIZE),
	id_stack:                        UI_Stack(UI_Id, UI_ID_STACK_SIZE),
	layout_stack:                    UI_Stack(UI_Layout, UI_LAYOUT_STACK_SIZE),
	groupbox_stack:                  UI_Stack(UI_Groupbox, UI_GROUPBOX_STACK_SIZE),
	// Nesting depth of `ui_begin_disabled`.
	disabled_depth:                  i32,
	container_pool:                  [UI_CONTAINER_POOL_SIZE]UI_Pool_Item,
	containers:                      [UI_CONTAINER_POOL_SIZE]UI_Container,
	// overflow_container holds a container that cannot get a pool slot. It
	// resets each frame and never overwrites an active pool container.
	overflow_container:              UI_Container,
	treenode_pool:                   [UI_TREENODE_POOL_SIZE]UI_Pool_Item,
	// Trackpad scroll that does not add up to a whole pixel yet.
	scroll_remainder:                [2]f32,
	mouse_pos, last_mouse_pos:       UI_Vec2,
	mouse_delta, scroll_delta:       UI_Vec2,
	mouse_down_bits:                 UI_Mouse_Set,
	mouse_pressed_bits:              UI_Mouse_Set,
	mouse_released_bits:             UI_Mouse_Set,
	key_down_bits, key_pressed_bits: UI_Key_Set,
	// Backing store for `text_input`.
	_text_store:                     [UI_MAX_TEXT_STORE]u8,
	// Typed text for the current frame.
	text_input:                      strings.Builder,
	// Text edit state and horizontal scroll of the focused textbox.
	textbox_state:                   textedit.State,
	textbox_offset:                  i32,
	// In-process clipboard store. It keeps copy and paste working when the
	// platform clipboard is missing or rejects a write.
	_clipboard_buffer:               [UI_CLIPBOARD_SIZE]u8,
	_clipboard_length:               int,
	_clipboard_platform_ok:          bool,
	_clipboard_set:                  proc(user_data: rawptr, text: string) -> (ok: bool),
	_clipboard_get:                  proc(user_data: rawptr) -> (text: string, ok: bool),
	_clipboard_user_data:            rawptr,
	// Live notifications.
	toasts:                          [dynamic]UI_Toast,
	// Deferred tooltip. `ui_tooltip` records it and `ui_end` draws it above
	// every window, so a later window cannot cover it.
	tooltip_active:                  bool,
	tooltip_length:                  int,
	tooltip_buffer:                  [UI_TOOLTIP_SIZE]u8,
}

//==============================================================================
// STACK TEMPLATE
//==============================================================================

// Fixed-capacity stack. `idx` is the count of live items.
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
