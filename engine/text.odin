package engine

import k2 "../vendor/karl2d"

TEXT_FONT_DEFAULT :: k2.FONT_DEFAULT

Text_Font :: k2.Font
Text_Font_Options :: k2.Font_Options

text_load_font_from_bytes :: proc(data: []u8, options: Text_Font_Options = {}) -> Text_Font {
	return k2.load_dynamic_font_from_bytes(data, options)
}

text_load_font_from_file :: proc(filename: string, options: Text_Font_Options = {}) -> Text_Font {
	return k2.load_dynamic_font_from_file(filename, options)
}

text_destroy_font :: proc(font: Text_Font) {
	k2.destroy_font(font)
}

text_measure :: proc(text: string, font_size: f32, font: Text_Font = TEXT_FONT_DEFAULT) -> Vec2 {
	return k2.measure_text(text, font_size, font)
}

text_draw :: proc(
	text: string,
	position: Vec2,
	font_size: f32,
	color: Color,
	font: Text_Font = TEXT_FONT_DEFAULT,
) {
	k2.draw_text(text, position, font_size, color, font)
}
