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
package microui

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
COMMAND_LIST_SIZE :: #config(MICROUI_COMMAND_LIST_SIZE, 256 * 1024)
// Maximum number of root-level containers (windows/panels) that can be open
ROOT_LIST_SIZE :: #config(MICROUI_ROOT_LIST_SIZE, 32)
// Maximum nesting depth for containers
CONTAINER_STACK_SIZE :: #config(MICROUI_CONTAINER_STACK_SIZE, 32)
// Maximum nesting depth for clipping rectangles
CLIP_STACK_SIZE :: #config(MICROUI_CLIP_STACK_SIZE, 32)
// Maximum nesting depth for ID stack (for widget identification)
ID_STACK_SIZE :: #config(MICROUI_ID_STACK_SIZE, 32)
// Maximum nesting depth for layouts
LAYOUT_STACK_SIZE :: #config(MICROUI_LAYOUT_STACK_SIZE, 16)
// Maximum number of windows/panels that can exist simultaneously
CONTAINER_POOL_SIZE :: #config(MICROUI_CONTAINER_POOL_SIZE, 48)
// Maximum number of tree nodes that can exist simultaneously
TREENODE_POOL_SIZE :: #config(MICROUI_TREENODE_POOL_SIZE, 48)
// Maximum number of column widths that can be specified in a row layout
MAX_WIDTHS :: #config(MICROUI_MAX_WIDTHS, 16)
// Format string for displaying slider values
SLIDER_FMT :: #config(MICROUI_SLIDER_FMT, "%.2f")
// Maximum length of formatted number string
MAX_FMT :: #config(MICROUI_MAX_FMT, 127)
// Maximum size of text input buffer
MAX_TEXT_STORE :: #config(MICROUI_MAX_TEXT_STORE, 1024)

//==============================================================================
// ENUMS - Used throughout the UI library
//==============================================================================

// Clip - Result of clipping calculation for a rectangle
// NONE = rectangle is fully visible (no clipping needed)
// PART = rectangle is partially visible (needs clipping)
// ALL  = rectangle is fully hidden (draw nothing)
Clip :: enum u32 {
	NONE, // Fully visible
	PART, // Partially visible - needs clipping
	ALL, // Fully hidden - skip drawing
}

// Color_Type - Different color categories for UI elements
// These reference slots in the style.colors array
Color_Type :: enum u32 {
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

// Icon - Built-in vector icons drawn by the library
Icon :: enum u32 {
	NONE,
	CLOSE, // X close button
	CHECK, // Check mark
	COLLAPSED, // Arrow pointing right (collapsed)
	EXPANDED, // Arrow pointing down (expanded)
	RESIZE, // Resize handle
}

// Result - Return values from widget functions indicating what happened
// ACTIVE  = Widget is currently being interacted with
// SUBMIT  = User submitted/clicked the widget (e.g., button pressed)
// CHANGE  = Widget value changed (e.g., checkbox toggled, text edited)
Result :: enum u32 {
	ACTIVE, // Widget is currently active/focused
	SUBMIT, // Widget was submitted (button clicked, enter in textbox)
	CHANGE, // Widget value changed (checkbox, slider, text)
}
Result_Set :: bit_set[Result;u32] // Set of Result flags

// Opt - Options for windows, panels, and widgets
// These modify behavior and appearance of UI elements
Opt :: enum u32 {
	ALIGN_CENTER, // Center-align text
	ALIGN_RIGHT, // Right-align text
	NO_INTERACT, // Disable mouse interaction
	NO_FRAME, // Don't draw frame/border
	NO_RESIZE, // Disable window resize
	NO_SCROLL, // Disable scrollbars
	NO_CLOSE, // Hide close button
	NO_TITLE, // Hide title bar
	HOLD_FOCUS, // Keep focus after interaction
	AUTO_SIZE, // Auto-size to content
	POPUP, // This is a popup window
	CLOSED, // Window is closed (don't create)
	EXPANDED, // Tree node is expanded (open)
}
Options :: distinct bit_set[Opt;u32] // Set of Option flags

// Mouse - Mouse button identifiers
Mouse :: enum u32 {
	LEFT,
	RIGHT,
	MIDDLE,
}
Mouse_Set :: distinct bit_set[Mouse;u32] // Set of pressed mouse buttons

// Key - Keyboard key identifiers for input handling
// Supports common editing keys and modifiers
Key :: enum u32 {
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
Key_Set :: distinct bit_set[Key;u32] // Set of pressed keys

//==============================================================================
// BASIC TYPES
//==============================================================================

Id :: distinct u32 // Unique identifier for widgets (generated from string/pointer)
Real :: f32 // Floating-point type for numeric values
Font :: distinct rawptr // Opaque font handle (set by user)
Vec2 :: distinct [2]i32 // 2D vector for positions and sizes

// Rect - Axis-aligned bounding box
// x, y: top-left corner position
// w, h: width and height
Rect :: struct {
	x, y, w, h: i32,
}

// Color - RGBA color values
// r, g, b: color components (0-255)
// a: alpha/transparency (0-255)
Color :: struct {
	r, g, b, a: u8,
}

Frame_Index :: distinct i32 // Frame counter for cache invalidation

// Pool_Item - Used for object pooling (windows, treenodes)
// Tracks which objects are currently in use
Pool_Item :: struct {
	id:          Id, // Unique ID of the pooled object
	last_update: Frame_Index, // Last frame this object was accessed
}

//==============================================================================
// COMMAND STRUCTURES - Drawing commands for the renderer
//==============================================================================
// MicroUI builds a list of commands each frame that the renderer executes.
// These commands describe what to draw (rectangles, text, icons, clipping).
// The renderer iterates through this command list to actually render the UI.
//==============================================================================

// Command_Variant - Different types of drawing commands
Command_Variant :: union {
	^Command_Jump, // Jump to another location (for container skipping)
	^Command_Clip, // Set clipping rectangle
	^Command_Rect, // Draw a filled rectangle
	^Command_Text, // Draw text string
	^Command_Icon, // Draw an icon
}

// Command - Base structure for all commands
// variant: Which type of command this is
// size: Size of this command in bytes (for iteration)
Command :: struct {
	variant: Command_Variant,
	size:    i32, // Size of command in bytes
}

// Command_Jump - Jump command for container flow control
// Used to skip over hidden containers when iterating commands
Command_Jump :: struct {
	using command: Command,
	dst:           rawptr, // Target address to jump to
}

// Command_Clip - Set clipping rectangle
// All subsequent drawing is clipped to this rect
Command_Clip :: struct {
	using command: Command,
	rect:          Rect,
}

// Command_Rect - Draw a filled rectangle
// Used for backgrounds and frame borders
Command_Rect :: struct {
	using command: Command,
	rect:          Rect,
	color:         Color,
}

// Command_Text - Draw a text string
// The string data follows the struct in memory (variable-length)
Command_Text :: struct {
	using command: Command,
	font:          Font,
	pos:           Vec2,
	color:         Color,
	str:           string, /* + string data (VLA) */
}

// Command_Icon - Draw a built-in vector icon
Command_Icon :: struct {
	using command: Command,
	rect:          Rect,
	id:            Icon, // Which icon to draw
	color:         Color,
}


//==============================================================================
// LAYOUT - Tracks widget positioning within a container
//==============================================================================

// Layout_Type - How the next layout position is determined
// NONE = Use automatic row/column positioning
// RELATIVE = Position relative to previously set rect
// ABSOLUTE = Use exact position from layout_set_next
Layout_Type :: enum {
	NONE     = 0,
	RELATIVE = 1,
	ABSOLUTE = 2,
}

// Layout - Tracks the current layout state within a container
// Used for automatic widget positioning (like flexbox)
Layout :: struct {
	body, next:                  Rect, // Current body area and next position hint
	position, size, max:         Vec2, // Current position, element size, max extent
	widths:                      [MAX_WIDTHS]i32, // Column widths for row layout
	items, item_index, next_row: i32, // Items in row, current index, next row Y
	next_type:                   Layout_Type, // How next position is determined
	indent:                      i32, // Indentation for nested content
}

//==============================================================================
// CONTAINER - A window, panel, or popup
//==============================================================================

// Container - Represents a window/panel containing UI elements
// Each window is a container that holds drawing commands
Container :: struct {
	head, tail:   ^Command, // First and last drawing commands
	rect, body:   Rect, // Window rectangle and content area
	content_size: Vec2, // Size of all content (for scrolling)
	scroll:       Vec2, // Current scroll offset
	zindex:       i32, // Z-order for stacking (higher = on top)
	open:         b32, // Whether window is open/visible
}

//==============================================================================
// STYLE - Visual appearance configuration
//==============================================================================

// Style - Visual styling for all UI elements
// Default values are provided, can be customized per-context
Style :: struct {
	font:           Font, // Font used for text (must be set by user)
	size:           Vec2, // Default widget size (width, height)
	padding:        i32, // Inner padding around text
	spacing:        i32, // Spacing between widgets
	indent:         i32, // Indentation for nested content
	title_height:   i32, // Height of title bar
	footer_height:  i32, // Height of footer area
	scrollbar_size: i32, // Width/height of scrollbars
	thumb_size:     i32, // Minimum size of scrollbar thumb
	colors:         [Color_Type]Color, // Color for each Color_Type
}

//==============================================================================
// CONTEXT - The main UI context containing all state
//==============================================================================
// The Context struct holds all state for a UI context.
// Each window/application should have one Context.
// You must call init() to set it up, then begin()/end() each frame.
//==============================================================================

Context :: struct {
	// CALLBACKS - Functions the user must provide
	text_width:                      proc(font: Font, str: string) -> i32,
	text_height:                     proc(font: Font) -> i32,
	draw_frame:                      proc(ctx: ^Context, rect: Rect, colorid: Color_Type),

	// CORE STATE - Internal tracking
	_style:                          Style,
	style:                           ^Style,
	hover_id, focus_id, last_id:     Id,
	last_rect:                       Rect,
	last_zindex:                     i32,
	updated_focus:                   b32,
	frame:                           Frame_Index,
	hover_root, next_hover_root:     ^Container,
	scroll_target:                   ^Container,
	number_edit_buf:                 [MAX_FMT]u8,
	number_edit_len:                 int,
	number_edit_id:                  Id,

	// STACKS - For nested UI elements
	command_list:                    Stack(u8, COMMAND_LIST_SIZE),
	root_list:                       Stack(^Container, ROOT_LIST_SIZE),
	container_stack:                 Stack(^Container, CONTAINER_STACK_SIZE),
	clip_stack:                      Stack(Rect, CLIP_STACK_SIZE),
	id_stack:                        Stack(Id, ID_STACK_SIZE),
	layout_stack:                    Stack(Layout, LAYOUT_STACK_SIZE),

	// RETAINED STATE - Persistent objects
	container_pool:                  [CONTAINER_POOL_SIZE]Pool_Item,
	containers:                      [CONTAINER_POOL_SIZE]Container,
	treenode_pool:                   [TREENODE_POOL_SIZE]Pool_Item,

	// INPUT STATE - Current frame input
	mouse_pos, last_mouse_pos:       Vec2,
	mouse_delta, scroll_delta:       Vec2,
	mouse_down_bits:                 Mouse_Set,
	mouse_pressed_bits:              Mouse_Set,
	mouse_released_bits:             Mouse_Set,
	key_down_bits, key_pressed_bits: Key_Set,

	// TEXT INPUT - For textbox editing
	_text_store:                     [MAX_TEXT_STORE]u8,
	text_input:                      strings.Builder,
	textbox_state:                   textedit.State,
	textbox_offset:                  i32,
}

//==============================================================================
// STACK - Simple fixed-size stack template
//==============================================================================

// Stack - A fixed-size LIFO stack for tracking nested UI elements
// T: element type, N: maximum number of elements
Stack :: struct($T: typeid, $N: int) {
	idx:   i32, // Current number of items
	items: [N]T, // Storage for stack items
}

// push - Push a value onto the stack
push :: #force_inline proc(stk: ^$T/Stack($V, $N), val: V) {
	assert(stk.idx < len(stk.items))
	stk.items[stk.idx] = val
	stk.idx += 1
}

// pop - Remove the top value from the stack
pop :: #force_inline proc(stk: ^$T/Stack($V, $N)) {
	assert(stk.idx > 0)
	stk.idx -= 1
}

unclipped_rect := Rect{0, 0, 0x1000000, 0x1000000}

default_style := Style {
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

// expand_rect - Expand a rectangle by a margin
// rect: Original rectangle
// n: Amount to expand in each direction (positive = larger)
// Returns a larger rectangle with the same center
expand_rect :: proc(rect: Rect, n: i32) -> Rect {
	return Rect{rect.x - n, rect.y - n, rect.w + n * 2, rect.h + n * 2}
}

// intersect_rects - Calculate the intersection of two rectangles
// r1, r2: Rectangles to intersect
// Returns the overlapping area, or zero-area rect if no overlap
intersect_rects :: proc(r1, r2: Rect) -> Rect {
	x1 := max(r1.x, r2.x)
	y1 := max(r1.y, r2.y)
	x2 := min(r1.x + r1.w, r2.x + r2.w)
	y2 := min(r1.y + r1.h, r2.y + r2.h)
	if x2 < x1 {x2 = x1}
	if y2 < y1 {y2 = y1}
	return Rect{x1, y1, x2 - x1, y2 - y1}
}

// rect_overlaps_vec2 - Check if a point is inside a rectangle
// r: Rectangle to test
// p: Point to check
// Returns true if point is within the rectangle's bounds
rect_overlaps_vec2 :: proc(r: Rect, p: Vec2) -> bool {
	return p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h
}

// default_draw_frame - Default frame drawing implementation
// Draws a filled rectangle with optional border
@(private)
default_draw_frame :: proc(ctx: ^Context, rect: Rect, colorid: Color_Type) {
	draw_rect(ctx, rect, ctx.style.colors[colorid])
	if colorid == .SCROLL_BASE || colorid == .SCROLL_THUMB || colorid == .TITLE_BG {
		return
	}
	if ctx.style.colors[.BORDER].a != 0 { /* draw border */
		draw_box(ctx, expand_rect(rect, 1), ctx.style.colors[.BORDER])
	}
}

//==============================================================================
// CORE FUNCTIONS - Context lifecycle and frame management
//==============================================================================

// init - Initialize a Context for use
// Must be called before using the context.
// Optional clipboard callbacks enable Ctrl+C/X/V in textboxes.
init :: proc(
	ctx: ^Context,
	// Callback to set clipboard contents (nil = not supported)
	set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil,
	// Callback to get clipboard contents (nil = not supported)
	get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil,
	// User data passed to clipboard callbacks
	clipboard_user_data: rawptr = nil,
) {
	ctx^ = {} // zero/reset all memory
	ctx.draw_frame = default_draw_frame // Use default frame drawing
	ctx._style = default_style // Copy default style
	ctx.style = &ctx._style // Point to our style
	ctx.text_input = strings.builder_from_bytes(ctx._text_store[:])


	// Set up clipboard callbacks for text editing
	ctx.textbox_state.set_clipboard = set_clipboard
	ctx.textbox_state.get_clipboard = get_clipboard
	ctx.textbox_state.clipboard_user_data = clipboard_user_data
}

// begin - Start a new UI frame
// Call this at the start of each frame before building UI.
// Must call input_* functions to provide mouse/keyboard state.
begin :: proc(ctx: ^Context) {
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

// end - Finish building the UI frame
// Call this at the end of each frame after building all UI.
// Processes input, handles scrolling, sorts windows by z-index.
end :: proc(ctx: ^Context) {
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
	if mouse_pressed(ctx) &&
	   ctx.next_hover_root != nil &&
	   ctx.next_hover_root.zindex < ctx.last_zindex &&
	   ctx.next_hover_root.zindex >= 0 {
		bring_to_front(ctx, ctx.next_hover_root)
	}

	/* reset input state */
	ctx.key_pressed_bits = {} // clear
	strings.builder_reset(&ctx.text_input)
	ctx.mouse_pressed_bits = {} // clear
	ctx.mouse_released_bits = {} // clear
	ctx.scroll_delta = Vec2{0, 0}
	ctx.last_mouse_pos = ctx.mouse_pos

	/* sort root containers by zindex */
	n := ctx.root_list.idx
	sort.quick_sort_proc(ctx.root_list.items[:n], proc(a, b: ^Container) -> int {
		return int(a.zindex) - int(b.zindex)
	})

	/* set root container jump commands */
	for i: i32 = 0; i < n; i += 1 {
		cnt := ctx.root_list.items[i]
		/* if this is the first container then make the first command jump to it.
		** otherwise set the previous container's tail to jump to this one */
		if i == 0 {
			cmd := (^Command_Jump)(&ctx.command_list.items[0])
			cmd.dst = rawptr(uintptr(cnt.head) + size_of(Command_Jump))
		} else {
			prev := ctx.root_list.items[i - 1]
			prev.tail.variant.(^Command_Jump).dst = rawptr(
				uintptr(cnt.head) + size_of(Command_Jump),
			)
		}
		/* make the last container's tail jump to the end of command list */
		if i == n - 1 {
			cnt.tail.variant.(^Command_Jump).dst = rawptr(
				&ctx.command_list.items[ctx.command_list.idx],
			)
		}
	}
}

// set_focus - Set keyboard focus to a widget
// id: The ID of the widget to receive focus
// This makes the widget receive keyboard input
set_focus :: proc(ctx: ^Context, id: Id) {
	ctx.focus_id = id
	ctx.updated_focus = true
}


//==============================================================================
// ID MANAGEMENT - Generate unique IDs for widgets
//==============================================================================
// IDs are used to track widget state (hover, focus, etc.)
// Uses FNV-1a hash to create deterministic IDs from strings/data
//==============================================================================

// get_id - Generate a unique ID from various sources
get_id :: proc {
	get_id_string, // From string
	get_id_bytes, // From byte slice
	get_id_rawptr, // From pointer + size
	get_id_uintptr, // From pointer value
}

// get_id_string - Generate ID from a string
get_id_string :: #force_inline proc(ctx: ^Context, str: string) -> Id {return get_id_bytes(
		ctx,
		transmute([]byte)str,
	)}

// get_id_rawptr - Generate ID from raw memory
get_id_rawptr :: #force_inline proc(
	ctx: ^Context,
	data: rawptr,
	size: int,
) -> Id {return get_id_bytes(ctx, ([^]u8)(data)[:size])}

// get_id_uintptr - Generate ID from a pointer value
get_id_uintptr :: #force_inline proc(ctx: ^Context, ptr: uintptr) -> Id {
	ptr := ptr
	return get_id_bytes(ctx, ([^]u8)(&ptr)[:size_of(ptr)])
}

// get_id_bytes - Core ID generation using FNV-1a hash
// Hashes the bytes along with any parent IDs on the stack
get_id_bytes :: proc(ctx: ^Context, bytes: []byte) -> Id {
	/* 32bit fnv-1a hash */
	HASH_INITIAL :: 2166136261
	hash :: proc(hash: ^Id, data: []byte) {
		size := len(data)
		cptr := ([^]u8)(raw_data(data))
		for ; size > 0; size -= 1 {
			hash^ = Id(u32(hash^) ~ u32(cptr[0])) * 16777619
			cptr = cptr[1:]
		}
	}

	idx := ctx.id_stack.idx
	res := ctx.id_stack.items[idx - 1] if idx > 0 else HASH_INITIAL
	hash(&res, bytes)
	ctx.last_id = res
	return res
}

//==============================================================================
// ID STACK - Push/pop for nested widget scoping
//==============================================================================

// push_id - Push an ID onto the stack (for nested scoping)
push_id :: proc {
	push_id_string, // Push string as ID
	push_id_bytes, // Push bytes as ID
	push_id_rawptr, // Push pointer as ID
	push_id_uintptr, // Push uintptr as ID
}

// push_id_string - Push a string ID onto the stack
push_id_string :: #force_inline proc(ctx: ^Context, str: string) {push(
		&ctx.id_stack,
		get_id(ctx, str),
	)}

// push_id_rawptr - Push a pointer ID onto the stack
push_id_rawptr :: #force_inline proc(ctx: ^Context, data: rawptr, size: int) {push(
		&ctx.id_stack,
		get_id(ctx, data, size),
	)}

// push_id_uintptr - Push a uintptr ID onto the stack
push_id_uintptr :: #force_inline proc(ctx: ^Context, ptr: uintptr) {push(
		&ctx.id_stack,
		get_id(ctx, ptr),
	)}
push_id_bytes :: #force_inline proc(ctx: ^Context, bytes: []byte) {push(
		&ctx.id_stack,
		get_id(ctx, bytes),
	)}

pop_id :: proc(ctx: ^Context) {
	pop(&ctx.id_stack)
}

//==============================================================================
// CLIPPING - Control what regions can be drawn to
//==============================================================================
// Clipping restricts drawing to a specific rectangle.
// Stack-based for nested clipping (e.g., scrollable areas).
//==============================================================================

// push_clip_rect - Push a new clipping rectangle
// rect: New clip rect (intersected with current clip)
push_clip_rect :: proc(ctx: ^Context, rect: Rect) {
	last := get_clip_rect(ctx)
	push(&ctx.clip_stack, intersect_rects(rect, last))
}

// pop_clip_rect - Pop the current clipping rectangle
// Restores the previous clip rect
pop_clip_rect :: proc(ctx: ^Context) {
	pop(&ctx.clip_stack)
}

// get_clip_rect - Get the current clipping rectangle
get_clip_rect :: proc(ctx: ^Context) -> Rect {
	assert(ctx.clip_stack.idx > 0)
	return ctx.clip_stack.items[ctx.clip_stack.idx - 1]
}

// check_clip - Check if a rectangle is clipped
// r: Rectangle to check
// Returns: NONE (fully visible), PART (partially visible), ALL (fully hidden)
check_clip :: proc(ctx: ^Context, r: Rect) -> Clip {
	cr := get_clip_rect(ctx)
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
// Layout tracks where the next widget should be placed.
// Supports rows, columns, and absolute positioning.
//==============================================================================

// get_layout - Get the current layout state
get_layout :: proc(ctx: ^Context) -> ^Layout {
	return &ctx.layout_stack.items[ctx.layout_stack.idx - 1]
}

// push_layout - Push a new layout for a container
@(private)
push_layout :: proc(ctx: ^Context, body: Rect, scroll: Vec2) {
	layout: Layout
	layout.body = Rect{body.x - scroll.x, body.y - scroll.y, body.w, body.h}
	layout.max = Vec2{-0x1000000, -0x1000000}
	push(&ctx.layout_stack, layout)
	layout_row(ctx, {0})
}

// pop_container - Pop container, layout, and ID when exiting a container
@(private)
pop_container :: proc(ctx: ^Context) {
	cnt := get_current_container(ctx)
	layout := get_layout(ctx)
	cnt.content_size.x = layout.max.x - layout.body.x
	cnt.content_size.y = layout.max.y - layout.body.y
	/* pop container, layout and id */
	pop(&ctx.container_stack)
	pop(&ctx.layout_stack)
	pop_id(ctx)
}

// get_current_container - Get the currently active container
get_current_container :: proc(ctx: ^Context) -> ^Container {
	assert(ctx.container_stack.idx > 0)
	return ctx.container_stack.items[ctx.container_stack.idx - 1]
}

// internal_get_container - Get or create a container by ID
@(private)
internal_get_container :: proc(ctx: ^Context, id: Id, opt: Options) -> ^Container {
	/* try to get existing container from pool */
	idx, ok := pool_get(ctx, ctx.container_pool[:], id)
	if ok {
		if ctx.containers[idx].open || .CLOSED not_in opt {
			pool_update(ctx, &ctx.container_pool[idx])
		}
		return &ctx.containers[idx]
	}
	if .CLOSED in opt {return nil}
	/* container not found in pool: init new container */
	idx = pool_init(ctx, ctx.container_pool[:], id)
	cnt := &ctx.containers[idx]
	cnt^ = {} // clear memory
	cnt.open = true
	bring_to_front(ctx, cnt)
	return cnt
}

get_container :: proc(ctx: ^Context, name: string, opt := Options{}) -> ^Container {
	id := get_id(ctx, name)
	return internal_get_container(ctx, id, opt)
}

// bring_to_front - Bring a container to the front (top of z-order)
// cnt: Container to bring to front
bring_to_front :: proc(ctx: ^Context, cnt: ^Container) {
	ctx.last_zindex += 1
	cnt.zindex = ctx.last_zindex
}

//==============================================================================
// OBJECT POOLING - Reuse containers and tree nodes
//==============================================================================
// Pools track objects to reuse them instead of allocating new ones.
// Uses LRU-like eviction based on last_update frame number.
//==============================================================================

// pool_init - Initialize a new pool item (reuse oldest)
// items: Pool to allocate from
// id: ID to assign to the new item
// Returns index of the allocated item
pool_init :: proc(ctx: ^Context, items: []Pool_Item, id: Id) -> int {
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
	pool_update(ctx, &items[n])
	return n
}

// pool_get - Find an existing item in the pool by ID
// items: Pool to search
// id: ID to look for
// Returns (index, found)
pool_get :: proc(ctx: ^Context, items: []Pool_Item, id: Id) -> (int, bool) {
	for _, i in items {
		if items[i].id == id {
			return i, true
		}
	}
	return -1, false
}

// pool_update - Mark a pool item as recently used
pool_update :: proc(ctx: ^Context, item: ^Pool_Item) {
	item.last_update = ctx.frame
}

//==============================================================================
// INPUT HANDLERS - Feed external input to the UI
//==============================================================================
// Call these from your game/application's input handlers.
// Call them BEFORE begin() so the UI responds to input for this frame.
//==============================================================================

// input_mouse_move - Report mouse position to UI
// x, y: Mouse coordinates (typically window-relative)
input_mouse_move :: proc(ctx: ^Context, x, y: i32) {
	ctx.mouse_pos = Vec2{x, y}
}

// input_mouse_down - Report mouse button press
// x, y: Mouse coordinates, btn: Which button was pressed
input_mouse_down :: proc(ctx: ^Context, x, y: i32, btn: Mouse) {
	input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits += {btn} // Mark button as held
	ctx.mouse_pressed_bits += {btn} // Mark as just pressed this frame
}

// input_mouse_up - Report mouse button release
input_mouse_up :: proc(ctx: ^Context, x, y: i32, btn: Mouse) {
	input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits -= {btn} // Clear held state
	ctx.mouse_released_bits += {btn} // Mark as just released this frame
}

// input_scroll - Report mouse wheel/scroll input
// x, y: Scroll amount (typically y is vertical scroll)
input_scroll :: proc(ctx: ^Context, x, y: i32) {
	ctx.scroll_delta.x += x
	ctx.scroll_delta.y += y
}

// input_key_down - Report key press
// key: Which key was pressed
input_key_down :: proc(ctx: ^Context, key: Key) {
	ctx.key_pressed_bits += {key} // Mark as just pressed
	ctx.key_down_bits += {key} // Mark as held
}

// input_key_up - Report key release
input_key_up :: proc(ctx: ^Context, key: Key) {
	ctx.key_down_bits -= {key} // Clear held state
}

// input_text - Report character input (for textboxes)
// text: The characters typed this frame (e.g., "abc")
input_text :: proc(ctx: ^Context, text: string) {
	strings.write_string(&ctx.text_input, text)
}

//==============================================================================
// COMMAND LIST - Building the frame's drawing commands
//==============================================================================
// The command list stores all drawing operations for a frame.
// After end(), iterate through commands to actually render the UI.
//==============================================================================

// push_command - Allocate space for a new command in the command list
// Type: The command type to create
// extra_size: Extra bytes to allocate (for variable-length data like text)
// Returns pointer to the new command
push_command :: proc(ctx: ^Context, $Type: typeid, extra_size := 0) -> ^Type {
	size := i32(size_of(Type) + extra_size)
	cmd := transmute(^Type)&ctx.command_list.items[ctx.command_list.idx]
	assert(ctx.command_list.idx + size < COMMAND_LIST_SIZE)
	ctx.command_list.idx += size
	cmd.variant = cmd
	cmd.size = size
	return cmd
}

// next_command - Iterate to the next command in the list
// pcmd: Pointer to current command pointer (will be updated)
// Returns true if there is a next command, false at end of list
next_command :: proc "contextless" (ctx: ^Context, pcmd: ^^Command) -> bool {
	cmd := pcmd^
	defer pcmd^ = cmd
	if cmd != nil {
		cmd = (^Command)(uintptr(cmd) + uintptr(cmd.size))
	} else {
		cmd = (^Command)(&ctx.command_list.items[0])
	}
	invalid_command :: #force_inline proc "contextless" (ctx: ^Context) -> ^Command {
		return (^Command)(&ctx.command_list.items[ctx.command_list.idx])
	}
	for cmd != invalid_command(ctx) {
		if jmp, ok := cmd.variant.(^Command_Jump); ok {
			cmd = (^Command)(jmp.dst)
			continue
		}
		return true
	}
	return false
}

// next_command_iterator - Iterate through commands returning the variant
// Convenience wrapper around next_command
next_command_iterator :: proc "contextless" (
	ctx: ^Context,
	pcm: ^^Command,
) -> (
	Command_Variant,
	bool,
) {
	if next_command(ctx, pcm) {
		return pcm^.variant, true
	}
	return nil, false
}

// push_jump - Add a jump command (for container flow control)
@(private)
push_jump :: proc(ctx: ^Context, dst: ^Command) -> ^Command {
	cmd := push_command(ctx, Command_Jump)
	cmd.dst = dst
	return cmd
}

// set_clip - Add a clipping rectangle command
set_clip :: proc(ctx: ^Context, rect: Rect) {
	cmd := push_command(ctx, Command_Clip)
	cmd.rect = rect
}

// draw_rect - Add a filled rectangle command
draw_rect :: proc(ctx: ^Context, rect: Rect, color: Color) {
	rect := rect
	rect = intersect_rects(rect, get_clip_rect(ctx))
	if rect.w > 0 && rect.h > 0 {
		cmd := push_command(ctx, Command_Rect)
		cmd.rect = rect
		cmd.color = color
	}
}

// draw_box - Add a border/box outline command
// Draws 4 rectangles to form a border around the rect
draw_box :: proc(ctx: ^Context, rect: Rect, color: Color) {
	draw_rect(ctx, Rect{rect.x + 1, rect.y, rect.w - 2, 1}, color)
	draw_rect(ctx, Rect{rect.x + 1, rect.y + rect.h - 1, rect.w - 2, 1}, color)
	draw_rect(ctx, Rect{rect.x, rect.y, 1, rect.h}, color)
	draw_rect(ctx, Rect{rect.x + rect.w - 1, rect.y, 1, rect.h}, color)
}

// draw_text - Add a text drawing command
// Checks clipping and handles partial visibility
draw_text :: proc(ctx: ^Context, font: Font, str: string, pos: Vec2, color: Color) {
	rect := Rect{pos.x, pos.y, ctx.text_width(font, str), ctx.text_height(font)}
	clipped := check_clip(ctx, rect)
	switch clipped {
	case .NONE: // okay
	case .ALL:
		return
	case .PART:
		set_clip(ctx, get_clip_rect(ctx))
	}
	/* add command */
	text_cmd := push_command(ctx, Command_Text, len(str))
	text_cmd.pos = pos
	text_cmd.color = color
	text_cmd.font = font
	/* copy string */
	dst_str := ([^]byte)(text_cmd)[size_of(Command_Text):][:len(str)]
	copy(dst_str, str)
	text_cmd.str = string(dst_str)
	/* reset clipping if it was set */
	if clipped != .NONE {
		set_clip(ctx, unclipped_rect)
	}
}

// draw_icon - Add an icon drawing command
// id: Which icon to draw, rect: Position and size, color: Icon color
draw_icon :: proc(ctx: ^Context, id: Icon, rect: Rect, color: Color) {
	/* do clip command if the rect isn't fully contained within the cliprect */
	clipped := check_clip(ctx, rect)
	switch clipped {
	case .NONE: // okay
	case .ALL:
		return
	case .PART:
		set_clip(ctx, get_clip_rect(ctx))
	}
	/* do icon command */
	cmd := push_command(ctx, Command_Icon)
	cmd.id = id
	cmd.rect = rect
	cmd.color = color
	/* reset clipping if it was set */
	if clipped != .NONE {
		set_clip(ctx, unclipped_rect)
	}
}

//==============================================================================
// LAYOUT FUNCTIONS - Widget positioning
//==============================================================================
// These functions control how widgets are positioned.
// Use before calling widget functions.
//==============================================================================

// layout_begin_column - Start a new column layout
// Widgets will be placed vertically until layout_end_column
layout_begin_column :: proc(ctx: ^Context) {
	push_layout(ctx, layout_next(ctx), Vec2{0, 0})
}

// layout_end_column - End the current column layout
// Merges column dimensions back into parent layout
layout_end_column :: proc(ctx: ^Context) {
	b := get_layout(ctx)
	pop(&ctx.layout_stack)
	/* inherit position/next_row/max from child layout if they are greater */
	a := get_layout(ctx)
	a.position.x = max(a.position.x, b.position.x + b.body.x - a.body.x)
	a.next_row = max(a.next_row, b.next_row + b.body.y - a.body.y)
	a.max.x = max(a.max.x, b.max.x)
	a.max.y = max(a.max.y, b.max.y)
}

// layout_column - Scoped column (use in if-statement)
@(deferred_in = layout_end_column)
layout_column :: proc(ctx: ^Context) -> bool {
	layout_begin_column(ctx)
	return true
}

// layout_row - Start a horizontal row layout
// widths: Array of column widths (nil = auto-size each)
// height: Fixed height for all items (0 = auto)
layout_row :: proc(ctx: ^Context, widths: []i32, height: i32 = 0) {
	layout := get_layout(ctx)
	items := len(widths)
	if len(widths) > 0 {
		items = copy(layout.widths[:], widths[:])
	}
	layout.items = i32(items)
	layout.position = Vec2{layout.indent, layout.next_row}
	layout.size.y = height
	layout.item_index = 0
}

// layout_row_items - Start a row with a fixed number of items
// items: Number of items in the row
// height: Fixed height for all items (0 = auto)
layout_row_items :: proc(ctx: ^Context, items: i32, height: i32 = 0) {
	layout := get_layout(ctx)
	layout.items = items
	layout.position = Vec2{layout.indent, layout.next_row}
	layout.size.y = height
	layout.item_index = 0
}


// layout_width - Set the width for the next widget
layout_width :: proc(ctx: ^Context, width: i32) {
	get_layout(ctx).size.x = width
}

// layout_height - Set the height for the next widget
layout_height :: proc(ctx: ^Context, height: i32) {
	get_layout(ctx).size.y = height
}

// layout_set_next - Set explicit position/size for next widget
// r: Rectangle to use
// relative: If true, position is relative to current position
layout_set_next :: proc(ctx: ^Context, r: Rect, relative: bool) {
	layout := get_layout(ctx)
	layout.next = r
	layout.next_type = .RELATIVE if relative else .ABSOLUTE
}

// layout_next - Get the rectangle for the next widget
// This is called automatically by widget functions
layout_next :: proc(ctx: ^Context) -> (res: Rect) {
	layout := get_layout(ctx)
	style := ctx.style
	defer ctx.last_rect = res

	if layout.next_type != .NONE {
		/* handle rect set by `layout_set_next` */
		type := layout.next_type
		layout.next_type = .NONE
		res = layout.next
		if type == .ABSOLUTE {
			return
		}
	} else {
		/* handle next row */
		if layout.item_index == layout.items {
			layout_row_items(ctx, layout.items, layout.size.y)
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

// in_hover_root - Check if current container is in the hover root
// Used to determine if mouse input should be processed
@(private)
in_hover_root :: proc(ctx: ^Context) -> bool {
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

// draw_control_frame - Draw the background frame for a control
// id: Widget ID, rect: Position/size, colorid: Base color type
// Automatically adjusts for hover/focus state
draw_control_frame :: proc(
	ctx: ^Context,
	id: Id,
	rect: Rect,
	colorid: Color_Type,
	opt := Options{},
) {
	if .NO_FRAME in opt {
		return
	}
	assert(colorid == .BUTTON || colorid == .BASE)
	colorid := colorid
	colorid = Color_Type(
		int(colorid) + int((ctx.focus_id == id) ? 2 : (ctx.hover_id == id) ? 1 : 0),
	)
	ctx.draw_frame(ctx, rect, colorid)
}

// draw_control_text - Draw text centered in a control area
// Handles alignment options (center, right, left)
draw_control_text :: proc(
	ctx: ^Context,
	str: string,
	rect: Rect,
	colorid: Color_Type,
	opt := Options{},
) {
	pos: Vec2
	font := ctx.style.font
	tw := ctx.text_width(font, str)
	push_clip_rect(ctx, rect)
	pos.y = rect.y + (rect.h - ctx.text_height(font)) / 2
	if .ALIGN_CENTER in opt {
		pos.x = rect.x + (rect.w - tw) / 2
	} else if .ALIGN_RIGHT in opt {
		pos.x = rect.x + rect.w - tw - ctx.style.padding
	} else {
		pos.x = rect.x + ctx.style.padding
	}
	draw_text(ctx, font, str, pos, ctx.style.colors[colorid])
	pop_clip_rect(ctx)
}

// mouse_over - Check if mouse is over a given rectangle
// rect: Rectangle to check
// Returns true if mouse is over the rect and not clipped
mouse_over :: proc(ctx: ^Context, rect: Rect) -> bool {
	return(
		rect_overlaps_vec2(rect, ctx.mouse_pos) &&
		rect_overlaps_vec2(get_clip_rect(ctx), ctx.mouse_pos) &&
		in_hover_root(ctx) \
	)
}

// update_control - Update widget hover/focus state based on mouse input
// id: Widget ID, rect: Widget rectangle, opt: Options
// Handles hover detection, focus changes, and click handling
update_control :: proc(ctx: ^Context, id: Id, rect: Rect, opt := Options{}) {
	mouseover := mouse_over(ctx, rect)

	if ctx.focus_id == id {
		ctx.updated_focus = true
	}
	if .NO_INTERACT in opt {
		return
	}
	if mouseover && !mouse_down(ctx) {
		ctx.hover_id = id
	}

	if ctx.focus_id == id {
		if mouse_pressed(ctx) && !mouseover {
			set_focus(ctx, 0)
		}
		if !mouse_down(ctx) && .HOLD_FOCUS not_in opt {
			set_focus(ctx, 0)
		}
	}

	if ctx.hover_id == id {
		if mouse_pressed(ctx) {
			set_focus(ctx, id)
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
text :: proc(ctx: ^Context, text: string) {
	text := text
	font := ctx.style.font
	color := ctx.style.colors[.TEXT]
	layout_begin_column(ctx)
	layout_row(ctx, {-1}, ctx.text_height(font))
	for len(text) > 0 {
		w: i32
		start: int
		end: int = len(text)
		r := layout_next(ctx)
		for ch, i in text {
			if ch == ' ' || ch == '\n' {
				word := text[start:i]
				w += ctx.text_width(font, word)
				if w > r.w && start != 0 {
					end = start
					break
				}
				w += ctx.text_width(font, text[i:i + 1])
				if ch == '\n' {
					end = i + 1
					break
				}
				start = i + 1
			}
		}
		draw_text(ctx, font, text[:end], Vec2{r.x, r.y}, color)
		text = text[end:]
	}
	layout_end_column(ctx)
}

// label - Draw a single-line non-interactive text label
// Used for displaying read-only information
label :: proc(ctx: ^Context, text: string) {
	draw_control_text(ctx, text, layout_next(ctx), .TEXT)
}

// button - Create a clickable button widget
// label: Text to display on the button
// icon: Optional icon to display
// Returns Result_Set with SUBMIT when button is clicked
button :: proc(
	ctx: ^Context,
	label: string,
	icon: Icon = .NONE,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	id := len(label) > 0 ? get_id(ctx, label) : get_id(ctx, uintptr(icon))
	r := layout_next(ctx)
	update_control(ctx, id, r, opt)
	/* handle click */
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		res += {.SUBMIT}
	}
	/* draw */
	draw_control_frame(ctx, id, r, .BUTTON, opt)
	if len(label) > 0 {
		draw_control_text(ctx, label, r, .TEXT, opt)
	}
	if icon != .NONE {
		draw_icon(ctx, icon, r, ctx.style.colors[.TEXT])
	}
	return
}

// checkbox - Create a toggleable checkbox
// label: Text label next to the checkbox
// state: Pointer to bool - true = checked, false = unchecked
// Returns Result_Set with CHANGE when state changes
checkbox :: proc(ctx: ^Context, label: string, state: ^bool) -> (res: Result_Set) {
	id := get_id(ctx, uintptr(state))
	r := layout_next(ctx)
	box := Rect{r.x, r.y, r.h, r.h}
	update_control(ctx, id, r, {})
	/* handle click */
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.CHANGE}
		state^ = !state^
	}
	/* draw */
	draw_control_frame(ctx, id, box, .BASE, {})
	if state^ {
		draw_icon(ctx, .CHECK, box, ctx.style.colors[.TEXT])
	}
	r = Rect{r.x + box.w, r.y, r.w - box.w, r.h}
	draw_control_text(ctx, label, r, .TEXT)
	return
}

// textbox_raw - Low-level text input field
// textbuf: Buffer containing the text
// textlen: Pointer to text length (will be updated)
// id: Widget ID
// r: Rectangle area
// Returns Result_Set with CHANGE on text modification, SUBMIT on Enter
textbox_raw :: proc(
	ctx: ^Context,
	textbuf: []u8,
	textlen: ^int,
	id: Id,
	r: Rect,
	opt := Options{},
) -> (
	res: Result_Set,
) {
	update_control(ctx, id, r, opt | {.HOLD_FOCUS})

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
		/* handle home/end */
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
			set_focus(ctx, 0)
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
	draw_control_frame(ctx, id, r, .BASE, opt)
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
		push_clip_rect(ctx, r)
		draw_rect(
			ctx,
			Rect{textx + min(headx, tailx), texty, abs(headx - tailx), texth},
			sel_color,
		)
		draw_text(ctx, font, textstr, Vec2{textx, texty}, text_color)
		draw_rect(ctx, Rect{textx + headx, texty, 1, texth}, text_color)
		pop_clip_rect(ctx)
	} else {
		draw_control_text(ctx, textstr, r, .TEXT, opt)
	}

	return
}

// parse_real - Parse a string to a Real (f32) value
@(private)
parse_real :: #force_inline proc(s: string) -> (Real, bool) {
	f, ok := strconv.parse_f64(s)
	return Real(f), ok
}

// number_textbox - Internal handler for editing number values via text input
// Activates when shift+clicking on a slider or number widget
// Returns true if in text editing mode
number_textbox :: proc(ctx: ^Context, value: ^Real, r: Rect, id: Id, fmt_string: string) -> bool {
	if ctx.mouse_pressed_bits == {.LEFT} && .SHIFT in ctx.key_down_bits && ctx.hover_id == id {
		ctx.number_edit_id = id
		nstr := fmt.bprintf(ctx.number_edit_buf[:], fmt_string, value^)
		ctx.number_edit_len = len(nstr)
	}
	if ctx.number_edit_id == id {
		res := textbox_raw(ctx, ctx.number_edit_buf[:], &ctx.number_edit_len, id, r, {})
		if .SUBMIT in res || ctx.focus_id != id {
			value^, _ = parse_real(string(ctx.number_edit_buf[:ctx.number_edit_len]))
			ctx.number_edit_id = 0
		} else {
			return true
		}
	}
	return false
}

// textbox - Create a text input field
// buf: Buffer to hold/edit text, textlen: Pointer to current text length
// Returns Result_Set with CHANGE on edit, SUBMIT on Enter
textbox :: proc(ctx: ^Context, buf: []u8, textlen: ^int, opt := Options{}) -> Result_Set {
	id := get_id(ctx, uintptr(&buf[0]))
	r := layout_next(ctx)
	return textbox_raw(ctx, buf, textlen, id, r, opt)
}

// slider - Create a horizontal slider widget
// value: Pointer to current value (modified by dragging or text input)
// low: Minimum value
// high: Maximum value
// step: Optional step value (0.0 = no stepping)
// fmt_string: Format string for displaying value (e.g., "%.2f")
// Click and drag to change value, or click to edit as text
// Returns Result_Set with CHANGE when value changes
slider :: proc(
	ctx: ^Context,
	value: ^Real,
	low, high: Real,
	step: Real = 0.0,
	fmt_string: string = SLIDER_FMT,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	last := value^
	v := last
	id := get_id(ctx, uintptr(value))
	base := layout_next(ctx)

	/* handle text input mode */
	if number_textbox(ctx, &v, base, id, fmt_string) {
		return
	}

	/* handle normal mode */
	update_control(ctx, id, base, opt)

	/* handle input */
	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} {
		v = low + Real(ctx.mouse_pos.x - base.x) * (high - low) / Real(base.w)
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
	draw_control_frame(ctx, id, base, .BASE, opt)
	/* draw thumb */
	w := ctx.style.thumb_size
	x := i32((v - low) * Real(base.w - w) / (high - low))
	thumb := Rect{base.x + x, base.y, w, base.h}
	draw_control_frame(ctx, id, thumb, .BUTTON, opt)
	/* draw text  */
	text_buf: [4096]byte
	draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, v), base, .TEXT, opt)

	return
}

// number - Create a numeric input field with +/- buttons
// value: Pointer to current value
// step: Amount to increment/decrement on button click
// fmt_string: Format string for displaying value
// Click +/- buttons or edit text directly
// Returns Result_Set with CHANGE when value changes
number :: proc(
	ctx: ^Context,
	value: ^Real,
	step: Real,
	fmt_string: string = SLIDER_FMT,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, uintptr(value))
	base := layout_next(ctx)
	last := value^

	/* handle text input mode */
	if number_textbox(ctx, value, base, id, fmt_string) {
		return
	}

	/* handle normal mode */
	update_control(ctx, id, base, opt)

	/* handle input */
	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} {
		value^ += Real(ctx.mouse_delta.x) * step
	}
	/* set flag if value changed */
	if value^ != last {
		res += {.CHANGE}
	}

	/* draw base */
	draw_control_frame(ctx, id, base, .BASE, opt)
	/* draw text  */
	text_buf: [4096]byte
	draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, value^), base, .TEXT, opt)

	return
}

// _header - Internal implementation for header/treenode toggle
// is_treenode: If true, behaves like tree node (with indentation)
@(private)
_header :: proc(ctx: ^Context, label: string, is_treenode: bool, opt := Options{}) -> Result_Set {
	id := get_id(ctx, label)
	idx, active := pool_get(ctx, ctx.treenode_pool[:], id)
	expanded := .EXPANDED in opt ? !active : active
	layout_row(ctx, {-1})
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	/* handle click */
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		active = !active
	}
	/* update pool ref */
	if idx >= 0 {
		if active {
			pool_update(ctx, &ctx.treenode_pool[idx])
		} else {
			ctx.treenode_pool[idx] = {}
		}
	} else if active {
		pool_init(ctx, ctx.treenode_pool[:], id)
	}
	/* draw */
	if is_treenode {
		if ctx.hover_id == id {
			ctx.draw_frame(ctx, r, .BUTTON_HOVER)
		}
	} else {
		draw_control_frame(ctx, id, r, .BUTTON)
	}
	draw_icon(
		ctx,
		expanded ? .EXPANDED : .COLLAPSED,
		Rect{r.x, r.y, r.h, r.h},
		ctx.style.colors[.TEXT],
	)
	r.x += r.h - ctx.style.padding
	r.w -= r.h - ctx.style.padding
	draw_control_text(ctx, label, r, .TEXT)
	return expanded ? {.ACTIVE} : {}
}

// header - Simple non-collapsible header (like tree node without children)
header :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set {
	return _header(ctx, label, false, opt)
}

//==============================================================================
// TREENODE FUNCTIONS - Collapsible tree nodes
//==============================================================================
// Tree nodes are collapsible containers with a clickable header.
// Use the scoped version (treenode()) in if-statements.
//==============================================================================

// begin_treenode - Start a collapsible tree node
// label: Text to display in the header
// opt: Options like EXPANDED (starts open)
// Returns Result_Set with ACTIVE when node is expanded
// When ACTIVE is returned, add widgets inside the if-block
begin_treenode :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set {
	res := _header(ctx, label, true, opt)
	if .ACTIVE in res {
		get_layout(ctx).indent += ctx.style.indent
		push(&ctx.id_stack, ctx.last_id)
	}
	return res
}

// end_treenode - Finish building the current tree node
end_treenode :: proc(ctx: ^Context) {
	get_layout(ctx).indent -= ctx.style.indent
	pop_id(ctx)
}


// scoped_end_treenode - Deferred cleanup for scoped treenode
// Automatically called when the treenode if-block exits
scoped_end_treenode :: proc(ctx: ^Context, _: string, _: Options, result_set: Result_Set) {
	if result_set != nil {
		end_treenode(ctx)
	}
}

/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = scoped_end_treenode)
// treenode - Scoped helper for tree nodes
// Use in if-statement: if treenode(ctx, "Label") { ... add widgets ... }
// Returns Result_Set - check for .ACTIVE to know if expanded
treenode :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set {
	return begin_treenode(ctx, label, opt)
}


// scrollbar - Internal scrollbar implementation
// cnt: Container, _b: Body rect, cs: Content size, id_string: ID, i: Axis (0=x, 1=y)
@(private)
scrollbar :: proc(ctx: ^Context, cnt: ^Container, _b: ^Rect, cs: Vec2, id_string: string, i: int) {
	b := (^struct {
			pos, size: [2]i32,
		})(_b)
	#assert(size_of(b^) == size_of(_b^))

	/* only add scrollbar if content size is larger than body */
	maxscroll := cs[i] - b.size[i]
	contentsize := b.size[i]
	if maxscroll > 0 && contentsize > 0 {
		id := get_id(ctx, id_string)

		/* get sizing / positioning */
		base := b^
		base.pos[1 - i] = b.pos[1 - i] + b.size[1 - i]
		base.size[1 - i] = ctx.style.scrollbar_size

		/* handle input */
		update_control(ctx, id, transmute(Rect)base)
		if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
			cnt.scroll[i] += ctx.mouse_delta[i] * cs[i] / base.size[i]
		}
		/* clamp scroll to limits */
		cnt.scroll[i] = clamp(cnt.scroll[i], 0, maxscroll)

		/* draw base and thumb */
		ctx.draw_frame(ctx, transmute(Rect)base, .SCROLL_BASE)
		thumb := base
		thumb.size[i] = max(ctx.style.thumb_size, base.size[i] * b.size[i] / cs[i])
		thumb.pos[i] += cnt.scroll[i] * (base.size[i] - thumb.size[i]) / maxscroll
		ctx.draw_frame(ctx, transmute(Rect)thumb, .SCROLL_THUMB)

		/* set this as the scroll_target (will get scrolled on mousewheel) */
		/* if the mouse is over it */
		if mouse_over(ctx, transmute(Rect)b^) {
			ctx.scroll_target = cnt
		}
	} else {
		cnt.scroll[i] = 0
	}
}

// scrollbars - Add scrollbars to a container if content overflows
// cnt: Container to add scrollbars to, body: Pointer to body rect (may be resized)
@(private)
scrollbars :: proc(ctx: ^Context, cnt: ^Container, body: ^Rect) {
	sz := ctx.style.scrollbar_size
	cs := cnt.content_size
	cs.x += ctx.style.padding * 2
	cs.y += ctx.style.padding * 2
	push_clip_rect(ctx, body^)
	/* resize body to make room for scrollbars */
	if cs.y > cnt.body.h {body.w -= sz}
	if cs.x > cnt.body.w {body.h -= sz}
	/* to create a horizontal or vertical scrollbar almost-identical code is
	** used; only the references to `x|y` `w|h` need to be switched */
	scrollbar(ctx, cnt, body, cs, "!scrollbarv", 1) // 1 = y,h
	scrollbar(ctx, cnt, body, cs, "!scrollbarh", 0) // 0 = x,w
	pop_clip_rect(ctx)
}

// push_container_body - Set up the content area of a container
@(private)
push_container_body :: proc(ctx: ^Context, cnt: ^Container, body: Rect, opt := Options{}) {
	body := body
	if .NO_SCROLL not_in opt {
		scrollbars(ctx, cnt, &body)
	}
	push_layout(ctx, expand_rect(body, -ctx.style.padding), cnt.scroll)
	cnt.body = body
}

// begin_root_container - Start a root-level container (window/popup)
@(private)
begin_root_container :: proc(ctx: ^Context, cnt: ^Container) {
	push(&ctx.container_stack, cnt)
	/* push container to roots list and push head command */
	push(&ctx.root_list, cnt)
	cnt.head = push_jump(ctx, nil)
	/* set as hover root if the mouse is overlapping this container and it has a
	** higher zindex than the current hover root */
	if rect_overlaps_vec2(cnt.rect, ctx.mouse_pos) &&
	   (ctx.next_hover_root == nil || cnt.zindex > ctx.next_hover_root.zindex) {
		ctx.next_hover_root = cnt
	}
	/* clipping is reset here in case a root-container is made within
	** another root-containers's begin/end block; this prevents the inner
	** root-container being clipped to the outer */
	push(&ctx.clip_stack, unclipped_rect)
}

// end_root_container - Finish a root container and set up jump commands
@(private)
end_root_container :: proc(ctx: ^Context) {
	/* push tail 'goto' jump command and set head 'skip' command. the final steps
	** on initing these are done in end() */
	cnt := get_current_container(ctx)
	cnt.tail = push_jump(ctx, nil)
	cnt.head.variant.(^Command_Jump).dst = &ctx.command_list.items[ctx.command_list.idx]
	/* pop base clip rect and container */
	pop_clip_rect(ctx)
	pop_container(ctx)
}

//==============================================================================
// WINDOW AND PANEL FUNCTIONS - Container widgets
//==============================================================================
// Windows and panels are containers that hold other widgets.
// Use the scoped versions (window(), panel()) in if-statements.
//==============================================================================

// begin_window - Start building a window's contents
// title: Window title (used as unique ID)
// rect: Initial position and size {x, y, w, h}
// opt: Options like NO_FRAME, NO_TITLE, NO_RESIZE, etc.
// Returns true if window is open and being rendered
begin_window :: proc(ctx: ^Context, title: string, rect: Rect, opt := Options{}) -> bool {
	assert(title != "", "missing window title")
	id := get_id(ctx, title)
	cnt := internal_get_container(ctx, id, opt)
	if cnt == nil || !cnt.open {
		return false
	}
	push(&ctx.id_stack, id)
	rect := rect

	if cnt.rect.w == 0 {
		cnt.rect = rect
	}
	begin_root_container(ctx, cnt)
	rect = cnt.rect
	body := cnt.rect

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
			tid := get_id(ctx, "!title")
			update_control(ctx, tid, tr, opt)
			draw_control_text(ctx, title, tr, .TITLE_TEXT, opt)
			if tid == ctx.focus_id && ctx.mouse_down_bits == {.LEFT} {
				cnt.rect.x += ctx.mouse_delta.x
				cnt.rect.y += ctx.mouse_delta.y
			}
			body.y += tr.h
			body.h -= tr.h
		}

		/* do `close` button */
		if .NO_CLOSE not_in opt {
			cid := get_id(ctx, "!close")
			r := Rect{tr.x + tr.w - tr.h, tr.y, tr.h, tr.h}
			tr.w -= r.w
			draw_icon(ctx, .CLOSE, r, ctx.style.colors[.TITLE_TEXT])
			update_control(ctx, cid, r, opt)
			if .LEFT in ctx.mouse_released_bits && cid == ctx.hover_id {
				cnt.open = false
			}
		}
	}

	/* do `resize` handle */
	if .NO_RESIZE not_in opt {
		sz := ctx.style.footer_height
		rid := get_id(ctx, "!resize")
		r := Rect{rect.x + rect.w - sz, rect.y + rect.h - sz, sz, sz}
		draw_icon(ctx, .RESIZE, r, ctx.style.colors[.TEXT])
		update_control(ctx, rid, r, opt)
		if rid == ctx.focus_id && .LEFT in ctx.mouse_down_bits {
			cnt.rect.w = max(96, cnt.rect.w + ctx.mouse_delta.x)
			cnt.rect.h = max(64, cnt.rect.h + ctx.mouse_delta.y)
		}
		body.h -= sz
	}

	push_container_body(ctx, cnt, body, opt)

	/* resize to content size */
	if .AUTO_SIZE in opt {
		r := get_layout(ctx).body
		cnt.rect.w = cnt.content_size.x + (cnt.rect.w - r.w)
		cnt.rect.h = cnt.content_size.y + (cnt.rect.h - r.h)
	}

	/* close if this is a popup window and elsewhere was clicked */
	if .POPUP in opt && mouse_pressed(ctx) && ctx.hover_root != cnt {
		cnt.open = false
	}

	push_clip_rect(ctx, cnt.body)
	pop_clip_rect(ctx)
	return true
}

// end_window - Finish building the current window
end_window :: proc(ctx: ^Context) {
	pop_clip_rect(ctx)
	end_root_container(ctx)
}


/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = scoped_end_window)
// window - Scoped helper for windows
// Use in if-statement: if window(ctx, "Title", {x,y,w,h}) { ... }
window :: proc(ctx: ^Context, title: string, rect: Rect, opt := Options{}) -> bool {
	return begin_window(ctx, title, rect, opt)
}

scoped_end_window :: proc(ctx: ^Context, _: string, _: Rect, _: Options, ok: bool) {
	if ok {
		end_window(ctx)
	}
}

// open_popup - Open a popup at the current mouse position
// name: Popup name (will be created if doesn't exist)
open_popup :: proc(ctx: ^Context, name: string) {
	cnt := get_container(ctx, name)
	/* set as hover root so popup isn't closed in begin_window()  */
	ctx.hover_root = cnt
	ctx.next_hover_root = cnt
	/* position at mouse cursor, open and bring-to-front */
	cnt.rect = Rect{ctx.mouse_pos.x, ctx.mouse_pos.y, 1, 1}
	cnt.open = true
	bring_to_front(ctx, cnt)
}

// begin_popup - Start building a popup window
// name: Popup identifier
// Returns true if popup is open
begin_popup :: proc(ctx: ^Context, name: string) -> bool {
	opt := Options{.POPUP, .AUTO_SIZE, .NO_RESIZE, .NO_SCROLL, .NO_TITLE, .CLOSED}
	return begin_window(ctx, name, Rect{}, opt)
}

// end_popup - Finish building the current popup
end_popup :: proc(ctx: ^Context) {
	end_window(ctx)
}


/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = scoped_end_popup)
// popup - Scoped helper for popups
// Use in if-statement: if popup(ctx, "My Popup") { ... }
popup :: proc(ctx: ^Context, name: string) -> bool {
	return begin_popup(ctx, name)
}

// scoped_end_popup - Deferred cleanup for scoped popup
// Automatically called when the popup if-block exits
scoped_end_popup :: proc(ctx: ^Context, _: string, ok: bool) {
	if ok {
		end_popup(ctx)
	}
}

// begin_panel - Start building a panel (group of widgets)
// name: Panel name (used as unique ID)
// opt: Options like NO_FRAME
// Panels group widgets together and can have their own layout
begin_panel :: proc(ctx: ^Context, name: string, opt := Options{}) {
	assert(name != "", "missing panel name")
	push_id(ctx, name)
	cnt := internal_get_container(ctx, ctx.last_id, opt)
	cnt.rect = layout_next(ctx)
	if .NO_FRAME not_in opt {
		ctx.draw_frame(ctx, cnt.rect, .PANEL_BG)
	}
	push(&ctx.container_stack, cnt)
	push_container_body(ctx, cnt, cnt.rect, opt)
	push_clip_rect(ctx, cnt.body)
}

// end_panel - Finish building the current panel
end_panel :: proc(ctx: ^Context) {
	pop_clip_rect(ctx)
	pop_container(ctx)
}

//==============================================================================
// INTERNAL HELPERS - Mouse state queries
//==============================================================================

// mouse_released - Check if any mouse button was released this frame
@(private)
mouse_released :: #force_inline proc(ctx: ^Context) -> bool {return ctx.mouse_released_bits != nil}
// mouse_pressed - Check if any mouse button was pressed this frame
@(private)
mouse_pressed :: #force_inline proc(ctx: ^Context) -> bool {return ctx.mouse_pressed_bits != nil}
// mouse_down - Check if any mouse button is currently held
@(private)
mouse_down :: #force_inline proc(ctx: ^Context) -> bool {return ctx.mouse_down_bits != nil}

//==============================================================================
// USAGE FLOW - How to use MicroUI in your application
//==============================================================================
//
// 1. SETUP (once at startup)
//    --------------------
//    - Create a Context variable
//    - Call init(ctx) to initialize it
//    - Set required callbacks on ctx:
//        ctx.text_width  = your_font_width_function
//        ctx.text_height = your_font_height_function
//        ctx.draw_frame  = your_frame_drawing_function
//    - Optionally set ctx.style.font to your font
//
// 2. EACH FRAME (game loop)
//    -------------------
//    a) Pass input to MicroUI BEFORE begin():
//        input_mouse_move(ctx, mouse_x, mouse_y)
//        input_mouse_down(ctx, mouse_x, mouse_y, .LEFT)
//        input_key_down(ctx, .CTRL)
//        input_text(ctx, "typed characters")
//        input_scroll(ctx, 0, wheel_delta)
//
//    b) Call begin(ctx) to start a new frame:
//        begin(ctx)
//
//    c) Build your UI by calling widget functions:
//        // Windows
//        if window(ctx, "My Window", {100, 100, 300, 200}) {
//            // Inside window - widgets go here
//            text(ctx, "Hello World!")
//            button(ctx, "Click Me")
//            checkbox(ctx, "Enable Feature", &enabled)
//            slider(ctx, &value, 0.0, 100.0)
//        }
//
//        // Panels (grouping)
//        if panel(ctx, "Settings") {
//            label(ctx, "Some setting:")
//        }
//
//        // Tree nodes (collapsible)
//        if treenode(ctx, "Advanced Options") {
//            // These are hidden until expanded
//        }
//
//    d) Call end(ctx) to finish building the frame:
//        end(ctx)
//
// 3. RENDERING (after end())
//    -----------------------
//    - Iterate through the command list to actually draw the UI
//    - Use next_command() to iterate:
//
//        cmd: ^Command = nil
//        for next_command(ctx, \u0026cmd) {
//            switch v in cmd.variant {
//            case ^Command_Text:
//                draw_text(v.pos, v.str, v.color)
//            case ^Command_Rect:
//                draw_rectangle(v.rect, v.color)
//            case ^Command_Clip:
//                set_clipping(v.rect)
//            case ^Command_Icon:
//                draw_icon(v.id, v.rect, v.color)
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
// - Layout: Widgets are placed automatically in a column by default.
//   Use layout_row() for horizontal layouts, layout_column() for groups.
//
// - Result Values: Widgets return Result_Set with flags:
//   - .SUBMIT: User clicked/activated (button pressed, enter in textbox)
//   - .CHANGE: Value changed (checkbox toggled, slider moved)
//   - .ACTIVE: Widget is currently expanded/open (tree nodes)
//
// - Scoped Helpers: Use window(), panel(), treenode() in if-statements.
//   They automatically call end_* when the block exits.
//
// EXAMPLE
// -------
//
//    // Setup
//    ctx: microui.Context
//    microui.init(&ctx)
//    ctx.text_width = font_width
//    ctx.text_height = font_height
//    ctx.draw_frame = draw_frame
//    ctx.style.font = my_font
//
//    // Game loop
//    for {
//        // Input
//        input_mouse_move(&ctx, win.mouse_x, win.mouse_y)
//        for btn in win.mouse_buttons {
//            if win.just_pressed[btn] { input_mouse_down(&ctx, ..., btn) }
//            if win.just_released[btn] { input_mouse_up(&ctx, ..., btn) }
//        }
//        input_text(&ctx, win.input_text)
//
//        // Build UI
//        begin(&ctx)
//
//        if window(&ctx, "Demo", {50, 50, 400, 300}) {
//            text(&ctx, "Welcome to MicroUI!")
//
//            if button(&ctx, "Open Popup") == {.SUBMIT} {
//                open_popup(&ctx, "My Popup")
//            }
//
//            if begin_popup(&ctx, "My Popup") {
//                text(&ctx, "This is a popup!")
//                if button(&ctx, "Close") == {.SUBMIT} {
//                    close_popup(&ctx)
//                }
//                end_popup(&ctx)
//            }
//
//            checkbox(&ctx, "Enable feature", \u0026feature_enabled)
//            slider(&ctx, \u0026volume, 0.0, 100.0)
//        }
//
//        end(&ctx)
//
//        // Render commands
//        render_commands(&ctx)
//    }
//
//==============================================================================
