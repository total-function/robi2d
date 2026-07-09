package engine

@(private)
_ui_font_size: f32 = 16

UI :: struct {
	ctx:  UI_Context,
	font: Text_Font,
}

ui_init :: proc(ui: ^UI, font: Text_Font = TEXT_FONT_DEFAULT, font_size: f32 = 16) {
	ui.font = font
	_ui_font_size = font_size

	_ui_init(&ui.ctx)
	ui.ctx.text_width = _ui_text_width
	ui.ctx.text_height = _ui_text_height
	ui.ctx.style.font = UI_Font(rawptr(uintptr(font)))
}

ui_begin :: proc(ui: ^UI, input_manager: ^Input_Manager) {
	ctx := &ui.ctx

	// Mouse position
	pos := mouse_get_position()
	_ui_input_mouse_move(ctx, i32(pos.x), i32(pos.y))

	if input_manager_is_layer_active(input_manager^, .UI) {
		// Mouse buttons
		if mouse_button_went_down(.Left)   { _ui_input_mouse_down(ctx, i32(pos.x), i32(pos.y), .LEFT) }
		if mouse_button_went_down(.Right)  { _ui_input_mouse_down(ctx, i32(pos.x), i32(pos.y), .RIGHT) }
		if mouse_button_went_down(.Middle) { _ui_input_mouse_down(ctx, i32(pos.x), i32(pos.y), .MIDDLE) }
		if mouse_button_went_up(.Left)     { _ui_input_mouse_up(ctx, i32(pos.x), i32(pos.y), .LEFT) }
		if mouse_button_went_up(.Right)    { _ui_input_mouse_up(ctx, i32(pos.x), i32(pos.y), .RIGHT) }
		if mouse_button_went_up(.Middle)   { _ui_input_mouse_up(ctx, i32(pos.x), i32(pos.y), .MIDDLE) }

		// Scroll
		scroll := mouse_get_wheel_delta()
		if scroll != 0 {
			_ui_input_scroll(ctx, 0, i32(scroll))
		}

		// Keyboard
		_ui_feed_key_input(ctx)
	}

	_ui_begin(ctx)

	if input_manager_is_layer_active(input_manager^, .UI) {
		if mouse_button_went_down(.Left) && ctx.hover_root != nil {
			input_manager_consume_peripheral_event(input_manager, .Mouse)
		}
		if _ui_has_focus(ctx) {
			input_manager_block_other_layers(input_manager, .UI)
		} else {
			input_manager_clear_layer_blocks(input_manager)
		}
	}
}

ui_end :: proc(ui: ^UI) {
	_ui_end(&ui.ctx)
}

ui_render :: proc(ui: ^UI) {
	cmd: ^UI_Command = nil
	for _ui_next_command(&ui.ctx, &cmd) {
		#partial switch v in cmd.variant {
		case ^UI_Command_Clip:
			screen_set_scissor_rect(_ui_rect_to_engine(v.rect))
		case ^UI_Command_Rect:
			shapes_draw_rectangle(_ui_rect_to_engine(v.rect), _ui_color_to_engine(v.color))
		case ^UI_Command_Text:
			font := Text_Font(uintptr(v.font))
			pos := Vec2{f32(v.pos.x), f32(v.pos.y)}
			text_draw(v.str, pos, _ui_font_size, _ui_color_to_engine(v.color), font)
		case ^UI_Command_Icon:
			_ui_render_icon(v.id, v.rect, _ui_color_to_engine(v.color))
		}
	}
	screen_set_scissor_rect(nil)
}

@(private)
_ui_text_width :: proc(font: UI_Font, str: string) -> i32 {
	engine_font := Text_Font(uintptr(font))
	m := text_measure(str, _ui_font_size, engine_font)
	return i32(m.x)
}

@(private)
_ui_text_height :: proc(font: UI_Font) -> i32 {
	engine_font := Text_Font(uintptr(font))
	m := text_measure(" ", _ui_font_size, engine_font)
	return i32(m.y)
}

@(private)
_ui_color_to_engine :: proc(c: UI_Color) -> Color {
	return Color{c.r, c.g, c.b, c.a}
}

@(private)
_ui_rect_to_engine :: proc(r: UI_Rect) -> Rect {
	return Rect{f32(r.x), f32(r.y), f32(r.w), f32(r.h)}
}

@(private)
_ui_render_icon :: proc(id: UI_Icon, rect: UI_Rect, color: Color) {
	w := f32(rect.w)
	h := f32(rect.h)
	x := f32(rect.x)
	y := f32(rect.y)
	pad := w * 0.2

	switch id {
	case .NONE:
		// No icon to draw
	case .CLOSE:
		shapes_draw_line({x + pad, y + pad}, {x + w - pad, y + h - pad}, 0.5, color)
		shapes_draw_line({x + w - pad, y + pad}, {x + pad, y + h - pad}, 0.5, color)
	case .CHECK:
		cx := x + w * 0.3
		cy := y + h * 0.5
		shapes_draw_line({cx, cy}, {cx + w * 0.2, cy + h * 0.3}, 0.5, color)
		shapes_draw_line({cx + w * 0.2, cy + h * 0.3}, {x + w - pad, y + pad}, 0.5, color)
	case .COLLAPSED:
		shapes_draw_line({x + pad, y + pad}, {x + w - pad, y + h * 0.5}, 0.5, color)
		shapes_draw_line({x + w - pad, y + h * 0.5}, {x + pad, y + h - pad}, 0.5, color)
	case .EXPANDED:
		shapes_draw_line({x + pad, y + pad}, {x + w * 0.5, y + h - pad}, 0.5, color)
		shapes_draw_line({x + w * 0.5, y + h - pad}, {x + w - pad, y + pad}, 0.5, color)
	case .RESIZE:
		for i in 0 ..< 3 {
			offset := f32(i) * (w * 0.15)
			shapes_draw_line(
				{x + w - pad - offset, y + h - pad},
				{x + w - pad, y + h - pad - offset},
				0.5,
				color,
			)
		}
	}
}

@(private)
_ui_feed_key_input :: proc(ctx: ^UI_Context) {
	key_mappings := [?]struct {
		engine_key: Keyboard_Key,
		ui_key:     UI_Key,
	} {
		{.Backspace,       .BACKSPACE},
		{.Delete,          .DELETE},
		{.Enter,           .RETURN},
		{.Left,            .LEFT},
		{.Right,           .RIGHT},
		{.Home,            .HOME},
		{.End,             .END},
		{.A,               .A},
		{.X,               .X},
		{.C,               .C},
		{.V,               .V},
		{.Left_Shift,      .SHIFT},
		{.Right_Shift,     .SHIFT},
		{.Left_Control,    .CTRL},
		{.Right_Control,   .CTRL},
		{.Left_Alt,        .ALT},
		{.Right_Alt,       .ALT},
	}

	for mapping in key_mappings {
		if keyboard_key_went_down(mapping.engine_key) {
			_ui_input_key_down(ctx, mapping.ui_key)
		}
		if keyboard_key_went_up(mapping.engine_key) {
			_ui_input_key_up(ctx, mapping.ui_key)
		}
	}

	events := event_get_events()
	for event in events {
		#partial switch e in event {
		case Event_Key_Went_Down:
			if char := _keyboard_key_to_char(e.key); char != "" {
				_ui_input_text(ctx, char)
			}
		}
	}
}

@(private)
_keyboard_key_to_char :: proc(key: Keyboard_Key) -> string {
	modifiers := keyboard_get_held_modifiers()
	shift := .Shift in modifiers

	#partial switch key {
	case .Space:
		return " "
	case .A ..= .Z:
		if shift {
			return string([]u8{u8(u32(key))})
		}
		return string([]u8{u8(u32(key) + 32)})
	case .N0 ..= .N9:
		if shift {
			shifted := ")!@#$%^&*("
			idx := int(u32(key) - u32(Keyboard_Key.N0))
			return string([]u8{shifted[idx]})
		}
		return string([]u8{u8(u32(key))})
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
