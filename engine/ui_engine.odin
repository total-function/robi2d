package engine

@(private)
_UI_FONT_SIZE_DEFAULT :: 16
@(private)
_UI_ICON_PAD_RATIO :: 0.2
@(private)
_UI_ICON_LINE_THICKNESS :: 0.5
@(private)
_UI_ICON_HALF :: 0.5
@(private)
_UI_ICON_CHECK_START_RATIO :: 0.3
@(private)
_UI_ICON_CHECK_KINK_WIDTH_RATIO :: 0.2
@(private)
_UI_ICON_CHECK_KINK_HEIGHT_RATIO :: 0.3
@(private)
_UI_ICON_RESIZE_LINE_COUNT :: 3
@(private)
_UI_ICON_RESIZE_STEP_RATIO :: 0.15

@(private)
_ui_font_size: f32 = _UI_FONT_SIZE_DEFAULT

UI :: struct {
	ctx:  UI_Context,
	font: Text_Font,
}

ui_init :: proc(
	ui: ^UI,
	font: Text_Font = TEXT_FONT_DEFAULT,
	font_size: f32 = _UI_FONT_SIZE_DEFAULT,
) {
	ui.font = font
	_ui_font_size = font_size

	_ui_init(&ui.ctx)
	ui.ctx.text_width = _ui_text_width
	ui.ctx.text_height = _ui_text_height
	ui.ctx.font = UI_Font(rawptr(uintptr(font)))
}

ui_begin :: proc(ui: ^UI, input_manager: ^Input_Manager) {
	ctx := &ui.ctx

	// Mouse positions arrive in physical pixels; the UI operates in logical pixels.
	mouse_position := mouse_get_position()
	_ui_input_mouse_move(ctx, i32(mouse_position.x), i32(mouse_position.y))

	if input_manager_is_layer_active(input_manager^, .UI) {
		for event in input_manager.events {
			#partial switch event_variant in event {
			case Event_Mouse_Button_Went_Down:
				if btn, ok := _ui_mouse_button_to_ui(event_variant.button).?; ok {
					_ui_input_mouse_down(ctx, i32(mouse_position.x), i32(mouse_position.y), btn)
				}
			case Event_Mouse_Button_Went_Up:
				if btn, ok := _ui_mouse_button_to_ui(event_variant.button).?; ok {
					_ui_input_mouse_up(ctx, i32(mouse_position.x), i32(mouse_position.y), btn)
				}
			case Event_Mouse_Wheel:
				_ui_input_scroll(ctx, 0, i32(event_variant.delta))
			case Event_Mouse_Move:
				move_position := mouse_position_to_logical(event_variant.position)
				_ui_input_mouse_move(ctx, i32(move_position.x), i32(move_position.y))
			case Event_Key_Went_Down:
				if key, ok := _ui_keyboard_to_ui_key(event_variant.key).?; ok {
					_ui_input_key_down(ctx, key)
				}
				modifiers := keyboard_get_held_modifiers()
				if char := _ui_keyboard_key_to_char(event_variant.key, .Shift in modifiers);
				   char != "" {
					_ui_input_text(ctx, char)
				}
			case Event_Key_Went_Up:
				if key, ok := _ui_keyboard_to_ui_key(event_variant.key).?; ok {
					_ui_input_key_up(ctx, key)
				}
			}
		}
	}

	_ui_begin(ctx)

	if input_manager_is_layer_active(input_manager^, .UI) {
		if _ui_is_hovered(ctx) {
			input_manager_consume_peripheral_event(input_manager, .Mouse)
		}
		if _ui_has_focus(ctx) {
			input_manager_block_layers(input_manager, {.Gameplay})
			input_manager_consume_peripheral_event(input_manager, .Keyboard)
		} else {
			input_manager_unblock_layers(input_manager, {.Gameplay})
		}
	}
}

ui_end :: proc(ui: ^UI) {
	_ui_end(&ui.ctx)
}

ui_set_theme :: proc(ui: ^UI, theme: UI_Style) {
	ui.ctx.style = theme
}

ui_render :: proc(ui: ^UI) {
	scale := window_get_scale()
	command: ^UI_Command = nil
	for _ui_next_command(&ui.ctx, &command) {
		#partial switch command_variant in command.variant {
		case ^UI_Command_Clip:
			screen_set_scissor_rect(_ui_rect_to_engine(command_variant.rect, scale))
		case ^UI_Command_Rect:
			shapes_draw_rectangle(
				_ui_rect_to_engine(command_variant.rect, scale),
				_ui_color_to_engine(command_variant.color),
			)
		case ^UI_Command_Text:
			font := Text_Font(uintptr(command_variant.font))
			pos := Vec2{f32(command_variant.pos.x) * scale, f32(command_variant.pos.y) * scale}
			text_draw(
				command_variant.str,
				pos,
				_ui_font_size * scale,
				_ui_color_to_engine(command_variant.color),
				font,
			)
		case ^UI_Command_Icon:
			_ui_render_icon(
				command_variant.id,
				_ui_rect_to_engine(command_variant.rect, scale),
				_ui_color_to_engine(command_variant.color),
				scale,
			)
		case ^UI_Command_Image:
			texture_draw_fit(
				command_variant.texture,
				command_variant.source,
				_ui_rect_to_engine(command_variant.rect, scale),
				{},
				0,
				_ui_color_to_engine(command_variant.tint),
			)
		}
	}
	screen_set_scissor_rect(nil)
}

@(private)
_ui_text_width :: proc(font: UI_Font, str: string) -> i32 {
	engine_font := Text_Font(uintptr(font))
	measurement := text_measure(str, _ui_font_size, engine_font)
	return i32(measurement.x)
}

@(private)
_ui_text_height :: proc(font: UI_Font) -> i32 {
	engine_font := Text_Font(uintptr(font))
	measurement := text_measure(" ", _ui_font_size, engine_font)
	return i32(measurement.y)
}

_ui_color_to_engine :: proc(color: UI_Color) -> Color {
	return Color{color.r, color.g, color.b, color.a}
}

_ui_rect_to_engine :: proc(rect: UI_Rect, scale: f32) -> Rect {
	return Rect{f32(rect.x) * scale, f32(rect.y) * scale, f32(rect.w) * scale, f32(rect.h) * scale}
}

_ui_icon_lines :: proc(id: UI_Icon, rect: Rect) -> (line_points: [8]Vec2, line_count: int) {
	w := rect.w
	h := rect.h
	x := rect.x
	y := rect.y
	pad := w * _UI_ICON_PAD_RATIO

	switch id {
	case .NONE:
	// No icon to draw
	case .CLOSE:
		line_points[0] = {x + pad, y + pad}
		line_points[1] = {x + w - pad, y + h - pad}
		line_points[2] = {x + w - pad, y + pad}
		line_points[3] = {x + pad, y + h - pad}
		line_count = 2
	case .CHECK:
		center_x := x + w * _UI_ICON_CHECK_START_RATIO
		center_y := y + h * _UI_ICON_HALF
		line_points[0] = {center_x, center_y}
		line_points[1] = {
			center_x + w * _UI_ICON_CHECK_KINK_WIDTH_RATIO,
			center_y + h * _UI_ICON_CHECK_KINK_HEIGHT_RATIO,
		}
		line_points[2] = line_points[1]
		line_points[3] = {x + w - pad, y + pad}
		line_count = 2
	case .COLLAPSED:
		line_points[0] = {x + pad, y + pad}
		line_points[1] = {x + w - pad, y + h * _UI_ICON_HALF}
		line_points[2] = {x + w - pad, y + h * _UI_ICON_HALF}
		line_points[3] = {x + pad, y + h - pad}
		line_count = 2
	case .EXPANDED:
		line_points[0] = {x + pad, y + pad}
		line_points[1] = {x + w * _UI_ICON_HALF, y + h - pad}
		line_points[2] = {x + w * _UI_ICON_HALF, y + h - pad}
		line_points[3] = {x + w - pad, y + pad}
		line_count = 2
	case .RESIZE:
		for line_index in 0 ..< _UI_ICON_RESIZE_LINE_COUNT {
			offset := f32(line_index) * (w * _UI_ICON_RESIZE_STEP_RATIO)
			line_points[line_index * 2] = {x + w - pad - offset, y + h - pad}
			line_points[line_index * 2 + 1] = {x + w - pad, y + h - pad - offset}
		}
		line_count = _UI_ICON_RESIZE_LINE_COUNT
	}
	return line_points, line_count
}

@(private)
_ui_render_icon :: proc(id: UI_Icon, rect: Rect, color: Color, scale: f32) {
	thickness := _UI_ICON_LINE_THICKNESS * scale
	line_points, line_count := _ui_icon_lines(id, rect)
	for index in 0 ..< line_count {
		shapes_draw_line(line_points[index * 2], line_points[index * 2 + 1], thickness, color)
	}
}

_ui_keyboard_to_ui_key :: proc(key: Keyboard_Key) -> Maybe(UI_Key) {
	#partial switch key {
	case .Backspace:
		return .BACKSPACE
	case .Delete:
		return .DELETE
	case .Enter:
		return .RETURN
	case .Left:
		return .LEFT
	case .Right:
		return .RIGHT
	case .Home:
		return .HOME
	case .End:
		return .END
	case .A:
		return .A
	case .X:
		return .X
	case .C:
		return .C
	case .V:
		return .V
	case .Left_Shift, .Right_Shift:
		return .SHIFT
	case .Left_Control, .Right_Control:
		return .CTRL
	case .Left_Alt, .Right_Alt:
		return .ALT
	}
	return nil
}

_ui_mouse_button_to_ui :: proc(button: Mouse_Button) -> Maybe(UI_Mouse) {
	#partial switch button {
	case .Left:
		return .LEFT
	case .Right:
		return .RIGHT
	case .Middle:
		return .MIDDLE
	}
	return nil
}

_ui_keyboard_key_to_char :: proc(key: Keyboard_Key, shift: bool) -> string {
	#partial switch key {
	case .Space:
		return " "
	case .A ..= .Z:
		idx := int(u32(key) - u32(Keyboard_Key.A))
		if shift {
			uppercase := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
			return uppercase[idx:idx + 1]
		}
		lowercase := "abcdefghijklmnopqrstuvwxyz"
		return lowercase[idx:idx + 1]
	case .N0 ..= .N9:
		index := int(u32(key) - u32(Keyboard_Key.N0))
		if shift {
			shifted_chars := ")!@#$%^&*("
			return shifted_chars[index:index + 1]
		}
		digits := "0123456789"
		return digits[index:index + 1]
	case .Apostrophe:
		return shift ? "\"" : "'"
	case .Comma:
		return shift ? "<" : ","
	case .Minus:
		return shift ? "_" : "-"
	case .Period:
		return shift ? ">" : "."
	case .Slash:
		return shift ? "?" : "/"
	case .Semicolon:
		return shift ? ":" : ";"
	case .Equal:
		return shift ? "+" : "="
	case .Left_Bracket:
		return shift ? "{" : "["
	case .Backslash:
		return shift ? "|" : "\\"
	case .Right_Bracket:
		return shift ? "}" : "]"
	case .Backtick:
		return shift ? "~" : "`"
	}
	return ""
}
