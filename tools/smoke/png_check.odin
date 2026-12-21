// PNG checks for the smoke probe frames.
//
// The probe draws red, green, blue, and white quadrants. A failed check draws
// a full red screen. The checker samples the middle of each quadrant so the
// texture at the center does not affect the result.
package main

import "core:image/png"

// Png_Check_Error names why a smoke frame failed its color check.
Png_Check_Error :: enum {
	None,
	Unreadable,
	Too_Small,
	Red_Quadrant,
	Green_Quadrant,
	Blue_Quadrant,
	White_Quadrant,
}

// png_check_error_string returns a short message for a frame check failure.
png_check_error_string :: proc(err: Png_Check_Error) -> string {
	switch err {
	case .None:
		return "the frame has the expected quadrants"
	case .Unreadable:
		return "the PNG cannot be read"
	case .Too_Small:
		return "the PNG is too small to sample"
	case .Red_Quadrant:
		return "the top-left quadrant is not red"
	case .Green_Quadrant:
		return "the top-right quadrant is not green"
	case .Blue_Quadrant:
		return "the bottom-left quadrant is not blue"
	case .White_Quadrant:
		return "the bottom-right quadrant is not white"
	}
	return "unknown frame check error"
}

// _png_check_file loads one PNG file and checks its quadrants. It uses the
// current allocator for both decoding and destruction.
@(private)
_png_check_file :: proc(path: string) -> Png_Check_Error {
	img, load_err := png.load_from_file(path, {.alpha_add_if_missing})
	if load_err != nil {
		return .Unreadable
	}
	defer png.destroy(img)
	return _png_check_image(img)
}

// _png_check_bytes decodes PNG bytes and checks their quadrants. It uses the
// current allocator for both decoding and destruction.
@(private)
_png_check_bytes :: proc(data: []u8) -> Png_Check_Error {
	if len(data) == 0 {
		return .Unreadable
	}
	img, load_err := png.load_from_bytes(data, {.alpha_add_if_missing})
	if load_err != nil {
		return .Unreadable
	}
	defer png.destroy(img)
	return _png_check_image(img)
}

// _png_check_image checks that each quadrant has its expected average color.
@(private)
_png_check_image :: proc(img: ^png.Image) -> Png_Check_Error {
	if img == nil || img.width < 8 || img.height < 8 {
		return .Too_Small
	}
	channels := img.channels
	if channels < 3 || len(img.pixels) < img.width * img.height * channels {
		return .Unreadable
	}

	half_width := img.width / 2
	half_height := img.height / 2
	sample_width := max(img.width / 4, 1)
	sample_height := max(img.height / 4, 1)
	margin_x := max(img.width / 8, 1)
	margin_y := max(img.height / 8, 1)

	red, red_ok := _png_check_quadrant(img, margin_x, margin_y, sample_width, sample_height)
	if !red_ok || !(red[0] > 140 && red[1] < 110 && red[2] < 110) {
		return .Red_Quadrant
	}
	green, green_ok := _png_check_quadrant(
		img,
		half_width + margin_x,
		margin_y,
		min(sample_width, img.width - half_width - margin_x),
		sample_height,
	)
	if !green_ok || !(green[1] > 140 && green[0] < 110 && green[2] < 110) {
		return .Green_Quadrant
	}
	blue, blue_ok := _png_check_quadrant(
		img,
		margin_x,
		half_height + margin_y,
		sample_width,
		min(sample_height, img.height - half_height - margin_y),
	)
	if !blue_ok || !(blue[2] > 140 && blue[0] < 110 && blue[1] < 110) {
		return .Blue_Quadrant
	}
	white, white_ok := _png_check_quadrant(
		img,
		half_width + margin_x,
		half_height + margin_y,
		min(sample_width, img.width - half_width - margin_x),
		min(sample_height, img.height - half_height - margin_y),
	)
	if !white_ok || !(white[0] > 150 && white[1] > 150 && white[2] > 150) {
		return .White_Quadrant
	}
	return .None
}

// _png_check_quadrant averages the RGB channels in one rectangle.
@(private)
_png_check_quadrant :: proc(
	img: ^png.Image,
	x, y, width, height: int,
) -> (
	average: [3]u8,
	ok: bool,
) {
	if width <= 0 || height <= 0 || x < 0 || y < 0 {
		return {}, false
	}
	if x + width > img.width || y + height > img.height {
		return {}, false
	}
	channels := img.channels
	total := [3]int{}
	count := 0
	for row in y ..< y + height {
		for column in x ..< x + width {
			index := (row * img.width + column) * channels
			if index + 2 >= len(img.pixels) {
				return {}, false
			}
			total[0] += int(img.pixels[index + 0])
			total[1] += int(img.pixels[index + 1])
			total[2] += int(img.pixels[index + 2])
			count += 1
		}
	}
	if count == 0 {
		return {}, false
	}
	return [3]u8{u8(total[0] / count), u8(total[1] / count), u8(total[2] / count)}, true
}
