package engine

import k2 "../vendor/karl2d"
import "core:fmt"
import "core:math"
import "core:strconv"

// Color is an RGBA color with 8-bit channels. The channel order is red, green,
// blue, alpha.
Color :: k2.Color

// COLOR_BLACK is opaque black.
COLOR_BLACK :: k2.BLACK
// COLOR_WHITE is opaque white.
COLOR_WHITE :: k2.WHITE
// COLOR_BLANK is fully transparent black.
COLOR_BLANK :: k2.BLANK

// COLOR_LIGHT_GRAY is opaque light gray.
COLOR_LIGHT_GRAY :: k2.LIGHT_GRAY
// COLOR_GRAY is opaque gray.
COLOR_GRAY :: k2.GRAY
// COLOR_DARK_GRAY is opaque dark gray.
COLOR_DARK_GRAY :: k2.DARK_GRAY

// COLOR_LIGHT_BLUE is opaque light blue.
COLOR_LIGHT_BLUE :: k2.LIGHT_BLUE
// COLOR_BLUE is opaque blue.
COLOR_BLUE :: k2.BLUE
// COLOR_DARK_BLUE is opaque dark blue.
COLOR_DARK_BLUE :: k2.DARK_BLUE

// COLOR_LIGHT_GREEN is opaque light green.
COLOR_LIGHT_GREEN :: k2.LIGHT_GREEN
// COLOR_GREEN is opaque green.
COLOR_GREEN :: k2.GREEN
// COLOR_DARK_GREEN is opaque dark green.
COLOR_DARK_GREEN :: k2.DARK_GREEN

// COLOR_ORANGE is opaque orange.
COLOR_ORANGE :: k2.ORANGE

// COLOR_LIGHT_RED is opaque light red.
COLOR_LIGHT_RED :: k2.LIGHT_RED
// COLOR_RED is opaque red.
COLOR_RED :: k2.RED
// COLOR_DARK_RED is opaque dark red.
COLOR_DARK_RED :: k2.DARK_RED

// COLOR_LIGHT_BROWN is opaque light brown.
COLOR_LIGHT_BROWN :: k2.LIGHT_BROWN
// COLOR_BROWN is opaque brown.
COLOR_BROWN :: k2.BROWN
// COLOR_DARK_BROWN is opaque dark brown.
COLOR_DARK_BROWN :: k2.DARK_BROWN

// COLOR_LIGHT_PURPLE is opaque light purple.
COLOR_LIGHT_PURPLE :: k2.LIGHT_PURPLE
// COLOR_PURPLE is opaque purple.
COLOR_PURPLE :: k2.PURPLE

// COLOR_MAGENTA is opaque magenta.
COLOR_MAGENTA :: k2.MAGENTA

// COLOR_LIGHT_YELLOW is opaque light yellow.
COLOR_LIGHT_YELLOW :: k2.LIGHT_YELLOW
// COLOR_YELLOW is opaque yellow.
COLOR_YELLOW :: k2.YELLOW

// COLOR_CYAN is the middle cyan with full alpha.
COLOR_CYAN :: Color{0, 255, 255, 255}
// COLOR_PINK is the CSS pink color with full alpha.
COLOR_PINK :: Color{255, 192, 203, 255}
// COLOR_TRANSPARENT is black with zero alpha.
COLOR_TRANSPARENT :: Color{0, 0, 0, 0}

// color_lerp blends two colors channel by channel, alpha included. A `t` of 0
// returns `a` and a `t` of 1 returns `b`.
color_lerp :: proc(a, b: Color, t: f32) -> Color {
	clamped := clamp(t, 0, 1)
	return {
		_color_channel(f32(a[0]) + (f32(b[0]) - f32(a[0])) * clamped),
		_color_channel(f32(a[1]) + (f32(b[1]) - f32(a[1])) * clamped),
		_color_channel(f32(a[2]) + (f32(b[2]) - f32(a[2])) * clamped),
		_color_channel(f32(a[3]) + (f32(b[3]) - f32(a[3])) * clamped),
	}
}

// color_darken moves the red, green, and blue channels toward black by
// `amount`. The amount is clamped to 0 to 1. Alpha does not change.
color_darken :: proc(color: Color, amount: f32) -> Color {
	factor := 1 - clamp(amount, 0, 1)
	return {
		_color_channel(f32(color[0]) * factor),
		_color_channel(f32(color[1]) * factor),
		_color_channel(f32(color[2]) * factor),
		color[3],
	}
}

// color_lighten moves the red, green, and blue channels toward white by
// `amount`. The amount is clamped to 0 to 1. Alpha does not change.
color_lighten :: proc(color: Color, amount: f32) -> Color {
	factor := clamp(amount, 0, 1)
	return {
		_color_channel(f32(color[0]) + (255 - f32(color[0])) * factor),
		_color_channel(f32(color[1]) + (255 - f32(color[1])) * factor),
		_color_channel(f32(color[2]) + (255 - f32(color[2])) * factor),
		color[3],
	}
}

// color_from_hex parses `#RRGGBB` or `#RRGGBBAA`. The leading `#` is optional.
// Six digits use `alpha`; eight digits use the embedded alpha. It returns false
// for a wrong length or a non-hex digit.
color_from_hex :: proc(hex: string, alpha: u8 = 255) -> (color: Color, ok: bool) {
	digits := hex
	if len(digits) > 0 && digits[0] == '#' {
		digits = digits[1:]
	}
	if len(digits) != 6 && len(digits) != 8 {
		return {}, false
	}

	value, parsed := strconv.parse_u64(digits, 16)
	if !parsed {
		return {}, false
	}
	if len(digits) == 8 {
		return {u8(value >> 24), u8(value >> 16), u8(value >> 8), u8(value)}, true
	}
	return {u8(value >> 16), u8(value >> 8), u8(value), alpha}, true
}

// Color_Hex_Format selects whether color_to_hex includes the alpha channel.
Color_Hex_Format :: enum {
	// RGB writes six hex digits: #RRGGBB.
	RGB,
	// RGBA writes eight hex digits: #RRGGBBAA.
	RGBA,
}

// color_to_hex formats a color as `#RRGGBB`, or `#RRGGBBAA` when `format` is
// `.RGBA`. The caller owns the result through `allocator`.
color_to_hex :: proc(
	color: Color,
	format := Color_Hex_Format.RGB,
	allocator := context.temp_allocator,
) -> string {
	length := format == .RGBA ? 9 : 7
	buf := make([]u8, length, allocator)
	if format == .RGBA {
		return fmt.bprintf(buf, "#%02x%02x%02x%02x", color[0], color[1], color[2], color[3])
	}
	return fmt.bprintf(buf, "#%02x%02x%02x", color[0], color[1], color[2])
}

// color_from_hsla builds a color from hue, saturation, lightness, and alpha.
// Hue is in degrees and wraps. Saturation, lightness, and alpha are clamped to
// 0 to 1.
color_from_hsla :: proc(hue, saturation, lightness, alpha: f32) -> Color {
	h := math.mod(hue, 360)
	if h < 0 {
		h += 360
	}
	s := clamp(saturation, 0, 1)
	l := clamp(lightness, 0, 1)

	chroma := (1 - abs(2 * l - 1)) * s
	hue_sector := h / 60
	x := chroma * (1 - abs(math.mod(hue_sector, 2) - 1))

	red: f32
	green: f32
	blue: f32
	switch {
	case hue_sector < 1:
		red, green, blue = chroma, x, 0
	case hue_sector < 2:
		red, green, blue = x, chroma, 0
	case hue_sector < 3:
		red, green, blue = 0, chroma, x
	case hue_sector < 4:
		red, green, blue = 0, x, chroma
	case hue_sector < 5:
		red, green, blue = x, 0, chroma
	case:
		red, green, blue = chroma, 0, x
	}

	m := l - chroma / 2
	return {
		_color_channel((red + m) * 255),
		_color_channel((green + m) * 255),
		_color_channel((blue + m) * 255),
		_color_channel(clamp(alpha, 0, 1) * 255),
	}
}

// color_to_hsla returns hue in degrees, saturation, lightness, and alpha.
// Saturation, lightness, and alpha are in the range 0 to 1.
color_to_hsla :: proc(color: Color) -> (hue: f32, saturation: f32, lightness: f32, alpha: f32) {
	red := f32(color[0]) / 255
	green := f32(color[1]) / 255
	blue := f32(color[2]) / 255
	alpha = f32(color[3]) / 255

	max_channel := max(red, max(green, blue))
	min_channel := min(red, min(green, blue))
	lightness = (max_channel + min_channel) / 2

	if max_channel == min_channel {
		return 0, 0, lightness, alpha
	}

	delta := max_channel - min_channel
	if lightness > 0.5 {
		saturation = delta / (2 - max_channel - min_channel)
	} else {
		saturation = delta / (max_channel + min_channel)
	}

	if max_channel == red {
		hue = (green - blue) / delta
		if green < blue {
			hue += 6
		}
	} else if max_channel == green {
		hue = (blue - red) / delta + 2
	} else {
		hue = (red - green) / delta + 4
	}
	hue *= 60
	return hue, saturation, lightness, alpha
}

@(private)
_color_channel :: proc(value: f32) -> u8 {
	return u8(math.round(clamp(value, 0, 255)))
}
