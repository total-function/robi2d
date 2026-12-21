package engine

import "core:sort"
import "core:strings"
import textedit "core:text/edit"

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

// Default dark color palette.
DARK_THEME := UI_Style {
	size = {68, 10},
	padding = 5,
	spacing = 4,
	indent = 24,
	title_height = 24,
	footer_height = 20,
	scrollbar_size = 12,
	thumb_size = 8,
	border_width = 1,
	corner_radius = 4,
	shadow_offset = 0,
	shadow_color = .SHADOW,
	text_shadow_offset = 0,
	text_shadow_color = .SHADOW,
	roles = {
		.ACCENT = {75, 75, 75, 255},
		.ACCENT_HOVER = {95, 95, 95, 255},
		.ACCENT_FOCUS = {115, 115, 115, 255},
		.ACCENT_ACTIVE = {65, 65, 65, 255},
		.SURFACE = {50, 50, 50, 255},
		.SURFACE_HOVER = {55, 55, 55, 255},
		.SURFACE_FOCUS = {60, 60, 60, 255},
		.SURFACE_ACTIVE = {40, 40, 40, 255},
		.SURFACE_TITLE = {25, 25, 25, 255},
		.SURFACE_TITLE_HOVER = {40, 40, 40, 255},
		.SURFACE_TITLE_ACTIVE = {35, 35, 35, 255},
		.SCROLL_TRACK = {43, 43, 43, 255},
		.SCROLL_THUMB = {30, 30, 30, 255},
		.BACKGROUND = {20, 20, 20, 255},
		.ERROR = {200, 50, 50, 255},
		.OUTLINE = {25, 25, 25, 255},
		.SELECTION = {90, 90, 90, 255},
		.ON_ACCENT = {230, 230, 230, 255},
		.ON_SURFACE = {230, 230, 230, 255},
		.ON_SURFACE_TITLE = {240, 240, 240, 255},
		.ON_BACKGROUND = {200, 200, 200, 255},
		.ON_ERROR = {255, 255, 255, 255},
		.SHADOW = {0, 0, 0, 100},
		.FOCUS_RING = {245, 190, 70, 255},
	},
}

// Light color palette with a blue accent.
LIGHT_THEME := UI_Style {
	size = {68, 10},
	padding = 5,
	spacing = 4,
	indent = 24,
	title_height = 24,
	footer_height = 20,
	scrollbar_size = 12,
	thumb_size = 8,
	border_width = 1,
	corner_radius = 4,
	shadow_offset = 0,
	shadow_color = .SHADOW,
	text_shadow_offset = 0,
	text_shadow_color = .SHADOW,
	roles = {
		.ACCENT = {50, 120, 220, 255},
		.ACCENT_HOVER = {70, 140, 240, 255},
		.ACCENT_FOCUS = {90, 160, 255, 255},
		.ACCENT_ACTIVE = {40, 100, 200, 255},
		.SURFACE = {240, 240, 240, 255},
		.SURFACE_HOVER = {230, 230, 230, 255},
		.SURFACE_FOCUS = {220, 220, 220, 255},
		.SURFACE_ACTIVE = {200, 200, 200, 255},
		.SURFACE_TITLE = {220, 220, 220, 255},
		.SURFACE_TITLE_HOVER = {210, 210, 210, 255},
		.SURFACE_TITLE_ACTIVE = {200, 200, 200, 255},
		.SCROLL_TRACK = {215, 215, 215, 255},
		.SCROLL_THUMB = {190, 190, 190, 255},
		.BACKGROUND = {255, 255, 255, 255},
		.ERROR = {220, 50, 50, 255},
		.OUTLINE = {180, 180, 180, 255},
		.SELECTION = {180, 200, 230, 255},
		.ON_ACCENT = {255, 255, 255, 255},
		.ON_SURFACE = {30, 30, 30, 255},
		.ON_SURFACE_TITLE = {20, 20, 20, 255},
		.ON_BACKGROUND = {60, 60, 60, 255},
		.ON_ERROR = {255, 255, 255, 255},
		.SHADOW = {0, 0, 0, 80},
		.FOCUS_RING = {230, 120, 20, 255},
	},
}

// Top-level UI handle. Holds the context and the font used for text.
UI :: struct {
	ctx:  UI_Context,
	font: Text_Font,
}

// Input snapshot passed to `_ui_begin`.
UI_Input_State :: struct {
	// Logical position of the pointer in the drawing area.
	mouse_position: Vec2,
	// Held modifiers, used for the key-to-char fallback.
	modifiers:      bit_set[Keyboard_Modifier],
	// Logical size of the drawing area, used to place toasts.
	screen_size:    Vec2,
	// Seconds since engine start, used by animated widgets such as the spinner.
	time:           f64,
}

// Initializes the context, sets the font, and installs the text callbacks.
// ui_init initializes a caller-owned UI. Use ui_new when you want the engine
// to allocate the UI.
ui_init :: proc(
	ui: ^UI,
	font: Text_Font = TEXT_FONT_DEFAULT,
	font_size: f32 = _UI_FONT_SIZE_DEFAULT,
	allocator := context.allocator,
) {
	ui.font = font

	_ui_init(&ui.ctx, allocator)
	ui.ctx.text_width = _ui_text_width
	ui.ctx.text_height = _ui_text_height
	ui.ctx.font = UI_Font(uintptr(font))
	ui.ctx.font_size = font_size
}

// ui_new allocates and initializes a UI. Free it with ui_free.
ui_new :: proc(
	font: Text_Font = TEXT_FONT_DEFAULT,
	font_size: f32 = _UI_FONT_SIZE_DEFAULT,
	allocator := context.allocator,
) -> ^UI {
	ui := new(UI, allocator)
	ui_init(ui, font, font_size, allocator)
	return ui
}

// ui_free destroys a UI from ui_new and frees the allocation.
ui_free :: proc(ui: ^UI, allocator := context.allocator) {
	ui_destroy(ui)
	free(ui, allocator)
}

// Frees the toasts and the text input builder. Call it before the app exits.
ui_destroy :: proc(ui: ^UI) {
	ctx := &ui.ctx

	for &toast in ctx.toasts {
		delete(toast.text)
	}
	delete(ctx.toasts)

	textedit.destroy(&ctx.textbox_state)
	strings.builder_destroy(&ctx.text_input)
}

@(private)
_ui_init :: proc(ctx: ^UI_Context, allocator := context.allocator) {
	ctx^ = {}
	ctx.draw_frame = _ui_default_draw_frame
	ctx.style = DARK_THEME
	ctx.text_input = strings.builder_from_bytes(ctx._text_store[:])
	textedit.init(&ctx.textbox_state, allocator, allocator)
	ctx._clipboard_platform_ok = true
	ctx.textbox_state.set_clipboard = _ui_clipboard_set
	ctx.textbox_state.get_clipboard = _ui_clipboard_get
	ctx.textbox_state.clipboard_user_data = rawptr(ctx)
}

// ui_screen_size returns the logical drawing area in UI pixels. Use it with
// `ui_anchor_rect` to place a panel that follows a window resize.
ui_screen_size :: proc() -> UI_Vec2 {
	size := screen_get_size()
	return {i32(size.x), i32(size.y)}
}

// Starts a frame. Reads UI layer input and resets per-frame state: the command
// list, the dropped count, the inspector, the root list, and the scroll target.
// Sets `hover_root` from the previous frame and increases the frame counter.
ui_begin :: proc(ui: ^UI, input_manager: ^Input_Manager) {
	_ui_begin(
		ui,
		input_manager,
		UI_Input_State {
			mouse_position = mouse_get_position(),
			modifiers = keyboard_get_held_modifiers(),
			screen_size = screen_get_size(),
			time = engine_get_time(),
		},
	)
}

@(private)
_ui_begin :: proc(ui: ^UI, input_manager: ^Input_Manager, input_state: UI_Input_State) {
	ctx := &ui.ctx

	mouse_position := input_state.mouse_position
	_ui_input_mouse_move(ctx, i32(mouse_position.x), i32(mouse_position.y))
	ctx.screen_size = UI_Vec2{i32(input_state.screen_size.x), i32(input_state.screen_size.y)}
	nav_dt := f32(input_state.time - ctx.time)
	if nav_dt < 0 {
		nav_dt = 0
	}
	ctx.time = input_state.time
	_ui_nav_begin_frame(ctx)

	mouse_took_over := false
	window_unfocused := false
	nav_used_input := false
	for event in input_manager.events {
		if _, is_unfocused := event.(Event_Window_Unfocused); is_unfocused {
			window_unfocused = true
			break
		}
	}

	if input_is_layer_active(input_manager^, .UI) {
		// Typed runes carry the active keyboard layout, so use them when the
		// backend sends any. The key-code fallback keeps backends without
		// typed runes working.
		has_typed_runes := false
		for event in input_manager.events {
			if _, is_typed_rune := event.(Event_Text_Input); is_typed_rune {
				has_typed_runes = true
				break
			}
		}

		// Do not turn a shortcut into text. Ctrl and Cmd are shortcuts on every
		// platform. Alt is allowed because AltGr sends Ctrl+Alt on some layouts.
		shortcut_held :=
			(.Control in input_state.modifiers || .Super in input_state.modifiers) &&
			.Alt not_in input_state.modifiers
		text_input_allowed := !shortcut_held

		for event in input_manager.events {
			#partial switch event_variant in event {
			case Event_Mouse_Button_Went_Down:
				mouse_took_over = true
				if btn, ok := _ui_mouse_button_to_ui(event_variant.button).?; ok {
					_ui_input_mouse_down(ctx, i32(mouse_position.x), i32(mouse_position.y), btn)
				}
			case Event_Mouse_Button_Went_Up:
				if btn, ok := _ui_mouse_button_to_ui(event_variant.button).?; ok {
					_ui_input_mouse_up(ctx, i32(mouse_position.x), i32(mouse_position.y), btn)
				}
			case Event_Mouse_Wheel:
				_ui_input_scroll(ctx, 0, event_variant.delta * UI_WHEEL_SCROLL)
			case Event_Mouse_Wheel_Horizontal:
				_ui_input_scroll(ctx, event_variant.delta * UI_WHEEL_SCROLL, 0)
			case Event_Window_Unfocused:
				window_unfocused = true
			case Event_Mouse_Move:
				mouse_took_over = true
				_ui_input_mouse_move(
					ctx,
					i32(event_variant.position.x),
					i32(event_variant.position.y),
				)
			case Event_Text_Input:
				if text_input_allowed {
					_ui_input_rune(ctx, event_variant.typed)
				}
			case Event_Key_Went_Down:
				if key, ok := _ui_keyboard_to_ui_key(event_variant.key).?; ok {
					_ui_input_key_down(ctx, key)
				}
				if !has_typed_runes && text_input_allowed {
					if char := _ui_keyboard_key_to_char(
						event_variant.key,
						.Shift in input_state.modifiers,
					); char != "" {
						_ui_input_text(ctx, char)
					}
				}
			case Event_Key_Went_Up:
				if key, ok := _ui_keyboard_to_ui_key(event_variant.key).?; ok {
					_ui_input_key_up(ctx, key)
				}
			}
		}

		shift_held := .SHIFT in ctx.key_down_bits || .Shift in input_state.modifiers
		nav_used_input = _ui_nav_process_input(
			ctx,
			input_manager,
			_UI_Nav_Input_Options {
				delta_time = nav_dt,
				shift_held = shift_held,
				mouse_took_over = mouse_took_over,
				window_unfocused = window_unfocused,
			},
		)
	}

	if window_unfocused {
		// karl2d clears its held state without sending key-up or button-up
		// events, so clear the UI bits here even when the UI layer is blocked.
		ctx.key_down_bits = {}
		ctx.key_pressed_bits = {}
		ctx.mouse_down_bits = {}
		ctx.mouse_pressed_bits = {}
		ctx.mouse_released_bits = {}
		ctx.hover_id = 0
		_ui_set_focus(ctx, 0)
		ui_nav_clear(ctx)
		ctx.nav_back_pressed = false
		ctx.nav_back_handled = false
		ctx.nav_edit_cancelled = false
	}

	assert(ctx.text_width != nil, "ctx.text_width is not set")
	assert(ctx.text_height != nil, "ctx.text_height is not set")

	ctx.command_list.idx = 0
	ctx.dropped_commands = 0
	ctx.dropped_containers = 0
	ctx.dropped_nav_items = 0
	ctx.overflow_container = {}
	ctx.inspect_id = 0
	ctx.inspect_kind = .Unknown
	ctx.inspect_rect = {}
	ctx.inspect_role = .SURFACE
	ctx.root_list.idx = 0
	ctx.scroll_target = nil
	ctx.next_modal_active = false
	ctx.next_modal_rect = {}
	ctx.hover_root = ctx.next_hover_root
	ctx.next_hover_root = nil
	ctx.tooltip_active = false
	ctx.tooltip_length = 0

	ctx.mouse_delta.x = ctx.mouse_pos.x - ctx.last_mouse_pos.x
	ctx.mouse_delta.y = ctx.mouse_pos.y - ctx.last_mouse_pos.y
	ctx.frame += 1

	if input_is_layer_active(input_manager^, .UI) {
		if _ui_is_hovered(ctx) {
			input_consume_peripheral_event(input_manager, .Mouse)
		}
		if _ui_has_focus(ctx) ||
		   ui_nav_is_active(ctx) ||
		   _ui_is_text_editing(ctx) ||
		   ctx.nav_back_pressed {
			input_block_layers(input_manager, {.Gameplay})
		} else {
			input_unblock_layers(input_manager, {.Gameplay})
		}
		if _ui_has_focus(ctx) ||
		   _ui_is_text_editing(ctx) ||
		   ctx.nav_back_pressed ||
		   nav_used_input {
			input_consume_peripheral_event(input_manager, .Keyboard)
			input_consume_peripheral_event(input_manager, .Gamepad)
		}
	}
}

// Ends a frame. Applies scroll, clears focus when no widget claimed it, sorts
// root containers by z index, links command jumps, draws any toasts, and resets
// the per-frame input bits.
ui_end :: proc(ui: ^UI) {
	_ui_end(&ui.ctx)
}

@(private)
_ui_end :: proc(ctx: ^UI_Context) {
	assert(ctx.container_stack.idx == 0, "_ui_end: container stack must be empty")
	assert(ctx.clip_stack.idx == 0, "_ui_end: clip stack must be empty")
	assert(ctx.id_stack.idx == 0, "_ui_end: id stack must be empty")
	assert(ctx.layout_stack.idx == 0, "_ui_end: layout stack must be empty")
	assert(ctx.groupbox_stack.idx == 0, "_ui_end: groupbox stack must be empty")
	assert(ctx.font_stack.idx == 0, "_ui_end: font stack must be empty")
	assert(ctx.disabled_depth == 0, "_ui_end: disabled depth must be zero")
	ctx.disabled_depth = 0

	if ctx.scroll_target != nil {
		ctx.scroll_target.scroll.x += ctx.scroll_delta.x
		ctx.scroll_target.scroll.y += ctx.scroll_delta.y
	}

	if !ctx.updated_focus {
		ctx.focus_id = 0
	}
	ctx.updated_focus = false

	// A modal drawn this frame owns the input on the next frame, including the
	// frames before it is drawn again.
	previous_modal_active := ctx.modal_active
	previous_modal_container := ctx.modal_container
	ctx.modal_active = ctx.next_modal_active
	ctx.modal_rect = ctx.next_modal_rect
	if !ctx.modal_active {
		ctx.modal_container = nil
	}
	if previous_modal_active && !ctx.modal_active && previous_modal_container != nil {
		restore_id := previous_modal_container.nav_return_id
		previous_modal_container.nav_return_id = 0
		if restore_id != 0 {
			ctx.nav_id = restore_id
			ctx.nav_claimed = true
			ctx.nav_focused_index = -1
		}
	}
	modal_closed_this_frame := previous_modal_active && !ctx.modal_active
	_ui_nav_end_frame(ctx, modal_closed_this_frame)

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

	container_count := ctx.root_list.idx
	sort.quick_sort_proc(
		ctx.root_list.items[:container_count],
		proc(left, right: ^UI_Container) -> int {
			return int(left.zindex) - int(right.zindex)
		},
	)

	for index: i32 = 0; index < container_count; index += 1 {
		container := ctx.root_list.items[index]
		if index == 0 {
			jump_command := (^UI_Command_Jump)(&ctx.command_list.items[0])
			jump_command.dst = uintptr(container.head) + size_of(UI_Command_Jump)
		} else {
			previous := ctx.root_list.items[index - 1]
			previous.tail.variant.(^UI_Command_Jump).dst =
				uintptr(container.head) + size_of(UI_Command_Jump)
		}
		if index == container_count - 1 {
			container.tail.variant.(^UI_Command_Jump).dst = uintptr(
				&ctx.command_list.items[ctx.command_list.idx],
			)
		}
	}

	overlay_start: i32 = -1
	if len(ctx.toasts) > 0 {
		overlay_start = ctx.command_list.idx
		_ui_push(&ctx.clip_stack, _ui_unclipped_rect)
		_ui_draw_toasts(ctx)
		_ui_pop(&ctx.clip_stack)
	}
	if ctx.tooltip_active {
		if overlay_start < 0 {
			overlay_start = ctx.command_list.idx
		}
		_ui_push(&ctx.clip_stack, _ui_unclipped_rect)
		_ui_draw_tooltip(ctx)
		_ui_pop(&ctx.clip_stack)
	}
	if container_count > 0 && overlay_start >= 0 {
		last := ctx.root_list.items[container_count - 1]
		last.tail.variant.(^UI_Command_Jump).dst = uintptr(&ctx.command_list.items[overlay_start])
	}

	ctx.last_dropped_commands = ctx.dropped_commands
	ctx.last_dropped_containers = ctx.dropped_containers
	ctx.last_dropped_nav_items = ctx.dropped_nav_items
}

// Replaces the style used by the context.
ui_set_theme :: proc(ui: ^UI, theme: UI_Style) {
	ui.ctx.style = theme
}

// Saves the current font and size, then uses `font` at `size` pixels for the
// widgets that follow. Call `ui_pop_font` to restore the saved state. Every
// push must have a matching pop before the frame ends.
ui_push_font :: proc(ctx: ^UI_Context, font: UI_Font, size: f32) {
	_ui_push(&ctx.font_stack, UI_Font_State{ctx.font, ctx.font_size})
	ctx.font = font
	ctx.font_size = size
}

// Restores the font and size saved by the last `ui_push_font`. Asserts that a
// font state is open.
ui_pop_font :: proc(ctx: ^UI_Context) {
	assert(ctx.font_stack.idx > 0, "ui_pop_font without ui_push_font")
	state := ctx.font_stack.items[ctx.font_stack.idx - 1]
	_ui_pop(&ctx.font_stack)
	ctx.font = state.font
	ctx.font_size = state.size
}

// Connects copy and paste in text fields to a platform clipboard. Call it after
// `ui_init`. The UI always keeps an in-process copy, so copy and paste still
// work when the platform clipboard is missing or rejects a write. Pass nil
// callbacks to use only the in-process copy.
ui_set_clipboard :: proc(
	ui: ^UI,
	set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil,
	get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil,
	clipboard_user_data: rawptr = nil,
) {
	ui.ctx._clipboard_set = set_clipboard
	ui.ctx._clipboard_get = get_clipboard
	ui.ctx._clipboard_user_data = clipboard_user_data
	ui.ctx._clipboard_platform_ok = true
}

@(private)
_ui_clipboard_set :: proc(user_data: rawptr, text: string) -> bool {
	ctx := (^UI_Context)(user_data)
	length := min(len(text), len(ctx._clipboard_buffer))
	copy(ctx._clipboard_buffer[:length], text[:length])
	ctx._clipboard_length = length

	ctx._clipboard_platform_ok = false
	if ctx._clipboard_set != nil {
		ctx._clipboard_platform_ok = ctx._clipboard_set(ctx._clipboard_user_data, text)

		// Some backends accept a write and keep the old value. Read it back once
		// so paste does not return stale text.
		if ctx._clipboard_platform_ok && ctx._clipboard_get != nil {
			readback, read_ok := ctx._clipboard_get(ctx._clipboard_user_data)
			if !read_ok || readback != text {
				ctx._clipboard_platform_ok = false
			}
		}
	}
	return true
}

@(private)
_ui_clipboard_get :: proc(user_data: rawptr) -> (text: string, ok: bool) {
	ctx := (^UI_Context)(user_data)

	if ctx._clipboard_platform_ok && ctx._clipboard_get != nil {
		platform_text, platform_ok := ctx._clipboard_get(ctx._clipboard_user_data)
		if platform_ok && len(platform_text) > 0 {
			return platform_text, true
		}
	}
	if ctx._clipboard_length > 0 {
		return string(ctx._clipboard_buffer[:ctx._clipboard_length]), true
	}
	if !ctx._clipboard_platform_ok && ctx._clipboard_get != nil {
		platform_text, platform_ok := ctx._clipboard_get(ctx._clipboard_user_data)
		if platform_ok && len(platform_text) > 0 {
			return platform_text, true
		}
	}
	return "", false
}

// Draws the frame command list through the engine renderer in logical pixels.
// Resets the scissor rect when it finishes.
ui_render :: proc(ui: ^UI) {
	command: ^UI_Command = nil
	for _ui_next_command(&ui.ctx, &command) {
		#partial switch command_variant in command.variant {
		case ^UI_Command_Clip:
			screen_set_scissor_rect(_ui_rect_to_engine(command_variant.rect))
		case ^UI_Command_Rect:
			rect := _ui_rect_to_engine(command_variant.rect)
			color := _ui_color_to_engine(command_variant.color)
			if command_variant.corner_radius > 0 {
				shapes_draw_rounded_rect(rect, f32(command_variant.corner_radius), color)
			} else {
				shapes_draw_rectangle(rect, color)
			}
		case ^UI_Command_Text:
			font := Text_Font(uintptr(command_variant.font))
			pos := Vec2{f32(command_variant.pos.x), f32(command_variant.pos.y)}
			text_draw(
				command_variant.str,
				pos,
				command_variant.size,
				_ui_color_to_engine(command_variant.color),
				font,
			)
		case ^UI_Command_Icon:
			_ui_render_icon(
				command_variant.id,
				_ui_rect_to_engine(command_variant.rect),
				_ui_color_to_engine(command_variant.color),
			)
		case ^UI_Command_Arc:
			shapes_draw_arc(
				Vec2{f32(command_variant.center.x), f32(command_variant.center.y)},
				f32(command_variant.radius),
				command_variant.start_angle,
				command_variant.end_angle,
				f32(command_variant.thickness),
				_ui_color_to_engine(command_variant.color),
				24,
			)
		case ^UI_Command_Image:
			texture_draw_fit(
				command_variant.texture,
				command_variant.source,
				_ui_rect_to_engine(command_variant.rect),
				{},
				0,
				_ui_color_to_engine(command_variant.tint),
			)
		}
	}
	screen_set_scissor_rect(nil)
}

@(private)
_ui_text_width :: proc(font: UI_Font, str: string, size: f32) -> i32 {
	engine_font := Text_Font(uintptr(font))
	measurement := text_measure(str, size, engine_font)
	return i32(measurement.x)
}

@(private)
_ui_text_height :: proc(font: UI_Font, size: f32) -> i32 {
	engine_font := Text_Font(uintptr(font))
	measurement := text_measure(" ", size, engine_font)
	return i32(measurement.y)
}

@(private)
_ui_color_to_engine :: proc(color: UI_Color) -> Color {
	return Color{color.r, color.g, color.b, color.a}
}

@(private)
_ui_rect_to_engine :: proc(rect: UI_Rect) -> Rect {
	return Rect{f32(rect.x), f32(rect.y), f32(rect.w), f32(rect.h)}
}

@(private)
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
_ui_render_icon :: proc(id: UI_Icon, rect: Rect, color: Color) {
	thickness := f32(_UI_ICON_LINE_THICKNESS)
	line_points, line_count := _ui_icon_lines(id, rect)
	for index in 0 ..< line_count {
		shapes_draw_line(line_points[index * 2], line_points[index * 2 + 1], thickness, color)
	}
}

@(private)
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
	case .Up:
		return .UP
	case .Down:
		return .DOWN
	case .Tab:
		return .TAB
	case .Escape:
		return .ESCAPE
	case .Space:
		return .SPACE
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
	case .Left_Super, .Right_Super:
		return .SUPER
	}
	return nil
}

@(private)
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

@(private)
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
