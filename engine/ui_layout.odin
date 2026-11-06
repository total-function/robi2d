package engine

//==============================================================================
// LAYOUT SYSTEM
//==============================================================================

@(private)
_ui_get_layout :: proc(ctx: ^UI_Context) -> ^UI_Layout {
	return &ctx.layout_stack.items[ctx.layout_stack.idx - 1]
}

// Returns the gap after the current row item. A row may override the theme
// spacing, which `ui_layout_grid` does.
@(private)
_ui_layout_spacing :: proc(ctx: ^UI_Context) -> i32 {
	spacing := _ui_get_layout(ctx).spacing
	return spacing >= 0 ? spacing : ctx.style.spacing
}

@(private)
_ui_push_layout :: proc(ctx: ^UI_Context, body: UI_Rect, scroll: UI_Vec2) {
	layout: UI_Layout
	layout.body = UI_Rect{body.x - scroll.x, body.y - scroll.y, body.w, body.h}
	layout.max = UI_Vec2{-0x1000000, -0x1000000}
	_ui_push(&ctx.layout_stack, layout)
	ui_layout_row(ctx, {0})
}

@(private)
_ui_pop_container :: proc(ctx: ^UI_Context) {
	container := _ui_get_current_container(ctx)
	layout := _ui_get_layout(ctx)
	container.content_size.x = layout.max.x - layout.body.x
	container.content_size.y = layout.max.y - layout.body.y
	_ui_pop(&ctx.container_stack)
	_ui_pop(&ctx.layout_stack)
	_ui_pop_id(ctx)
}

@(private)
_ui_get_current_container :: proc(ctx: ^UI_Context) -> ^UI_Container {
	assert(ctx.container_stack.idx > 0, "_ui_get_current_container: container stack is empty")
	return ctx.container_stack.items[ctx.container_stack.idx - 1]
}

@(private)
_ui_container_on_stack :: proc(ctx: ^UI_Context, index: int) -> bool {
	container := &ctx.containers[index]
	for stack_index in 0 ..< ctx.container_stack.idx {
		if ctx.container_stack.items[stack_index] == container {
			return true
		}
	}
	return false
}

// Finds the oldest pool slot that is not an open ancestor. A container that
// already left the stack can be reused even when it was drawn this frame.
@(private)
_ui_container_pool_find_evictable :: proc(ctx: ^UI_Context) -> int {
	oldest_index := -1
	oldest_frame := UI_Frame_Index(0x7fff_ffff)
	for item, index in ctx.container_pool {
		if _ui_container_on_stack(ctx, index) {
			continue
		}
		if item.last_update <= oldest_frame {
			oldest_frame = item.last_update
			oldest_index = index
		}
	}
	return oldest_index
}

@(private)
_ui_internal_get_container :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
	options: UI_Options,
) -> ^UI_Container {
	index, ok := _ui_pool_get(ctx, ctx.container_pool[:], id)
	if ok {
		if ctx.containers[index].open || .CLOSED not_in options {
			_ui_pool_update(ctx, &ctx.container_pool[index])
		}
		return &ctx.containers[index]
	}
	if .CLOSED in options {return nil}
	index = _ui_container_pool_find_evictable(ctx)
	if index < 0 {
		// Every slot is an open ancestor. Use the frame-local overflow container
		// instead of overwriting one of them.
		ctx.dropped_containers += 1
		if ctx.dropped_containers == 1 {
			logger_warnf("ui: container pool is full, using the overflow container")
		}
		container := &ctx.overflow_container
		container^ = {}
		container.open = true
		_ui_bring_to_front(ctx, container)
		return container
	}
	ctx.container_pool[index].id = id
	_ui_pool_update(ctx, &ctx.container_pool[index])
	container := &ctx.containers[index]
	container^ = {}
	container.open = true
	_ui_bring_to_front(ctx, container)
	return container
}

@(private)
_ui_get_container :: proc(
	ctx: ^UI_Context,
	name: string,
	options := UI_Options{},
) -> ^UI_Container {
	id := _ui_get_id(ctx, name)
	return _ui_internal_get_container(ctx, id, options)
}

@(private)
_ui_bring_to_front :: proc(ctx: ^UI_Context, container: ^UI_Container) {
	ctx.last_zindex += 1
	container.zindex = ctx.last_zindex
}

//==============================================================================
// LAYOUT FUNCTIONS
//==============================================================================

@(private)
_ui_layout_begin_column :: proc(ctx: ^UI_Context) {
	_ui_push_layout(ctx, _ui_layout_next(ctx), UI_Vec2{0, 0})
}

@(private)
_ui_layout_end_column :: proc(ctx: ^UI_Context) {
	child_layout := _ui_get_layout(ctx)
	_ui_pop(&ctx.layout_stack)
	parent_layout := _ui_get_layout(ctx)
	parent_layout.position.x = max(
		parent_layout.position.x,
		child_layout.position.x + child_layout.body.x - parent_layout.body.x,
	)
	parent_layout.next_row = max(
		parent_layout.next_row,
		child_layout.next_row + child_layout.body.y - parent_layout.body.y,
	)
	parent_layout.max.x = max(parent_layout.max.x, child_layout.max.x)
	parent_layout.max.y = max(parent_layout.max.y, child_layout.max.y)
}

// Starts a column layout. The deferred end call folds the column size into the
// parent layout. Always returns true.
@(deferred_in = _ui_layout_end_column)
ui_layout_column :: proc(ctx: ^UI_Context) -> bool {
	_ui_layout_begin_column(ctx)
	return true
}

// Places `size` at `anchor` inside the screen, keeping `margin` clear on every
// side. A size larger than the screen is clamped to fit, so a panel stays
// visible in a small tiled window.
ui_anchor_rect :: proc(
	screen_size: UI_Vec2,
	size: UI_Vec2,
	anchor: UI_Anchor,
	margin: i32 = 0,
) -> UI_Rect {
	max_width := max(screen_size.x - margin * 2, 0)
	max_height := max(screen_size.y - margin * 2, 0)
	width := min(size.x, max_width)
	height := min(size.y, max_height)

	rect := UI_Rect {
		w = width,
		h = height,
	}
	switch anchor {
	case .Top_Left, .Middle_Left, .Bottom_Left:
		rect.x = margin
	case .Top_Center, .Middle_Center, .Bottom_Center:
		rect.x = (screen_size.x - width) / 2
	case .Top_Right, .Middle_Right, .Bottom_Right:
		rect.x = screen_size.x - width - margin
	}
	switch anchor {
	case .Top_Left, .Top_Center, .Top_Right:
		rect.y = margin
	case .Middle_Left, .Middle_Center, .Middle_Right:
		rect.y = (screen_size.y - height) / 2
	case .Bottom_Left, .Bottom_Center, .Bottom_Right:
		rect.y = screen_size.y - height - margin
	}
	return rect
}

// Starts a row with one width per column. A width of `-1` fills the space left
// in the row. A width of `0` uses the default widget size. A `height` of `0`
// uses the default widget height.
@(private)
_ui_layout_row_overflow_warned: bool

ui_layout_row :: proc(ctx: ^UI_Context, widths: []i32, height: i32 = 0) {
	layout := _ui_get_layout(ctx)
	items_count := len(widths)
	if len(widths) > 0 {
		if len(widths) > UI_MAX_WIDTHS && !_ui_layout_row_overflow_warned {
			_ui_layout_row_overflow_warned = true
			logger_warnf(
				"ui layout: row has %d widths, only the first %d are used",
				len(widths),
				UI_MAX_WIDTHS,
			)
		}
		items_count = copy(layout.widths[:], widths[:])
	}
	layout.items = i32(items_count)
	layout.position = UI_Vec2{layout.indent, layout.next_row}
	layout.row_y = layout.next_row
	layout.size.y = height
	layout.item_index = 0
	layout.spacing = -1
}

@(private)
_ui_layout_row_items :: proc(ctx: ^UI_Context, items_count: i32, height: i32 = 0) {
	layout := _ui_get_layout(ctx)
	layout.items = items_count
	layout.position = UI_Vec2{layout.indent, layout.next_row}
	layout.row_y = layout.next_row
	layout.size.y = height
	layout.item_index = 0
}

@(private)
_ui_layout_width :: proc(ctx: ^UI_Context, width: i32) {
	_ui_get_layout(ctx).size.x = width
}

@(private)
_ui_layout_height :: proc(ctx: ^UI_Context, height: i32) {
	_ui_get_layout(ctx).size.y = height
}

@(private)
_ui_layout_set_next :: proc(ctx: ^UI_Context, rect: UI_Rect, relative: bool) {
	layout := _ui_get_layout(ctx)
	layout.next = rect
	layout.next_type = .RELATIVE if relative else .ABSOLUTE
}

// Starts a row of `columns` items, each `item_size` wide, with `spacing` between
// them. The spacing applies to this row only, so later rows keep the theme
// spacing.
ui_layout_grid :: proc(ctx: ^UI_Context, columns: i32, item_size: i32, spacing: i32) {
	column_count := min(columns, i32(UI_MAX_WIDTHS))
	widths: [UI_MAX_WIDTHS]i32
	for i in 0 ..< int(column_count) {
		widths[i] = item_size
	}
	ui_layout_row(ctx, widths[:column_count], item_size)
	_ui_get_layout(ctx).spacing = spacing
}

// Places the next widget on the current row instead of starting a new one.
// `spacing` overrides the gap after the previous widget; a negative value keeps
// the style spacing. `y_offset` shifts the widget down.
ui_same_line :: proc(ctx: ^UI_Context, spacing: i32 = -1, y_offset: i32 = 0) {
	layout := _ui_get_layout(ctx)
	if layout.item_index > 0 {
		layout.items = layout.item_index + 1
	}
	if spacing >= 0 {
		layout.position.x += spacing - _ui_layout_spacing(ctx)
	}
	layout.position.y = layout.row_y + y_offset
}

// Consumes one layout slot and draws nothing. Use it as a spacer, or to reserve
// a fixed width inside a row. A width of 0 keeps the slot width from the row,
// and a height of 0 keeps the row height.
ui_dummy :: proc(ctx: ^UI_Context, width: i32 = 0, height: i32 = 0) {
	layout := _ui_get_layout(ctx)
	if layout.item_index == layout.items {
		_ui_layout_row_items(ctx, max(layout.items, 1), layout.size.y)
	}
	if height > 0 {
		layout.size.y = height
	}
	if width > 0 {
		slot := min(layout.item_index, i32(UI_MAX_WIDTHS - 1))
		layout.widths[slot] = width
	}
	_ui_layout_next(ctx)
}

@(private)
_ui_layout_next :: proc(ctx: ^UI_Context) -> (result: UI_Rect) {
	layout := _ui_get_layout(ctx)
	style := ctx.style
	spacing := _ui_layout_spacing(ctx)
	defer ctx.last_rect = result

	if layout.next_type != .NONE {
		saved_type := layout.next_type
		layout.next_type = .NONE
		result = layout.next
		if saved_type == .ABSOLUTE {
			return result
		}
	} else {
		if layout.item_index == layout.items {
			_ui_layout_row_items(ctx, layout.items, layout.size.y)
		}

		result.x = layout.position.x
		result.y = layout.position.y

		result.w = layout.items > 0 ? layout.widths[layout.item_index] : layout.size.x
		result.h = layout.size.y
		if result.w == 0 {result.w = style.size.x + style.padding * 2}
		if result.h == 0 {result.h = style.size.y + style.padding * 2}
		if result.w < 0 {
			// Negative widths share the space left after the fixed widths in
			// this row. Count the negative items and reserve the fixed items
			// that follow, so two -1 buttons split the row instead of the
			// second one collapsing to zero.
			negative_count := i32(0)
			fixed_after := i32(0)
			for index in layout.item_index ..< layout.items {
				width := layout.widths[index]
				if width < 0 {
					negative_count += 1
				} else if width > 0 {
					fixed_after += width + spacing
				}
			}
			if negative_count < 1 {negative_count = 1}
			available := layout.body.w - result.x - fixed_after - spacing * (negative_count - 1)
			result.w = max(1, available / negative_count)
		}
		if result.h < 0 {result.h += layout.body.h - result.y + 1}

		layout.item_index += 1
	}

	layout.position.x += result.w + spacing
	layout.next_row = max(layout.next_row, result.y + result.h + spacing)

	result.x += layout.body.x
	result.y += layout.body.y

	layout.max.x = max(layout.max.x, result.x + result.w)
	layout.max.y = max(layout.max.y, result.y + result.h)
	return result
}
