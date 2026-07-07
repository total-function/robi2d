/*
An Odin-native source port of [[ rxi's microui ; https://github.com/rxi/microui ]] immediate mode UI.

** Original work: Copyright (c) 2020 rxi
** Modified work: Copyright (c) 2020 oskarnp
** Modified work: Copyright (c) 2021 gingerBill
**
** Permission is hereby granted, free of charge, to any person obtaining a copy
** of this software and associated documentation files (the "Software"), to
** deal in the Software without restriction, including without limitation the
** rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
** sell copies of the Software, and to permit persons to whom the Software is
** furnished to do so, subject to the following conditions:
**
** The above copyright notice and this permission notice shall be included in
** all copies or substantial portions of the Software.
**
** THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
** IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
** FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
** AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
** LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
** FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
** IN THE SOFTWARE.
*/
package engine

//==============================================================================
// MicroUI - An Odin-native immediate mode GUI library
//==============================================================================
// Based on rxi's microui: https://github.com/rxi/microui
// This is an immediate mode UI library - UI is rebuilt each frame from scratch.
// No retained state - you call widget functions every frame to render and handle input.
//==============================================================================

import "core:fmt"
import "core:math"
import "core:sort"
import "core:strconv"
import "core:strings"
import textedit "core:text/edit"

//==============================================================================
// CONFIGURATION CONSTANTS
//==============================================================================
// These can be overridden at compile time with #config

// Maximum size of the command buffer (stores all drawing commands for a frame)
UI_COMMAND_LIST_SIZE :: #config(UI_COMMAND_LIST_SIZE, 256 * 1024)
// Maximum ui_number of root-level containers (windows/panels) that can be open
UI_ROOT_LIST_SIZE :: #config(UI_ROOT_LIST_SIZE, 32)
// Maximum nesting depth for containers
UI_CONTAINER_STACK_SIZE :: #config(UI_CONTAINER_STACK_SIZE, 32)
// Maximum nesting depth for clipping rectangles
UI_CLIP_STACK_SIZE :: #config(UI_CLIP_STACK_SIZE, 32)
// Maximum nesting depth for ID stack (for widget identification)
UI_ID_STACK_SIZE :: #config(UI_ID_STACK_SIZE, 32)
// Maximum nesting depth for layouts
UI_LAYOUT_STACK_SIZE :: #config(UI_LAYOUT_STACK_SIZE, 16)
// Maximum ui_number of windows/panels that can exist simultaneously
UI_CONTAINER_POOL_SIZE :: #config(UI_CONTAINER_POOL_SIZE, 48)
// Maximum ui_number of tree nodes that can exist simultaneously
UI_TREENODE_POOL_SIZE :: #config(UI_TREENODE_POOL_SIZE, 48)
// Maximum ui_number of column widths that can be specified in a row layout
UI_MAX_WIDTHS :: #config(UI_MAX_WIDTHS, 16)
// Format string for displaying ui_slider values
UI_SLIDER_FMT :: #config(UI_SLIDER_FMT, "%.2f")
// Maximum length of formatted ui_number string
UI_MAX_FMT :: #config(UI_MAX_FMT, 127)
// Maximum size of text input buffer
UI_MAX_TEXT_STORE :: #config(UI_MAX_TEXT_STORE, 1024)

//==============================================================================
// ENUMS - Used throughout the UI library
//==============================================================================

// UI_Clip - UI_Result of clipping calculation for a rectangle
// NONE = rectangle is fully visible (no clipping needed)
// PART = rectangle is partially visible (needs clipping)
// ALL  = rectangle is fully hidden (draw nothing)
UI_Clip :: enum u32 {
	NONE, // Fully visible
	PART, // Partially visible - needs clipping
	ALL, // Fully hidden - skip drawing
}

// UI_Color_Type - Different color categories for UI elements
// These reference slots in the style.colors array
UI_Color_Type :: enum u32 {
	TEXT, // Regular text color
	SELECTION_BG, // Text selection highlight
	BORDER, // Border lines around elements
	WINDOW_BG, // Window background
	TITLE_BG, // Window title bar background
	TITLE_TEXT, // Window title text
	PANEL_BG, // Panel background
	BUTTON, // Button background (base state)
	BUTTON_HOVER = BUTTON + 1, // Button hover state
	BUTTON_FOCUS = BUTTON + 2, // Button focused/clicked state
	BASE, // Base control background (base state)
	BASE_HOVER = BASE + 1, // Base control hover state
	BASE_FOCUS = BASE + 2, // Base control focus state
	SCROLL_BASE, // Scrollbar track background
	SCROLL_THUMB, // Scrollbar thumb/grabber
}

// UI_Icon - Built-in vector icons drawn by the library
UI_Icon :: enum u32 {
	NONE,
	CLOSE, // X close ui_button
	CHECK, // Check mark
	COLLAPSED, // Arrow pointing right (collapsed)
	EXPANDED, // Arrow pointing down (expanded)
	RESIZE, // Resize handle
}

// UI_Result - Return values from widget functions indicating what happened
// ACTIVE  = Widget is currently being interacted with
// SUBMIT  = User submitted/clicked the widget (e.g., ui_button pressed)
// CHANGE  = Widget value changed (e.g., ui_checkbox toggled, text edited)
UI_Result :: enum u32 {
	ACTIVE, // Widget is currently active/focused
	SUBMIT, // Widget was submitted (ui_button clicked, enter in ui_textbox)
	CHANGE, // Widget value changed (ui_checkbox, ui_slider, text)
}
UI_Result_Set :: bit_set[UI_Result;u32] // Set of UI_Result flags

// UI_Opt - UI_Options for windows, panels, and widgets
// These modify behavior and appearance of UI elements
UI_Opt :: enum u32 {
	ALIGN_CENTER, // Center-align text
	ALIGN_RIGHT, // Right-align text
	NO_INTERACT, // Disable mouse interaction
	NO_FRAME, // Don't draw frame/border
	NO_RESIZE, // Disable ui_window resize
	NO_SCROLL, // Disable scrollbars
	NO_CLOSE, // Hide close ui_button
	NO_TITLE, // Hide title bar
	HOLD_FOCUS, // Keep focus after interaction
	AUTO_SIZE, // Auto-size to content
	POPUP, // This is a ui_popup ui_window
	CLOSED, // Window is closed (don't create)
	EXPANDED, // Tree node is expanded (open)
}
UI_Options :: distinct bit_set[UI_Opt;u32] // Set of Option flags

// UI_Mouse - UI_Mouse ui_button identifiers
UI_Mouse :: enum u32 {
	LEFT,
	RIGHT,
	MIDDLE,
}
UI_Mouse_Set :: distinct bit_set[UI_Mouse;u32] // Set of pressed mouse buttons

// UI_Key - Keyboard key identifiers for input handling
// Supports common editing keys and modifiers
UI_Key :: enum u32 {
	SHIFT,
	CTRL,
	ALT,
	BACKSPACE,
	DELETE,
	RETURN, // Enter key
	LEFT,
	RIGHT,
	HOME,
	END,
	A, // Ctrl+A select all
	X, // Ctrl+X cut
	C, // Ctrl+C copy
	V, // Ctrl+V paste
}
UI_Key_Set :: distinct bit_set[UI_Key;u32] // Set of pressed keys

//==============================================================================
// BASIC TYPES
//==============================================================================

UI_Id :: distinct u32 // Unique identifier for widgets (generated from string/pointer)
UI_Real :: f32 // Floating-point type for numeric values
UI_Font :: distinct rawptr // Opaque font handle (set by user)
UI_Vec2 :: distinct [2]i32 // 2D vector for positions and sizes

// UI_Rect - Axis-aligned bounding box
// x, y: top-left corner position
// w, h: width and height
UI_Rect :: struct {
	x, y, w, h: i32,
}

// UI_Color - RGBA color values
// r, g, b: color components (0-255)
// a: alpha/transparency (0-255)
UI_Color :: struct {
	r, g, b, a: u8,
}

UI_Frame_Index :: distinct i32 // Frame counter for cache invalidation

// UI_Pool_Item - Used for object pooling (windows, treenodes)
// Tracks which objects are currently in use
UI_Pool_Item :: struct {
	id:          UI_Id, // Unique ID of the pooled object
	last_update: UI_Frame_Index, // Last frame this object was accessed
}

//==============================================================================
// COMMAND STRUCTURES - Drawing commands for the renderer
//==============================================================================
// MicroUI builds a list of commands each frame that the renderer executes.
// These commands describe what to draw (rectangles, text, icons, clipping).
// The renderer iterates through this command list to actually render the UI.
//==============================================================================

// UI_Command_Variant - Different types of drawing commands
UI_Command_Variant :: union {
	^UI_Command_Jump, // Jump to another location (for container skipping)
	^UI_Command_Clip, // Set clipping rectangle
	^UI_Command_Rect, // Draw a filled rectangle
	^UI_Command_Text, // Draw text string
	^UI_Command_Icon, // Draw an icon
}

// UI_Command - Base structure for all commands
// variant: Which type of command this is
// size: Size of this command in bytes (for iteration)
UI_Command :: struct {
	variant: UI_Command_Variant,
	size:    i32, // Size of command in bytes
}

// UI_Command_Jump - Jump command for container flow control
// Used to skip over hidden containers when iterating commands
UI_Command_Jump :: struct {
	using command: UI_Command,
	dst:           rawptr, // Target address to jump to
}

// UI_Command_Clip - Set clipping rectangle
// All subsequent drawing is clipped to this rect
UI_Command_Clip :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
}

// UI_Command_Rect - Draw a filled rectangle
// Used for backgrounds and frame borders
UI_Command_Rect :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	color:         UI_Color,
}

// UI_Command_Text - Draw a text string
// The string data follows the struct in memory (variable-length)
UI_Command_Text :: struct {
	using command: UI_Command,
	font:          UI_Font,
	pos:           UI_Vec2,
	color:         UI_Color,
	str:           string, /* + string data (VLA) */
}

// UI_Command_Icon - Draw a built-in vector icon
UI_Command_Icon :: struct {
	using command: UI_Command,
	rect:          UI_Rect,
	id:            UI_Icon, // Which icon to draw
	color:         UI_Color,
}


//==============================================================================
// LAYOUT - Tracks widget positioning within a container
//==============================================================================

// UI_Layout_Type - How the next layout position is determined
// NONE = Use automatic row/column positioning
// RELATIVE = Position relative to previously set rect
// ABSOLUTE = Use exact position from _ui_layout_set_next
UI_Layout_Type :: enum {
	NONE     = 0,
	RELATIVE = 1,
	ABSOLUTE = 2,
}

// UI_Layout - Tracks the current layout state within a container
// Used for automatic widget positioning (like flexbox)
UI_Layout :: struct {
	body, next:                  UI_Rect, // Current body area and next position hint
	position, size, max:         UI_Vec2, // Current position, element size, max extent
	widths:                      [UI_MAX_WIDTHS]i32, // Column widths for row layout
	items, item_index, next_row: i32, // Items in row, current index, next row Y
	next_type:                   UI_Layout_Type, // How next position is determined
	indent:                      i32, // Indentation for nested content
}

//==============================================================================
// CONTAINER - A ui_window, ui_panel, or ui_popup
//==============================================================================

// UI_Container - Represents a ui_window/ui_panel containing UI elements
// Each ui_window is a container that holds drawing commands
UI_Container :: struct {
	head, tail:   ^UI_Command, // First and last drawing commands
	rect, body:   UI_Rect, // Window rectangle and content area
	content_size: UI_Vec2, // Size of all content (for scrolling)
	scroll:       UI_Vec2, // Current scroll offset
	zindex:       i32, // Z-order for stacking (higher = on top)
	open:         b32, // Whether ui_window is open/visible
}

//==============================================================================
// STYLE - Visual appearance configuration
//==============================================================================

// UI_Style - Visual styling for all UI elements
// Default values are provided, can be customized per-context
UI_Style :: struct {
	font:           UI_Font, // UI_Font used for text (must be set by user)
	size:           UI_Vec2, // Default widget size (width, height)
	padding:        i32, // Inner padding around text
	spacing:        i32, // Spacing between widgets
	indent:         i32, // Indentation for nested content
	title_height:   i32, // Height of title bar
	footer_height:  i32, // Height of footer area
	scrollbar_size: i32, // Width/height of scrollbars
	thumb_size:     i32, // Minimum size of scrollbar thumb
	colors:         [UI_Color_Type]UI_Color, // UI_Color for each UI_Color_Type
}

//==============================================================================
// CONTEXT - The main UI context containing all state
//==============================================================================
// The UI_Context struct holds all state for a UI context.
// Each ui_window/application should have one UI_Context.
// You must call ui_init() to set it up, then ui_begin()/ui_end() each frame.
//==============================================================================

UI_Context :: struct {
	// CALLBACKS - Functions the user must provide
	text_width:                      proc(font: UI_Font, str: string) -> i32,
	text_height:                     proc(font: UI_Font) -> i32,
	draw_frame:                      proc(ctx: ^UI_Context, rect: UI_Rect, colorid: UI_Color_Type),

	// CORE STATE - Internal tracking
	_style:                          UI_Style,
	style:                           ^UI_Style,
	hover_id, focus_id, last_id:     UI_Id,
	last_rect:                       UI_Rect,
	last_zindex:                     i32,
	updated_focus:                   b32,
	frame:                           UI_Frame_Index,
	hover_root, next_hover_root:     ^UI_Container,
	scroll_target:                   ^UI_Container,
	number_edit_buf:                 [UI_MAX_FMT]u8,
	number_edit_len:                 int,
	number_edit_id:                  UI_Id,

	// STACKS - For nested UI elements
	command_list:                    UI_Stack(u8, UI_COMMAND_LIST_SIZE),
	root_list:                       UI_Stack(^UI_Container, UI_ROOT_LIST_SIZE),
	container_stack:                 UI_Stack(^UI_Container, UI_CONTAINER_STACK_SIZE),
	clip_stack:                      UI_Stack(UI_Rect, UI_CLIP_STACK_SIZE),
	id_stack:                        UI_Stack(UI_Id, UI_ID_STACK_SIZE),
	layout_stack:                    UI_Stack(UI_Layout, UI_LAYOUT_STACK_SIZE),

	// RETAINED STATE - Persistent objects
	container_pool:                  [UI_CONTAINER_POOL_SIZE]UI_Pool_Item,
	containers:                      [UI_CONTAINER_POOL_SIZE]UI_Container,
	treenode_pool:                   [UI_TREENODE_POOL_SIZE]UI_Pool_Item,

	// INPUT STATE - Current frame input
	mouse_pos, last_mouse_pos:       UI_Vec2,
	mouse_delta, scroll_delta:       UI_Vec2,
	mouse_down_bits:                 UI_Mouse_Set,
	mouse_pressed_bits:              UI_Mouse_Set,
	mouse_released_bits:             UI_Mouse_Set,
	key_down_bits, key_pressed_bits: UI_Key_Set,

	// TEXT INPUT - For ui_textbox editing
	_text_store:                     [UI_MAX_TEXT_STORE]u8,
	text_input:                      strings.Builder,
	textbox_state:                   textedit.State,
	textbox_offset:                  i32,
}

//==============================================================================
// STACK - Simple fixed-size stack template
//==============================================================================

// UI_Stack - A fixed-size LIFO stack for tracking nested UI elements
// T: element type, N: maximum ui_number of elements
UI_Stack :: struct($T: typeid, $N: int) {
	idx:   i32, // Current ui_number of items
	items: [N]T, // Storage for stack items
}

// _ui_push - Push a value onto the stack
@(private)
_ui_push :: #force_inline proc(stk: ^$T/UI_Stack($V, $N), val: V) {
	assert(stk.idx < len(stk.items))
	stk.items[stk.idx] = val
	stk.idx += 1
}

// _ui_pop - Remove the top value from the stack
@(private)
_ui_pop :: #force_inline proc(stk: ^$T/UI_Stack($V, $N)) {
	assert(stk.idx > 0)
	stk.idx -= 1
}

@(private)
_ui_unclipped_rect := UI_Rect{0, 0, 0x1000000, 0x1000000}

@(private)
_ui_default_style := UI_Style {
	font = nil,
	size = {68, 10},
	padding = 5,
	spacing = 4,
	indent = 24,
	title_height = 24,
	footer_height = 20,
	scrollbar_size = 12,
	thumb_size = 8,
	colors = {
		.TEXT = {230, 230, 230, 255},
		.SELECTION_BG = {90, 90, 90, 255},
		.BORDER = {25, 25, 25, 255},
		.WINDOW_BG = {50, 50, 50, 255},
		.TITLE_BG = {25, 25, 25, 255},
		.TITLE_TEXT = {240, 240, 240, 255},
		.PANEL_BG = {0, 0, 0, 0},
		.BUTTON = {75, 75, 75, 255},
		.BUTTON_HOVER = {95, 95, 95, 255},
		.BUTTON_FOCUS = {115, 115, 115, 255},
		.BASE = {30, 30, 30, 255},
		.BASE_HOVER = {35, 35, 35, 255},
		.BASE_FOCUS = {40, 40, 40, 255},
		.SCROLL_BASE = {43, 43, 43, 255},
		.SCROLL_THUMB = {30, 30, 30, 255},
	},
}

// _ui_expand_rect - Expand a rectangle by a margin
// rect: Original rectangle
// n: Amount to expand in each direction (positive = larger)
// Returns a larger rectangle with the same center
@(private)
_ui_expand_rect :: proc(rect: UI_Rect, n: i32) -> UI_Rect {
	return UI_Rect{rect.x - n, rect.y - n, rect.w + n * 2, rect.h + n * 2}
}

// _ui_intersect_rects - Calculate the intersection of two rectangles
// r1, r2: Rectangles to intersect
// Returns the overlapping area, or zero-area rect if no overlap
@(private)
_ui_intersect_rects :: proc(r1, r2: UI_Rect) -> UI_Rect {
	x1 := max(r1.x, r2.x)
	y1 := max(r1.y, r2.y)
	x2 := min(r1.x + r1.w, r2.x + r2.w)
	y2 := min(r1.y + r1.h, r2.y + r2.h)
	if x2 < x1 {x2 = x1}
	if y2 < y1 {y2 = y1}
	return UI_Rect{x1, y1, x2 - x1, y2 - y1}
}

// _ui_rect_overlaps_vec2 - Check if a point is inside a rectangle
// r: Rectangle to test
// p: Point to check
// Returns true if point is within the rectangle's bounds
@(private)
_ui_rect_overlaps_vec2 :: proc(r: UI_Rect, p: UI_Vec2) -> bool {
	return p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h
}

// _ui_default_draw_frame - Default frame drawing implementation
// Draws a filled rectangle with optional border
@(private)
_ui_default_draw_frame :: proc(ctx: ^UI_Context, rect: UI_Rect, colorid: UI_Color_Type) {
	_ui_draw_rect(ctx, rect, ctx.style.colors[colorid])
	if colorid == .SCROLL_BASE || colorid == .SCROLL_THUMB || colorid == .TITLE_BG {
		return
	}
	if ctx.style.colors[.BORDER].a != 0 { /* draw border */
		_ui_draw_box(ctx, _ui_expand_rect(rect, 1), ctx.style.colors[.BORDER])
	}
}

//==============================================================================
// CORE FUNCTIONS - UI_Context lifecycle and frame management
//==============================================================================

// ui_init - Initialize a UI_Context for use
// Must be called before using the context.
// Optional clipboard callbacks enable Ctrl+C/X/V in textboxes.
@(private)
_ui_init :: proc(
	ctx: ^UI_Context,
	// Callback to set clipboard contents (nil = not supported)
	set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil,
	// Callback to get clipboard contents (nil = not supported)
	get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil,
	// User data passed to clipboard callbacks
	clipboard_user_data: rawptr = nil,
) {
	ctx^ = {} // zero/reset all memory
	ctx.draw_frame = _ui_default_draw_frame // Use default frame drawing
	ctx._style = _ui_default_style // Copy default style
	ctx.style = &ctx._style // Point to our style
	ctx.text_input = strings.builder_from_bytes(ctx._text_store[:])


	// Set up clipboard callbacks for text editing
	ctx.textbox_state.set_clipboard = set_clipboard
	ctx.textbox_state.get_clipboard = get_clipboard
	ctx.textbox_state.clipboard_user_data = clipboard_user_data
}

// ui_begin - Start a new UI frame
// Call this at the start of each frame before building UI.
// Must call input_* functions to provide mouse/keyboard state.
@(private)
_ui_begin :: proc(ctx: ^UI_Context) {
	assert(ctx.text_width != nil, "ctx.text_width is not set")
	assert(ctx.text_height != nil, "ctx.text_height is not set")

	ctx.command_list.idx = 0 // Clear command buffer
	ctx.root_list.idx = 0 // Clear root containers
	ctx.scroll_target = nil // Clear scroll target
	ctx.hover_root = ctx.next_hover_root // Promote hover root
	ctx.next_hover_root = nil // Reset for next frame

	// Calculate mouse delta (movement since last frame)
	ctx.mouse_delta.x = ctx.mouse_pos.x - ctx.last_mouse_pos.x
	ctx.mouse_delta.y = ctx.mouse_pos.y - ctx.last_mouse_pos.y
	ctx.frame += 1 // Increment frame counter
}

// ui_end - Finish building the UI frame
// Call this at the ui_end of each frame after building all UI.
// Processes input, handles scrolling, sorts windows by z-index.
@(private)
_ui_end :: proc(ctx: ^UI_Context) {
	/* check stacks */
	assert(ctx.container_stack.idx == 0)
	assert(ctx.clip_stack.idx == 0)
	assert(ctx.id_stack.idx == 0)
	assert(ctx.layout_stack.idx == 0)

	/* handle scroll input */
	if ctx.scroll_target != nil {
		ctx.scroll_target.scroll.x += ctx.scroll_delta.x
		ctx.scroll_target.scroll.y += ctx.scroll_delta.y
	}

	/* unset focus if focus id was not touched this frame */
	if !ctx.updated_focus {
		ctx.focus_id = 0
	}
	ctx.updated_focus = false

	/* bring hover root to front if mouse was pressed */
	if _ui_mouse_pressed(ctx) &&
	   ctx.next_hover_root != nil &&
	   ctx.next_hover_root.zindex < ctx.last_zindex &&
	   ctx.next_hover_root.zindex >= 0 {
		_ui_bring_to_front(ctx, ctx.next_hover_root)
	}

	/* reset input state */
	ctx.key_pressed_bits = {} // clear
	strings.builder_reset(&ctx.text_input)
	ctx.mouse_pressed_bits = {} // clear
	ctx.mouse_released_bits = {} // clear
	ctx.scroll_delta = UI_Vec2{0, 0}
	ctx.last_mouse_pos = ctx.mouse_pos

	/* sort root containers by zindex */
	n := ctx.root_list.idx
	sort.quick_sort_proc(ctx.root_list.items[:n], proc(a, b: ^UI_Container) -> int {
		return int(a.zindex) - int(b.zindex)
	})

	/* set root container jump commands */
	for i: i32 = 0; i < n; i += 1 {
		cnt := ctx.root_list.items[i]
		/* if this is the first container then make the first command jump to it.
		** otherwise set the previous container's tail to jump to this one */
		if i == 0 {
			cmd := (^UI_Command_Jump)(&ctx.command_list.items[0])
			cmd.dst = rawptr(uintptr(cnt.head) + size_of(UI_Command_Jump))
		} else {
			prev := ctx.root_list.items[i - 1]
			prev.tail.variant.(^UI_Command_Jump).dst = rawptr(
				uintptr(cnt.head) + size_of(UI_Command_Jump),
			)
		}
		/* make the last container's tail jump to the ui_end of command list */
		if i == n - 1 {
			cnt.tail.variant.(^UI_Command_Jump).dst = rawptr(
				&ctx.command_list.items[ctx.command_list.idx],
			)
		}
	}
}

// _ui_set_focus - Set keyboard focus to a widget
// id: The ID of the widget to receive focus
// This makes the widget receive keyboard input
@(private)
_ui_set_focus :: proc(ctx: ^UI_Context, id: UI_Id) {
	ctx.focus_id = id
	ctx.updated_focus = true
}


//==============================================================================
// ID MANAGEMENT - Generate unique IDs for widgets
//==============================================================================
// IDs are used to track widget state (hover, focus, etc.)
// Uses FNV-1a ui_hash to create deterministic IDs from strings/data
//==============================================================================

// _ui_get_id - Generate a unique ID from various sources
@(private)
_ui_get_id :: proc {
	_ui_get_id_string, // From string
	_ui_get_id_bytes, // From byte slice
	_ui_get_id_rawptr, // From pointer + size
	_ui_get_id_uintptr, // From pointer value
}

// _ui_get_id_string - Generate ID from a string
@(private)
_ui_get_id_string :: #force_inline proc(ctx: ^UI_Context, str: string) -> UI_Id {return _ui_get_id_bytes(
		ctx,
		transmute([]byte)str,
	)}

// _ui_get_id_rawptr - Generate ID from raw memory
@(private)
_ui_get_id_rawptr :: #force_inline proc(
	ctx: ^UI_Context,
	data: rawptr,
	size: int,
) -> UI_Id {return _ui_get_id_bytes(ctx, ([^]u8)(data)[:size])}

// _ui_get_id_uintptr - Generate ID from a pointer value
@(private)
_ui_get_id_uintptr :: #force_inline proc(ctx: ^UI_Context, ptr: uintptr) -> UI_Id {
	ptr := ptr
	return _ui_get_id_bytes(ctx, ([^]u8)(&ptr)[:size_of(ptr)])
}

// _ui_get_id_bytes - Core ID generation using FNV-1a ui_hash
// Hashes the bytes along with any parent IDs on the stack
@(private)
_ui_get_id_bytes :: proc(ctx: ^UI_Context, bytes: []byte) -> UI_Id {
	/* 32bit fnv-1a ui_hash */
	UI_HASH_INITIAL :: 2166136261
	ui_hash :: proc(ui_hash: ^UI_Id, data: []byte) {
		size := len(data)
		cptr := ([^]u8)(raw_data(data))
		for ; size > 0; size -= 1 {
			ui_hash^ = UI_Id(u32(ui_hash^) ~ u32(cptr[0])) * 16777619
			cptr = cptr[1:]
		}
	}

	idx := ctx.id_stack.idx
	res := ctx.id_stack.items[idx - 1] if idx > 0 else UI_HASH_INITIAL
	ui_hash(&res, bytes)
	ctx.last_id = res
	return res
}

//==============================================================================
// ID STACK - Push/Pop for nested widget scoping
//==============================================================================

// _ui_push_id - Push an ID onto the stack (for nested scoping)
@(private)
_ui_push_id :: proc {
	_ui_push_id_string, // Push string as ID
	_ui_push_id_bytes, // Push bytes as ID
	_ui_push_id_rawptr, // Push pointer as ID
	_ui_push_id_uintptr, // Push uintptr as ID
}

// _ui_push_id_string - Push a string ID onto the stack
@(private)
_ui_push_id_string :: #force_inline proc(ctx: ^UI_Context, str: string) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, str),
	)}

// _ui_push_id_rawptr - Push a pointer ID onto the stack
@(private)
_ui_push_id_rawptr :: #force_inline proc(ctx: ^UI_Context, data: rawptr, size: int) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, data, size),
	)}

// _ui_push_id_uintptr - Push a uintptr ID onto the stack
@(private)
_ui_push_id_uintptr :: #force_inline proc(ctx: ^UI_Context, ptr: uintptr) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, ptr),
	)}
@(private)
_ui_push_id_bytes :: #force_inline proc(ctx: ^UI_Context, bytes: []byte) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, bytes),
	)}

@(private)
_ui_pop_id :: proc(ctx: ^UI_Context) {
	_ui_pop(&ctx.id_stack)
}

//==============================================================================
// CLIPPING - Control what regions can be drawn to
//==============================================================================
// Clipping restricts drawing to a specific rectangle.
// UI_Stack-based for nested clipping (e.g., scrollable areas).
//==============================================================================

// _ui_push_clip_rect - Push a new clipping rectangle
// rect: New clip rect (intersected with current clip)
@(private)
_ui_push_clip_rect :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	last := _ui_get_clip_rect(ctx)
	_ui_push(&ctx.clip_stack, _ui_intersect_rects(rect, last))
}

// _ui_pop_clip_rect - Pop the current clipping rectangle
// Restores the previous clip rect
@(private)
_ui_pop_clip_rect :: proc(ctx: ^UI_Context) {
	_ui_pop(&ctx.clip_stack)
}

// _ui_get_clip_rect - Get the current clipping rectangle
@(private)
_ui_get_clip_rect :: proc(ctx: ^UI_Context) -> UI_Rect {
	assert(ctx.clip_stack.idx > 0)
	return ctx.clip_stack.items[ctx.clip_stack.idx - 1]
}

// _ui_check_clip - Check if a rectangle is clipped
// r: Rectangle to check
// Returns: NONE (fully visible), PART (partially visible), ALL (fully hidden)
@(private)
_ui_check_clip :: proc(ctx: ^UI_Context, r: UI_Rect) -> UI_Clip {
	cr := _ui_get_clip_rect(ctx)
	if r.x > cr.x + cr.w || r.x + r.w < cr.x || r.y > cr.y + cr.h || r.y + r.h < cr.y {
		return .ALL
	}
	if r.x >= cr.x && r.x + r.w <= cr.x + cr.w && r.y >= cr.y && r.y + r.h <= cr.y + cr.h {
		return .NONE
	}
	return .PART
}

//==============================================================================
// LAYOUT - Widget positioning system
//==============================================================================
// UI_Layout tracks where the next widget should be placed.
// Supports rows, columns, and absolute positioning.
//==============================================================================

// _ui_get_layout - Get the current layout state
@(private)
_ui_get_layout :: proc(ctx: ^UI_Context) -> ^UI_Layout {
	return &ctx.layout_stack.items[ctx.layout_stack.idx - 1]
}

// _ui_push_layout - Push a new layout for a container
@(private)
_ui_push_layout :: proc(ctx: ^UI_Context, body: UI_Rect, scroll: UI_Vec2) {
	layout: UI_Layout
	layout.body = UI_Rect{body.x - scroll.x, body.y - scroll.y, body.w, body.h}
	layout.max = UI_Vec2{-0x1000000, -0x1000000}
	_ui_push(&ctx.layout_stack, layout)
	ui_layout_row(ctx, {0})
}

// _ui_pop_container - Pop container, layout, and ID when exiting a container
@(private)
_ui_pop_container :: proc(ctx: ^UI_Context) {
	cnt := _ui_get_current_container(ctx)
	layout := _ui_get_layout(ctx)
	cnt.content_size.x = layout.max.x - layout.body.x
	cnt.content_size.y = layout.max.y - layout.body.y
	/* _ui_pop container, layout and id */
	_ui_pop(&ctx.container_stack)
	_ui_pop(&ctx.layout_stack)
	_ui_pop_id(ctx)
}

// _ui_get_current_container - Get the currently active container
@(private)
_ui_get_current_container :: proc(ctx: ^UI_Context) -> ^UI_Container {
	assert(ctx.container_stack.idx > 0)
	return ctx.container_stack.items[ctx.container_stack.idx - 1]
}

// _ui_internal_get_container - Get or create a container by ID
@(private)
_ui_internal_get_container :: proc(ctx: ^UI_Context, id: UI_Id, opt: UI_Options) -> ^UI_Container {
	/* try to get existing container from pool */
	idx, ok := _ui_pool_get(ctx, ctx.container_pool[:], id)
	if ok {
		if ctx.containers[idx].open || .CLOSED not_in opt {
			_ui_pool_update(ctx, &ctx.container_pool[idx])
		}
		return &ctx.containers[idx]
	}
	if .CLOSED in opt {return nil}
	/* container not found in pool: ui_init new container */
	idx = _ui_pool_init(ctx, ctx.container_pool[:], id)
	cnt := &ctx.containers[idx]
	cnt^ = {} // clear memory
	cnt.open = true
	_ui_bring_to_front(ctx, cnt)
	return cnt
}

@(private)
_ui_get_container :: proc(ctx: ^UI_Context, name: string, opt := UI_Options{}) -> ^UI_Container {
	id := _ui_get_id(ctx, name)
	return _ui_internal_get_container(ctx, id, opt)
}

// _ui_bring_to_front - Bring a container to the front (top of z-order)
// cnt: UI_Container to bring to front
@(private)
_ui_bring_to_front :: proc(ctx: ^UI_Context, cnt: ^UI_Container) {
	ctx.last_zindex += 1
	cnt.zindex = ctx.last_zindex
}

//==============================================================================
// OBJECT POOLING - Reuse containers and tree nodes
//==============================================================================
// Pools track objects to reuse them instead of allocating new ones.
// Uses LRU-like eviction based on last_update frame ui_number.
//==============================================================================

// _ui_pool_init - Initialize a new pool item (reuse oldest)
// items: Pool to allocate from
// id: ID to assign to the new item
// Returns index of the allocated item
@(private)
_ui_pool_init :: proc(ctx: ^UI_Context, items: []UI_Pool_Item, id: UI_Id) -> int {
	f := ctx.frame
	n := -1
	for _, i in items {
		if items[i].last_update < f {
			f = items[i].last_update
			n = i
		}
	}
	assert(n > -1)
	items[n].id = id
	_ui_pool_update(ctx, &items[n])
	return n
}

// _ui_pool_get - Find an existing item in the pool by ID
// items: Pool to search
// id: ID to look for
// Returns (index, found)
@(private)
_ui_pool_get :: proc(ctx: ^UI_Context, items: []UI_Pool_Item, id: UI_Id) -> (int, bool) {
	for _, i in items {
		if items[i].id == id {
			return i, true
		}
	}
	return -1, false
}

// _ui_pool_update - Mark a pool item as recently used
@(private)
_ui_pool_update :: proc(ctx: ^UI_Context, item: ^UI_Pool_Item) {
	item.last_update = ctx.frame
}

//==============================================================================
// INPUT HANDLERS - Feed external input to the UI
//==============================================================================
// Call these from your game/application's input handlers.
// Call them BEFORE ui_begin() so the UI responds to input for this frame.
//==============================================================================

// _ui_input_mouse_move - Report mouse position to UI
// x, y: UI_Mouse coordinates (typically ui_window-relative)
@(private)
_ui_input_mouse_move :: proc(ctx: ^UI_Context, x, y: i32) {
	ctx.mouse_pos = UI_Vec2{x, y}
}

// _ui_input_mouse_down - Report mouse ui_button press
// x, y: UI_Mouse coordinates, btn: Which ui_button was pressed
@(private)
_ui_input_mouse_down :: proc(ctx: ^UI_Context, x, y: i32, btn: UI_Mouse) {
	_ui_input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits += {btn} // Mark ui_button as held
	ctx.mouse_pressed_bits += {btn} // Mark as just pressed this frame
}

// _ui_input_mouse_up - Report mouse ui_button release
@(private)
_ui_input_mouse_up :: proc(ctx: ^UI_Context, x, y: i32, btn: UI_Mouse) {
	_ui_input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits -= {btn} // Clear held state
	ctx.mouse_released_bits += {btn} // Mark as just released this frame
}

// _ui_input_scroll - Report mouse wheel/scroll input
// x, y: Scroll amount (typically y is vertical scroll)
@(private)
_ui_input_scroll :: proc(ctx: ^UI_Context, x, y: i32) {
	ctx.scroll_delta.x += x
	ctx.scroll_delta.y += y
}

// _ui_input_key_down - Report key press
// key: Which key was pressed
@(private)
_ui_input_key_down :: proc(ctx: ^UI_Context, key: UI_Key) {
	ctx.key_pressed_bits += {key} // Mark as just pressed
	ctx.key_down_bits += {key} // Mark as held
}

// _ui_input_key_up - Report key release
@(private)
_ui_input_key_up :: proc(ctx: ^UI_Context, key: UI_Key) {
	ctx.key_down_bits -= {key} // Clear held state
}

// _ui_input_text - Report character input (for textboxes)
// text: The characters typed this frame (e.g., "abc")
@(private)
_ui_input_text :: proc(ctx: ^UI_Context, text: string) {
	strings.write_string(&ctx.text_input, text)
}

//==============================================================================
// COMMAND LIST - Building the frame's drawing commands
//==============================================================================
// The command list stores all drawing operations for a frame.
// After ui_end(), iterate through commands to actually render the UI.
//==============================================================================

// _ui_push_command - Allocate space for a new command in the command list
// Type: The command type to create
// extra_size: Extra bytes to allocate (for variable-length data like text)
// Returns pointer to the new command
@(private)
_ui_push_command :: proc(ctx: ^UI_Context, $Type: typeid, extra_size := 0) -> ^Type {
	size := i32(size_of(Type) + extra_size)
	cmd := transmute(^Type)&ctx.command_list.items[ctx.command_list.idx]
	assert(ctx.command_list.idx + size < UI_COMMAND_LIST_SIZE)
	ctx.command_list.idx += size
	cmd.variant = cmd
	cmd.size = size
	return cmd
}

// _ui_next_command - Iterate to the next command in the list
// pcmd: Pointer to current command pointer (will be updated)
// Returns true if there is a next command, false at ui_end of list
@(private)
_ui_next_command :: proc "contextless" (ctx: ^UI_Context, pcmd: ^^UI_Command) -> bool {
	cmd := pcmd^
	defer pcmd^ = cmd
	if cmd != nil {
		cmd = (^UI_Command)(uintptr(cmd) + uintptr(cmd.size))
	} else {
		cmd = (^UI_Command)(&ctx.command_list.items[0])
	}
	ui_invalid_command :: #force_inline proc "contextless" (ctx: ^UI_Context) -> ^UI_Command {
		return (^UI_Command)(&ctx.command_list.items[ctx.command_list.idx])
	}
	for cmd != ui_invalid_command(ctx) {
		if jmp, ok := cmd.variant.(^UI_Command_Jump); ok {
			cmd = (^UI_Command)(jmp.dst)
			continue
		}
		return true
	}
	return false
}

// _ui_next_command_iterator - Iterate through commands returning the variant
// Convenience wrapper around _ui_next_command
@(private)
_ui_next_command_iterator :: proc "contextless" (
	ctx: ^UI_Context,
	pcm: ^^UI_Command,
) -> (
	UI_Command_Variant,
	bool,
) {
	if _ui_next_command(ctx, pcm) {
		return pcm^.variant, true
	}
	return nil, false
}

// _ui_push_jump - Add a jump command (for container flow control)
@(private)
_ui_push_jump :: proc(ctx: ^UI_Context, dst: ^UI_Command) -> ^UI_Command {
	cmd := _ui_push_command(ctx, UI_Command_Jump)
	cmd.dst = dst
	return cmd
}

// _ui_set_clip - Add a clipping rectangle command
@(private)
_ui_set_clip :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	cmd := _ui_push_command(ctx, UI_Command_Clip)
	cmd.rect = rect
}

// _ui_draw_rect - Add a filled rectangle command
@(private)
_ui_draw_rect :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color) {
	rect := rect
	rect = _ui_intersect_rects(rect, _ui_get_clip_rect(ctx))
	if rect.w > 0 && rect.h > 0 {
		cmd := _ui_push_command(ctx, UI_Command_Rect)
		cmd.rect = rect
		cmd.color = color
	}
}

// _ui_draw_box - Add a border/box outline command
// Draws 4 rectangles to form a border around the rect
@(private)
_ui_draw_box :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color) {
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y + rect.h - 1, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x, rect.y, 1, rect.h}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + rect.w - 1, rect.y, 1, rect.h}, color)
}

// _ui_draw_text - Add a text drawing command
// Checks clipping and handles partial visibility
@(private)
_ui_draw_text :: proc(ctx: ^UI_Context, font: UI_Font, str: string, pos: UI_Vec2, color: UI_Color) {
	rect := UI_Rect{pos.x, pos.y, ctx.text_width(font, str), ctx.text_height(font)}
	clipped := _ui_check_clip(ctx, rect)
	switch clipped {
	case .NONE: // okay
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	/* add command */
	text_cmd := _ui_push_command(ctx, UI_Command_Text, len(str))
	text_cmd.pos = pos
	text_cmd.color = color
	text_cmd.font = font
	/* copy string */
	dst_str := ([^]byte)(text_cmd)[size_of(UI_Command_Text):][:len(str)]
	copy(dst_str, str)
	text_cmd.str = string(dst_str)
	/* reset clipping if it was set */
	if clipped != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

// _ui_draw_icon - Add an icon drawing command
// id: Which icon to draw, rect: Position and size, color: UI_Icon color
@(private)
_ui_draw_icon :: proc(ctx: ^UI_Context, id: UI_Icon, rect: UI_Rect, color: UI_Color) {
	/* do clip command if the rect isn't fully contained within the cliprect */
	clipped := _ui_check_clip(ctx, rect)
	switch clipped {
	case .NONE: // okay
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	/* do icon command */
	cmd := _ui_push_command(ctx, UI_Command_Icon)
	cmd.id = id
	cmd.rect = rect
	cmd.color = color
	/* reset clipping if it was set */
	if clipped != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

//==============================================================================
// LAYOUT FUNCTIONS - Widget positioning
//==============================================================================
// These functions control how widgets are positioned.
// Use before calling widget functions.
//==============================================================================

// _ui_layout_begin_column - Start a new column layout
// Widgets will be placed vertically until _ui_layout_end_column
@(private)
_ui_layout_begin_column :: proc(ctx: ^UI_Context) {
	_ui_push_layout(ctx, _ui_layout_next(ctx), UI_Vec2{0, 0})
}

// _ui_layout_end_column - End the current column layout
// Merges column dimensions back into parent layout
@(private)
_ui_layout_end_column :: proc(ctx: ^UI_Context) {
	b := _ui_get_layout(ctx)
	_ui_pop(&ctx.layout_stack)
	/* inherit position/next_row/max from child layout if they are greater */
	a := _ui_get_layout(ctx)
	a.position.x = max(a.position.x, b.position.x + b.body.x - a.body.x)
	a.next_row = max(a.next_row, b.next_row + b.body.y - a.body.y)
	a.max.x = max(a.max.x, b.max.x)
	a.max.y = max(a.max.y, b.max.y)
}

// ui_layout_column - Scoped column (use in if-statement)
@(deferred_in = _ui_layout_end_column)
ui_layout_column :: proc(ctx: ^UI_Context) -> bool {
	_ui_layout_begin_column(ctx)
	return true
}

// ui_layout_row - Start a horizontal row layout
// widths: Array of column widths (nil = auto-size each)
// height: Fixed height for all items (0 = auto)
ui_layout_row :: proc(ctx: ^UI_Context, widths: []i32, height: i32 = 0) {
	layout := _ui_get_layout(ctx)
	items := len(widths)
	if len(widths) > 0 {
		items = copy(layout.widths[:], widths[:])
	}
	layout.items = i32(items)
	layout.position = UI_Vec2{layout.indent, layout.next_row}
	layout.size.y = height
	layout.item_index = 0
}

// _ui_layout_row_items - Start a row with a fixed ui_number of items
// items: Number of items in the row
// height: Fixed height for all items (0 = auto)
@(private)
_ui_layout_row_items :: proc(ctx: ^UI_Context, items: i32, height: i32 = 0) {
	layout := _ui_get_layout(ctx)
	layout.items = items
	layout.position = UI_Vec2{layout.indent, layout.next_row}
	layout.size.y = height
	layout.item_index = 0
}


// _ui_layout_width - Set the width for the next widget
@(private)
_ui_layout_width :: proc(ctx: ^UI_Context, width: i32) {
	_ui_get_layout(ctx).size.x = width
}

// _ui_layout_height - Set the height for the next widget
@(private)
_ui_layout_height :: proc(ctx: ^UI_Context, height: i32) {
	_ui_get_layout(ctx).size.y = height
}

// _ui_layout_set_next - Set explicit position/size for next widget
// r: Rectangle to use
// relative: If true, position is relative to current position
@(private)
_ui_layout_set_next :: proc(ctx: ^UI_Context, r: UI_Rect, relative: bool) {
	layout := _ui_get_layout(ctx)
	layout.next = r
	layout.next_type = .RELATIVE if relative else .ABSOLUTE
}

// _ui_layout_next - Get the rectangle for the next widget
// This is called automatically by widget functions
@(private)
_ui_layout_next :: proc(ctx: ^UI_Context) -> (res: UI_Rect) {
	layout := _ui_get_layout(ctx)
	style := ctx.style
	defer ctx.last_rect = res

	if layout.next_type != .NONE {
		/* handle rect set by `_ui_layout_set_next` */
		type := layout.next_type
		layout.next_type = .NONE
		res = layout.next
		if type == .ABSOLUTE {
			return
		}
	} else {
		/* handle next row */
		if layout.item_index == layout.items {
			_ui_layout_row_items(ctx, layout.items, layout.size.y)
		}

		/* position */
		res.x = layout.position.x
		res.y = layout.position.y

		/* size */
		res.w = layout.items > 0 ? layout.widths[layout.item_index] : layout.size.x
		res.h = layout.size.y
		if res.w == 0 {res.w = style.size.x + style.padding * 2}
		if res.h == 0 {res.h = style.size.y + style.padding * 2}
		if res.w < 0 {res.w += layout.body.w - res.x + 1}
		if res.h < 0 {res.h += layout.body.h - res.y + 1}

		layout.item_index += 1
	}

	/* update position */
	layout.position.x += res.w + style.spacing
	layout.next_row = max(layout.next_row, res.y + res.h + style.spacing)

	/* apply body offset */
	res.x += layout.body.x
	res.y += layout.body.y

	/* update max position */
	layout.max.x = max(layout.max.x, res.x + res.w)
	layout.max.y = max(layout.max.y, res.y + res.h)
	return
}

//==============================================================================
// CONTROL HELPERS - Internal widget rendering and interaction
//==============================================================================
// These are helper functions used by widget implementations.
//==============================================================================

// _ui_in_hover_root - Check if current container is in the hover root
// Used to determine if mouse input should be processed
@(private)
_ui_in_hover_root :: proc(ctx: ^UI_Context) -> bool {
	for i := ctx.container_stack.idx - 1; i >= 0; i -= 1 {
		if ctx.container_stack.items[i] == ctx.hover_root {
			return true
		}
		/* only root containers have their `head` field set; stop searching if we've
		** reached the current root container */
		if ctx.container_stack.items[i].head != nil {
			break
		}
	}
	return false
}

// _ui_draw_control_frame - Draw the background frame for a control
// id: Widget ID, rect: Position/size, colorid: Base color type
// Automatically adjusts for hover/focus state
@(private)
_ui_draw_control_frame :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
	rect: UI_Rect,
	colorid: UI_Color_Type,
	opt := UI_Options{},
) {
	if .NO_FRAME in opt {
		return
	}
	assert(colorid == .BUTTON || colorid == .BASE)
	colorid := colorid
	colorid = UI_Color_Type(
		int(colorid) + int((ctx.focus_id == id) ? 2 : (ctx.hover_id == id) ? 1 : 0),
	)
	ctx.draw_frame(ctx, rect, colorid)
}

// _ui_draw_control_text - Draw text centered in a control area
// Handles alignment options (center, right, left)
@(private)
_ui_draw_control_text :: proc(
	ctx: ^UI_Context,
	str: string,
	rect: UI_Rect,
	colorid: UI_Color_Type,
	opt := UI_Options{},
) {
	pos: UI_Vec2
	font := ctx.style.font
	tw := ctx.text_width(font, str)
	_ui_push_clip_rect(ctx, rect)
	pos.y = rect.y + (rect.h - ctx.text_height(font)) / 2
	if .ALIGN_CENTER in opt {
		pos.x = rect.x + (rect.w - tw) / 2
	} else if .ALIGN_RIGHT in opt {
		pos.x = rect.x + rect.w - tw - ctx.style.padding
	} else {
		pos.x = rect.x + ctx.style.padding
	}
	_ui_draw_text(ctx, font, str, pos, ctx.style.colors[colorid])
	_ui_pop_clip_rect(ctx)
}

// _ui_mouse_over - Check if mouse is over a given rectangle
// rect: Rectangle to check
// Returns true if mouse is over the rect and not clipped
@(private)
_ui_mouse_over :: proc(ctx: ^UI_Context, rect: UI_Rect) -> bool {
	return(
		_ui_rect_overlaps_vec2(rect, ctx.mouse_pos) &&
		_ui_rect_overlaps_vec2(_ui_get_clip_rect(ctx), ctx.mouse_pos) &&
		_ui_in_hover_root(ctx) \
	)
}

// _ui_update_control - Update widget hover/focus state based on mouse input
// id: Widget ID, rect: Widget rectangle, opt: UI_Options
// Handles hover detection, focus changes, and click handling
@(private)
_ui_update_control :: proc(ctx: ^UI_Context, id: UI_Id, rect: UI_Rect, opt := UI_Options{}) {
	mouseover := _ui_mouse_over(ctx, rect)

	if ctx.focus_id == id {
		ctx.updated_focus = true
	}
	if .NO_INTERACT in opt {
		return
	}
	if mouseover && !_ui_mouse_down(ctx) {
		ctx.hover_id = id
	}

	if ctx.focus_id == id {
		if _ui_mouse_pressed(ctx) && !mouseover {
			_ui_set_focus(ctx, 0)
		}
		if !_ui_mouse_down(ctx) && .HOLD_FOCUS not_in opt {
			_ui_set_focus(ctx, 0)
		}
	}

	if ctx.hover_id == id {
		if _ui_mouse_pressed(ctx) {
			_ui_set_focus(ctx, id)
		} else if !mouseover {
			ctx.hover_id = 0
		}
	}
}

//==============================================================================
// WIDGET FUNCTIONS - UI building blocks
//==============================================================================
// These are the main API functions you call to build your UI.
// Each widget is placed according to the current layout.
//==============================================================================

// text - Draw multi-line word-wrapped text
// Automatically wraps text to fit the available width
ui_text :: proc(ctx: ^UI_Context, text: string) {
	text := text
	font := ctx.style.font
	color := ctx.style.colors[.TEXT]
	_ui_layout_begin_column(ctx)
	ui_layout_row(ctx, {-1}, ctx.text_height(font))
	for len(text) > 0 {
		w: i32
		start: int
		ui_end: int = len(text)
		r := _ui_layout_next(ctx)
		for ch, i in text {
			if ch == ' ' || ch == '\n' {
				word := text[start:i]
				w += ctx.text_width(font, word)
				if w > r.w && start != 0 {
					ui_end = start
					break
				}
				w += ctx.text_width(font, text[i:i + 1])
				if ch == '\n' {
					ui_end = i + 1
					break
				}
				start = i + 1
			}
		}
		_ui_draw_text(ctx, font, text[:ui_end], UI_Vec2{r.x, r.y}, color)
		text = text[ui_end:]
	}
	_ui_layout_end_column(ctx)
}

// ui_label - Draw a single-line non-interactive text ui_label
// Used for displaying read-only information
ui_label :: proc(ctx: ^UI_Context, text: string) {
	_ui_draw_control_text(ctx, text, _ui_layout_next(ctx), .TEXT)
}

// ui_button - Create a clickable ui_button widget
// ui_label: Text to display on the ui_button
// icon: Optional icon to display
// Returns UI_Result_Set with SUBMIT when ui_button is clicked
ui_button :: proc(
	ctx: ^UI_Context,
	ui_label: string,
	icon: UI_Icon = .NONE,
	opt: UI_Options = {.ALIGN_CENTER},
) -> (
	res: UI_Result_Set,
) {
	id := len(ui_label) > 0 ? _ui_get_id(ctx, ui_label) : _ui_get_id(ctx, uintptr(icon))
	r := _ui_layout_next(ctx)
	_ui_update_control(ctx, id, r, opt)
	/* handle click */
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		res += {.SUBMIT}
	}
	/* draw */
	_ui_draw_control_frame(ctx, id, r, .BUTTON, opt)
	if len(ui_label) > 0 {
		_ui_draw_control_text(ctx, ui_label, r, .TEXT, opt)
	}
	if icon != .NONE {
		_ui_draw_icon(ctx, icon, r, ctx.style.colors[.TEXT])
	}
	return
}

// ui_checkbox - Create a toggleable ui_checkbox
// ui_label: Text ui_label next to the ui_checkbox
// state: Pointer to bool - true = checked, false = unchecked
// Returns UI_Result_Set with CHANGE when state changes
ui_checkbox :: proc(ctx: ^UI_Context, ui_label: string, state: ^bool) -> (res: UI_Result_Set) {
	id := _ui_get_id(ctx, uintptr(state))
	r := _ui_layout_next(ctx)
	box := UI_Rect{r.x, r.y, r.h, r.h}
	_ui_update_control(ctx, id, r, {})
	/* handle click */
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.CHANGE}
		state^ = !state^
	}
	/* draw */
	_ui_draw_control_frame(ctx, id, box, .BASE, {})
	if state^ {
		_ui_draw_icon(ctx, .CHECK, box, ctx.style.colors[.TEXT])
	}
	r = UI_Rect{r.x + box.w, r.y, r.w - box.w, r.h}
	_ui_draw_control_text(ctx, ui_label, r, .TEXT)
	return
}

// _ui_textbox_raw - Low-level text input field
// textbuf: Buffer containing the text
// textlen: Pointer to text length (will be updated)
// id: Widget ID
// r: Rectangle area
// Returns UI_Result_Set with CHANGE on text modification, SUBMIT on Enter
@(private)
_ui_textbox_raw :: proc(
	ctx: ^UI_Context,
	textbuf: []u8,
	textlen: ^int,
	id: UI_Id,
	r: UI_Rect,
	opt := UI_Options{},
) -> (
	res: UI_Result_Set,
) {
	_ui_update_control(ctx, id, r, opt | {.HOLD_FOCUS})

	font := ctx.style.font

	if ctx.focus_id == id {
		/* create a builder backed by the user's buffer */
		builder := strings.builder_from_bytes(textbuf)
		non_zero_resize(&builder.buf, textlen^)
		ctx.textbox_state.builder = &builder
		if ctx.textbox_state.id != u64(id) {
			ctx.textbox_state.id = u64(id)
			ctx.textbox_state.selection = {}
		}

		/* check selection bounds */
		if ctx.textbox_state.selection[0] > textlen^ || ctx.textbox_state.selection[1] > textlen^ {
			ctx.textbox_state.selection = {}
		}

		/* handle text input */
		if strings.builder_len(ctx.text_input) > 0 {
			if textedit.input_text(&ctx.textbox_state, strings.to_string(ctx.text_input)) > 0 {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		/* handle ctrl+a */
		if .A in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			ctx.textbox_state.selection = {textlen^, 0}
		}
		/* handle ctrl+x */
		if .X in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			if textedit.cut(&ctx.textbox_state) {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		/* handle ctrl+c */
		if .C in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			textedit.copy(&ctx.textbox_state)
		}
		/* handle ctrl+v */
		if .V in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			if textedit.paste(&ctx.textbox_state) {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		/* handle left/right */
		if .LEFT in ctx.key_pressed_bits {
			move: textedit.Translation = .Word_Left if .CTRL in ctx.key_down_bits else .Left
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, move)
			} else {
				textedit.move_to(&ctx.textbox_state, move)
			}
		}
		if .RIGHT in ctx.key_pressed_bits {
			move: textedit.Translation = .Word_Right if .CTRL in ctx.key_down_bits else .Right
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, move)
			} else {
				textedit.move_to(&ctx.textbox_state, move)
			}
		}
		/* handle home/ui_end */
		if .HOME in ctx.key_pressed_bits {
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, .Start)
			} else {
				textedit.move_to(&ctx.textbox_state, .Start)
			}
		}
		if .END in ctx.key_pressed_bits {
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, .End)
			} else {
				textedit.move_to(&ctx.textbox_state, .End)
			}
		}
		/* handle backspace/delete */
		if .BACKSPACE in ctx.key_pressed_bits && textlen^ > 0 {
			move: textedit.Translation = .Word_Left if .CTRL in ctx.key_down_bits else .Left
			textedit.delete_to(&ctx.textbox_state, move)
			textlen^ = strings.builder_len(builder)
			res += {.CHANGE}
		}
		if .DELETE in ctx.key_pressed_bits && textlen^ > 0 {
			move: textedit.Translation = .Word_Right if .CTRL in ctx.key_down_bits else .Right
			textedit.delete_to(&ctx.textbox_state, move)
			textlen^ = strings.builder_len(builder)
			res += {.CHANGE}
		}
		/* handle return */
		if .RETURN in ctx.key_pressed_bits {
			_ui_set_focus(ctx, 0)
			res += {.SUBMIT}
		}

		/* handle click/drag */
		if .LEFT in ctx.mouse_down_bits {
			idx := textlen^
			for i in 0 ..< textlen^ {
				/* skip continuation bytes */
				if textbuf[i] >= 0x80 && textbuf[i] < 0xc0 {
					continue
				}
				if ctx.mouse_pos.x <
				   r.x + ctx.textbox_offset + ctx.text_width(font, string(textbuf[:i])) {
					idx = i
					break
				}
			}
			ctx.textbox_state.selection[0] = idx
			if .LEFT in ctx.mouse_pressed_bits && .SHIFT not_in ctx.key_down_bits {
				ctx.textbox_state.selection[1] = idx
			}
		}
	}

	textstr := string(textbuf[:textlen^])

	/* draw */
	_ui_draw_control_frame(ctx, id, r, .BASE, opt)
	if ctx.focus_id == id {
		text_color := ctx.style.colors[.TEXT]
		sel_color := ctx.style.colors[.SELECTION_BG]
		textw := ctx.text_width(font, textstr)
		texth := ctx.text_height(font)
		headx := ctx.text_width(font, textstr[:ctx.textbox_state.selection[0]])
		tailx := ctx.text_width(font, textstr[:ctx.textbox_state.selection[1]])
		ofmin := max(ctx.style.padding - headx, r.w - textw - ctx.style.padding)
		ofmax := min(r.w - headx - ctx.style.padding, ctx.style.padding)
		ctx.textbox_offset = clamp(ctx.textbox_offset, ofmin, ofmax)
		textx := r.x + ctx.textbox_offset
		texty := r.y + (r.h - texth) / 2
		_ui_push_clip_rect(ctx, r)
		_ui_draw_rect(
			ctx,
			UI_Rect{textx + min(headx, tailx), texty, abs(headx - tailx), texth},
			sel_color,
		)
		_ui_draw_text(ctx, font, textstr, UI_Vec2{textx, texty}, text_color)
		_ui_draw_rect(ctx, UI_Rect{textx + headx, texty, 1, texth}, text_color)
		_ui_pop_clip_rect(ctx)
	} else {
		_ui_draw_control_text(ctx, textstr, r, .TEXT, opt)
	}

	return
}

// _ui_parse_real - Parse a string to a UI_Real (f32) value
@(private)
_ui_parse_real :: #force_inline proc(s: string) -> (UI_Real, bool) {
	f, ok := strconv.parse_f64(s)
	return UI_Real(f), ok
}

// _ui_number_textbox - Internal handler for editing ui_number values via text input
// Activates when shift+clicking on a ui_slider or ui_number widget
// Returns true if in text editing mode
@(private)
_ui_number_textbox :: proc(ctx: ^UI_Context, value: ^UI_Real, r: UI_Rect, id: UI_Id, fmt_string: string) -> bool {
	if ctx.mouse_pressed_bits == {.LEFT} && .SHIFT in ctx.key_down_bits && ctx.hover_id == id {
		ctx.number_edit_id = id
		nstr := fmt.bprintf(ctx.number_edit_buf[:], fmt_string, value^)
		ctx.number_edit_len = len(nstr)
	}
	if ctx.number_edit_id == id {
		res := _ui_textbox_raw(ctx, ctx.number_edit_buf[:], &ctx.number_edit_len, id, r, {})
		if .SUBMIT in res || ctx.focus_id != id {
			value^, _ = _ui_parse_real(string(ctx.number_edit_buf[:ctx.number_edit_len]))
			ctx.number_edit_id = 0
		} else {
			return true
		}
	}
	return false
}

// ui_textbox - Create a text input field
// buf: Buffer to hold/edit text, textlen: Pointer to current text length
// Returns UI_Result_Set with CHANGE on edit, SUBMIT on Enter
ui_textbox :: proc(ctx: ^UI_Context, buf: []u8, textlen: ^int, opt := UI_Options{}) -> UI_Result_Set {
	id := _ui_get_id(ctx, uintptr(&buf[0]))
	r := _ui_layout_next(ctx)
	return _ui_textbox_raw(ctx, buf, textlen, id, r, opt)
}

// ui_slider - Create a horizontal ui_slider widget
// value: Pointer to current value (modified by dragging or text input)
// low: Minimum value
// high: Maximum value
// step: Optional step value (0.0 = no stepping)
// fmt_string: Format string for displaying value (e.g., "%.2f")
// Click and drag to change value, or click to edit as text
// Returns UI_Result_Set with CHANGE when value changes
ui_slider :: proc(
	ctx: ^UI_Context,
	value: ^UI_Real,
	low, high: UI_Real,
	step: UI_Real = 0.0,
	fmt_string: string = UI_SLIDER_FMT,
	opt: UI_Options = {.ALIGN_CENTER},
) -> (
	res: UI_Result_Set,
) {
	last := value^
	v := last
	id := _ui_get_id(ctx, uintptr(value))
	base := _ui_layout_next(ctx)

	/* handle text input mode */
	if _ui_number_textbox(ctx, &v, base, id, fmt_string) {
		return
	}

	/* handle normal mode */
	_ui_update_control(ctx, id, base, opt)

	/* handle input */
	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} {
		v = low + UI_Real(ctx.mouse_pos.x - base.x) * (high - low) / UI_Real(base.w)
		if step != 0.0 {
			v = math.floor((v + step / 2) / step) * step
		}
	}
	/* clamp and store value, update res */
	v = clamp(v, low, high); value^ = v
	if last != v {
		res += {.CHANGE}
	}

	/* draw base */
	_ui_draw_control_frame(ctx, id, base, .BASE, opt)
	/* draw thumb */
	w := ctx.style.thumb_size
	x := i32((v - low) * UI_Real(base.w - w) / (high - low))
	thumb := UI_Rect{base.x + x, base.y, w, base.h}
	_ui_draw_control_frame(ctx, id, thumb, .BUTTON, opt)
	/* draw text  */
	text_buf: [4096]byte
	_ui_draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, v), base, .TEXT, opt)

	return
}

// ui_number - Create a numeric input field with +/- buttons
// value: Pointer to current value
// step: Amount to increment/decrement on ui_button click
// fmt_string: Format string for displaying value
// Click +/- buttons or edit text directly
// Returns UI_Result_Set with CHANGE when value changes
ui_number :: proc(
	ctx: ^UI_Context,
	value: ^UI_Real,
	step: UI_Real,
	fmt_string: string = UI_SLIDER_FMT,
	opt: UI_Options = {.ALIGN_CENTER},
) -> (
	res: UI_Result_Set,
) {
	id := _ui_get_id(ctx, uintptr(value))
	base := _ui_layout_next(ctx)
	last := value^

	/* handle text input mode */
	if _ui_number_textbox(ctx, value, base, id, fmt_string) {
		return
	}

	/* handle normal mode */
	_ui_update_control(ctx, id, base, opt)

	/* handle input */
	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} {
		value^ += UI_Real(ctx.mouse_delta.x) * step
	}
	/* set flag if value changed */
	if value^ != last {
		res += {.CHANGE}
	}

	/* draw base */
	_ui_draw_control_frame(ctx, id, base, .BASE, opt)
	/* draw text  */
	text_buf: [4096]byte
	_ui_draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, value^), base, .TEXT, opt)

	return
}

// _ui_header_internal - Internal implementation for ui_header/ui_treenode toggle
// is_treenode: If true, behaves like tree node (with indentation)
@(private)
_ui_header_internal :: proc(ctx: ^UI_Context, ui_label: string, is_treenode: bool, opt := UI_Options{}) -> UI_Result_Set {
	id := _ui_get_id(ctx, ui_label)
	idx, active := _ui_pool_get(ctx, ctx.treenode_pool[:], id)
	expanded := .EXPANDED in opt ? !active : active
	ui_layout_row(ctx, {-1})
	r := _ui_layout_next(ctx)
	_ui_update_control(ctx, id, r, {})
	/* handle click */
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		active = !active
	}
	/* update pool ref */
	if idx >= 0 {
		if active {
			_ui_pool_update(ctx, &ctx.treenode_pool[idx])
		} else {
			ctx.treenode_pool[idx] = {}
		}
	} else if active {
		_ui_pool_init(ctx, ctx.treenode_pool[:], id)
	}
	/* draw */
	if is_treenode {
		if ctx.hover_id == id {
			ctx.draw_frame(ctx, r, .BUTTON_HOVER)
		}
	} else {
		_ui_draw_control_frame(ctx, id, r, .BUTTON)
	}
	_ui_draw_icon(
		ctx,
		expanded ? .EXPANDED : .COLLAPSED,
		UI_Rect{r.x, r.y, r.h, r.h},
		ctx.style.colors[.TEXT],
	)
	r.x += r.h - ctx.style.padding
	r.w -= r.h - ctx.style.padding
	_ui_draw_control_text(ctx, ui_label, r, .TEXT)
	return expanded ? {.ACTIVE} : {}
}

// ui_header - Simple non-collapsible ui_header (like tree node without children)
ui_header :: proc(ctx: ^UI_Context, ui_label: string, opt := UI_Options{}) -> UI_Result_Set {
	return _ui_header_internal(ctx, ui_label, false, opt)
}

//==============================================================================
// TREENODE FUNCTIONS - Collapsible tree nodes
//==============================================================================
// Tree nodes are collapsible containers with a clickable ui_header.
// Use the scoped version (ui_treenode()) in if-statements.
//==============================================================================

// _ui_begin_treenode - Start a collapsible tree node
// ui_label: Text to display in the ui_header
// opt: UI_Options like EXPANDED (starts open)
// Returns UI_Result_Set with ACTIVE when node is expanded
// When ACTIVE is returned, add widgets inside the if-block
@(private)
_ui_begin_treenode :: proc(ctx: ^UI_Context, ui_label: string, opt := UI_Options{}) -> UI_Result_Set {
	res := _ui_header_internal(ctx, ui_label, true, opt)
	if .ACTIVE in res {
		_ui_get_layout(ctx).indent += ctx.style.indent
		_ui_push(&ctx.id_stack, ctx.last_id)
	}
	return res
}

// _ui_end_treenode - Finish building the current tree node
@(private)
_ui_end_treenode :: proc(ctx: ^UI_Context) {
	_ui_get_layout(ctx).indent -= ctx.style.indent
	_ui_pop_id(ctx)
}


// _ui_scoped_end_treenode - Deferred cleanup for scoped ui_treenode
// Automatically called when the ui_treenode if-block exits
@(private)
_ui_scoped_end_treenode :: proc(ctx: ^UI_Context, _: string, _: UI_Options, result_set: UI_Result_Set) {
	if result_set != nil {
		_ui_end_treenode(ctx)
	}
}

/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = _ui_scoped_end_treenode)
// ui_treenode - Scoped helper for tree nodes
// Use in if-statement: if ui_treenode(ctx, "Label") { ... add widgets ... }
// Returns UI_Result_Set - check for .ACTIVE to know if expanded
ui_treenode :: proc(ctx: ^UI_Context, ui_label: string, opt := UI_Options{}) -> UI_Result_Set {
	return _ui_begin_treenode(ctx, ui_label, opt)
}


// _ui_scrollbar - Internal _ui_scrollbar implementation
// cnt: UI_Container, _b: Body rect, cs: Content size, id_string: ID, i: Axis (0=x, 1=y)
@(private)
_ui_scrollbar :: proc(ctx: ^UI_Context, cnt: ^UI_Container, _b: ^UI_Rect, cs: UI_Vec2, id_string: string, i: int) {
	b := (^struct {
			pos, size: [2]i32,
		})(_b)
	#assert(size_of(b^) == size_of(_b^))

	/* only add _ui_scrollbar if content size is larger than body */
	maxscroll := cs[i] - b.size[i]
	contentsize := b.size[i]
	if maxscroll > 0 && contentsize > 0 {
		id := _ui_get_id(ctx, id_string)

		/* get sizing / positioning */
		base := b^
		base.pos[1 - i] = b.pos[1 - i] + b.size[1 - i]
		base.size[1 - i] = ctx.style.scrollbar_size

		/* handle input */
		_ui_update_control(ctx, id, transmute(UI_Rect)base)
		if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
			cnt.scroll[i] += ctx.mouse_delta[i] * cs[i] / base.size[i]
		}
		/* clamp scroll to limits */
		cnt.scroll[i] = clamp(cnt.scroll[i], 0, maxscroll)

		/* draw base and thumb */
		ctx.draw_frame(ctx, transmute(UI_Rect)base, .SCROLL_BASE)
		thumb := base
		thumb.size[i] = max(ctx.style.thumb_size, base.size[i] * b.size[i] / cs[i])
		thumb.pos[i] += cnt.scroll[i] * (base.size[i] - thumb.size[i]) / maxscroll
		ctx.draw_frame(ctx, transmute(UI_Rect)thumb, .SCROLL_THUMB)

		/* set this as the scroll_target (will get scrolled on mousewheel) */
		/* if the mouse is over it */
		if _ui_mouse_over(ctx, transmute(UI_Rect)b^) {
			ctx.scroll_target = cnt
		}
	} else {
		cnt.scroll[i] = 0
	}
}

// _ui_scrollbars - Add _ui_scrollbars to a container if content overflows
// cnt: UI_Container to add _ui_scrollbars to, body: Pointer to body rect (may be resized)
@(private)
_ui_scrollbars :: proc(ctx: ^UI_Context, cnt: ^UI_Container, body: ^UI_Rect) {
	sz := ctx.style.scrollbar_size
	cs := cnt.content_size
	cs.x += ctx.style.padding * 2
	cs.y += ctx.style.padding * 2
	_ui_push_clip_rect(ctx, body^)
	/* resize body to make room for _ui_scrollbars */
	if cs.y > cnt.body.h {body.w -= sz}
	if cs.x > cnt.body.w {body.h -= sz}
	/* to create a horizontal or vertical _ui_scrollbar almost-identical code is
	** used; only the references to `x|y` `w|h` need to be switched */
	_ui_scrollbar(ctx, cnt, body, cs, "!scrollbarv", 1) // 1 = y,h
	_ui_scrollbar(ctx, cnt, body, cs, "!scrollbarh", 0) // 0 = x,w
	_ui_pop_clip_rect(ctx)
}

// _ui_push_container_body - Set up the content area of a container
@(private)
_ui_push_container_body :: proc(ctx: ^UI_Context, cnt: ^UI_Container, body: UI_Rect, opt := UI_Options{}) {
	body := body
	if .NO_SCROLL not_in opt {
		_ui_scrollbars(ctx, cnt, &body)
	}
	_ui_push_layout(ctx, _ui_expand_rect(body, -ctx.style.padding), cnt.scroll)
	cnt.body = body
}

// _ui_begin_root_container - Start a root-level container (ui_window/ui_popup)
@(private)
_ui_begin_root_container :: proc(ctx: ^UI_Context, cnt: ^UI_Container) {
	_ui_push(&ctx.container_stack, cnt)
	/* _ui_push container to roots list and _ui_push head command */
	_ui_push(&ctx.root_list, cnt)
	cnt.head = _ui_push_jump(ctx, nil)
	/* set as hover root if the mouse is overlapping this container and it has a
	** higher zindex than the current hover root */
	if _ui_rect_overlaps_vec2(cnt.rect, ctx.mouse_pos) &&
	   (ctx.next_hover_root == nil || cnt.zindex > ctx.next_hover_root.zindex) {
		ctx.next_hover_root = cnt
	}
	/* clipping is reset here in case a root-container is made within
	** another root-containers's ui_begin/ui_end block; this prevents the inner
	** root-container being clipped to the outer */
	_ui_push(&ctx.clip_stack, _ui_unclipped_rect)
}

// _ui_end_root_container - Finish a root container and set up jump commands
@(private)
_ui_end_root_container :: proc(ctx: ^UI_Context) {
	/* _ui_push tail 'goto' jump command and set head 'skip' command. the final steps
	** on initing these are done in ui_end() */
	cnt := _ui_get_current_container(ctx)
	cnt.tail = _ui_push_jump(ctx, nil)
	cnt.head.variant.(^UI_Command_Jump).dst = &ctx.command_list.items[ctx.command_list.idx]
	/* _ui_pop base clip rect and container */
	_ui_pop_clip_rect(ctx)
	_ui_pop_container(ctx)
}

//==============================================================================
// WINDOW AND PANEL FUNCTIONS - UI_Container widgets
//==============================================================================
// Windows and panels are containers that hold other widgets.
// Use the scoped versions (ui_window(), ui_panel()) in if-statements.
//==============================================================================

// _ui_begin_window - Start building a ui_window's contents
// title: Window title (used as unique ID)
// rect: Initial position and size {x, y, w, h}
// opt: UI_Options like NO_FRAME, NO_TITLE, NO_RESIZE, etc.
// Returns true if ui_window is open and being rendered
@(private)
_ui_begin_window :: proc(ctx: ^UI_Context, title: string, rect: UI_Rect, opt := UI_Options{}) -> bool {
	assert(title != "", "missing ui_window title")
	id := _ui_get_id(ctx, title)
	cnt := _ui_internal_get_container(ctx, id, opt)
	if cnt == nil || !cnt.open {
		return false
	}
	_ui_push(&ctx.id_stack, id)
	rect := rect

	if cnt.rect.w == 0 {
		cnt.rect = rect
	}
	_ui_begin_root_container(ctx, cnt)
	rect = cnt.rect
	body := cnt.rect

	/* resize to content size before drawing anything */
	if .AUTO_SIZE in opt {
		proj_body := body
		if .NO_TITLE not_in opt {
			proj_body.y += ctx.style.title_height
			proj_body.h -= ctx.style.title_height
		}
		if .NO_RESIZE not_in opt {
			proj_body.h -= ctx.style.footer_height
		}
		proj_r := _ui_expand_rect(proj_body, -ctx.style.padding)

		cnt.rect.w = cnt.content_size.x + (cnt.rect.w - proj_r.w)
		cnt.rect.h = cnt.content_size.y + (cnt.rect.h - proj_r.h)

		rect = cnt.rect
		body = cnt.rect
	}

	/* draw frame */
	if .NO_FRAME not_in opt {
		ctx.draw_frame(ctx, rect, .WINDOW_BG)
	}

	/* do title bar */
	if .NO_TITLE not_in opt {
		tr := rect
		tr.h = ctx.style.title_height
		ctx.draw_frame(ctx, tr, .TITLE_BG)

		/* do title text */
		if .NO_TITLE not_in opt {
			tid := _ui_get_id(ctx, "!title")
			_ui_update_control(ctx, tid, tr, opt)
			_ui_draw_control_text(ctx, title, tr, .TITLE_TEXT, opt)
			if tid == ctx.focus_id && ctx.mouse_down_bits == {.LEFT} {
				cnt.rect.x += ctx.mouse_delta.x
				cnt.rect.y += ctx.mouse_delta.y
			}
			body.y += tr.h
			body.h -= tr.h
		}

		/* do `close` ui_button */
		if .NO_CLOSE not_in opt {
			cid := _ui_get_id(ctx, "!close")
			r := UI_Rect{tr.x + tr.w - tr.h, tr.y, tr.h, tr.h}
			tr.w -= r.w
			_ui_draw_icon(ctx, .CLOSE, r, ctx.style.colors[.TITLE_TEXT])
			_ui_update_control(ctx, cid, r, opt)
			if .LEFT in ctx.mouse_released_bits && cid == ctx.hover_id {
				cnt.open = false
			}
		}
	}

	/* do `resize` handle */
	if .NO_RESIZE not_in opt {
		sz := ctx.style.footer_height
		rid := _ui_get_id(ctx, "!resize")
		r := UI_Rect{rect.x + rect.w - sz, rect.y + rect.h - sz, sz, sz}
		_ui_draw_icon(ctx, .RESIZE, r, ctx.style.colors[.TEXT])
		_ui_update_control(ctx, rid, r, opt)
		if rid == ctx.focus_id && .LEFT in ctx.mouse_down_bits {
			cnt.rect.w = max(96, cnt.rect.w + ctx.mouse_delta.x)
			cnt.rect.h = max(64, cnt.rect.h + ctx.mouse_delta.y)
		}
		body.h -= sz
	}

	_ui_push_container_body(ctx, cnt, body, opt)

	/* close if this is a ui_popup ui_window and elsewhere was clicked */
	if .POPUP in opt && _ui_mouse_pressed(ctx) && ctx.hover_root != cnt {
		cnt.open = false
	}

	_ui_push_clip_rect(ctx, cnt.body)
	return true
}

// _ui_end_window - Finish building the current ui_window
@(private)
_ui_end_window :: proc(ctx: ^UI_Context) {
	_ui_pop_clip_rect(ctx)
	_ui_end_root_container(ctx)
}


/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = _ui_scoped_end_window)
// ui_window - Scoped helper for windows
// Use in if-statement: if ui_window(ctx, "Title", {x,y,w,h}) { ... }
ui_window :: proc(ctx: ^UI_Context, title: string, rect: UI_Rect, opt := UI_Options{}) -> bool {
	return _ui_begin_window(ctx, title, rect, opt)
}

@(private)
_ui_scoped_end_window :: proc(ctx: ^UI_Context, _: string, _: UI_Rect, _: UI_Options, ok: bool) {
	if ok {
		_ui_end_window(ctx)
	}
}

// ui_open_popup - Open a ui_popup at the current mouse position
// name: Popup name (will be created if doesn't exist)
ui_open_popup :: proc(ctx: ^UI_Context, name: string) {
	cnt := _ui_get_container(ctx, name)
	/* set as hover root so ui_popup isn't closed in _ui_begin_window()  */
	ctx.hover_root = cnt
	ctx.next_hover_root = cnt
	/* position at mouse cursor, open and bring-to-front */
	cnt.rect = UI_Rect{ctx.mouse_pos.x, ctx.mouse_pos.y, 1, 1}
	cnt.open = true
	_ui_bring_to_front(ctx, cnt)
}

// _ui_begin_popup - Start building a ui_popup ui_window
// name: Popup identifier
// Returns true if ui_popup is open
@(private)
_ui_begin_popup :: proc(ctx: ^UI_Context, name: string) -> bool {
	opt := UI_Options{.POPUP, .AUTO_SIZE, .NO_RESIZE, .NO_SCROLL, .NO_TITLE, .CLOSED}
	return _ui_begin_window(ctx, name, UI_Rect{}, opt)
}

// _ui_end_popup - Finish building the current ui_popup
@(private)
_ui_end_popup :: proc(ctx: ^UI_Context) {
	_ui_end_window(ctx)
}


/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = _ui_scoped_end_popup)
// ui_popup - Scoped helper for popups
// Use in if-statement: if ui_popup(ctx, "My Popup") { ... }
ui_popup :: proc(ctx: ^UI_Context, name: string) -> bool {
	return _ui_begin_popup(ctx, name)
}

// _ui_scoped_end_popup - Deferred cleanup for scoped ui_popup
// Automatically called when the ui_popup if-block exits
@(private)
_ui_scoped_end_popup :: proc(ctx: ^UI_Context, _: string, ok: bool) {
	if ok {
		_ui_end_popup(ctx)
	}
}

// _ui_begin_panel - Start building a ui_panel (group of widgets)
// name: Panel name (used as unique ID)
// opt: UI_Options like NO_FRAME
// Panels group widgets together and can have their own layout
@(private)
_ui_begin_panel :: proc(ctx: ^UI_Context, name: string, opt := UI_Options{}) {
	assert(name != "", "missing ui_panel name")
	_ui_push_id(ctx, name)
	cnt := _ui_internal_get_container(ctx, ctx.last_id, opt)
	cnt.rect = _ui_layout_next(ctx)
	if .NO_FRAME not_in opt {
		ctx.draw_frame(ctx, cnt.rect, .PANEL_BG)
	}
	_ui_push(&ctx.container_stack, cnt)
	_ui_push_container_body(ctx, cnt, cnt.rect, opt)
	_ui_push_clip_rect(ctx, cnt.body)
}

// _ui_end_panel - Finish building the current ui_panel
@(private)
_ui_end_panel :: proc(ctx: ^UI_Context) {
	_ui_pop_clip_rect(ctx)
	_ui_pop_container(ctx)
}

//==============================================================================
// INTERNAL HELPERS - UI_Mouse state queries
//==============================================================================

// _ui_mouse_released - Check if any mouse ui_button was released this frame
@(private)
_ui_mouse_released :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_released_bits != nil}
// _ui_mouse_pressed - Check if any mouse ui_button was pressed this frame
@(private)
_ui_mouse_pressed :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_pressed_bits != nil}
// _ui_mouse_down - Check if any mouse ui_button is currently held
@(private)
_ui_mouse_down :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_down_bits != nil}

//==============================================================================
// USAGE FLOW - How to use MicroUI in your application
//==============================================================================
//
// 1. SETUP (once at startup)
//    --------------------
//    - Create a UI_Context variable
//    - Call ui_init(ctx) to initialize it
//    - Set required callbacks on ctx:
//        ctx.text_width  = your_font_width_function
//        ctx.text_height = your_font_height_function
//        ctx.draw_frame  = your_frame_drawing_function
//    - Optionally set ctx.style.font to your font
//
// 2. EACH FRAME (game loop)
//    -------------------
//    a) Pass input to MicroUI BEFORE ui_begin():
//        _ui_input_mouse_move(ctx, mouse_x, mouse_y)
//        _ui_input_mouse_down(ctx, mouse_x, mouse_y, .LEFT)
//        _ui_input_key_down(ctx, .CTRL)
//        _ui_input_text(ctx, "typed characters")
//        _ui_input_scroll(ctx, 0, wheel_delta)
//
//    b) Call ui_begin(ctx) to start a new frame:
//        ui_begin(ctx)
//
//    c) Build your UI by calling widget functions:
//        // Windows
//        if ui_window(ctx, "My Window", {100, 100, 300, 200}) {
//            // Inside ui_window - widgets go here
//            ui_text(ctx, "Hello World!")
//            ui_button(ctx, "Click Me")
//            ui_checkbox(ctx, "Enable Feature", &enabled)
//            ui_slider(ctx, &value, 0.0, 100.0)
//        }
//
//        // Panels (grouping)
//        if ui_panel(ctx, "Settings") {
//            ui_label(ctx, "Some setting:")
//        }
//
//        // Tree nodes (collapsible)
//        if ui_treenode(ctx, "Advanced UI_Options") {
//            // These are hidden until expanded
//        }
//
//    d) Call ui_end(ctx) to finish building the frame:
//        ui_end(ctx)
//
// 3. RENDERING (after ui_end())
//    -----------------------
//    - Iterate through the command list to actually draw the UI
//    - Use _ui_next_command() to iterate:
//
//        cmd: ^UI_Command = nil
//        for _ui_next_command(ctx, \u0026cmd) {
//            switch v in cmd.variant {
//            case ^UI_Command_Text:
//                _ui_draw_text(v.pos, v.str, v.color)
//            case ^UI_Command_Rect:
//                draw_rectangle(v.rect, v.color)
//            case ^UI_Command_Clip:
//                set_clipping(v.rect)
//            case ^UI_Command_Icon:
//                _ui_draw_icon(v.id, v.rect, v.color)
//            }
//        }
//
// KEY CONCEPTS
// ------------
//
// - Immediate Mode: UI is rebuilt every frame. No persistent widgets.
//   You call widget functions each frame - they handle their own state.
//
// - ID System: Every widget needs a unique ID. Use strings ("Save Button")
//   or pointers (\u0026my_bool) as IDs. The ID stack allows nested scoping.
//
// - UI_Layout: Widgets are placed automatically in a column by default.
//   Use ui_layout_row() for horizontal layouts, ui_layout_column() for groups.
//
// - UI_Result Values: Widgets return UI_Result_Set with flags:
//   - .SUBMIT: User clicked/activated (ui_button pressed, enter in ui_textbox)
//   - .CHANGE: Value changed (ui_checkbox toggled, ui_slider moved)
//   - .ACTIVE: Widget is currently expanded/open (tree nodes)
//
// - Scoped Helpers: Use ui_window(), ui_panel(), ui_treenode() in if-statements.
//   They automatically call end_* when the block exits.
//
// EXAMPLE
// -------
//
//    // Setup
//    ctx: microui.UI_Context
//    microui.ui_init(&ctx)
//    ctx.text_width = font_width
//    ctx.text_height = font_height
//    ctx.draw_frame = draw_frame
//    ctx.style.font = my_font
//
//    // Game loop
//    for {
//        // Input
//        _ui_input_mouse_move(&ctx, win.mouse_x, win.mouse_y)
//        for btn in win.mouse_buttons {
//            if win.just_pressed[btn] { _ui_input_mouse_down(&ctx, ..., btn) }
//            if win.just_released[btn] { _ui_input_mouse_up(&ctx, ..., btn) }
//        }
//        _ui_input_text(&ctx, win.input_text)
//
//        // Build UI
//        ui_begin(&ctx)
//
//        if ui_window(&ctx, "Demo", {50, 50, 400, 300}) {
//            ui_text(&ctx, "Welcome to MicroUI!")
//
//            if ui_button(&ctx, "Open Popup") == {.SUBMIT} {
//                ui_open_popup(&ctx, "My Popup")
//            }
//
//            if _ui_begin_popup(&ctx, "My Popup") {
//                ui_text(&ctx, "This is a ui_popup!")
//                if ui_button(&ctx, "Close") == {.SUBMIT} {
//                    close_popup(&ctx)
//                }
//                _ui_end_popup(&ctx)
//            }
//
//            ui_checkbox(&ctx, "Enable feature", \u0026feature_enabled)
//            ui_slider(&ctx, \u0026volume, 0.0, 100.0)
//        }
//
//        ui_end(&ctx)
//
//        // Render commands
//        render_commands(&ctx)
//    }
//
//==============================================================================
