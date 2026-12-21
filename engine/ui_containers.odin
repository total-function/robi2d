package engine

@(private)
_UI_WINDOW_MIN_WIDTH :: 96
@(private)
_UI_WINDOW_MIN_HEIGHT :: 64
// Alpha of the dim layer behind a modal.
@(private)
_UI_MODAL_DIM_ALPHA :: 120

//==============================================================================
// SCROLLBARS
//==============================================================================

@(private)
_ui_scrollbar :: proc(
	ctx: ^UI_Context,
	container: ^UI_Container,
	body_rect: ^UI_Rect,
	content_size: UI_Vec2,
	id_string: string,
	axis: int,
) {
	rect_arr := (^struct {
			pos, size: [2]i32,
		})(body_rect)
	#assert(size_of(rect_arr^) == size_of(body_rect^))

	max_scroll := content_size[axis] - rect_arr.size[axis]
	visible_size := rect_arr.size[axis]
	if max_scroll > 0 && visible_size > 0 {
		id := _ui_get_id(ctx, id_string)

		bar_rect := rect_arr^
		bar_rect.pos[1 - axis] = rect_arr.pos[1 - axis] + rect_arr.size[1 - axis]
		bar_rect.size[1 - axis] = ctx.style.scrollbar_size

		_ui_update_control(ctx, id, transmute(UI_Rect)bar_rect, {.NO_NAV}, .Scrollbar)
		if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
			container.scroll[axis] +=
				ctx.mouse_delta[axis] * content_size[axis] / bar_rect.size[axis]
		}
		container.scroll[axis] = clamp(container.scroll[axis], 0, max_scroll)

		ctx.draw_frame(ctx, transmute(UI_Rect)bar_rect, .SCROLL_TRACK)
		thumb_rect := bar_rect
		thumb_rect.size[axis] = max(
			ctx.style.thumb_size,
			bar_rect.size[axis] * rect_arr.size[axis] / content_size[axis],
		)
		thumb_rect.pos[axis] +=
			container.scroll[axis] * (bar_rect.size[axis] - thumb_rect.size[axis]) / max_scroll
		ctx.draw_frame(ctx, transmute(UI_Rect)thumb_rect, .SCROLL_THUMB)

		if _ui_mouse_over(ctx, transmute(UI_Rect)rect_arr^) {
			ctx.scroll_target = container
		}
	} else {
		container.scroll[axis] = 0
	}
}

@(private)
_ui_scrollbars :: proc(ctx: ^UI_Context, container: ^UI_Container, body_rect: ^UI_Rect) {
	scrollbar_size := ctx.style.scrollbar_size
	content_size := container.content_size
	content_size.x += ctx.style.padding * 2
	content_size.y += ctx.style.padding * 2
	_ui_push_clip_rect(ctx, body_rect^)
	if content_size.y > container.body.h {body_rect.w -= scrollbar_size}
	if content_size.x > container.body.w {body_rect.h -= scrollbar_size}
	_ui_scrollbar(ctx, container, body_rect, content_size, "!scrollbarv", 1)
	_ui_scrollbar(ctx, container, body_rect, content_size, "!scrollbarh", 0)
	_ui_pop_clip_rect(ctx)
}

@(private)
_ui_push_container_body :: proc(
	ctx: ^UI_Context,
	container: ^UI_Container,
	body_rect: UI_Rect,
	options := UI_Options{},
) {
	body_rect := body_rect
	if .NO_SCROLL not_in options {
		_ui_scrollbars(ctx, container, &body_rect)
	}
	_ui_push_layout(ctx, _ui_expand_rect(body_rect, -ctx.style.padding), container.scroll)
	container.body = body_rect
	container.no_scroll = .NO_SCROLL in options
}

//==============================================================================
// ROOT CONTAINER
//==============================================================================

@(private)
_ui_remove_root_container :: proc(ctx: ^UI_Context, container: ^UI_Container) {
	for index: i32 = 0; index < ctx.root_list.idx; index += 1 {
		if ctx.root_list.items[index] != container {
			continue
		}
		for next_index := index; next_index < ctx.root_list.idx - 1; next_index += 1 {
			ctx.root_list.items[next_index] = ctx.root_list.items[next_index + 1]
		}
		ctx.root_list.idx -= 1
		return
	}
}

@(private)
_ui_begin_root_container :: proc(ctx: ^UI_Context, container: ^UI_Container) {
	container.parent = nil
	_ui_push(&ctx.container_stack, container)
	container.head = _ui_push_jump(ctx, nil)
	if container.head != nil {
		_ui_push(&ctx.root_list, container)
		if _ui_rect_overlaps_vec2(container.rect, ctx.mouse_pos) &&
		   (ctx.next_hover_root == nil || container.zindex > ctx.next_hover_root.zindex) {
			// A modal keeps hover for its own root only.
			if !ctx.modal_active || container == ctx.modal_container {
				ctx.next_hover_root = container
			}
		}
	}
	_ui_push(&ctx.clip_stack, _ui_unclipped_rect)
}

@(private)
_ui_end_root_container :: proc(ctx: ^UI_Context) {
	container := _ui_get_current_container(ctx)
	if container.head != nil {
		container.tail = _ui_push_jump(ctx, nil)
		if container.tail == nil {
			_ui_remove_root_container(ctx, container)
		}
		container.head.variant.(^UI_Command_Jump).dst = uintptr(
			&ctx.command_list.items[ctx.command_list.idx],
		)
	}
	_ui_pop_clip_rect(ctx)
	_ui_pop_container(ctx)
}

//==============================================================================
// WINDOW
//==============================================================================

@(private)
_ui_begin_window :: proc(
	ctx: ^UI_Context,
	title: string,
	initial_rect: UI_Rect,
	options := UI_Options{},
) -> bool {
	assert(title != "", "missing ui_window title")
	id := _ui_get_id(ctx, title)
	container := _ui_internal_get_container(ctx, id, options)
	if container == nil || !container.open {
		return false
	}
	_ui_push(&ctx.id_stack, id)
	window_rect := initial_rect

	if container.rect.w == 0 || .RESPONSIVE in options {
		container.rect = window_rect
	}

	// Apply last frame's drag and resize before the frame is drawn, so the
	// window follows the mouse in the same frame. A responsive window gets its
	// rect from the game, so the user cannot move or resize it.
	if .RESPONSIVE not_in options && .NO_TITLE not_in options {
		title_id := _ui_get_id(ctx, "!title")
		if title_id == ctx.focus_id && ctx.mouse_down_bits == {.LEFT} {
			container.rect.x += ctx.mouse_delta.x
			container.rect.y += ctx.mouse_delta.y
		}
	}
	if .RESPONSIVE not_in options && .NO_RESIZE not_in options {
		resize_id := _ui_get_id(ctx, "!resize")
		if resize_id == ctx.focus_id && .LEFT in ctx.mouse_down_bits {
			container.rect.w = max(_UI_WINDOW_MIN_WIDTH, container.rect.w + ctx.mouse_delta.x)
			container.rect.h = max(_UI_WINDOW_MIN_HEIGHT, container.rect.h + ctx.mouse_delta.y)
		}
	}

	newly_shown := container.last_frame == 0 || ctx.frame - container.last_frame > 1
	container.last_frame = ctx.frame
	container.is_popup = .POPUP in options
	if newly_shown {
		container.nav_initial_pending = true
		is_modal := ctx.modal_active && ctx.modal_container == container
		container.nav_initial_required = container.is_popup || is_modal
		// A new or reopened window goes on top before hover root selection.
		_ui_bring_to_front(ctx, container)
	}

	_ui_begin_root_container(ctx, container)
	if ctx.draw_modal_dim && container == ctx.modal_container {
		ctx.draw_modal_dim = false
		dim_rect := _ui_unclipped_rect
		if ctx.screen_size.x > 0 && ctx.screen_size.y > 0 {
			dim_rect = {0, 0, i32(ctx.screen_size.x), i32(ctx.screen_size.y)}
		}
		_ui_draw_rect(ctx, dim_rect, {0, 0, 0, _UI_MODAL_DIM_ALPHA})
	}
	window_rect = container.rect
	body_rect := container.rect

	if .AUTO_SIZE in options {
		projected_body := body_rect
		if .NO_TITLE not_in options {
			projected_body.y += ctx.style.title_height
			projected_body.h -= ctx.style.title_height
		}
		if .NO_RESIZE not_in options {
			projected_body.h -= ctx.style.footer_height
		}
		projected_rect := _ui_expand_rect(projected_body, -ctx.style.padding)

		if container.content_size.x > 0 || container.content_size.y > 0 {
			container.rect.w = container.content_size.x + (container.rect.w - projected_rect.w)
			container.rect.h = container.content_size.y + (container.rect.h - projected_rect.h)
		}

		window_rect = container.rect
		body_rect = container.rect
	}

	if .NO_FRAME not_in options {
		ctx.draw_frame(ctx, window_rect, .SURFACE)
	}

	if .NO_TITLE not_in options {
		title_rect := window_rect
		title_rect.h = ctx.style.title_height
		ctx.draw_frame(ctx, title_rect, .SURFACE_TITLE)

		if .NO_TITLE not_in options {
			title_id := _ui_get_id(ctx, "!title")
			_ui_update_control(ctx, title_id, title_rect, options | {.NO_NAV}, .Window_Title)
			_ui_draw_control_text(ctx, title, title_rect, .ON_SURFACE_TITLE, options)
			body_rect.y += title_rect.h
			body_rect.h -= title_rect.h
		}

		if .NO_CLOSE not_in options {
			close_id := _ui_get_id(ctx, "!close")
			close_rect := UI_Rect {
				title_rect.x + title_rect.w - title_rect.h,
				title_rect.y,
				title_rect.h,
				title_rect.h,
			}
			title_rect.w -= close_rect.w
			_ui_draw_icon(ctx, .CLOSE, close_rect, ctx.style.roles[.ON_SURFACE_TITLE])
			_ui_update_control(ctx, close_id, close_rect, options | {.NO_NAV}, .Window_Close)
			if .LEFT in ctx.mouse_released_bits && close_id == ctx.hover_id {
				container.open = false
			}
		}
	}

	if .NO_RESIZE not_in options && .RESPONSIVE not_in options {
		footer_size := ctx.style.footer_height
		resize_id := _ui_get_id(ctx, "!resize")
		resize_rect := UI_Rect {
			window_rect.x + window_rect.w - footer_size,
			window_rect.y + window_rect.h - footer_size,
			footer_size,
			footer_size,
		}
		_ui_draw_icon(ctx, .RESIZE, resize_rect, ctx.style.roles[.ON_SURFACE])
		_ui_update_control(ctx, resize_id, resize_rect, options | {.NO_NAV}, .Window_Resize)
		body_rect.h -= footer_size
	}

	_ui_push_container_body(ctx, container, body_rect, options)

	if .POPUP in options && _ui_mouse_pressed(ctx) && ctx.hover_root != container {
		container.open = false
	}

	_ui_push_clip_rect(ctx, container.body)
	return true
}

@(private)
_ui_end_window :: proc(ctx: ^UI_Context) {
	container := _ui_get_current_container(ctx)
	if !container.open {
		ctx.mouse_released_bits = {}
		ctx.mouse_pressed_bits = {}
	}
	_ui_pop_clip_rect(ctx)
	_ui_end_root_container(ctx)
}

// Draws a window with a title, close button, and resize grip unless options
// disable them. Returns false when the window is closed, so guard the content
// with `if ui_window(...)`. Pushes an id scope, a root container, a layout, and a
// clip rect. The deferred end call pops them and closes the container.
//
// Example:
//
//	if ui_window(ctx, "Panel", {16, 16, 320, 200}) {
//		ui_label(ctx, "Hello")
//	}
//
// See docs/recipes/ui_panel.md for the panel shape.
@(deferred_in_out = _ui_scoped_end_window)
ui_window :: proc(
	ctx: ^UI_Context,
	title: string,
	initial_rect: UI_Rect,
	options := UI_Options{},
) -> bool {
	return _ui_begin_window(ctx, title, initial_rect, options)
}

@(private)
_ui_scoped_end_window :: proc(ctx: ^UI_Context, _: string, _: UI_Rect, _: UI_Options, ok: bool) {
	if ok {
		_ui_end_window(ctx)
	}
}

//==============================================================================
// HUD WINDOW
//==============================================================================

// Draws a window with no title, resize grip, or scrolling. `extra_options` are
// added to those defaults. Returns false when the window is closed.
@(deferred_in_out = _ui_scoped_end_window)
ui_hud_window :: proc(
	ctx: ^UI_Context,
	title: string,
	body_rect: UI_Rect,
	extra_options: UI_Options = {},
) -> bool {
	options := UI_Options{.NO_TITLE, .NO_RESIZE, .NO_SCROLL}
	options += extra_options
	return _ui_begin_window(ctx, title, body_rect, options)
}

//==============================================================================
// MODAL DIALOG
//==============================================================================

// Draws a window with a message and a row of buttons. Returns the index of the
// button pressed this frame, or `-1` when no button was pressed or the window is
// closed. The dialog dims the screen and blocks hover, focus, and submit for
// every other root until it closes.
ui_modal :: proc(
	ctx: ^UI_Context,
	title: string,
	message: string,
	buttons: []string,
	body_rect: UI_Rect,
	extra_options: UI_Options = {},
) -> int {
	result := -1

	options := UI_Options{.NO_RESIZE, .NO_CLOSE}
	options += extra_options

	// Register the container before the window call, so the widgets it draws
	// stay interactive while the other roots are blocked.
	id := _ui_get_id(ctx, title)
	container := _ui_internal_get_container(ctx, id, options)

	first_frame := !ctx.modal_active
	ctx.modal_active = true
	ctx.modal_container = container
	ctx.modal_rect = body_rect
	ctx.next_modal_active = true
	ctx.next_modal_rect = body_rect
	ctx.draw_modal_dim = true
	if first_frame {
		ctx.focus_id = 0
		ctx.hover_id = 0
		if container != nil {
			container.nav_return_id = ctx.nav_id
			container.nav_initial_pending = true
			container.nav_initial_required = true
		}
	}
	if first_frame && container != nil {
		_ui_bring_to_front(ctx, container)
	}

	if ui_window(ctx, title, body_rect, options) {
		ui_text(ctx, message)
		button_count := min(len(buttons), UI_MAX_WIDTHS)
		widths: [UI_MAX_WIDTHS]i32
		for i in 0 ..< button_count {
			widths[i] = -1
		}
		ui_layout_row(ctx, widths[:button_count])
		for button, idx in buttons {
			if .SUBMIT in ui_button(ctx, button) {
				result = idx
			}
		}
	}
	ctx.draw_modal_dim = false
	if container != nil {
		ctx.modal_rect = container.rect
		ctx.next_modal_rect = container.rect
	}

	return result
}

//==============================================================================
// POPUP
//==============================================================================

// Opens the named popup at the mouse position and brings it to the front. Sets
// `hover_root` and `next_hover_root` to the popup container.
ui_open_popup :: proc(ctx: ^UI_Context, name: string) {
	container := _ui_get_container(ctx, name)
	was_open := bool(container.open)
	ctx.hover_root = container
	ctx.next_hover_root = container
	container.rect = UI_Rect{ctx.mouse_pos.x, ctx.mouse_pos.y, 1, 1}
	container.open = true
	container.is_popup = true
	if !was_open {
		container.nav_return_id = ctx.nav_id
		container.nav_initial_pending = true
		container.nav_initial_required = true
	}
	_ui_bring_to_front(ctx, container)
}

@(private)
_ui_begin_popup :: proc(ctx: ^UI_Context, name: string) -> bool {
	options := UI_Options{.POPUP, .AUTO_SIZE, .NO_RESIZE, .NO_SCROLL, .NO_TITLE, .CLOSED}
	return _ui_begin_window(ctx, name, UI_Rect{}, options)
}

@(private)
_ui_end_popup :: proc(ctx: ^UI_Context) {
	_ui_end_window(ctx)
}

// Draws the named popup when it is open. Returns false when it is closed. The
// deferred end call closes the container only when the popup drew.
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
// GROUP BOX
//==============================================================================

// Frames the widgets that follow in a titled box and insets their layout. The
// title is the widget id scope, so it must be unique among sibling groupboxes.
ui_begin_groupbox :: proc(ctx: ^UI_Context, title: string) {
	assert(title != "", "missing ui_begin_groupbox title")
	layout := _ui_get_layout(ctx)
	padding := ctx.style.padding
	text_height := ctx.text_height(ctx.font, ctx.font_size)

	parent_body := layout.body
	parent_indent := layout.indent
	title_width := ctx.text_width(ctx.font, title, ctx.font_size)
	outer := UI_Rect {
		x = parent_body.x + parent_indent,
		y = parent_body.y + layout.next_row + text_height / 2,
		w = parent_body.w - parent_indent,
		h = 0,
	}
	_ui_push(
		&ctx.groupbox_stack,
		UI_Groupbox {
			outer = outer,
			title_width = title_width,
			body = parent_body,
			indent = parent_indent,
		},
	)
	_ui_push_id(ctx, title)

	// Draw the top border in two parts and put the title in the gap, so the
	// text sits on the line.
	line_color := ctx.style.roles[.OUTLINE]
	gap_x := outer.x + padding
	gap_width := title_width + padding * 2
	_ui_draw_rect(ctx, UI_Rect{outer.x, outer.y, padding, 1}, line_color)
	_ui_draw_rect(
		ctx,
		UI_Rect{gap_x + gap_width, outer.y, max(outer.w - padding - gap_width, 0), 1},
		line_color,
	)
	_ui_draw_text(
		ctx,
		ctx.font,
		ctx.font_size,
		title,
		UI_Vec2{gap_x + padding, outer.y - text_height / 2},
		ctx.style.roles[.ON_SURFACE],
	)

	// Move the content below the border and inset it on both sides.
	layout.next_row += text_height + padding
	layout.body = UI_Rect {
		x = parent_body.x + padding,
		y = parent_body.y,
		w = parent_body.w - padding * 2,
		h = parent_body.h,
	}
}

// Restores the parent layout and draws the bottom and side borders. Pops the
// groupbox id scope. Asserts that a groupbox is open.
ui_end_groupbox :: proc(ctx: ^UI_Context) {
	assert(ctx.groupbox_stack.idx > 0, "ui_end_groupbox without ui_begin_groupbox")
	group := ctx.groupbox_stack.items[ctx.groupbox_stack.idx - 1]
	_ui_pop(&ctx.groupbox_stack)
	layout := _ui_get_layout(ctx)

	layout.body = group.body
	layout.indent = group.indent

	title_band := ctx.text_height(ctx.font, ctx.font_size) / 2 + ctx.style.padding
	bottom := max(layout.max.y, group.outer.y + title_band)
	outer := group.outer
	outer.h = bottom + ctx.style.padding - outer.y

	line_color := ctx.style.roles[.OUTLINE]
	_ui_draw_rect(ctx, UI_Rect{outer.x, outer.y + outer.h - 1, outer.w, 1}, line_color)
	_ui_draw_rect(ctx, UI_Rect{outer.x, outer.y, 1, outer.h}, line_color)
	_ui_draw_rect(ctx, UI_Rect{outer.x + outer.w - 1, outer.y, 1, outer.h}, line_color)

	layout.next_row = max(layout.next_row, outer.y + outer.h + ctx.style.spacing - layout.body.y)
	layout.max.x = max(layout.max.x, outer.x + outer.w)
	layout.max.y = max(layout.max.y, outer.y + outer.h)
	_ui_pop_id(ctx)
}

//==============================================================================
// PANEL
//==============================================================================

// Starts a named panel inside the current layout. Pushes an id scope, a
// container, a layout, and a clip rect. Call `ui_end_panel` when done.
ui_begin_panel :: proc(ctx: ^UI_Context, name: string, options := UI_Options{}) {
	assert(name != "", "missing ui_panel name")
	_ui_push_id(ctx, name)
	_ui_begin_panel_pushed(ctx, options)
}

@(private)
_ui_begin_panel_id :: proc(ctx: ^UI_Context, id: UI_Id, options := UI_Options{}) {
	_ui_push(&ctx.id_stack, id)
	ctx.last_id = id
	_ui_begin_panel_pushed(ctx, options)
}

@(private)
_ui_begin_panel_pushed :: proc(ctx: ^UI_Context, options: UI_Options) {
	container := _ui_internal_get_container(ctx, ctx.last_id, options)
	container.parent = ctx.container_stack.idx > 0 ? _ui_get_current_container(ctx) : nil
	container.rect = _ui_layout_next(ctx)
	if .NO_FRAME not_in options {
		ctx.draw_frame(ctx, container.rect, .SURFACE)
	}
	_ui_push(&ctx.container_stack, container)
	_ui_push_container_body(ctx, container, container.rect, options)
	_ui_push_clip_rect(ctx, container.body)
}

// Pops the panel clip rect and container, which also restores the parent layout
// and id scope.
ui_end_panel :: proc(ctx: ^UI_Context) {
	_ui_pop_clip_rect(ctx)
	_ui_pop_container(ctx)
}
