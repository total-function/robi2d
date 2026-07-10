package engine

import "core:sort"
import "core:strings"
import textedit "core:text/edit"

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

@(private)
_ui_expand_rect :: proc(rect: UI_Rect, n: i32) -> UI_Rect {
	return UI_Rect{rect.x - n, rect.y - n, rect.w + n * 2, rect.h + n * 2}
}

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

@(private)
_ui_rect_overlaps_vec2 :: proc(r: UI_Rect, p: UI_Vec2) -> bool {
	return p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h
}

@(private)
_ui_default_draw_frame :: proc(ctx: ^UI_Context, rect: UI_Rect, colorid: UI_Color_Type) {
	_ui_draw_rect(ctx, rect, ctx.style.colors[colorid])
	if colorid == .SCROLL_BASE || colorid == .SCROLL_THUMB || colorid == .TITLE_BG {
		return
	}
	if ctx.style.colors[.BORDER].a != 0 {
		_ui_draw_box(ctx, _ui_expand_rect(rect, 1), ctx.style.colors[.BORDER])
	}
}

//==============================================================================
// CORE LIFECYCLE
//==============================================================================

@(private)
_ui_init :: proc(
	ctx: ^UI_Context,
	set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil,
	get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil,
	clipboard_user_data: rawptr = nil,
) {
	ctx^ = {}
	ctx.draw_frame = _ui_default_draw_frame
	ctx._style = _ui_default_style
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

	n := ctx.root_list.idx
	sort.quick_sort_proc(ctx.root_list.items[:n], proc(a, b: ^UI_Container) -> int {
		return int(a.zindex) - int(b.zindex)
	})

	for i: i32 = 0; i < n; i += 1 {
		cnt := ctx.root_list.items[i]
		if i == 0 {
			cmd := (^UI_Command_Jump)(&ctx.command_list.items[0])
			cmd.dst = rawptr(uintptr(cnt.head) + size_of(UI_Command_Jump))
		} else {
			prev := ctx.root_list.items[i - 1]
			prev.tail.variant.(^UI_Command_Jump).dst = rawptr(
				uintptr(cnt.head) + size_of(UI_Command_Jump),
			)
		}
		if i == n - 1 {
			cnt.tail.variant.(^UI_Command_Jump).dst = rawptr(
				&ctx.command_list.items[ctx.command_list.idx],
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
_ui_get_id_string :: #force_inline proc(ctx: ^UI_Context, str: string) -> UI_Id {return _ui_get_id_bytes(
		ctx,
		transmute([]byte)str,
	)}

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
	last := _ui_get_clip_rect(ctx)
	_ui_push(&ctx.clip_stack, _ui_intersect_rects(rect, last))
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
// OBJECT POOLING
//==============================================================================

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

@(private)
_ui_pool_get :: proc(ctx: ^UI_Context, items: []UI_Pool_Item, id: UI_Id) -> (int, bool) {
	for _, i in items {
		if items[i].id == id {
			return i, true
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
	size := i32(size_of(Type) + extra_size)
	cmd := transmute(^Type)&ctx.command_list.items[ctx.command_list.idx]
	assert(ctx.command_list.idx + size < UI_COMMAND_LIST_SIZE)
	ctx.command_list.idx += size
	cmd.variant = cmd
	cmd.size = size
	return cmd
}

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

@(private)
_ui_push_jump :: proc(ctx: ^UI_Context, dst: ^UI_Command) -> ^UI_Command {
	cmd := _ui_push_command(ctx, UI_Command_Jump)
	cmd.dst = dst
	return cmd
}

@(private)
_ui_set_clip :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	cmd := _ui_push_command(ctx, UI_Command_Clip)
	cmd.rect = rect
}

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

@(private)
_ui_draw_box :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color) {
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y + rect.h - 1, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x, rect.y, 1, rect.h}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + rect.w - 1, rect.y, 1, rect.h}, color)
}

@(private)
_ui_draw_text :: proc(ctx: ^UI_Context, font: UI_Font, str: string, pos: UI_Vec2, color: UI_Color) {
	rect := UI_Rect{pos.x, pos.y, ctx.text_width(font, str), ctx.text_height(font)}
	clipped := _ui_check_clip(ctx, rect)
	switch clipped {
	case .NONE:
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	text_cmd := _ui_push_command(ctx, UI_Command_Text, len(str))
	text_cmd.pos = pos
	text_cmd.color = color
	text_cmd.font = font
	dst_str := ([^]byte)(text_cmd)[size_of(UI_Command_Text):][:len(str)]
	copy(dst_str, str)
	text_cmd.str = string(dst_str)
	if clipped != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

@(private)
_ui_draw_icon :: proc(ctx: ^UI_Context, id: UI_Icon, rect: UI_Rect, color: UI_Color) {
	clipped := _ui_check_clip(ctx, rect)
	switch clipped {
	case .NONE:
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	cmd := _ui_push_command(ctx, UI_Command_Icon)
	cmd.id = id
	cmd.rect = rect
	cmd.color = color
	if clipped != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

//==============================================================================
// MOUSE STATE HELPERS
//==============================================================================

@(private)
_ui_mouse_released :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_released_bits != nil}
@(private)
_ui_mouse_pressed :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_pressed_bits != nil}
@(private)
_ui_mouse_down :: #force_inline proc(ctx: ^UI_Context) -> bool {return ctx.mouse_down_bits != nil}
