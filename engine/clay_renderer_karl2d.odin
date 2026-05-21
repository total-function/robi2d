package engine

import k2 "../vendor/karl2d"
import "base:runtime"
import clay "../vendor/clay"

Karl2d_Font :: struct {
    fontId: u16,
    font:   k2.Font,
}

karl2d_fonts := [dynamic]Karl2d_Font{}

clay_color_to_k2_color :: proc(color: clay.Color) -> k2.Color {
    return {u8(color.r), u8(color.g), u8(color.b), u8(color.a)}
}

measure_text :: proc "c" (text: clay.StringSlice, config: ^clay.TextElementConfig, userData: rawptr) -> clay.Dimensions {
    context = runtime.default_context()
    font := karl2d_fonts[config.fontId].font
    text := string(text.chars[:text.length])

    bounds := k2.measure_text(text, f32(config.fontSize), font)

    return {width = bounds.x, height = bounds.y}
}

clay_karl2d_render :: proc(render_commands: ^clay.ClayArray(clay.RenderCommand), allocator := context.temp_allocator) {
    k2.clear(k2.BLACK)

    for i in 0 ..< render_commands.length {
        render_command := clay.RenderCommandArray_Get(render_commands, i)
        bounds := render_command.boundingBox

        switch render_command.commandType {
        case .None:
        // No-op
        case .Text:
            config := render_command.renderData.text
            font := karl2d_fonts[config.fontId].font
            text := string(config.stringContents.chars[:config.stringContents.length])

            k2.draw_text(text, {bounds.x, bounds.y}, f32(config.fontSize), clay_color_to_k2_color(config.textColor), font)
        case .Image:
            config := render_command.renderData.image
            texture := (^k2.Texture)(config.imageData)
            tint := config.backgroundColor
            if tint == 0 {
                tint = {255, 255, 255, 255}
            }

            k2.draw_texture(texture^, {bounds.x, bounds.y}, tint = clay_color_to_k2_color(tint))
        case .ScissorStart:
            k2.set_scissor_rect(k2.Rect{bounds.x, bounds.y, bounds.width, bounds.height})
        case .ScissorEnd:
            k2.set_scissor_rect(nil)
        case .Rectangle:
            config := render_command.renderData.rectangle
            k2.draw_rect({bounds.x, bounds.y, bounds.width, bounds.height}, clay_color_to_k2_color(config.backgroundColor))
        case .Border:
            config := render_command.renderData.border
            border_color := clay_color_to_k2_color(config.color)

            // Left border
            if config.width.left > 0 {
                k2.draw_rect(
                    {bounds.x, bounds.y + config.cornerRadius.topLeft, f32(config.width.left), bounds.height - config.cornerRadius.topLeft - config.cornerRadius.bottomLeft},
                    border_color,
                )
            }
            // Right border
            if config.width.right > 0 {
                k2.draw_rect(
                    {
                        bounds.x + bounds.width - f32(config.width.right),
                        bounds.y + config.cornerRadius.topRight,
                        f32(config.width.right),
                        bounds.height - config.cornerRadius.topRight - config.cornerRadius.bottomRight,
                    },
                    border_color,
                )
            }
            // Top border
            if config.width.top > 0 {
                k2.draw_rect(
                    {bounds.x + config.cornerRadius.topLeft, bounds.y, bounds.width - config.cornerRadius.topLeft - config.cornerRadius.topRight, f32(config.width.top)},
                    border_color,
                )
            }
            // Bottom border
            if config.width.bottom > 0 {
                k2.draw_rect(
                    {
                        bounds.x + config.cornerRadius.bottomLeft,
                        bounds.y + bounds.height - f32(config.width.bottom),
                        bounds.width - config.cornerRadius.bottomLeft - config.cornerRadius.bottomRight,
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
