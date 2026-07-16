package engine

import "core:sort"
import "core:strings"
import textedit "core:text/edit"

@(private)
_ui_unclipped_rect := UI_Rect{0, 0, 0x1000000, 0x1000000}

DARK_THEME := UI_Style {
	font = nil,
	size = {68, 10},
	padding = 5,
	spacing = 4,
	indent = 24,
	title_height = 24,
	footer_height = 20,
	scrollbar_size = 12,
	thumb_size = 8,
	border_width = 1,
	roles = {
		.ACCENT = {75, 75, 75, 255},
		.ACCENT_HOVER = {95, 95, 95, 255},
		.ACCENT_FOCUS = {115, 115, 115, 255},
		.ACCENT_ACTIVE = {65, 65, 65, 255},
		.SURFACE = {50, 50, 50, 255},
		.SURFACE_HOVER = {55, 55, 55, 255},
		.SURFACE_FOCUS = {60, 60, 60, 255},
		.SURFACE_ACTIVE = {40, 40, 40, 255},
		.SURFACE_TITLE = {25, 25, 25, 255},
		.SURFACE_TITLE_HOVER = {40, 40, 40, 255},
		.SURFACE_TITLE_ACTIVE = {35, 35, 35, 255},
		.SCROLL_TRACK = {43, 43, 43, 255},
		.SCROLL_THUMB = {30, 30, 30, 255},
		.BACKGROUND = {20, 20, 20, 255},
		.ERROR = {200, 50, 50, 255},
		.OUTLINE = {25, 25, 25, 255},
		.SELECTION = {90, 90, 90, 255},
		.ON_ACCENT = {230, 230, 230, 255},
		.ON_SURFACE = {230, 230, 230, 255},
		.ON_SURFACE_TITLE = {240, 240, 240, 255},
		.ON_BACKGROUND = {200, 200, 200, 255},
		.ON_ERROR = {255, 255, 255, 255},
	},
}

LIGHT_THEME := UI_Style {
	font = nil,
	size = {68, 10},
	padding = 5,
	spacing = 4,
	indent = 24,
	title_height = 24,
	footer_height = 20,
	scrollbar_size = 12,
	thumb_size = 8,
	border_width = 1,
	roles = {
		.ACCENT = {50, 120, 220, 255},
		.ACCENT_HOVER = {70, 140, 240, 255},
		.ACCENT_FOCUS = {90, 160, 255, 255},
		.ACCENT_ACTIVE = {40, 100, 200, 255},
		.SURFACE = {240, 240, 240, 255},
		.SURFACE_HOVER = {230, 230, 230, 255},
		.SURFACE_FOCUS = {220, 220, 220, 255},
		.SURFACE_ACTIVE = {200, 200, 200, 255},
		.SURFACE_TITLE = {220, 220, 220, 255},
		.SURFACE_TITLE_HOVER = {210, 210, 210, 255},
		.SURFACE_TITLE_ACTIVE = {200, 200, 200, 255},
		.SCROLL_TRACK = {215, 215, 215, 255},
		.SCROLL_THUMB = {190, 190, 190, 255},
		.BACKGROUND = {255, 255, 255, 255},
		.ERROR = {220, 50, 50, 255},
		.OUTLINE = {180, 180, 180, 255},
		.SELECTION = {180, 200, 230, 255},
		.ON_ACCENT = {255, 255, 255, 255},
		.ON_SURFACE = {30, 30, 30, 255},
		.ON_SURFACE_TITLE = {20, 20, 20, 255},
		.ON_BACKGROUND = {60, 60, 60, 255},
		.ON_ERROR = {255, 255, 255, 255},
	},
}

@(private)
_ui_expand_rect :: proc(rect: UI_Rect, offset: i32) -> UI_Rect {
	return UI_Rect{rect.x - offset, rect.y - offset, rect.w + offset * 2, rect.h + offset * 2}
}

@(private)
_ui_intersect_rects :: proc(rect_a, rect_b: UI_Rect) -> UI_Rect {
	x_min := max(rect_a.x, rect_b.x)
	y_min := max(rect_a.y, rect_b.y)
	x_max := min(rect_a.x + rect_a.w, rect_b.x + rect_b.w)
	y_max := min(rect_a.y + rect_a.h, rect_b.y + rect_b.h)
	if x_max < x_min {x_max = x_min}
	if y_max < y_min {y_max = y_min}
	return UI_Rect{x_min, y_min, x_max - x_min, y_max - y_min}
}

@(private)
_ui_rect_overlaps_vec2 :: proc(rect: UI_Rect, point: UI_Vec2) -> bool {
	return(
		point.x >= rect.x &&
		point.x < rect.x + rect.w &&
		point.y >= rect.y &&
		point.y < rect.y + rect.h \
	)
}

@(private)
_ui_default_draw_frame :: proc(ctx: ^UI_Context, rect: UI_Rect, role: UI_Color_Role) {
	_ui_draw_rect(ctx, rect, ctx.style.roles[role])
	#partial switch role {
	case .SCROLL_TRACK, .SCROLL_THUMB, .SURFACE_TITLE, .SURFACE_TITLE_HOVER, .SURFACE_TITLE_ACTIVE:
		return
	}
	if ctx.style.roles[.OUTLINE].a != 0 {
		_ui_draw_box(ctx, _ui_expand_rect(rect, ctx.style.border_width), ctx.style.roles[.OUTLINE])
	}
}

//==============================================================================
// CORE LIFECYCLE
//==============================================================================

//TODO: Add copyboard support
@(private)
_ui_init :: proc(
	ctx: ^UI_Context,
	set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil,
	get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil,
	clipboard_user_data: rawptr = nil,
) {
	ctx^ = {}
	ctx.draw_frame = _ui_default_draw_frame
	ctx._style = DARK_THEME
	ctx.style = &ctx._style
	ctx.text_input = strings.builder_from_bytes(ctx._text_store[:])

	ctx.textbox_state.set_clipboard = set_clipboard
	ctx.textbox_state.get_clipboard = get_clipboard
	ctx.textbox_state.clipboard_user_data = clipboard_user_data
}

@(private)
_ui_begin :: proc(ctx: ^UI_Context) {
	assert(ctx.text_width != nil, "ctx.text_width is not set")
	assert(ctx.text_height != nil, "ctx.text_height is not set")

	ctx.command_list.idx = 0
	ctx.root_list.idx = 0
	ctx.scroll_target = nil
	ctx.hover_root = ctx.next_hover_root
	ctx.next_hover_root = nil

	ctx.mouse_delta.x = ctx.mouse_pos.x - ctx.last_mouse_pos.x
	ctx.mouse_delta.y = ctx.mouse_pos.y - ctx.last_mouse_pos.y
	ctx.frame += 1
}

@(private)
_ui_end :: proc(ctx: ^UI_Context) {
	assert(ctx.container_stack.idx == 0)
	assert(ctx.clip_stack.idx == 0)
	assert(ctx.id_stack.idx == 0)
	assert(ctx.layout_stack.idx == 0)

	if ctx.scroll_target != nil {
		ctx.scroll_target.scroll.x += ctx.scroll_delta.x
		ctx.scroll_target.scroll.y += ctx.scroll_delta.y
	}

	if !ctx.updated_focus {
		ctx.focus_id = 0
	}
	ctx.updated_focus = false

	if _ui_mouse_pressed(ctx) &&
	   ctx.next_hover_root != nil &&
	   ctx.next_hover_root.zindex < ctx.last_zindex &&
	   ctx.next_hover_root.zindex >= 0 {
		_ui_bring_to_front(ctx, ctx.next_hover_root)
	}

	ctx.key_pressed_bits = {}
	strings.builder_reset(&ctx.text_input)
	ctx.mouse_pressed_bits = {}
	ctx.mouse_released_bits = {}
	ctx.scroll_delta = UI_Vec2{0, 0}
	ctx.last_mouse_pos = ctx.mouse_pos

	container_count := ctx.root_list.idx
	sort.quick_sort_proc(
		ctx.root_list.items[:container_count],
		proc(left, right: ^UI_Container) -> int {
			return int(left.zindex) - int(right.zindex)
		},
	)

	for index: i32 = 0; index < container_count; index += 1 {
		container := ctx.root_list.items[index]
		if index == 0 {
			jump_command := (^UI_Command_Jump)(&ctx.command_list.items[0])
			jump_command.dst = rawptr(uintptr(container.head) + size_of(UI_Command_Jump))
		} else {
			previous := ctx.root_list.items[index - 1]
			previous.tail.variant.(^UI_Command_Jump).dst = rawptr(
				uintptr(container.head) + size_of(UI_Command_Jump),
			)
		}
		if index == container_count - 1 {
			container.tail.variant.(^UI_Command_Jump).dst = rawptr(
				&ctx.command_list.items[ctx.command_list.idx],
			)
		}
	}

	if len(ctx.toasts) > 0 {
		toasts_start := ctx.command_list.idx
		_ui_push(&ctx.clip_stack, _ui_unclipped_rect)
		_ui_draw_toasts(ctx)
		_ui_pop(&ctx.clip_stack)
		if container_count > 0 {
			last := ctx.root_list.items[container_count - 1]
			last.tail.variant.(^UI_Command_Jump).dst = rawptr(
				&ctx.command_list.items[toasts_start],
			)
		}
	}
}

//==============================================================================
// FOCUS
//==============================================================================

@(private)
_ui_set_focus :: proc(ctx: ^UI_Context, id: UI_Id) {
	ctx.focus_id = id
	ctx.updated_focus = true
}

@(private)
_ui_has_focus :: proc(ctx: ^UI_Context) -> bool {
	return ctx.focus_id != 0
}

@(private)
_ui_is_hovered :: proc(ctx: ^UI_Context) -> bool {
	return ctx.hover_root != nil
}

//==============================================================================
// ID MANAGEMENT
//==============================================================================

@(private)
_ui_get_id :: proc {
	_ui_get_id_string,
	_ui_get_id_bytes,
	_ui_get_id_rawptr,
	_ui_get_id_uintptr,
}

@(private)
_ui_get_id_string :: #force_inline proc(
	ctx: ^UI_Context,
	str: string,
) -> UI_Id {return _ui_get_id_bytes(ctx, transmute([]byte)str)}

@(private)
_ui_get_id_rawptr :: #force_inline proc(
	ctx: ^UI_Context,
	data: rawptr,
	size: int,
) -> UI_Id {return _ui_get_id_bytes(ctx, ([^]u8)(data)[:size])}

@(private)
_ui_get_id_uintptr :: #force_inline proc(ctx: ^UI_Context, ptr: uintptr) -> UI_Id {
	ptr := ptr
	return _ui_get_id_bytes(ctx, ([^]u8)(&ptr)[:size_of(ptr)])
}

@(private)
_ui_get_id_bytes :: proc(ctx: ^UI_Context, bytes: []byte) -> UI_Id {
	UI_HASH_INITIAL :: 2166136261
	ui_hash :: proc(ui_hash: ^UI_Id, data: []byte) {
		data_size := len(data)
		current_ptr := ([^]u8)(raw_data(data))
		for ; data_size > 0; data_size -= 1 {
			ui_hash^ = UI_Id(u32(ui_hash^) ~ u32(current_ptr[0])) * 16777619
			current_ptr = current_ptr[1:]
		}
	}

	index := ctx.id_stack.idx
	result := ctx.id_stack.items[index - 1] if index > 0 else UI_HASH_INITIAL
	ui_hash(&result, bytes)
	ctx.last_id = result
	return result
}

//==============================================================================
// ID STACK
//==============================================================================

@(private)
_ui_push_id :: proc {
	_ui_push_id_string,
	_ui_push_id_bytes,
	_ui_push_id_rawptr,
	_ui_push_id_uintptr,
}

@(private)
_ui_push_id_string :: #force_inline proc(ctx: ^UI_Context, str: string) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, str),
	)}

@(private)
_ui_push_id_rawptr :: #force_inline proc(ctx: ^UI_Context, data: rawptr, size: int) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, data, size),
	)}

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
// CLIPPING
//==============================================================================

@(private)
_ui_push_clip_rect :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	last_rect := _ui_get_clip_rect(ctx)
	_ui_push(&ctx.clip_stack, _ui_intersect_rects(rect, last_rect))
}

@(private)
_ui_pop_clip_rect :: proc(ctx: ^UI_Context) {
	_ui_pop(&ctx.clip_stack)
}

@(private)
_ui_get_clip_rect :: proc(ctx: ^UI_Context) -> UI_Rect {
	assert(ctx.clip_stack.idx > 0)
	return ctx.clip_stack.items[ctx.clip_stack.idx - 1]
}

@(private)
_ui_check_clip :: proc(ctx: ^UI_Context, rect: UI_Rect) -> UI_Clip {
	clip_rect := _ui_get_clip_rect(ctx)
	if rect.x > clip_rect.x + clip_rect.w ||
	   rect.x + rect.w < clip_rect.x ||
	   rect.y > clip_rect.y + clip_rect.h ||
	   rect.y + rect.h < clip_rect.y {
		return .ALL
	}
	if rect.x >= clip_rect.x &&
	   rect.x + rect.w <= clip_rect.x + clip_rect.w &&
	   rect.y >= clip_rect.y &&
	   rect.y + rect.h <= clip_rect.y + clip_rect.h {
		return .NONE
	}
	return .PART
}

//==============================================================================
// OBJECT POOLING
//==============================================================================

@(private)
_ui_pool_init :: proc(ctx: ^UI_Context, items: []UI_Pool_Item, id: UI_Id) -> int {
	oldest_frame := ctx.frame
	oldest_index := -1
	for _, item_index in items {
		if items[item_index].last_update < oldest_frame {
			oldest_frame = items[item_index].last_update
			oldest_index = item_index
		}
	}
	assert(oldest_index > -1)
	items[oldest_index].id = id
	_ui_pool_update(ctx, &items[oldest_index])
	return oldest_index
}

@(private)
_ui_pool_get :: proc(ctx: ^UI_Context, items: []UI_Pool_Item, id: UI_Id) -> (int, bool) {
	for _, item_index in items {
		if items[item_index].id == id {
			return item_index, true
		}
	}
	return -1, false
}

@(private)
_ui_pool_update :: proc(ctx: ^UI_Context, item: ^UI_Pool_Item) {
	item.last_update = ctx.frame
}

//==============================================================================
// INPUT HANDLERS
//==============================================================================

@(private)
_ui_input_mouse_move :: proc(ctx: ^UI_Context, x, y: i32) {
	ctx.mouse_pos = UI_Vec2{x, y}
}

@(private)
_ui_input_mouse_down :: proc(ctx: ^UI_Context, x, y: i32, btn: UI_Mouse) {
	_ui_input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits += {btn}
	ctx.mouse_pressed_bits += {btn}
}

@(private)
_ui_input_mouse_up :: proc(ctx: ^UI_Context, x, y: i32, btn: UI_Mouse) {
	_ui_input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits -= {btn}
	ctx.mouse_released_bits += {btn}
}

@(private)
_ui_input_scroll :: proc(ctx: ^UI_Context, x, y: i32) {
	ctx.scroll_delta.x += x
	ctx.scroll_delta.y += y
}

@(private)
_ui_input_key_down :: proc(ctx: ^UI_Context, key: UI_Key) {
	ctx.key_pressed_bits += {key}
	ctx.key_down_bits += {key}
}

@(private)
_ui_input_key_up :: proc(ctx: ^UI_Context, key: UI_Key) {
	ctx.key_down_bits -= {key}
}

@(private)
_ui_input_text :: proc(ctx: ^UI_Context, text: string) {
	strings.write_string(&ctx.text_input, text)
}

//==============================================================================
// COMMAND LIST
//==============================================================================

@(private)
_ui_push_command :: proc(ctx: ^UI_Context, $Type: typeid, extra_size := 0) -> ^Type {
	command_size := i32(size_of(Type) + extra_size)
	command := transmute(^Type)&ctx.command_list.items[ctx.command_list.idx]
	assert(ctx.command_list.idx + command_size < UI_COMMAND_LIST_SIZE)
	ctx.command_list.idx += command_size
	command.variant = command
	command.size = command_size
	return command
}

@(private)
_ui_next_command :: proc "contextless" (ctx: ^UI_Context, p_command: ^^UI_Command) -> bool {
	command := p_command^
	defer p_command^ = command
	if command != nil {
		command = (^UI_Command)(uintptr(command) + uintptr(command.size))
	} else {
		command = (^UI_Command)(&ctx.command_list.items[0])
	}
	ui_invalid_command :: #force_inline proc "contextless" (ctx: ^UI_Context) -> ^UI_Command {
		return (^UI_Command)(&ctx.command_list.items[ctx.command_list.idx])
	}
	for command != ui_invalid_command(ctx) {
		if jump, ok := command.variant.(^UI_Command_Jump); ok {
			command = (^UI_Command)(jump.dst)
			continue
		}
		return true
	}
	return false
}

@(private)
_ui_next_command_iterator :: proc "contextless" (
	ctx: ^UI_Context,
	p_command: ^^UI_Command,
) -> (
	UI_Command_Variant,
	bool,
) {
	if _ui_next_command(ctx, p_command) {
		return p_command^.variant, true
	}
	return nil, false
}

@(private)
_ui_push_jump :: proc(ctx: ^UI_Context, destination: ^UI_Command) -> ^UI_Command {
	command := _ui_push_command(ctx, UI_Command_Jump)
	command.dst = destination
	return command
}

@(private)
_ui_set_clip :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	command := _ui_push_command(ctx, UI_Command_Clip)
	command.rect = rect
}

@(private)
_ui_draw_rect :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color) {
	rect := rect
	rect = _ui_intersect_rects(rect, _ui_get_clip_rect(ctx))
	if rect.w > 0 && rect.h > 0 {
		command := _ui_push_command(ctx, UI_Command_Rect)
		command.rect = rect
		command.color = color
	}
}

@(private)
_ui_draw_box :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color) {
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y + rect.h - 1, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x, rect.y, 1, rect.h}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + rect.w - 1, rect.y, 1, rect.h}, color)
}

@(private)
_ui_draw_text :: proc(
	ctx: ^UI_Context,
	font: UI_Font,
	str: string,
	pos: UI_Vec2,
	color: UI_Color,
) {
	text_rect := UI_Rect{pos.x, pos.y, ctx.text_width(font, str), ctx.text_height(font)}
	clip_state := _ui_check_clip(ctx, text_rect)
	switch clip_state {
	case .NONE:
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	text_command := _ui_push_command(ctx, UI_Command_Text, len(str))
	text_command.pos = pos
	text_command.color = color
	text_command.font = font
	dest_str := ([^]byte)(text_command)[size_of(UI_Command_Text):][:len(str)]
	copy(dest_str, str)
	text_command.str = string(dest_str)
	if clip_state != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

@(private)
_ui_draw_icon :: proc(ctx: ^UI_Context, id: UI_Icon, rect: UI_Rect, color: UI_Color) {
	clip_state := _ui_check_clip(ctx, rect)
	switch clip_state {
	case .NONE:
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	command := _ui_push_command(ctx, UI_Command_Icon)
	command.id = id
	command.rect = rect
	command.color = color
	if clip_state != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

//==============================================================================
// MOUSE STATE HELPERS
//==============================================================================

@(private)
_ui_mouse_released :: #force_inline proc(ctx: ^UI_Context) -> bool {return(
		ctx.mouse_released_bits !=
		nil \
	)}
@(private)
_ui_mouse_pressed :: #force_inline proc(ctx: ^UI_Context) -> bool {return(
		ctx.mouse_pressed_bits !=
		nil \
	)}
@(private)
_ui_mouse_down :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_down_bits != nil}
