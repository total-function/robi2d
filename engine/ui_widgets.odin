package engine

import "core:fmt"
import "core:math"
import "core:strconv"
import "core:strings"
import textedit "core:text/edit"

//==============================================================================
// CONTROL HELPERS
//==============================================================================

@(private)
_ui_in_hover_root :: proc(ctx: ^UI_Context) -> bool {
	for i := ctx.container_stack.idx - 1; i >= 0; i -= 1 {
		if ctx.container_stack.items[i] == ctx.hover_root {
			return true
		}
		if ctx.container_stack.items[i].head != nil {
			break
		}
	}
	return false
}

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

@(private)
_ui_mouse_over :: proc(ctx: ^UI_Context, rect: UI_Rect) -> bool {
	return(
		_ui_rect_overlaps_vec2(rect, ctx.mouse_pos) &&
		_ui_rect_overlaps_vec2(_ui_get_clip_rect(ctx), ctx.mouse_pos) &&
		_ui_in_hover_root(ctx) \
	)
}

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
// WIDGET FUNCTIONS
//==============================================================================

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

ui_label :: proc(ctx: ^UI_Context, text: string) {
	_ui_draw_control_text(ctx, text, _ui_layout_next(ctx), .TEXT)
}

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
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		res += {.SUBMIT}
	}
	_ui_draw_control_frame(ctx, id, r, .BUTTON, opt)
	if len(ui_label) > 0 {
		_ui_draw_control_text(ctx, ui_label, r, .TEXT, opt)
	}
	if icon != .NONE {
		_ui_draw_icon(ctx, icon, r, ctx.style.colors[.TEXT])
	}
	return
}

ui_checkbox :: proc(ctx: ^UI_Context, ui_label: string, state: ^bool) -> (res: UI_Result_Set) {
	id := _ui_get_id(ctx, uintptr(state))
	r := _ui_layout_next(ctx)
	box := UI_Rect{r.x, r.y, r.h, r.h}
	_ui_update_control(ctx, id, r, {})
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.CHANGE}
		state^ = !state^
	}
	_ui_draw_control_frame(ctx, id, box, .BASE, {})
	if state^ {
		_ui_draw_icon(ctx, .CHECK, box, ctx.style.colors[.TEXT])
	}
	r = UI_Rect{r.x + box.w, r.y, r.w - box.w, r.h}
	_ui_draw_control_text(ctx, ui_label, r, .TEXT)
	return
}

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
		builder := strings.builder_from_bytes(textbuf)
		non_zero_resize(&builder.buf, textlen^)
		ctx.textbox_state.builder = &builder
		if ctx.textbox_state.id != u64(id) {
			ctx.textbox_state.id = u64(id)
			ctx.textbox_state.selection = {}
		}

		if ctx.textbox_state.selection[0] > textlen^ || ctx.textbox_state.selection[1] > textlen^ {
			ctx.textbox_state.selection = {}
		}

		if strings.builder_len(ctx.text_input) > 0 {
			if textedit.input_text(&ctx.textbox_state, strings.to_string(ctx.text_input)) > 0 {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		if .A in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			ctx.textbox_state.selection = {textlen^, 0}
		}
		if .X in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			if textedit.cut(&ctx.textbox_state) {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		if .C in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			textedit.copy(&ctx.textbox_state)
		}
		if .V in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			if textedit.paste(&ctx.textbox_state) {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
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
		if .RETURN in ctx.key_pressed_bits {
			_ui_set_focus(ctx, 0)
			res += {.SUBMIT}
		}

		if .LEFT in ctx.mouse_down_bits {
			idx := textlen^
			for i in 0 ..< textlen^ {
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

@(private)
_ui_parse_real :: #force_inline proc(s: string) -> (UI_Real, bool) {
	f, ok := strconv.parse_f64(s)
	return UI_Real(f), ok
}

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

ui_textbox :: proc(ctx: ^UI_Context, buf: []u8, textlen: ^int, opt := UI_Options{}) -> UI_Result_Set {
	id := _ui_get_id(ctx, uintptr(&buf[0]))
	r := _ui_layout_next(ctx)
	return _ui_textbox_raw(ctx, buf, textlen, id, r, opt)
}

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

	if _ui_number_textbox(ctx, &v, base, id, fmt_string) {
		return
	}

	_ui_update_control(ctx, id, base, opt)

	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} {
		v = low + UI_Real(ctx.mouse_pos.x - base.x) * (high - low) / UI_Real(base.w)
		if step != 0.0 {
			v = math.floor((v + step / 2) / step) * step
		}
	}
	v = clamp(v, low, high); value^ = v
	if last != v {
		res += {.CHANGE}
	}

	_ui_draw_control_frame(ctx, id, base, .BASE, opt)
	w := ctx.style.thumb_size
	x := i32((v - low) * UI_Real(base.w - w) / (high - low))
	thumb := UI_Rect{base.x + x, base.y, w, base.h}
	_ui_draw_control_frame(ctx, id, thumb, .BUTTON, opt)
	text_buf: [4096]byte
	_ui_draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, v), base, .TEXT, opt)

	return
}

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

	if _ui_number_textbox(ctx, value, base, id, fmt_string) {
		return
	}

	_ui_update_control(ctx, id, base, opt)

	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} {
		value^ += UI_Real(ctx.mouse_delta.x) * step
	}
	if value^ != last {
		res += {.CHANGE}
	}

	_ui_draw_control_frame(ctx, id, base, .BASE, opt)
	text_buf: [4096]byte
	_ui_draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, value^), base, .TEXT, opt)

	return
}

//==============================================================================
// HEADER / TREENODE
//==============================================================================

@(private)
_ui_header_internal :: proc(ctx: ^UI_Context, ui_label: string, is_treenode: bool, opt := UI_Options{}) -> UI_Result_Set {
	id := _ui_get_id(ctx, ui_label)
	idx, active := _ui_pool_get(ctx, ctx.treenode_pool[:], id)
	expanded := .EXPANDED in opt ? !active : active
	ui_layout_row(ctx, {-1})
	r := _ui_layout_next(ctx)
	_ui_update_control(ctx, id, r, {})
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		active = !active
	}
	if idx >= 0 {
		if active {
			_ui_pool_update(ctx, &ctx.treenode_pool[idx])
		} else {
			ctx.treenode_pool[idx] = {}
		}
	} else if active {
		_ui_pool_init(ctx, ctx.treenode_pool[:], id)
	}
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

ui_header :: proc(ctx: ^UI_Context, ui_label: string, opt := UI_Options{}) -> UI_Result_Set {
	return _ui_header_internal(ctx, ui_label, false, opt)
}

@(private)
_ui_begin_treenode :: proc(ctx: ^UI_Context, ui_label: string, opt := UI_Options{}) -> UI_Result_Set {
	res := _ui_header_internal(ctx, ui_label, true, opt)
	if .ACTIVE in res {
		_ui_get_layout(ctx).indent += ctx.style.indent
		_ui_push(&ctx.id_stack, ctx.last_id)
	}
	return res
}

@(private)
_ui_end_treenode :: proc(ctx: ^UI_Context) {
	_ui_get_layout(ctx).indent -= ctx.style.indent
	_ui_pop_id(ctx)
}

@(private)
_ui_scoped_end_treenode :: proc(ctx: ^UI_Context, _: string, _: UI_Options, result_set: UI_Result_Set) {
	if result_set != nil {
		_ui_end_treenode(ctx)
	}
}

@(deferred_in_out = _ui_scoped_end_treenode)
ui_treenode :: proc(ctx: ^UI_Context, ui_label: string, opt := UI_Options{}) -> UI_Result_Set {
	return _ui_begin_treenode(ctx, ui_label, opt)
}
