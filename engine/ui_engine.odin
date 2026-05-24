package engine

import clay "../vendor/clay"
import "base:runtime"

UI_Font :: struct {
	fontId: u16,
	font:   Text_Font,
}

ui_fonts := [dynamic]UI_Font{}

ui_engine_color_conversion :: proc(color: clay.Color) -> Color {
	return {u8(color.r), u8(color.g), u8(color.b), u8(color.a)}
}

ui_engine_measure_text :: proc "c" (
	text: clay.StringSlice,
	config: ^clay.TextElementConfig,
	userData: rawptr,
) -> clay.Dimensions {
	context = runtime.default_context()
	font := ui_fonts[config.fontId].font
	text := string(text.chars[:text.length])

	bounds := text_measure(text, f32(config.fontSize), font)

	return {width = bounds.x, height = bounds.y}
}

ui_engine_render :: proc(
	render_commands: ^clay.ClayArray(clay.RenderCommand),
	allocator := context.temp_allocator,
) {

	for i in 0 ..< render_commands.length {
		render_command := clay.RenderCommandArray_Get(render_commands, i)
		bounds := render_command.boundingBox

		switch render_command.commandType {
		case .None:
		// No-op
		case .Text:
			config := render_command.renderData.text
			font := ui_fonts[config.fontId].font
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
		case clay.RenderCommandType.Custom:
		// Implement custom element rendering here
		}
	}
}
