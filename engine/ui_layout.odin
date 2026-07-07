package engine

//==============================================================================
// LAYOUT SYSTEM
//==============================================================================

@(private)
_ui_get_layout :: proc(ctx: ^UI_Context) -> ^UI_Layout {
	return &ctx.layout_stack.items[ctx.layout_stack.idx - 1]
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
	cnt := _ui_get_current_container(ctx)
	layout := _ui_get_layout(ctx)
	cnt.content_size.x = layout.max.x - layout.body.x
	cnt.content_size.y = layout.max.y - layout.body.y
	_ui_pop(&ctx.container_stack)
	_ui_pop(&ctx.layout_stack)
	_ui_pop_id(ctx)
}

@(private)
_ui_get_current_container :: proc(ctx: ^UI_Context) -> ^UI_Container {
	assert(ctx.container_stack.idx > 0)
	return ctx.container_stack.items[ctx.container_stack.idx - 1]
}

@(private)
_ui_internal_get_container :: proc(ctx: ^UI_Context, id: UI_Id, opt: UI_Options) -> ^UI_Container {
	idx, ok := _ui_pool_get(ctx, ctx.container_pool[:], id)
	if ok {
		if ctx.containers[idx].open || .CLOSED not_in opt {
			_ui_pool_update(ctx, &ctx.container_pool[idx])
		}
		return &ctx.containers[idx]
	}
	if .CLOSED in opt {return nil}
	idx = _ui_pool_init(ctx, ctx.container_pool[:], id)
	cnt := &ctx.containers[idx]
	cnt^ = {}
	cnt.open = true
	_ui_bring_to_front(ctx, cnt)
	return cnt
}

@(private)
_ui_get_container :: proc(ctx: ^UI_Context, name: string, opt := UI_Options{}) -> ^UI_Container {
	id := _ui_get_id(ctx, name)
	return _ui_internal_get_container(ctx, id, opt)
}

@(private)
_ui_bring_to_front :: proc(ctx: ^UI_Context, cnt: ^UI_Container) {
	ctx.last_zindex += 1
	cnt.zindex = ctx.last_zindex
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
	b := _ui_get_layout(ctx)
	_ui_pop(&ctx.layout_stack)
	a := _ui_get_layout(ctx)
	a.position.x = max(a.position.x, b.position.x + b.body.x - a.body.x)
	a.next_row = max(a.next_row, b.next_row + b.body.y - a.body.y)
	a.max.x = max(a.max.x, b.max.x)
	a.max.y = max(a.max.y, b.max.y)
}

@(deferred_in = _ui_layout_end_column)
ui_layout_column :: proc(ctx: ^UI_Context) -> bool {
	_ui_layout_begin_column(ctx)
	return true
}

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

@(private)
_ui_layout_row_items :: proc(ctx: ^UI_Context, items: i32, height: i32 = 0) {
	layout := _ui_get_layout(ctx)
	layout.items = items
	layout.position = UI_Vec2{layout.indent, layout.next_row}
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
_ui_layout_set_next :: proc(ctx: ^UI_Context, r: UI_Rect, relative: bool) {
	layout := _ui_get_layout(ctx)
	layout.next = r
	layout.next_type = .RELATIVE if relative else .ABSOLUTE
}

@(private)
_ui_layout_next :: proc(ctx: ^UI_Context) -> (res: UI_Rect) {
	layout := _ui_get_layout(ctx)
	style := ctx.style
	defer ctx.last_rect = res

	if layout.next_type != .NONE {
		type := layout.next_type
		layout.next_type = .NONE
		res = layout.next
		if type == .ABSOLUTE {
			return
		}
	} else {
		if layout.item_index == layout.items {
			_ui_layout_row_items(ctx, layout.items, layout.size.y)
		}

		res.x = layout.position.x
		res.y = layout.position.y

		res.w = layout.items > 0 ? layout.widths[layout.item_index] : layout.size.x
		res.h = layout.size.y
		if res.w == 0 {res.w = style.size.x + style.padding * 2}
		if res.h == 0 {res.h = style.size.y + style.padding * 2}
		if res.w < 0 {res.w += layout.body.w - res.x + 1}
		if res.h < 0 {res.h += layout.body.h - res.y + 1}

		layout.item_index += 1
	}

	layout.position.x += res.w + style.spacing
	layout.next_row = max(layout.next_row, res.y + res.h + style.spacing)

	res.x += layout.body.x
	res.y += layout.body.y

	layout.max.x = max(layout.max.x, res.x + res.w)
	layout.max.y = max(layout.max.y, res.y + res.h)
	return
}
