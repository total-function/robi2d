package engine

import k2 "../vendor/karl2d"

// TEXT_FONT_DEFAULT is the built-in Roboto font. It is the zero Text_Font.
TEXT_FONT_DEFAULT :: k2.FONT_DEFAULT

// Text_Font is a font handle. The zero value is TEXT_FONT_DEFAULT.
Text_Font :: k2.Font
// Text_Font_Options configures font loading. It sets alpha premultiplication, the texture filter,
// and the font index for files that contain several fonts.
Text_Font_Options :: k2.Font_Options

// text_load_font_from_bytes loads a dynamic font from TTF or TTC data.
// On failure it logs an error and returns TEXT_FONT_DEFAULT.
text_load_font_from_bytes :: proc(data: []u8, options: Text_Font_Options = {}) -> Text_Font {
	return k2.load_dynamic_font_from_bytes(data, options)
}

// text_load_font_from_file loads a dynamic font from a TTF or TTC file.
// On failure it logs an error and returns TEXT_FONT_DEFAULT.
text_load_font_from_file :: proc(filename: string, options: Text_Font_Options = {}) -> Text_Font {
	return k2.load_dynamic_font_from_file(filename, options)
}

// text_destroy_font frees a loaded font. It ignores TEXT_FONT_DEFAULT.
text_destroy_font :: proc(font: Text_Font) {
	k2.destroy_font(font)
}

// text_measure returns the width and height that text will use at font_size.
text_measure :: proc(text: string, font_size: f32, font: Text_Font = TEXT_FONT_DEFAULT) -> Vec2 {
	return k2.measure_text(text, font_size, font)
}

// text_draw draws text with its top-left corner at position. color sets the fill.
// font selects the font. TEXT_FONT_DEFAULT is the default.
text_draw :: proc(
	text: string,
	position: Vec2,
	font_size: f32,
	color: Color,
	font: Text_Font = TEXT_FONT_DEFAULT,
) {
	k2.draw_text(text, position, font_size, color, font)
}
