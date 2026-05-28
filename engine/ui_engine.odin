package engine

import clay "../vendor/clay"
import "base:runtime"
import "core:c"

UI_Engine_Font :: struct {
	fontId: u16,
	font:   Text_Font,
}

UI_Engine :: struct {
	min_memory_size: c.size_t,
	memory:          [^]u8,
	arena:           UI_Arena,
	fonts:           [dynamic]UI_Engine_Font,
}

UI_Engine_Text_Measure_Function :: proc "c" (
	text: UI_String_Slice,
	config: ^UI_Text_Element_Config,
	user_data: rawptr,
) -> UI_Dimensions

ui_engine_initialize :: proc(
	arena: UI_Arena,
	layout_dimensions: UI_Dimensions,
	error_handler: UI_Error_Handler,
) -> ^UI_Context {
	return clay.Initialize(arena, layout_dimensions, error_handler)
}

ui_engine_set_measure_text_function :: proc(
	text_measure_function: UI_Engine_Text_Measure_Function,
	user_data: rawptr,
) {
	clay.SetMeasureTextFunction(text_measure_function, user_data)
}

ui_engine_create_arena_with_capacity_and_memory :: proc(
	capacity: uint,
	offset: [^]u8,
) -> UI_Arena {
	return clay.CreateArenaWithCapacityAndMemory(capacity, offset)
}

ui_engine_min_memory_size :: proc() -> u32 {
	return clay.MinMemorySize()
}

ui_engine_get_max_element_count :: proc() -> i32 {
	return clay.GetMaxElementCount()
}

ui_engine_set_max_element_count :: proc(max_element_count: i32) {
	clay.SetMaxElementCount(max_element_count)
}

ui_engine_get_max_measure_text_cache_word_count :: proc() -> i32 {
	return clay.GetMaxMeasureTextCacheWordCount()
}

ui_engine_set_max_measure_text_cache_word_count :: proc(max_measure_text_cache_word_count: i32) {
	clay.SetMaxMeasureTextCacheWordCount(max_measure_text_cache_word_count)
}

ui_engine_reset_measure_text_cache :: proc() {
	clay.ResetMeasureTextCache()
}

ui_engine_error_handler :: proc "c" (ui_error_data: UI_Error_Data) {
	context = runtime.default_context()
	logger_errorf("ui_engine_error_handler %v", ui_error_data)
}

ui_engine_init :: proc(
	ui_engine: ^UI_Engine,
	game_state: Game_State,
	allocator := context.allocator,
) {
	ui_engine.min_memory_size = c.size_t(ui_engine_min_memory_size())
	ui_engine.memory = make([^]u8, ui_engine.min_memory_size, allocator)
	ui_engine.arena = ui_engine_create_arena_with_capacity_and_memory(
		ui_engine.min_memory_size,
		ui_engine.memory,
	)
	ui_engine_initialize(
		ui_engine.arena,
		{f32(game_state.screen.width), f32(game_state.screen.height)},
		{handler = ui_engine_error_handler},
	)
	ui_engine_set_measure_text_function(ui_engine_text_measure, ui_engine)
	ui_engine.fonts = make([dynamic]UI_Engine_Font, allocator)
	assign_at(&ui_engine.fonts, 0, UI_Engine_Font{fontId = 0, font = TEXT_FONT_DEFAULT})
}

ui_engine_destroy :: proc(ui_engine: UI_Engine) {
	free(ui_engine.memory)
	delete(ui_engine.fonts)
}

ui_engine_update :: proc(game_state: Game_State) {
	ui_layout_set_dimensions({f32(game_state.screen.width), f32(game_state.screen.height)})
	ui_pointer_set_state(
		transmute(UI_Vector2)mouse_get_position(),
		mouse_button_went_down(.Left) ||
		mouse_button_went_down(.Right) ||
		mouse_button_went_down(.Middle),
	)
	ui_scroll_update_containers(
		false,
		UI_Vector2{0, mouse_get_wheel_delta()},
		engine_get_frame_time(),
	)
}

ui_engine_font_get :: proc(ui_engine: ^UI_Engine, font_id: u16) -> Text_Font {
	if font_id < u16(len(ui_engine.fonts)) {
		return ui_engine.fonts[font_id].font
	}
	logger_warnf("ui_engine_font_get: font_id %v not valid, falling back to default", font_id)
	return TEXT_FONT_DEFAULT
}

ui_engine_font_load :: proc(ui_engine: ^UI_Engine, font_id: u16, text_font: Text_Font) {
	if font_id == 0 {
		logger_warnf("ui_engine_font_load: font_id 0 is reserved for the default font")
		return
	}
	assign_at(&ui_engine.fonts, font_id, UI_Engine_Font{fontId = font_id, font = text_font})
}

ui_engine_text_measure :: proc "c" (
	text: UI_String_Slice,
	config: ^UI_Text_Element_Config,
	userData: rawptr,
) -> clay.Dimensions {
	context = runtime.default_context()
	ui_engine := (^UI_Engine)(userData)
	font := ui_engine_font_get(ui_engine, config.fontId)
	text := string(text.chars[:text.length])

	bounds := text_measure(text, f32(config.fontSize), font)

	return {width = bounds.x, height = bounds.y}
}

ui_engine_render_command_array_get :: proc(
	render_commands: ^UI_Array(UI_Render_Command),
	render_command_index: i32,
) -> ^UI_Render_Command {
	return clay.RenderCommandArray_Get(render_commands, render_command_index)
}

ui_engine_color_conversion :: proc(color: clay.Color) -> Color {
	return {u8(color.r), u8(color.g), u8(color.b), u8(color.a)}
}

ui_engine_render :: proc(ui_engine: ^UI_Engine, render_commands: ^UI_Array(UI_Render_Command)) {

	for i in 0 ..< render_commands.length {
		render_command := ui_engine_render_command_array_get(render_commands, i)
		bounds := render_command.boundingBox

		switch render_command.commandType {
		case .None:
		// No-op
		case .Text:
			config := render_command.renderData.text
			font := ui_engine_font_get(ui_engine, config.fontId)
			text := string(config.stringContents.chars[:config.stringContents.length])

			text_draw(
				text,
				{bounds.x, bounds.y},
				f32(config.fontSize),
				ui_engine_color_conversion(config.textColor),
				font,
			)
		case .Image:
			config := render_command.renderData.image
			texture := (^Texture)(config.imageData)
			tint := config.backgroundColor
			if tint == 0 {
				tint = {255, 255, 255, 255}
			}

			texture_draw(texture^, {bounds.x, bounds.y}, tint = ui_engine_color_conversion(tint))
		case .ScissorStart:
			screen_set_scissor_rect(Rect{bounds.x, bounds.y, bounds.width, bounds.height})
		case .ScissorEnd:
			screen_set_scissor_rect(nil)
		case .Rectangle:
			config := render_command.renderData.rectangle
			shapes_draw_rectangle(
				{bounds.x, bounds.y, bounds.width, bounds.height},
				ui_engine_color_conversion(config.backgroundColor),
			)
		case .Border:
			config := render_command.renderData.border
			border_color := ui_engine_color_conversion(config.color)

			// Left border
			if config.width.left > 0 {
				shapes_draw_rectangle(
					{
						bounds.x,
						bounds.y + config.cornerRadius.topLeft,
						f32(config.width.left),
						bounds.height -
						config.cornerRadius.topLeft -
						config.cornerRadius.bottomLeft,
					},
					border_color,
				)
			}
			// Right border
			if config.width.right > 0 {
				shapes_draw_rectangle(
					{
						bounds.x + bounds.width - f32(config.width.right),
						bounds.y + config.cornerRadius.topRight,
						f32(config.width.right),
						bounds.height -
						config.cornerRadius.topRight -
						config.cornerRadius.bottomRight,
					},
					border_color,
				)
			}
			// Top border
			if config.width.top > 0 {
				shapes_draw_rectangle(
					{
						bounds.x + config.cornerRadius.topLeft,
						bounds.y,
						bounds.width - config.cornerRadius.topLeft - config.cornerRadius.topRight,
						f32(config.width.top),
					},
					border_color,
				)
			}
			// Bottom border
			if config.width.bottom > 0 {
				shapes_draw_rectangle(
					{
						bounds.x + config.cornerRadius.bottomLeft,
						bounds.y + bounds.height - f32(config.width.bottom),
						bounds.width -
						config.cornerRadius.bottomLeft -
						config.cornerRadius.bottomRight,
						f32(config.width.bottom),
					},
					border_color,
				)
			}
		case .Custom:
		// Implement custom element rendering here
		}
	}
}
