package assetlib

// Preview_Error names a recoverable preview build failure.
Preview_Error :: enum {
	None,
	Invalid_Argument,
	Allocation_Failed,
}

// preview_error_string returns a short message for a preview error.
preview_error_string :: proc(err: Preview_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Argument:
		return "invalid preview argument"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown preview error"
}

// preview_fill writes one color across the whole canvas.
preview_fill :: proc(canvas: ^RGBA_Image, color: RGBA_Pixel) {
	if canvas == nil {
		return
	}
	for y in 0 ..< canvas.height {
		for x in 0 ..< canvas.width {
			png_write_image_set(canvas, x, y, color)
		}
	}
}

// preview_rect fills a rectangle. Pixels outside the canvas are skipped.
preview_rect :: proc(canvas: ^RGBA_Image, x, y, width, height: int, color: RGBA_Pixel) {
	if canvas == nil || width <= 0 || height <= 0 {
		return
	}
	for py in y ..< y + height {
		for px in x ..< x + width {
			png_write_image_set(canvas, px, py, color)
		}
	}
}

// preview_outline draws a one-pixel rectangle border. Pixels outside the
// canvas are skipped.
preview_outline :: proc(canvas: ^RGBA_Image, x, y, width, height: int, color: RGBA_Pixel) {
	if canvas == nil || width <= 0 || height <= 0 {
		return
	}
	for px in x ..< x + width {
		png_write_image_set(canvas, px, y, color)
		png_write_image_set(canvas, px, y + height - 1, color)
	}
	for py in y + 1 ..< y + height - 1 {
		png_write_image_set(canvas, x, py, color)
		png_write_image_set(canvas, x + width - 1, py, color)
	}
}

// preview_line draws a one-pixel line with the Bresenham algorithm. Pixels
// outside the canvas are skipped.
preview_line :: proc(canvas: ^RGBA_Image, x0, y0, x1, y1: int, color: RGBA_Pixel) {
	if canvas == nil {
		return
	}
	x := x0
	y := y0
	dx := abs(x1 - x0)
	dy := -abs(y1 - y0)
	sx := 1 if x0 < x1 else -1
	sy := 1 if y0 < y1 else -1
	error := dx + dy

	for {
		png_write_image_set(canvas, x, y, color)
		if x == x1 && y == y1 {
			break
		}
		doubled := 2 * error
		if doubled >= dy {
			error += dy
			x += sx
		}
		if doubled <= dx {
			error += dx
			y += sy
		}
	}
}

// preview_blit copies non-transparent source pixels to the destination.
//
// The copy is clipped to the destination bounds. Fully transparent source
// pixels leave the destination unchanged.
preview_blit :: proc(dst: ^RGBA_Image, src: RGBA_Image, dx, dy: int) {
	if dst == nil {
		return
	}
	if src.width <= 0 || src.height <= 0 {
		return
	}
	if len(src.pixels) != src.width * src.height * 4 {
		return
	}
	source := src
	for sy in 0 ..< src.height {
		ty := dy + sy
		if ty < 0 || ty >= dst.height {
			continue
		}
		for sx in 0 ..< src.width {
			tx := dx + sx
			if tx < 0 || tx >= dst.width {
				continue
			}
			color, ok := png_write_image_get(&source, sx, sy)
			if !ok || color[3] == 0 {
				continue
			}
			png_write_image_set(dst, tx, ty, color)
		}
	}
}

// preview_scale_nearest scales an image with nearest-neighbor sampling.
//
// The caller owns the result and frees it with png_write_image_destroy.
preview_scale_nearest :: proc(
	src: RGBA_Image,
	width, height: int,
	allocator := context.allocator,
) -> (
	dst: RGBA_Image,
	err: Preview_Error,
) {
	if src.width <= 0 || src.height <= 0 || width <= 0 || height <= 0 {
		return {}, .Invalid_Argument
	}
	if len(src.pixels) != src.width * src.height * 4 {
		return {}, .Invalid_Argument
	}
	created, create_err := png_write_image_create(width, height, allocator)
	if create_err != .None {
		if create_err == .Allocation_Failed {
			return {}, .Allocation_Failed
		}
		return {}, .Invalid_Argument
	}
	source := src
	for y in 0 ..< height {
		source_y := y * src.height / height
		for x in 0 ..< width {
			source_x := x * src.width / width
			color, ok := png_write_image_get(&source, source_x, source_y)
			if ok {
				png_write_image_set(&created, x, y, color)
			}
		}
	}
	return created, .None
}

// preview_checkerboard fills a canvas with a two-color checkerboard.
//
// cell_size is the side length of one square. A value of zero or less leaves
// the canvas unchanged.
preview_checkerboard :: proc(canvas: ^RGBA_Image, cell_size: int, light, dark: RGBA_Pixel) {
	if canvas == nil || cell_size <= 0 {
		return
	}
	for y in 0 ..< canvas.height {
		for x in 0 ..< canvas.width {
			cell := (x / cell_size) + (y / cell_size)
			color := light if cell % 2 == 0 else dark
			png_write_image_set(canvas, x, y, color)
		}
	}
}

// preview_contact_sheet lays images on a padded grid.
//
// Each image is scaled with nearest-neighbor sampling to fit its cell while
// keeping its aspect ratio, then centered. The sheet has no text. The caller
// owns the sheet and frees it with png_write_image_destroy.
preview_contact_sheet :: proc(
	images: []RGBA_Image,
	columns, cell_width, cell_height, padding: int,
	background: RGBA_Pixel,
	allocator := context.allocator,
) -> (
	sheet: RGBA_Image,
	err: Preview_Error,
) {
	if len(images) == 0 || columns <= 0 || cell_width <= 0 || cell_height <= 0 || padding < 0 {
		return {}, .Invalid_Argument
	}
	for image in images {
		if image.width <= 0 || image.height <= 0 {
			return {}, .Invalid_Argument
		}
	}

	rows := (len(images) + columns - 1) / columns
	sheet_width := (columns * cell_width) + ((columns + 1) * padding)
	sheet_height := (rows * cell_height) + ((rows + 1) * padding)

	created_sheet, create_err := png_write_image_create(sheet_width, sheet_height, allocator)
	if create_err != .None {
		if create_err == .Allocation_Failed {
			return {}, .Allocation_Failed
		}
		return {}, .Invalid_Argument
	}
	preview_fill(&created_sheet, background)

	for image, index in images {
		column := index % columns
		row := index / columns
		cell_x := padding + column * (cell_width + padding)
		cell_y := padding + row * (cell_height + padding)

		scaled_width := cell_width
		scaled_height := cell_height
		if image.width * cell_height >= image.height * cell_width {
			scaled_width = cell_width
			scaled_height = max(1, image.height * cell_width / image.width)
		} else {
			scaled_height = cell_height
			scaled_width = max(1, image.width * cell_height / image.height)
		}

		scaled, scale_err := preview_scale_nearest(image, scaled_width, scaled_height, allocator)
		if scale_err != .None {
			png_write_image_destroy(&created_sheet, allocator)
			return {}, scale_err
		}
		offset_x := cell_x + (cell_width - scaled_width) / 2
		offset_y := cell_y + (cell_height - scaled_height) / 2
		preview_blit(&created_sheet, scaled, offset_x, offset_y)
		png_write_image_destroy(&scaled, allocator)
	}

	return created_sheet, .None
}
