package engine

import "core:strings"

// Clip rect large enough to cover any screen. Push it to reset clipping.
@(private)
_ui_unclipped_rect := UI_Rect{0, 0, 0x1000000, 0x1000000}

// Alpha multiplier applied to colors while a disabled block is open.
@(private)
_UI_DISABLED_ALPHA :: 128

// Grows a rect on every side. A negative offset shrinks it.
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

// Halves the alpha of a color while a disabled block is open, so the whole
// block fades without every widget checking the disabled state itself.
@(private)
_ui_disabled_color :: proc(ctx: ^UI_Context, color: UI_Color) -> UI_Color {
	if ctx.disabled_depth == 0 {
		return color
	}
	return UI_Color{color.r, color.g, color.b, u8(u32(color.a) * _UI_DISABLED_ALPHA / 255)}
}

// Draws a role fill and its outline. A positive radius rounds both. The
// outline is an expanded filled shape behind the fill, so its band stays even
// at the corners.
@(private)
_ui_draw_frame :: proc(ctx: ^UI_Context, rect: UI_Rect, role: UI_Color_Role, corner_radius: i32) {
	outline := ctx.style.roles[.OUTLINE]
	if outline.a != 0 {
		outline_rect := _ui_expand_rect(rect, ctx.style.border_width)
		if corner_radius > 0 {
			_ui_draw_rect(ctx, outline_rect, outline, corner_radius + ctx.style.border_width)
		} else {
			_ui_draw_box(ctx, outline_rect, outline)
		}
	}
	_ui_draw_rect(ctx, rect, ctx.style.roles[role], corner_radius)
}

// Draws the role color and an outline, except for scroll and title roles.
@(private)
_ui_default_draw_frame :: proc(ctx: ^UI_Context, rect: UI_Rect, role: UI_Color_Role) {
	corner_radius := ctx.style.corner_radius
	// A full switch makes a new role a compile error here, so no role can be
	// added and silently skipped. The roles that return draw no outline.
	switch role {
	case .SCROLL_TRACK,
	     .SCROLL_THUMB,
	     .SURFACE_TITLE,
	     .SURFACE_TITLE_HOVER,
	     .SURFACE_TITLE_ACTIVE,
	     .SHADOW:
		corner_radius = 0
	case .ACCENT,
	     .ACCENT_HOVER,
	     .ACCENT_FOCUS,
	     .ACCENT_ACTIVE,
	     .SURFACE,
	     .SURFACE_HOVER,
	     .SURFACE_FOCUS,
	     .SURFACE_ACTIVE,
	     .BACKGROUND,
	     .ERROR,
	     .OUTLINE,
	     .SELECTION,
	     .ON_ACCENT,
	     .ON_SURFACE,
	     .ON_SURFACE_TITLE,
	     .ON_BACKGROUND,
	     .ON_ERROR,
	     .FOCUS_RING:
	}
	_ui_draw_frame(ctx, rect, role, corner_radius)
}

//==============================================================================
// FOCUS
//==============================================================================

@(private)
_ui_set_focus :: proc(ctx: ^UI_Context, id: UI_Id) {
	ctx.focus_id = id
	ctx.updated_focus = true
}

// Reports whether any widget has focus.
@(private)
_ui_has_focus :: proc(ctx: ^UI_Context) -> bool {
	return ctx.focus_id != 0
}

// Returns the root container that owns the current widget. A root has a jump
// command at its head; a panel inside it has no head command.
@(private)
_ui_current_root_container :: proc(ctx: ^UI_Context) -> ^UI_Container {
	if ctx.container_stack.idx == 0 {
		return nil
	}
	for index := ctx.container_stack.idx - 1; index >= 0; index -= 1 {
		container := ctx.container_stack.items[index]
		if container.head != nil {
			return container
		}
	}
	return ctx.container_stack.items[ctx.container_stack.idx - 1]
}

// Reports whether a root container is under the mouse.
@(private)
_ui_is_hovered :: proc(ctx: ^UI_Context) -> bool {
	return ctx.hover_root != nil
}

//==============================================================================
// ID MANAGEMENT
//==============================================================================

// Hashes a key into a widget id, seeded by the top id on the id stack.
@(private)
_ui_get_id :: proc {
	_ui_get_id_string,
	_ui_get_id_bytes,
	_ui_get_id_uintptr,
}

@(private)
_ui_get_id_string :: #force_inline proc(
	ctx: ^UI_Context,
	str: string,
) -> UI_Id {return _ui_get_id_bytes(ctx, transmute([]byte)str)}

@(private)
_ui_get_id_uintptr :: #force_inline proc(ctx: ^UI_Context, ptr: uintptr) -> UI_Id {
	ptr := ptr
	return _ui_get_id_bytes(ctx, ([^]u8)(&ptr)[:size_of(ptr)])
}

// FNV-1a hash of `bytes`. Stores the result in `ctx.last_id`.
@(private)
_ui_get_id_bytes :: proc(ctx: ^UI_Context, bytes: []byte) -> UI_Id {
	UI_HASH_INITIAL :: 2166136261
	UI_HASH_PRIME :: 16777619
	ui_hash :: proc(ui_hash: ^UI_Id, data: []byte) {
		data_size := len(data)
		current_ptr := ([^]u8)(raw_data(data))
		for ; data_size > 0; data_size -= 1 {
			ui_hash^ = UI_Id(u32(ui_hash^) ~ u32(current_ptr[0])) * UI_HASH_PRIME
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
	_ui_push_id_uintptr,
}

@(private)
_ui_push_id_string :: #force_inline proc(ctx: ^UI_Context, str: string) {_ui_push(
		&ctx.id_stack,
		_ui_get_id(ctx, str),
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

// Pushes the intersection of `rect` and the current clip rect.
@(private)
_ui_push_clip_rect :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	last_rect := _ui_get_clip_rect(ctx)
	_ui_push(&ctx.clip_stack, _ui_intersect_rects(rect, last_rect))
}

@(private)
_ui_pop_clip_rect :: proc(ctx: ^UI_Context) {
	_ui_pop(&ctx.clip_stack)
}

// Returns the clip rect on top of the clip stack.
@(private)
_ui_get_clip_rect :: proc(ctx: ^UI_Context) -> UI_Rect {
	assert(ctx.clip_stack.idx > 0, "_ui_get_clip_rect: clip stack is empty")
	return ctx.clip_stack.items[ctx.clip_stack.idx - 1]
}

// Reports whether a rect is outside, inside, or partly inside the clip rect.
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

// Reuses the oldest pool entry for `id` and returns its index. When every entry
// was used this frame it reuses slot 0. This pool backs cached tree nodes, where
// a reset is acceptable; containers use a stricter eviction rule.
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
	if oldest_index < 0 {
		oldest_index = 0
	}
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

// Marks a pool entry as used this frame.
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
_ui_input_scroll :: proc(ctx: ^UI_Context, x, y: f32) {
	// Keep the fraction for the next frame. A trackpad sends small deltas, and
	// truncating each event would drop them.
	ctx.scroll_remainder.x += x
	ctx.scroll_remainder.y += y
	scroll_x := i32(ctx.scroll_remainder.x)
	scroll_y := i32(ctx.scroll_remainder.y)
	ctx.scroll_remainder.x -= f32(scroll_x)
	ctx.scroll_remainder.y -= f32(scroll_y)
	ctx.scroll_delta.x += scroll_x
	ctx.scroll_delta.y += scroll_y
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

@(private)
_ui_input_rune :: proc(ctx: ^UI_Context, r: rune) {
	strings.write_rune(&ctx.text_input, r)
}

//==============================================================================
// COMMAND LIST
//==============================================================================

// Appends a command and returns it. Returns nil when the list is full.
@(private)
_ui_push_command :: proc(ctx: ^UI_Context, $Type: typeid, extra_size := 0) -> ^Type {
	command_size := i32(size_of(Type) + extra_size)
	// Keep one byte free for the end sentinel read by `_ui_next_command`.
	if ctx.command_list.idx + command_size >= UI_COMMAND_LIST_SIZE {
		ctx.dropped_commands += 1
		return nil
	}
	command := transmute(^Type)&ctx.command_list.items[ctx.command_list.idx]
	ctx.command_list.idx += command_size
	command.variant = command
	command.command_size = command_size
	return command
}

// Advances to the next command, following jumps. Returns false at the end.
@(private)
_ui_next_command :: proc "contextless" (ctx: ^UI_Context, p_command: ^^UI_Command) -> bool {
	command := p_command^
	defer p_command^ = command
	if command != nil {
		command = (^UI_Command)(uintptr(command) + uintptr(command.command_size))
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

// Appends a jump to `destination`. Returns nil when the list is full.
@(private)
_ui_push_jump :: proc(ctx: ^UI_Context, destination: ^UI_Command) -> ^UI_Command {
	command := _ui_push_command(ctx, UI_Command_Jump)
	if command == nil {
		return nil
	}
	command.dst = uintptr(destination)
	return command
}

// Appends a clip command.
@(private)
_ui_set_clip :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	command := _ui_push_command(ctx, UI_Command_Clip)
	if command == nil {
		return
	}
	command.rect = rect
}

// Clips `rect` and appends a filled rect command. A positive `corner_radius`
// rounds the corners, but a clipped rect falls back to square corners because
// the clip changes which corners are visible.
@(private)
_ui_draw_rect :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color, corner_radius: i32 = 0) {
	clipped_rect := _ui_intersect_rects(rect, _ui_get_clip_rect(ctx))
	if clipped_rect.w > 0 && clipped_rect.h > 0 {
		command := _ui_push_command(ctx, UI_Command_Rect)
		if command == nil {
			return
		}
		command.rect = clipped_rect
		command.color = _ui_disabled_color(ctx, color)
		command.corner_radius = clipped_rect == rect ? corner_radius : 0
	}
}

// Draws a one pixel outline around `rect`.
@(private)
_ui_draw_box :: proc(ctx: ^UI_Context, rect: UI_Rect, color: UI_Color) {
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + 1, rect.y + rect.h - 1, rect.w - 2, 1}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x, rect.y, 1, rect.h}, color)
	_ui_draw_rect(ctx, UI_Rect{rect.x + rect.w - 1, rect.y, 1, rect.h}, color)
}

// Appends a text command, clipping it when only part is visible.
@(private)
_ui_draw_text :: proc(
	ctx: ^UI_Context,
	font: UI_Font,
	size: f32,
	str: string,
	pos: UI_Vec2,
	color: UI_Color,
) {
	text_rect := UI_Rect {
		pos.x,
		pos.y,
		ctx.text_width(font, str, size),
		ctx.text_height(font, size),
	}
	clip_state := _ui_check_clip(ctx, text_rect)
	switch clip_state {
	case .NONE:
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	text_command := _ui_push_command(ctx, UI_Command_Text, len(str))
	if text_command == nil {
		if clip_state != .NONE {
			_ui_set_clip(ctx, _ui_unclipped_rect)
		}
		return
	}
	text_command.pos = pos
	text_command.color = _ui_disabled_color(ctx, color)
	text_command.font = font
	text_command.size = size
	dest_str := ([^]byte)(text_command)[size_of(UI_Command_Text):][:len(str)]
	copy(dest_str, str)
	text_command.str = string(dest_str)
	if clip_state != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

// Appends an arc command, clipping it when only part is visible. Angles are in
// radians and the radius and thickness are in UI pixels.
@(private)
_ui_draw_arc :: proc(
	ctx: ^UI_Context,
	center: UI_Vec2,
	radius: i32,
	start_angle, end_angle: f32,
	thickness: i32,
	color: UI_Color,
) {
	if radius <= 0 || thickness <= 0 {
		return
	}
	bounds := UI_Rect{center.x - radius, center.y - radius, radius * 2, radius * 2}
	clip_state := _ui_check_clip(ctx, bounds)
	switch clip_state {
	case .NONE:
	case .ALL:
		return
	case .PART:
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	command := _ui_push_command(ctx, UI_Command_Arc)
	if command == nil {
		if clip_state != .NONE {
			_ui_set_clip(ctx, _ui_unclipped_rect)
		}
		return
	}
	command.center = center
	command.radius = radius
	command.start_angle = start_angle
	command.end_angle = end_angle
	command.thickness = thickness
	command.color = _ui_disabled_color(ctx, color)
	if clip_state != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

// Appends an icon command, clipping it when only part is visible.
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
	if command == nil {
		if clip_state != .NONE {
			_ui_set_clip(ctx, _ui_unclipped_rect)
		}
		return
	}
	command.id = id
	command.rect = rect
	command.color = _ui_disabled_color(ctx, color)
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
