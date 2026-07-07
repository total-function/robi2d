package engine

//==============================================================================
// SCROLLBARS
//==============================================================================

@(private)
_ui_scrollbar :: proc(ctx: ^UI_Context, cnt: ^UI_Container, _b: ^UI_Rect, cs: UI_Vec2, id_string: string, i: int) {
	b := (^struct {
			pos, size: [2]i32,
		})(_b)
	#assert(size_of(b^) == size_of(_b^))

	maxscroll := cs[i] - b.size[i]
	contentsize := b.size[i]
	if maxscroll > 0 && contentsize > 0 {
		id := _ui_get_id(ctx, id_string)

		base := b^
		base.pos[1 - i] = b.pos[1 - i] + b.size[1 - i]
		base.size[1 - i] = ctx.style.scrollbar_size

		_ui_update_control(ctx, id, transmute(UI_Rect)base)
		if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
			cnt.scroll[i] += ctx.mouse_delta[i] * cs[i] / base.size[i]
		}
		cnt.scroll[i] = clamp(cnt.scroll[i], 0, maxscroll)

		ctx.draw_frame(ctx, transmute(UI_Rect)base, .SCROLL_BASE)
		thumb := base
		thumb.size[i] = max(ctx.style.thumb_size, base.size[i] * b.size[i] / cs[i])
		thumb.pos[i] += cnt.scroll[i] * (base.size[i] - thumb.size[i]) / maxscroll
		ctx.draw_frame(ctx, transmute(UI_Rect)thumb, .SCROLL_THUMB)

		if _ui_mouse_over(ctx, transmute(UI_Rect)b^) {
			ctx.scroll_target = cnt
		}
	} else {
		cnt.scroll[i] = 0
	}
}

@(private)
_ui_scrollbars :: proc(ctx: ^UI_Context, cnt: ^UI_Container, body: ^UI_Rect) {
	sz := ctx.style.scrollbar_size
	cs := cnt.content_size
	cs.x += ctx.style.padding * 2
	cs.y += ctx.style.padding * 2
	_ui_push_clip_rect(ctx, body^)
	if cs.y > cnt.body.h {body.w -= sz}
	if cs.x > cnt.body.w {body.h -= sz}
	_ui_scrollbar(ctx, cnt, body, cs, "!scrollbarv", 1)
	_ui_scrollbar(ctx, cnt, body, cs, "!scrollbarh", 0)
	_ui_pop_clip_rect(ctx)
}

@(private)
_ui_push_container_body :: proc(ctx: ^UI_Context, cnt: ^UI_Container, body: UI_Rect, opt := UI_Options{}) {
	body := body
	if .NO_SCROLL not_in opt {
		_ui_scrollbars(ctx, cnt, &body)
	}
	_ui_push_layout(ctx, _ui_expand_rect(body, -ctx.style.padding), cnt.scroll)
	cnt.body = body
}

//==============================================================================
// ROOT CONTAINER
//==============================================================================

@(private)
_ui_begin_root_container :: proc(ctx: ^UI_Context, cnt: ^UI_Container) {
	_ui_push(&ctx.container_stack, cnt)
	_ui_push(&ctx.root_list, cnt)
	cnt.head = _ui_push_jump(ctx, nil)
	if _ui_rect_overlaps_vec2(cnt.rect, ctx.mouse_pos) &&
	   (ctx.next_hover_root == nil || cnt.zindex > ctx.next_hover_root.zindex) {
		ctx.next_hover_root = cnt
	}
	_ui_push(&ctx.clip_stack, _ui_unclipped_rect)
}

@(private)
_ui_end_root_container :: proc(ctx: ^UI_Context) {
	cnt := _ui_get_current_container(ctx)
	cnt.tail = _ui_push_jump(ctx, nil)
	cnt.head.variant.(^UI_Command_Jump).dst = &ctx.command_list.items[ctx.command_list.idx]
	_ui_pop_clip_rect(ctx)
	_ui_pop_container(ctx)
}

//==============================================================================
// WINDOW
//==============================================================================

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

	if .NO_FRAME not_in opt {
		ctx.draw_frame(ctx, rect, .WINDOW_BG)
	}

	if .NO_TITLE not_in opt {
		tr := rect
		tr.h = ctx.style.title_height
		ctx.draw_frame(ctx, tr, .TITLE_BG)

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

	if .POPUP in opt && _ui_mouse_pressed(ctx) && ctx.hover_root != cnt {
		cnt.open = false
	}

	_ui_push_clip_rect(ctx, cnt.body)
	return true
}

@(private)
_ui_end_window :: proc(ctx: ^UI_Context) {
	_ui_pop_clip_rect(ctx)
	_ui_end_root_container(ctx)
}

@(deferred_in_out = _ui_scoped_end_window)
ui_window :: proc(ctx: ^UI_Context, title: string, rect: UI_Rect, opt := UI_Options{}) -> bool {
	return _ui_begin_window(ctx, title, rect, opt)
}

@(private)
_ui_scoped_end_window :: proc(ctx: ^UI_Context, _: string, _: UI_Rect, _: UI_Options, ok: bool) {
	if ok {
		_ui_end_window(ctx)
	}
}

//==============================================================================
// POPUP
//==============================================================================

ui_open_popup :: proc(ctx: ^UI_Context, name: string) {
	cnt := _ui_get_container(ctx, name)
	ctx.hover_root = cnt
	ctx.next_hover_root = cnt
	cnt.rect = UI_Rect{ctx.mouse_pos.x, ctx.mouse_pos.y, 1, 1}
	cnt.open = true
	_ui_bring_to_front(ctx, cnt)
}

@(private)
_ui_begin_popup :: proc(ctx: ^UI_Context, name: string) -> bool {
	opt := UI_Options{.POPUP, .AUTO_SIZE, .NO_RESIZE, .NO_SCROLL, .NO_TITLE, .CLOSED}
	return _ui_begin_window(ctx, name, UI_Rect{}, opt)
}

@(private)
_ui_end_popup :: proc(ctx: ^UI_Context) {
	_ui_end_window(ctx)
}

@(deferred_in_out = _ui_scoped_end_popup)
ui_popup :: proc(ctx: ^UI_Context, name: string) -> bool {
	return _ui_begin_popup(ctx, name)
}

@(private)
_ui_scoped_end_popup :: proc(ctx: ^UI_Context, _: string, ok: bool) {
	if ok {
		_ui_end_popup(ctx)
	}
}

//==============================================================================
// PANEL
//==============================================================================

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

@(private)
_ui_end_panel :: proc(ctx: ^UI_Context) {
	_ui_pop_clip_rect(ctx)
	_ui_pop_container(ctx)
}
