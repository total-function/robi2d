package engine

import "core:fmt"
import "core:math"
import "core:strconv"
import "core:strings"
import textedit "core:text/edit"

@(private)
_UI_RADIO_INNER_RATIO :: 0.25
@(private)
_UI_TOAST_ICON_PADDING :: 4
// Radians per second the spinner arc turns.
@(private)
_UI_SPINNER_SPEED :: 4.0
// Length of the visible part of the spinner arc, in radians.
@(private)
_UI_SPINNER_ARC_SPAN :: 1.5 * math.PI
// Draws an arc from the radius divided by this value. Keeps the ring readable
// at small sizes.
@(private)
_UI_SPINNER_THICKNESS_DIVISOR :: 4

//==============================================================================
// CONTROL HELPERS
//==============================================================================

@(private)
_ui_in_hover_root :: proc(ctx: ^UI_Context) -> bool {
	for index := ctx.container_stack.idx - 1; index >= 0; index -= 1 {
		if ctx.container_stack.items[index] == ctx.hover_root {
			return true
		}
		if ctx.container_stack.items[index].head != nil {
			break
		}
	}
	return false
}

@(private)
_ui_draw_focus_ring :: proc(ctx: ^UI_Context, rect: UI_Rect) {
	offset := max(ctx.style.border_width, 1) + 2
	ring_rect := _ui_expand_rect(rect, offset)
	radius := ctx.style.corner_radius > 0 ? ctx.style.corner_radius + offset : 0
	_ui_draw_rect(ctx, ring_rect, ctx.style.roles[.FOCUS_RING], radius)
}

@(private)
_ui_draw_control_frame :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
	rect: UI_Rect,
	base_role: UI_Color_Role,
	options := UI_Options{},
) {
	if .NO_FRAME in options {
		return
	}
	if ctx.inspect_id == id && id != 0 {
		ctx.inspect_role = base_role
	}
	role := base_role
	if id != 0 {
		if ctx.focus_id == id || _ui_nav_is_focused(ctx, id) {
			#partial switch base_role {
			case .ACCENT:
				role = .ACCENT_FOCUS
			case .SURFACE:
				role = .SURFACE_FOCUS
			}
		} else if ctx.hover_id == id {
			#partial switch base_role {
			case .ACCENT:
				role = .ACCENT_HOVER
			case .SURFACE:
				role = .SURFACE_HOVER
			}
		}
	}
	if ctx.style.shadow_offset > 0 {
		offset := ctx.style.shadow_offset
		shadow_rect := UI_Rect{rect.x + offset, rect.y + offset, rect.w, rect.h}
		_ui_draw_rect(
			ctx,
			shadow_rect,
			ctx.style.roles[ctx.style.shadow_color],
			ctx.style.corner_radius,
		)
	}
	if _ui_nav_is_focused(ctx, id) && .NO_NAV not_in options {
		_ui_draw_focus_ring(ctx, rect)
	}
	ctx.draw_frame(ctx, rect, role)
}

@(private)
_ui_draw_control_text :: proc(
	ctx: ^UI_Context,
	str: string,
	rect: UI_Rect,
	role: UI_Color_Role,
	options := UI_Options{},
) {
	pos: UI_Vec2
	font := ctx.font
	size := ctx.font_size
	text_width := ctx.text_width(font, str, size)
	_ui_push_clip_rect(ctx, rect)
	pos.y = rect.y + (rect.h - ctx.text_height(font, size)) / 2
	if .ALIGN_CENTER in options {
		pos.x = rect.x + (rect.w - text_width) / 2
	} else if .ALIGN_RIGHT in options {
		pos.x = rect.x + rect.w - text_width - ctx.style.padding
	} else {
		pos.x = rect.x + ctx.style.padding
	}
	if ctx.style.text_shadow_offset > 0 {
		offset := ctx.style.text_shadow_offset
		shadow_pos := UI_Vec2{pos.x + offset, pos.y + offset}
		_ui_draw_text(
			ctx,
			font,
			size,
			str,
			shadow_pos,
			ctx.style.roles[ctx.style.text_shadow_color],
		)
	}
	_ui_draw_text(ctx, font, size, str, pos, ctx.style.roles[role])
	_ui_pop_clip_rect(ctx)
}

@(private)
_ui_mouse_over :: proc(ctx: ^UI_Context, rect: UI_Rect) -> bool {
	if ctx.modal_active && _ui_current_root_container(ctx) != ctx.modal_container {
		return false
	}
	return(
		_ui_rect_overlaps_vec2(rect, ctx.mouse_pos) &&
		_ui_rect_overlaps_vec2(_ui_get_clip_rect(ctx), ctx.mouse_pos) &&
		_ui_in_hover_root(ctx) \
	)
}

@(private)
_ui_update_control :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
	rect: UI_Rect,
	options := UI_Options{},
	kind := UI_Widget_Kind.Unknown,
) {
	mouse_over := _ui_mouse_over(ctx, rect)
	if mouse_over {
		ctx.inspect_id = id
		ctx.inspect_kind = kind
		ctx.inspect_rect = rect
	}
	if ctx.disabled_depth > 0 {
		return
	}
	// A modal owns the input while it is open. Widgets in other roots do not
	// hover, take focus, or submit.
	if ctx.modal_active && _ui_current_root_container(ctx) != ctx.modal_container {
		return
	}

	_ui_nav_register(ctx, id, rect, kind, options)
	if ctx.focus_id == id {
		ctx.updated_focus = true
	}
	if .NO_INTERACT in options {
		return
	}

	if mouse_over {
		ctx.hover_id = id
		if _ui_mouse_pressed(ctx) {
			_ui_set_focus(ctx, id)
		}
	} else {
		if ctx.hover_id == id {
			ctx.hover_id = 0
		}
		if ctx.focus_id == id && _ui_mouse_pressed(ctx) {
			_ui_set_focus(ctx, 0)
		}
	}

	// Keep focus on the press frame, even when the backend sends only the press
	// bit. The next frame without a held button clears it unless the widget
	// asked to hold focus.
	if ctx.focus_id == id &&
	   !_ui_mouse_pressed(ctx) &&
	   !_ui_mouse_down(ctx) &&
	   .HOLD_FOCUS not_in options {
		_ui_set_focus(ctx, 0)
	}
}

//==============================================================================
// WIDGET FUNCTIONS
//==============================================================================

// Draws word-wrapped text in the current layout slot. Starts and ends a column
// layout. Does not interact with the mouse.
ui_text :: proc(ctx: ^UI_Context, text: string) {
	text := text
	font := ctx.font
	size := ctx.font_size
	color := ctx.style.roles[.ON_SURFACE]
	_ui_layout_begin_column(ctx)
	ui_layout_row(ctx, {-1}, ctx.text_height(font, size))
	for len(text) > 0 {
		word_width: i32
		start: int
		end: int = len(text)
		rect := _ui_layout_next(ctx)
		for ch, char_index in text {
			if ch == ' ' || ch == '\n' {
				word := text[start:char_index]
				word_width += ctx.text_width(font, word, size)
				if word_width > rect.w && start != 0 {
					end = start
					break
				}
				word_width += ctx.text_width(font, text[char_index:char_index + 1], size)
				if ch == '\n' {
					end = char_index + 1
					break
				}
				start = char_index + 1
			}
		}
		_ui_draw_text(ctx, font, size, text[:end], UI_Vec2{rect.x, rect.y}, color)
		text = text[end:]
	}
	_ui_layout_end_column(ctx)
}

// Draws text on one line in the next layout slot. Does not interact.
ui_label :: proc(ctx: ^UI_Context, text: string) {
	_ui_draw_control_text(ctx, text, _ui_layout_next(ctx), .ON_SURFACE)
}

@(private)
_ui_button_with_id :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
	label: string,
	icon: UI_Icon,
	options: UI_Options,
	trigger: UI_Button_Trigger,
) -> (
	result: UI_Result_Set,
) {
	base_rect := _ui_layout_next(ctx)
	_ui_update_control(ctx, id, base_rect, options, .Button)
	if _ui_nav_confirm(ctx, id) {
		result += {.SUBMIT}
	}
	switch trigger {
	case .RELEASE:
		if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
			result += {.SUBMIT}
		}
	case .PRESS:
		if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
			result += {.SUBMIT}
		}
	}
	_ui_draw_control_frame(ctx, id, base_rect, .ACCENT, options)
	if len(label) > 0 {
		_ui_draw_control_text(ctx, label, base_rect, .ON_ACCENT, options)
	}
	if icon != .NONE {
		_ui_draw_icon(ctx, icon, base_rect, ctx.style.roles[.ON_ACCENT])
	}
	return result
}

// Draws a button. Returns `.SUBMIT` when the trigger event fires. Uses the label
// as id, or the icon id when the label is empty. Updates hover and focus.
ui_button :: proc(
	ctx: ^UI_Context,
	label: string,
	icon: UI_Icon = .NONE,
	options: UI_Options = {.ALIGN_CENTER},
	trigger := UI_Button_Trigger.PRESS,
) -> (
	result: UI_Result_Set,
) {
	id := len(label) > 0 ? _ui_get_id(ctx, label) : _ui_get_id(ctx, uintptr(icon))
	return _ui_button_with_id(ctx, id, label, icon, options, trigger)
}

// Closes the root container that holds the current widget. Used by
// `ui_menuitem` so a menu click closes its popup.
@(private)
_ui_close_root_container :: proc(ctx: ^UI_Context) {
	for index := ctx.container_stack.idx - 1; index >= 0; index -= 1 {
		container := ctx.container_stack.items[index]
		if container.head != nil {
			container.open = false
			return
		}
	}
}

// Draws one context menu row. The row uses the button frame and left-aligned
// text. Returns `.SUBMIT` on a left press and closes the root popup that holds
// it. The label is the widget id, so sibling labels must differ.
ui_menuitem :: proc(ctx: ^UI_Context, label: string) -> (result: UI_Result_Set) {
	result = ui_button(ctx, label)
	if .SUBMIT in result {
		_ui_close_root_container(ctx)
	}
	return result
}

// Draws a checkbox and label. Toggles `state` and returns `.CHANGE` when the
// left button is released over it. Uses the address of `state` as id. Updates
// hover and focus.
ui_checkbox :: proc(ctx: ^UI_Context, label: string, state: ^bool) -> (result: UI_Result_Set) {
	id := _ui_get_id(ctx, uintptr(state))
	base_rect := _ui_layout_next(ctx)
	box_rect := UI_Rect{base_rect.x, base_rect.y, base_rect.h, base_rect.h}
	_ui_update_control(ctx, id, base_rect, {}, .Checkbox)
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		result += {.CHANGE}
		state^ = !state^
	}
	if _ui_nav_confirm(ctx, id) {
		state^ = !state^
		result += {.CHANGE}
	}
	_ui_draw_control_frame(ctx, id, box_rect, .SURFACE, {})
	if state^ {
		_ui_draw_icon(ctx, .CHECK, box_rect, ctx.style.roles[.ON_SURFACE])
	}
	label_rect := UI_Rect {
		base_rect.x + box_rect.w,
		base_rect.y,
		base_rect.w - box_rect.w,
		base_rect.h,
	}
	_ui_draw_control_text(ctx, label, label_rect, .ON_SURFACE)
	return result
}

@(private)
_ui_textbox_raw :: proc(
	ctx: ^UI_Context,
	textbuf: []u8,
	textlen: ^int,
	id: UI_Id,
	base_rect: UI_Rect,
	options := UI_Options{},
) -> (
	result: UI_Result_Set,
) {
	_ui_update_control(ctx, id, base_rect, options | {.HOLD_FOCUS}, .Textbox)

	entered_edit := false
	if ctx.textbox_entered_id == id {
		ctx.textbox_entered_id = 0
		entered_edit = true
	} else if ctx.focus_id != id && ctx.disabled_depth == 0 {
		if _ui_nav_confirm(ctx, id) {
			_ui_set_focus(ctx, id)
			ctx.textbox_state.id = u64(id)
			ctx.textbox_state.selection = {textlen^, textlen^}
			entered_edit = true
		}
	}

	font := ctx.font
	size := ctx.font_size

	if ctx.focus_id == id && ctx.disabled_depth == 0 {
		builder := strings.builder_from_bytes(textbuf)
		non_zero_resize(&builder.buf, textlen^)
		ctx.textbox_state.builder = &builder
		defer ctx.textbox_state.builder = nil
		if ctx.textbox_state.id != u64(id) {
			ctx.textbox_state.id = u64(id)
			ctx.textbox_state.selection = {}
		}

		if ctx.textbox_state.selection[0] > textlen^ || ctx.textbox_state.selection[1] > textlen^ {
			ctx.textbox_state.selection = {}
		}

		if entered_edit {
			// The confirm press that opened the edit must not submit it.
		} else if .ESCAPE in ctx.key_pressed_bits {
			ctx.nav_edit_cancelled = true
			_ui_set_focus(ctx, 0)
		} else {
			if strings.builder_len(ctx.text_input) > 0 {
				if textedit.input_text(&ctx.textbox_state, strings.to_string(ctx.text_input)) > 0 {
					textlen^ = strings.builder_len(builder)
					result += {.CHANGE}
				}
			}
			shortcut: bool
			when ODIN_OS == .Darwin {
				// macOS uses Command. Ctrl+C and Ctrl+V stay ignored.
				shortcut = .SUPER in ctx.key_down_bits && .ALT not_in ctx.key_down_bits
			} else {
				shortcut = .CTRL in ctx.key_down_bits && .ALT not_in ctx.key_down_bits
			}
			if shortcut && .A in ctx.key_pressed_bits {
				ctx.textbox_state.selection = {textlen^, 0}
			}
			if shortcut && .X in ctx.key_pressed_bits {
				if textedit.cut(&ctx.textbox_state) {
					textlen^ = strings.builder_len(builder)
					result += {.CHANGE}
				}
			}
			if shortcut && .C in ctx.key_pressed_bits {
				textedit.copy(&ctx.textbox_state)
			}
			if shortcut && .V in ctx.key_pressed_bits {
				if textedit.paste(&ctx.textbox_state) {
					textlen^ = strings.builder_len(builder)
					result += {.CHANGE}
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
				result += {.CHANGE}
			}
			if .DELETE in ctx.key_pressed_bits && textlen^ > 0 {
				move: textedit.Translation = .Word_Right if .CTRL in ctx.key_down_bits else .Right
				textedit.delete_to(&ctx.textbox_state, move)
				textlen^ = strings.builder_len(builder)
				result += {.CHANGE}
			}
			if .RETURN in ctx.key_pressed_bits {
				_ui_set_focus(ctx, 0)
				result += {.SUBMIT}
			}
		}

		if .LEFT in ctx.mouse_down_bits {
			cursor_index := textlen^
			for char_index in 0 ..< textlen^ {
				if textbuf[char_index] >= 0x80 && textbuf[char_index] < 0xc0 {
					continue
				}
				if ctx.mouse_pos.x <
				   base_rect.x +
					   ctx.textbox_offset +
					   ctx.text_width(font, string(textbuf[:char_index]), size) {
					cursor_index = char_index
					break
				}
			}
			ctx.textbox_state.selection[0] = cursor_index
			if .LEFT in ctx.mouse_pressed_bits && .SHIFT not_in ctx.key_down_bits {
				ctx.textbox_state.selection[1] = cursor_index
			}
		}
	}

	text_string := string(textbuf[:textlen^])

	_ui_draw_control_frame(ctx, id, base_rect, .SURFACE, options)
	if ctx.focus_id == id {
		text_color := ctx.style.roles[.ON_SURFACE]
		selection_color := ctx.style.roles[.SELECTION]
		text_width := ctx.text_width(font, text_string, size)
		text_height := ctx.text_height(font, size)
		head_x := ctx.text_width(font, text_string[:ctx.textbox_state.selection[0]], size)
		tail_x := ctx.text_width(font, text_string[:ctx.textbox_state.selection[1]], size)
		offset_min := max(ctx.style.padding - head_x, base_rect.w - text_width - ctx.style.padding)
		offset_max := min(base_rect.w - head_x - ctx.style.padding, ctx.style.padding)
		ctx.textbox_offset = clamp(ctx.textbox_offset, offset_min, offset_max)
		text_x := base_rect.x + ctx.textbox_offset
		text_y := base_rect.y + (base_rect.h - text_height) / 2
		_ui_push_clip_rect(ctx, base_rect)
		_ui_draw_rect(
			ctx,
			UI_Rect{text_x + min(head_x, tail_x), text_y, abs(head_x - tail_x), text_height},
			selection_color,
		)
		_ui_draw_text(ctx, font, size, text_string, UI_Vec2{text_x, text_y}, text_color)
		_ui_draw_rect(ctx, UI_Rect{text_x + head_x, text_y, 1, text_height}, text_color)
		_ui_pop_clip_rect(ctx)
	} else {
		_ui_draw_control_text(ctx, text_string, base_rect, .ON_SURFACE, options)
	}

	return result
}

@(private)
_ui_parse_real :: #force_inline proc(s: string) -> (UI_Real, bool) {
	f, ok := strconv.parse_f64(s)
	return UI_Real(f), ok
}

@(private)
_ui_start_number_edit :: proc(ctx: ^UI_Context, value: UI_Real, id: UI_Id, fmt_string: string) {
	ctx.number_edit_id = id
	num_string := fmt.bprintf(ctx.number_edit_buf[:], fmt_string, value)
	ctx.number_edit_len = len(num_string)
	ctx.textbox_state.id = u64(id)
	ctx.textbox_state.selection = {ctx.number_edit_len, ctx.number_edit_len}
	ctx.textbox_entered_id = id
	_ui_set_focus(ctx, id)
}

@(private)
_ui_number_textbox :: proc(
	ctx: ^UI_Context,
	value: ^UI_Real,
	base_rect: UI_Rect,
	id: UI_Id,
	fmt_string: string,
) -> bool {
	if ctx.mouse_pressed_bits == {.LEFT} && .SHIFT in ctx.key_down_bits && ctx.hover_id == id {
		ctx.number_edit_id = id
		num_string := fmt.bprintf(ctx.number_edit_buf[:], fmt_string, value^)
		ctx.number_edit_len = len(num_string)
	}
	if ctx.number_edit_id == id {
		inner_result := _ui_textbox_raw(
			ctx,
			ctx.number_edit_buf[:],
			&ctx.number_edit_len,
			id,
			base_rect,
			{},
		)
		if .SUBMIT in inner_result || ctx.focus_id != id {
			if !ctx.nav_edit_cancelled {
				if parsed, ok := _ui_parse_real(string(ctx.number_edit_buf[:ctx.number_edit_len]));
				   ok {
					value^ = parsed
				}
			}
			ctx.number_edit_id = 0
		} else {
			return true
		}
	}
	return false
}

// Draws a text box over `buf` and updates `textlen`. Handles typing, selection,
// and clipboard shortcuts while focused. Returns `.CHANGE` when the text changes
// and `.SUBMIT` on Enter. Uses the buffer address as id.
ui_textbox :: proc(
	ctx: ^UI_Context,
	buf: []u8,
	textlen: ^int,
	options := UI_Options{},
) -> UI_Result_Set {
	id := _ui_get_id(ctx, uintptr(&buf[0]))
	base_rect := _ui_layout_next(ctx)
	return _ui_textbox_raw(ctx, buf, textlen, id, base_rect, options)
}

// Draws a slider for `value` between `low` and `high`, with an optional `step`.
// Shift click opens an inline edit. Returns `.CHANGE` when the value changes.
// Clamps `value` in place and updates hover and focus.
ui_slider :: proc(
	ctx: ^UI_Context,
	value: ^UI_Real,
	low, high: UI_Real,
	step: UI_Real = 0.0,
	fmt_string: string = UI_SLIDER_FMT,
	options: UI_Options = {.ALIGN_CENTER},
) -> (
	result: UI_Result_Set,
) {
	last_value := value^
	current_value := last_value
	id := _ui_get_id(ctx, uintptr(value))
	base_rect := _ui_layout_next(ctx)

	if _ui_nav_confirm(ctx, id) {
		_ui_start_number_edit(ctx, current_value, id, fmt_string)
	}
	if _ui_number_textbox(ctx, &current_value, base_rect, id, fmt_string) {
		return result
	}

	_ui_update_control(ctx, id, base_rect, options, .Slider)

	if adjust := _ui_nav_take_adjust(ctx, id); adjust != 0 {
		delta := step != 0.0 ? step : (high - low) * UI_Real(0.05)
		current_value += delta * UI_Real(adjust)
		if step != 0.0 {
			current_value = math.floor((current_value + step / 2) / step) * step
		}
	}
	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} && ctx.disabled_depth == 0 {
		current_value =
			low + UI_Real(ctx.mouse_pos.x - base_rect.x) * (high - low) / UI_Real(base_rect.w)
		if step != 0.0 {
			current_value = math.floor((current_value + step / 2) / step) * step
		}
	}
	current_value = clamp(current_value, low, high); value^ = current_value
	if last_value != current_value {
		result += {.CHANGE}
	}

	_ui_draw_control_frame(ctx, id, base_rect, .SURFACE, options)
	thumb_width := ctx.style.thumb_size
	thumb_x := i32((current_value - low) * UI_Real(base_rect.w - thumb_width) / (high - low))
	thumb_rect := UI_Rect{base_rect.x + thumb_x, base_rect.y, thumb_width, base_rect.h}
	// The thumb reuses the slider id for its color but draws no second ring.
	_ui_draw_control_frame(ctx, id, thumb_rect, .ACCENT, options | {.NO_NAV})
	text_buf: [UI_MAX_FMT]u8
	_ui_draw_control_text(
		ctx,
		fmt.bprintf(text_buf[:], fmt_string, current_value),
		base_rect,
		.ON_SURFACE,
		options,
	)

	return result
}

// Draws a drag number field. Dragging left and right changes `value` by `step`.
// Shift click opens an inline edit. Returns `.CHANGE` when the value changes.
// Updates hover and focus.
ui_number :: proc(
	ctx: ^UI_Context,
	value: ^UI_Real,
	step: UI_Real,
	fmt_string: string = UI_SLIDER_FMT,
	options: UI_Options = {.ALIGN_CENTER},
) -> (
	result: UI_Result_Set,
) {
	id := _ui_get_id(ctx, uintptr(value))
	base_rect := _ui_layout_next(ctx)
	last_value := value^

	if _ui_nav_confirm(ctx, id) {
		_ui_start_number_edit(ctx, value^, id, fmt_string)
	}
	if _ui_number_textbox(ctx, value, base_rect, id, fmt_string) {
		return result
	}

	_ui_update_control(ctx, id, base_rect, options, .Number)

	if adjust := _ui_nav_take_adjust(ctx, id); adjust != 0 {
		value^ += UI_Real(adjust) * step
	}
	if ctx.focus_id == id && ctx.mouse_down_bits == {.LEFT} && ctx.disabled_depth == 0 {
		value^ += UI_Real(ctx.mouse_delta.x) * step
	}
	if value^ != last_value {
		result += {.CHANGE}
	}

	_ui_draw_control_frame(ctx, id, base_rect, .SURFACE, options)
	text_buf: [UI_MAX_FMT]u8
	_ui_draw_control_text(
		ctx,
		fmt.bprintf(text_buf[:], fmt_string, value^),
		base_rect,
		.ON_SURFACE,
		options,
	)

	return result
}

//==============================================================================
// TOGGLE BUTTON
//==============================================================================

// Draws a toggle button. Flips `state` and returns `.CHANGE` when the left
// button is released over it. Uses the address of `state` as id.
ui_toggle :: proc(
	ctx: ^UI_Context,
	label: string,
	state: ^bool,
	options: UI_Options = {.ALIGN_CENTER},
) -> (
	result: UI_Result_Set,
) {
	id := _ui_get_id(ctx, uintptr(state))
	base_rect := _ui_layout_next(ctx)
	_ui_update_control(ctx, id, base_rect, options, .Toggle)

	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		state^ = !state^
		result += {.CHANGE}
	}
	if _ui_nav_confirm(ctx, id) {
		state^ = !state^
		result += {.CHANGE}
	}
	if adjust := _ui_nav_take_adjust(ctx, id); adjust != 0 {
		wanted := adjust > 0
		if state^ != wanted {
			state^ = wanted
			result += {.CHANGE}
		}
	}

	if state^ {
		_ui_draw_control_frame(ctx, id, base_rect, .ACCENT, options)
		_ui_draw_control_text(ctx, label, base_rect, .ON_ACCENT, options)
	} else {
		_ui_draw_control_frame(ctx, id, base_rect, .SURFACE, options)
		_ui_draw_control_text(ctx, label, base_rect, .ON_SURFACE, options)
	}
	return result
}

//==============================================================================
// RADIO BUTTON
//==============================================================================

// Draws a radio button for `current_radio_option`. Sets `selected_radio_option`
// and returns `.CHANGE` when another option is clicked. The id combines the
// target pointer and the option value.
ui_radio :: proc(
	ctx: ^UI_Context,
	label: string,
	selected_radio_option: ^$Radio_Option,
	current_radio_option: Radio_Option,
	options: UI_Options = {.ALIGN_CENTER},
) -> (
	result: UI_Result_Set,
) {
	buf: [128]byte
	id_string := fmt.bprintf(buf[:], "radio.%p.%v", selected_radio_option, current_radio_option)
	id := _ui_get_id(ctx, id_string)
	base_rect := _ui_layout_next(ctx)
	indicator_size := base_rect.h
	indicator_rect := UI_Rect{base_rect.x, base_rect.y, indicator_size, indicator_size}

	_ui_update_control(ctx, id, base_rect, options, .Radio)

	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		if selected_radio_option^ != current_radio_option {
			selected_radio_option^ = current_radio_option
			result += {.CHANGE}
		}
	}
	if _ui_nav_confirm(ctx, id) {
		if selected_radio_option^ != current_radio_option {
			selected_radio_option^ = current_radio_option
			result += {.CHANGE}
		}
	}

	_ui_draw_control_frame(ctx, id, indicator_rect, .SURFACE, {})
	if selected_radio_option^ == current_radio_option {
		inner_margin := i32(f32(indicator_size) * _UI_RADIO_INNER_RATIO)
		inner_rect := UI_Rect {
			indicator_rect.x + inner_margin,
			indicator_rect.y + inner_margin,
			indicator_size - inner_margin * 2,
			indicator_size - inner_margin * 2,
		}
		// Scale the radius with the marker, so a 10 px marker inside a 20 px
		// indicator gets half of the frame radius instead of a near-circle.
		inner_radius := ctx.style.corner_radius
		if inner_radius > 0 {
			inner_radius = max(inner_radius * inner_rect.w / indicator_size, 1)
		}
		_ui_draw_rect(ctx, inner_rect, ctx.style.roles[.ON_SURFACE], inner_radius)
	}

	label_rect := UI_Rect {
		base_rect.x + indicator_size,
		base_rect.y,
		base_rect.w - indicator_size,
		base_rect.h,
	}
	_ui_draw_control_text(ctx, label, label_rect, .ON_SURFACE)
	return result
}

//==============================================================================
// PROGRESS BAR
//==============================================================================

// Draws a progress bar filled by `current_value / max_value` and clamps the fill
// to the range 0 to 1. Draws `overlay` centered when it is not empty. Does not
// interact with the mouse.
ui_progressbar :: proc(ctx: ^UI_Context, current_value, max_value: f32, overlay: string = "") {
	progressbar_rect := _ui_layout_next(ctx)

	fill_ratio := clamp(current_value / max_value, 0, 1) if max_value > 0 else 0

	_ui_draw_frame(ctx, progressbar_rect, .SURFACE, ctx.style.corner_radius)

	if fill_ratio > 0 && progressbar_rect.w > 0 {
		progress_rect := progressbar_rect
		progress_rect.w = max(1, i32(f32(progressbar_rect.w) * fill_ratio))
		_ui_draw_rect(ctx, progress_rect, ctx.style.roles[.ACCENT], ctx.style.corner_radius)
	}

	if len(overlay) > 0 {
		_ui_draw_control_text(ctx, overlay, progressbar_rect, .ON_SURFACE, {.ALIGN_CENTER})
	}
}

//==============================================================================
// SPINNER
//==============================================================================

// Draws a rotating arc with an optional label beside it. The arc reads
// `ctx.time`, so the caller must begin a frame for it to turn. Uses the
// `ACCENT` color. `radius` is in UI pixels and is clamped to the layout slot.
ui_spinner :: proc(ctx: ^UI_Context, label: string, radius: i32 = 10) {
	rect := _ui_layout_next(ctx)
	spinner_radius := clamp(radius, 1, max(rect.h / 2, 1))
	center := UI_Vec2{rect.x + spinner_radius, rect.y + rect.h / 2}
	start_angle := f32(ctx.time) * _UI_SPINNER_SPEED
	thickness := max(spinner_radius / _UI_SPINNER_THICKNESS_DIVISOR, 1)
	_ui_draw_arc(
		ctx,
		center,
		spinner_radius,
		start_angle,
		start_angle + _UI_SPINNER_ARC_SPAN,
		thickness,
		ctx.style.roles[.ACCENT],
	)

	if len(label) > 0 {
		label_x := center.x + spinner_radius + ctx.style.padding
		label_rect := UI_Rect {
			x = label_x,
			y = rect.y,
			w = max(rect.x + rect.w - label_x, 0),
			h = rect.h,
		}
		_ui_draw_control_text(ctx, label, label_rect, .ON_SURFACE)
	}
}

//==============================================================================
// SEPARATOR
//==============================================================================

// Draws a full-width horizontal line between sections.
ui_separator :: proc(ctx: ^UI_Context) {
	ui_layout_row(ctx, {-1}, 1)
	rect := _ui_layout_next(ctx)
	_ui_draw_rect(ctx, rect, ctx.style.roles[.OUTLINE])
}

// Draws a horizontal line with a centered label, such as `--- Audio ---`.
ui_separator_text :: proc(ctx: ^UI_Context, text: string) {
	font := ctx.font
	size := ctx.font_size
	padding := ctx.style.padding
	text_width := ctx.text_width(font, text, size)
	ui_layout_row(ctx, {-1}, ctx.text_height(font, size))
	rect := _ui_layout_next(ctx)

	line_y := rect.y + rect.h / 2
	text_x := rect.x + (rect.w - text_width) / 2
	left_width := max(text_x - rect.x - padding, 0)
	right_x := text_x + text_width + padding
	right_width := max(rect.x + rect.w - right_x, 0)
	line_color := ctx.style.roles[.OUTLINE]

	_ui_draw_rect(ctx, UI_Rect{rect.x, line_y, left_width, 1}, line_color)
	_ui_draw_rect(ctx, UI_Rect{right_x, line_y, right_width, 1}, line_color)
	_ui_draw_control_text(ctx, text, rect, .ON_SURFACE, {.ALIGN_CENTER})
}

//==============================================================================
// DISABLED BLOCK
//==============================================================================

// Greys out and blocks interaction for the widgets that follow, until the
// matching `ui_end_disabled`. Blocks may nest.
ui_begin_disabled :: proc(ctx: ^UI_Context) {
	ctx.disabled_depth += 1
}

// Ends a disabled block and restores interaction. Asserts that a block is open.
ui_end_disabled :: proc(ctx: ^UI_Context) {
	assert(ctx.disabled_depth > 0, "ui_end_disabled without ui_begin_disabled")
	ctx.disabled_depth -= 1
}

//==============================================================================
// TOAST / NOTIFICATION
//==============================================================================

// Adds a toast that lasts `duration_frames`. Copies the text. When the list is
// full, removes the oldest toast first. Pass `rect` with a zero width to center
// the toast at the top of the screen.
ui_toast :: proc(
	ctx: ^UI_Context,
	text: string,
	icon: UI_Icon = .NONE,
	duration_frames: i32 = 180,
	rect: UI_Rect = {},
	spacing: i32 = 8,
) {
	if len(ctx.toasts) >= UI_MAX_TOASTS {
		delete(ctx.toasts[0].text)
		ordered_remove(&ctx.toasts, 0)
	}
	append(
		&ctx.toasts,
		UI_Toast {
			text = strings.clone(text),
			icon = icon,
			duration = duration_frames,
			lifetime = duration_frames,
			rect = rect,
			spacing = spacing,
		},
	)
}

@(private)
_ui_draw_toasts :: proc(ctx: ^UI_Context) {
	if len(ctx.toasts) == 0 {
		return
	}

	for i := len(ctx.toasts) - 1; i >= 0; i -= 1 {
		ctx.toasts[i].lifetime -= 1
		if ctx.toasts[i].lifetime <= 0 {
			delete(ctx.toasts[i].text)
			ordered_remove(&ctx.toasts, i)
		}
	}

	for toast, idx in ctx.toasts {
		toast_rect := toast.rect
		if toast_rect.w == 0 {
			// Center the default rect on the logical screen. Keep the old left
			// edge when the context has no screen size.
			toast_rect = {480, 16, 320, 36}
			if ctx.screen_size.x > 0 {
				toast_rect.x = (i32(ctx.screen_size.x) - toast_rect.w) / 2
			}
		}
		rect := UI_Rect {
			toast_rect.x,
			toast_rect.y + i32(idx) * (toast_rect.h + toast.spacing),
			toast_rect.w,
			toast_rect.h,
		}

		_ui_draw_frame(ctx, rect, .SURFACE, ctx.style.corner_radius)

		if toast.icon != .NONE {
			icon_rect := UI_Rect {
				rect.x + _UI_TOAST_ICON_PADDING,
				rect.y + _UI_TOAST_ICON_PADDING,
				rect.h - _UI_TOAST_ICON_PADDING * 2,
				rect.h - _UI_TOAST_ICON_PADDING * 2,
			}
			_ui_draw_icon(ctx, toast.icon, icon_rect, ctx.style.roles[.ON_SURFACE])
		}

		_ui_draw_control_text(ctx, toast.text, rect, .ON_SURFACE, {.ALIGN_CENTER})
	}
}

//==============================================================================
// IMAGE RENDERING
//==============================================================================

// Draws `texture`, cropped to `source`, in the next layout slot. Applies the
// disabled alpha to `tint` and clips the image to the current clip rect.
ui_image :: proc(
	ctx: ^UI_Context,
	texture: Texture,
	source: Rect,
	tint: UI_Color = {255, 255, 255, 255},
) {
	rect := _ui_layout_next(ctx)
	clip_state := _ui_check_clip(ctx, rect)
	if clip_state == .ALL {return}
	if clip_state == .PART {
		_ui_set_clip(ctx, _ui_get_clip_rect(ctx))
	}
	cmd := _ui_push_command(ctx, UI_Command_Image)
	if cmd == nil {
		if clip_state != .NONE {
			_ui_set_clip(ctx, _ui_unclipped_rect)
		}
		return
	}
	cmd.rect = rect
	cmd.texture = texture
	cmd.source = source
	cmd.tint = _ui_disabled_color(ctx, tint)
	if clip_state != .NONE {
		_ui_set_clip(ctx, _ui_unclipped_rect)
	}
}

//==============================================================================
// MINIMAP
//==============================================================================

// Default drawn size of one minimap pixel, in UI pixels.
@(private)
_UI_MINIMAP_SCALE :: 4
// Default gap between the minimap window and the screen edge, in UI pixels.
@(private)
_UI_MINIMAP_MARGIN :: 16
// Default widget id.
@(private)
_UI_MINIMAP_ID :: "minimap"
// Width of the camera outline, in UI pixels.
@(private)
_UI_MINIMAP_CAMERA_BORDER :: 1

// UI_Minimap_Options describes how a minimap widget is placed and mapped back
// to world space.
UI_Minimap_Options :: struct {
	// id names the HUD window. Two minimaps in one frame need different ids.
	id:          string,
	// pixel_scale is the drawn size of one minimap pixel in UI pixels. 0 uses 4.
	pixel_scale: i32,
	// tile_size is the world size of one minimap tile in world pixels. A click
	// maps back with it. 0 uses 1.
	tile_size:   f32,
	// anchor is the screen corner that holds the window.
	anchor:      UI_Anchor,
	// margin is the gap to the screen edge in UI pixels. 0 uses 16.
	margin:      i32,
}

// Draws a framed HUD window with a minimap texture and the camera rectangle.
// A left press inside the map returns the world point under the pointer and
// clicked = true. A press outside the map, a press while a modal is open, or a
// zero minimap returns clicked = false. The caller draws the map pixels before
// the call.
ui_minimap :: proc(
	ctx: ^UI_Context,
	minimap: ^Minimap,
	camera_world_rect: Rect,
	options := UI_Minimap_Options{},
) -> (
	world_position: Vec2,
	clicked: bool,
) {
	if minimap == nil || minimap.width <= 0 || minimap.height <= 0 {
		return {}, false
	}

	resolved := options
	if len(resolved.id) == 0 {
		resolved.id = _UI_MINIMAP_ID
	}
	if resolved.pixel_scale <= 0 {
		resolved.pixel_scale = _UI_MINIMAP_SCALE
	}
	if resolved.tile_size <= 0 {
		resolved.tile_size = 1
	}

	frame := _ui_minimap_frame_rect(ctx, minimap^, resolved)
	viewport := _ui_minimap_viewport_rect(ctx, frame, minimap^, resolved)
	if ui_hud_window(ctx, resolved.id, frame, {.RESPONSIVE}) {
		ui_layout_row(ctx, {viewport.w}, viewport.h)
		ui_image(ctx, minimap_texture(minimap^), {0, 0, f32(minimap.width), f32(minimap.height)})
		_ui_minimap_draw_camera_rect(ctx, minimap^, viewport, camera_world_rect, resolved)

		inside := _ui_rect_overlaps_vec2(viewport, ctx.mouse_pos)
		if inside &&
		   ctx.disabled_depth == 0 &&
		   !ctx.modal_active &&
		   .LEFT in ctx.mouse_pressed_bits {
			world_position = _ui_minimap_world_position(
				minimap^,
				viewport,
				resolved,
				{f32(ctx.mouse_pos.x), f32(ctx.mouse_pos.y)},
			)
			clicked = true
		}
	}
	return world_position, clicked
}

// _ui_minimap_frame_rect returns the full window rect, including its padding.
@(private)
_ui_minimap_frame_rect :: proc(
	ctx: ^UI_Context,
	minimap: Minimap,
	options: UI_Minimap_Options,
) -> UI_Rect {
	padding := ctx.style.padding
	size := UI_Vec2 {
		i32(minimap.width) * options.pixel_scale + padding * 2,
		i32(minimap.height) * options.pixel_scale + padding * 2,
	}
	margin := options.margin > 0 ? options.margin : _UI_MINIMAP_MARGIN
	return ui_anchor_rect(ctx.screen_size, size, options.anchor, margin)
}

// _ui_minimap_viewport_rect returns the texture rect inside the window frame.
@(private)
_ui_minimap_viewport_rect :: proc(
	ctx: ^UI_Context,
	frame: UI_Rect,
	minimap: Minimap,
	options: UI_Minimap_Options,
) -> UI_Rect {
	padding := ctx.style.padding
	return {
		frame.x + padding,
		frame.y + padding,
		i32(minimap.width) * options.pixel_scale,
		i32(minimap.height) * options.pixel_scale,
	}
}

// _ui_minimap_world_position maps a UI point inside the viewport to world
// space. The point is a fraction of a tile, so a moving click is smooth.
@(private)
_ui_minimap_world_position :: proc(
	minimap: Minimap,
	viewport: UI_Rect,
	options: UI_Minimap_Options,
	point: Vec2,
) -> Vec2 {
	scale := f32(options.pixel_scale)
	tile_x := f32(minimap.origin.x) + (point.x - f32(viewport.x)) / scale
	tile_y := f32(minimap.origin.y) + (point.y - f32(viewport.y)) / scale
	return {tile_x * options.tile_size, tile_y * options.tile_size}
}

// _ui_minimap_draw_camera_rect outlines the camera world rect on the minimap.
@(private)
_ui_minimap_draw_camera_rect :: proc(
	ctx: ^UI_Context,
	minimap: Minimap,
	viewport: UI_Rect,
	camera_world_rect: Rect,
	options: UI_Minimap_Options,
) {
	if camera_world_rect.w <= 0 || camera_world_rect.h <= 0 {
		return
	}
	scale := f32(options.pixel_scale)
	tile_size := options.tile_size
	if tile_size <= 0 {
		return
	}

	left := (camera_world_rect.x / tile_size - f32(minimap.origin.x)) * scale
	top := (camera_world_rect.y / tile_size - f32(minimap.origin.y)) * scale
	right :=
		((camera_world_rect.x + camera_world_rect.w) / tile_size - f32(minimap.origin.x)) * scale
	bottom :=
		((camera_world_rect.y + camera_world_rect.h) / tile_size - f32(minimap.origin.y)) * scale

	left = clamp(left, 0, f32(viewport.w))
	top = clamp(top, 0, f32(viewport.h))
	right = clamp(right, 0, f32(viewport.w))
	bottom = clamp(bottom, 0, f32(viewport.h))
	if right <= left || bottom <= top {
		return
	}

	color := ctx.style.roles[.ON_SURFACE]
	x0 := viewport.x + i32(left)
	y0 := viewport.y + i32(top)
	x1 := viewport.x + i32(right)
	y1 := viewport.y + i32(bottom)
	border := i32(_UI_MINIMAP_CAMERA_BORDER)
	_ui_draw_rect(ctx, UI_Rect{x0, y0, x1 - x0, border}, color)
	_ui_draw_rect(ctx, UI_Rect{x0, y1 - border, x1 - x0, border}, color)
	_ui_draw_rect(ctx, UI_Rect{x0, y0, border, y1 - y0}, color)
	_ui_draw_rect(ctx, UI_Rect{x1 - border, y0, border, y1 - y0}, color)
}

//==============================================================================
// LISTBOX
//==============================================================================

// Draws a scrolling list in a panel. Sets `selected` and returns `.CHANGE` when
// another item is clicked. Uses the address of `selected` in the panel id.
ui_listbox :: proc(
	ctx: ^UI_Context,
	items: []string,
	selected: ^int,
	item_height: i32,
) -> UI_Result_Set {
	result: UI_Result_Set

	_ui_begin_panel_id(ctx, _ui_get_id(ctx, uintptr(selected)))
	defer ui_end_panel(ctx)

	for item, idx in items {
		ui_layout_row(ctx, {-1}, item_height)
		rect := _ui_layout_next(ctx)

		id := _ui_get_id(ctx, uintptr(&items[idx]))
		_ui_update_control(ctx, id, rect, {}, .Listbox)

		if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
			if selected^ != idx {
				selected^ = idx
				result += {.CHANGE}
			}
		}
		if _ui_nav_confirm(ctx, id) {
			if selected^ != idx {
				selected^ = idx
				result += {.CHANGE}
			}
		}

		if _ui_nav_is_focused(ctx, id) {
			_ui_draw_focus_ring(ctx, rect)
		}
		if selected^ == idx {
			_ui_draw_rect(ctx, rect, ctx.style.roles[.SELECTION], ctx.style.corner_radius)
		}
		_ui_draw_control_text(ctx, item, rect, .ON_SURFACE)
	}

	return result
}

//==============================================================================
// DROPDOWN / COMBOBOX
//==============================================================================

// Maximum height of a dropdown popup in UI pixels. A longer list scrolls.
@(private)
_UI_DROPDOWN_MAX_HEIGHT :: 200

// Height of one dropdown item, including the style padding.
@(private)
_ui_dropdown_item_height :: proc(ctx: ^UI_Context) -> i32 {
	return ctx.style.size.y + ctx.style.padding * 2
}

// Sets the popup height from the item count and the space below the button,
// then scrolls the selected item into view. Called when the popup opens.
@(private)
_ui_dropdown_open :: proc(
	ctx: ^UI_Context,
	container: ^UI_Container,
	button_rect: UI_Rect,
	item_count: int,
	selected: int,
	item_height: i32,
) {
	content_height := i32(item_count) * item_height
	max_height := min(content_height + ctx.style.padding * 2, _UI_DROPDOWN_MAX_HEIGHT)
	if ctx.screen_size.y > 0 {
		space_below := ctx.screen_size.y - (button_rect.y + button_rect.h) - ctx.style.padding
		max_height = min(max_height, max(space_below, item_height))
	}
	container.rect = UI_Rect {
		x = button_rect.x,
		y = button_rect.y + button_rect.h,
		w = button_rect.w,
		h = max(max_height, item_height),
	}
	// The first frame has no measured content yet. Set it from the item count,
	// so the scrollbars keep the scroll offset chosen below.
	container.content_size.y = content_height + ctx.style.padding * 2

	view_height := max(container.rect.h - ctx.style.padding * 2, item_height)
	max_scroll := max(content_height - view_height, 0)
	scroll := clamp(container.scroll.y, 0, max_scroll)
	if selected >= 0 && selected < item_count {
		item_top := i32(selected) * item_height
		item_bottom := item_top + item_height
		if item_top < scroll {
			scroll = item_top
		}
		if item_bottom > scroll + view_height {
			scroll = item_bottom - view_height
		}
	}
	container.scroll.y = clamp(scroll, 0, max_scroll)
}

// Draws a button that shows `label` and the selected item. Opens a popup list and
// sets `selected` when an item is clicked. The popup name comes from `label`, so
// labels must be unique. The popup caps its height and scrolls a long list.
ui_dropdown :: proc(ctx: ^UI_Context, items: []string, selected: ^int, label: string) {
	ui_layout_row(ctx, {-1})

	display_text := items[selected^] if selected^ >= 0 && selected^ < len(items) else ""
	full_buf: [256]byte
	full_label := fmt.bprintf(full_buf[:], "%s: %s", label, display_text)

	popup_buf: [256]byte
	popup_name := fmt.bprintf(popup_buf[:], "dropdown_%s", label)

	popup_id := _ui_get_id(ctx, popup_name)
	item_height := _ui_dropdown_item_height(ctx)

	button_buf: [256]byte
	button_name := fmt.bprintf(button_buf[:], "dropdown_button_%s", label)
	button_id := _ui_get_id(ctx, button_name)
	if .SUBMIT in _ui_button_with_id(ctx, button_id, full_label, .NONE, {.ALIGN_CENTER}, .PRESS) {
		ui_open_popup(ctx, popup_name)
		if container := _ui_internal_get_container(ctx, popup_id, {}); container != nil {
			_ui_dropdown_open(ctx, container, ctx.last_rect, len(items), selected^, item_height)
			container.nav_return_id = button_id
		}
	}

	options := UI_Options{.POPUP, .NO_RESIZE, .NO_TITLE, .CLOSED}
	if _ui_begin_window(ctx, popup_name, UI_Rect{}, options) {
		for item, idx in items {
			ui_layout_row(ctx, {-1})
			if .SUBMIT in ui_button(ctx, item, trigger = .RELEASE) {
				selected^ = idx
				if container := _ui_internal_get_container(ctx, popup_id, {}); container != nil {
					container.open = false
				}
			}
		}
		_ui_end_window(ctx)
	}
}

//==============================================================================
// TAB BAR
//==============================================================================

// Draws `tabs` as buttons and sets `active` when a tab is clicked. Starts a
// full-width row for the content that follows. With no `widths`, the tabs share
// the row evenly. With `widths`, each entry sets one tab width and an entry of
// `0` or less sizes the tab to its label plus padding, so tabs can vary in
// width.
ui_tab_bar :: proc(ctx: ^UI_Context, tabs: []string, active: ^int, widths: []i32 = nil) {
	if len(tabs) == 0 {return}
	tab_count := min(len(tabs), int(UI_MAX_WIDTHS))
	resolved_widths: [UI_MAX_WIDTHS]i32
	if len(widths) > 0 {
		for i in 0 ..< tab_count {
			width := i < len(widths) ? widths[i] : 0
			if width <= 0 {
				width = ctx.text_width(ctx.font, tabs[i], ctx.font_size) + ctx.style.padding * 2
			}
			resolved_widths[i] = max(width, 1)
		}
	} else {
		layout := _ui_get_layout(ctx)
		available := layout.body.w - layout.indent
		total_spacing := ctx.style.spacing * i32(max(tab_count - 1, 0))
		tab_width := max((available - total_spacing) / i32(max(tab_count, 1)), 1)
		for i in 0 ..< tab_count {
			resolved_widths[i] = tab_width
		}
	}
	ui_layout_row(ctx, resolved_widths[:tab_count])

	for tab, idx in tabs {
		rect := _ui_layout_next(ctx)
		id := _ui_get_id(ctx, tab)
		_ui_update_control(ctx, id, rect, {}, .Tab)

		if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
			active^ = idx
		}
		if _ui_nav_confirm(ctx, id) {
			active^ = idx
		}

		if idx == active^ {
			_ui_draw_control_frame(ctx, id, rect, .ACCENT)
			_ui_draw_control_text(ctx, tab, rect, .ON_ACCENT, {.ALIGN_CENTER})
		} else {
			_ui_draw_control_frame(ctx, id, rect, .SURFACE)
			_ui_draw_control_text(ctx, tab, rect, .ON_SURFACE, {.ALIGN_CENTER})
		}
	}
	ui_layout_row(ctx, {-1})
}

//==============================================================================
// TOOLTIP
//==============================================================================

@(private)
_UI_TOOLTIP_EXTRA_WIDTH :: 4
@(private)
_UI_TOOLTIP_EXTRA_HEIGHT :: 2
@(private)
_UI_TOOLTIP_CURSOR_OFFSET :: 12

// Records a tooltip for the widget `hover_id`. The tooltip is drawn by
// `ui_end` above every window, so a later window cannot cover it.
ui_tooltip :: proc(ctx: ^UI_Context, text: string, hover_id: UI_Id) {
	if ctx.hover_id != hover_id {
		return
	}
	length := min(len(text), UI_TOOLTIP_SIZE)
	copy(ctx.tooltip_buffer[:length], text[:length])
	ctx.tooltip_length = length
	ctx.tooltip_active = true
}

@(private)
_ui_draw_tooltip :: proc(ctx: ^UI_Context) {
	if !ctx.tooltip_active || ctx.tooltip_length == 0 {
		return
	}
	text := string(ctx.tooltip_buffer[:ctx.tooltip_length])
	tooltip_width :=
		ctx.text_width(ctx.font, text, ctx.font_size) +
		ctx.style.padding * 2 +
		_UI_TOOLTIP_EXTRA_WIDTH
	tooltip_height :=
		ctx.text_height(ctx.font, ctx.font_size) + ctx.style.padding + _UI_TOOLTIP_EXTRA_HEIGHT
	tooltip_rect := UI_Rect {
		ctx.mouse_pos.x + _UI_TOOLTIP_CURSOR_OFFSET,
		ctx.mouse_pos.y + _UI_TOOLTIP_CURSOR_OFFSET,
		tooltip_width,
		tooltip_height,
	}
	_ui_draw_frame(ctx, tooltip_rect, .SURFACE, ctx.style.corner_radius)
	_ui_draw_control_text(ctx, text, tooltip_rect, .ON_SURFACE, {.ALIGN_CENTER})
}

//==============================================================================
// HEADER / TREENODE
//==============================================================================

@(private)
_ui_header_internal :: proc(
	ctx: ^UI_Context,
	label: string,
	is_treenode: bool,
	options := UI_Options{},
) -> UI_Result_Set {
	id := _ui_get_id(ctx, label)
	index, active := _ui_pool_get(ctx, ctx.treenode_pool[:], id)
	expanded := .EXPANDED in options ? !active : active
	ui_layout_row(ctx, {-1})
	rect := _ui_layout_next(ctx)
	_ui_update_control(ctx, id, rect, options, is_treenode ? .Treenode : .Header)
	toggle_requested := ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id
	if _ui_nav_confirm(ctx, id) {
		toggle_requested = true
	}
	if toggle_requested {
		active = !active
	}
	if index >= 0 {
		if active {
			_ui_pool_update(ctx, &ctx.treenode_pool[index])
		} else {
			ctx.treenode_pool[index] = {}
		}
	} else if active {
		_ui_pool_init(ctx, ctx.treenode_pool[:], id)
	}
	if is_treenode {
		if _ui_nav_is_focused(ctx, id) {
			_ui_draw_focus_ring(ctx, rect)
			ctx.draw_frame(ctx, rect, .ACCENT_FOCUS)
		} else if ctx.hover_id == id {
			ctx.draw_frame(ctx, rect, .ACCENT_HOVER)
		}
	} else {
		_ui_draw_control_frame(ctx, id, rect, .ACCENT)
	}
	_ui_draw_icon(
		ctx,
		expanded ? .EXPANDED : .COLLAPSED,
		UI_Rect{rect.x, rect.y, rect.h, rect.h},
		ctx.style.roles[.ON_SURFACE],
	)
	rect.x += rect.h - ctx.style.padding
	rect.w -= rect.h - ctx.style.padding
	_ui_draw_control_text(ctx, label, rect, .ON_SURFACE)
	return expanded ? {.ACTIVE} : {}
}

// Draws a collapsible header with an arrow icon. Returns `.ACTIVE` while it is
// expanded. A click toggles the open state, which is stored in the treenode pool.
// Uses the label as id.
ui_header :: proc(ctx: ^UI_Context, label: string, options := UI_Options{}) -> UI_Result_Set {
	return _ui_header_internal(ctx, label, false, options)
}

@(private)
_ui_begin_treenode :: proc(
	ctx: ^UI_Context,
	label: string,
	options := UI_Options{},
) -> UI_Result_Set {
	result := _ui_header_internal(ctx, label, true, options)
	if .ACTIVE in result {
		_ui_get_layout(ctx).indent += ctx.style.indent
		_ui_push(&ctx.id_stack, ctx.last_id)
	}
	return result
}

@(private)
_ui_end_treenode :: proc(ctx: ^UI_Context) {
	_ui_get_layout(ctx).indent -= ctx.style.indent
	_ui_pop_id(ctx)
}

@(private)
_ui_scoped_end_treenode :: proc(
	ctx: ^UI_Context,
	_: string,
	_: UI_Options,
	result_set: UI_Result_Set,
) {
	if result_set != nil {
		_ui_end_treenode(ctx)
	}
}

// Starts a treenode. While expanded it indents the content and pushes an id
// scope. Returns `.ACTIVE` while expanded. The deferred end call restores the
// indent and pops the id scope.
@(deferred_in_out = _ui_scoped_end_treenode)
ui_treenode :: proc(ctx: ^UI_Context, label: string, options := UI_Options{}) -> UI_Result_Set {
	return _ui_begin_treenode(ctx, label, options)
}
