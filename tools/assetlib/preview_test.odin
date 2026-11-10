package assetlib

import "core:testing"

@(test)
preview_scale_nearest_repeats_pixels :: proc(t: ^testing.T) {
	// Given a 2x2 source image
	source, create_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, create_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&source)
	a := RGBA_Pixel{255, 0, 0, 255}
	b := RGBA_Pixel{0, 255, 0, 255}
	c := RGBA_Pixel{0, 0, 255, 255}
	d := RGBA_Pixel{255, 255, 0, 255}
	png_write_image_set(&source, 0, 0, a)
	png_write_image_set(&source, 1, 0, b)
	png_write_image_set(&source, 0, 1, c)
	png_write_image_set(&source, 1, 1, d)

	// When it is scaled to 4x4
	scaled, scale_err := preview_scale_nearest(source, 4, 4)
	if !testing.expect_value(t, scale_err, Preview_Error.None) {
		return
	}
	defer png_write_image_destroy(&scaled)

	// Then every 2x2 block repeats the source pixel
	testing.expect_value(t, _preview_test_pixel(&scaled, 0, 0), a)
	testing.expect_value(t, _preview_test_pixel(&scaled, 1, 1), a)
	testing.expect_value(t, _preview_test_pixel(&scaled, 2, 0), b)
	testing.expect_value(t, _preview_test_pixel(&scaled, 3, 1), b)
	testing.expect_value(t, _preview_test_pixel(&scaled, 0, 2), c)
	testing.expect_value(t, _preview_test_pixel(&scaled, 1, 3), c)
	testing.expect_value(t, _preview_test_pixel(&scaled, 2, 2), d)
	testing.expect_value(t, _preview_test_pixel(&scaled, 3, 3), d)
}

@(test)
preview_blit_clips_to_destination_bounds :: proc(t: ^testing.T) {
	// Given a 3x3 destination and a 2x2 source
	destination, destination_err := png_write_image_create(3, 3)
	if !testing.expect_value(t, destination_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&destination)
	background := RGBA_Pixel{10, 20, 30, 255}
	preview_fill(&destination, background)

	source, source_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, source_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&source)
	a := RGBA_Pixel{255, 0, 0, 255}
	b := RGBA_Pixel{0, 255, 0, 255}
	c := RGBA_Pixel{0, 0, 255, 255}
	d := RGBA_Pixel{255, 255, 0, 255}
	png_write_image_set(&source, 0, 0, a)
	png_write_image_set(&source, 1, 0, b)
	png_write_image_set(&source, 0, 1, c)
	png_write_image_set(&source, 1, 1, d)

	// When the source is blitted from the top-left corner outside the canvas
	preview_blit(&destination, source, -1, -1)

	// Then only the overlapping source pixel lands at (0, 0)
	testing.expect_value(t, _preview_test_pixel(&destination, 0, 0), d)
	testing.expect_value(t, _preview_test_pixel(&destination, 2, 2), background)

	// When the source is blitted from the bottom-right corner outside the canvas
	preview_blit(&destination, source, 2, 2)

	// Then only the overlapping source pixel lands at (2, 2)
	testing.expect_value(t, _preview_test_pixel(&destination, 2, 2), a)
	testing.expect_value(t, _preview_test_pixel(&destination, 0, 0), d)
}

@(test)
preview_checkerboard_and_contact_sheet_have_stable_layout :: proc(t: ^testing.T) {
	// Given a canvas and two source images
	canvas, canvas_err := png_write_image_create(4, 4)
	if !testing.expect_value(t, canvas_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&canvas)
	light := RGBA_Pixel{240, 240, 240, 255}
	dark := RGBA_Pixel{20, 20, 20, 255}
	preview_checkerboard(&canvas, 2, light, dark)

	// Then the checkerboard changes color every cell
	testing.expect_value(t, _preview_test_pixel(&canvas, 0, 0), light)
	testing.expect_value(t, _preview_test_pixel(&canvas, 2, 0), dark)
	testing.expect_value(t, _preview_test_pixel(&canvas, 0, 2), dark)
	testing.expect_value(t, _preview_test_pixel(&canvas, 2, 2), light)

	first_image, first_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, first_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&first_image)
	preview_fill(&first_image, RGBA_Pixel{255, 0, 0, 255})

	second_image, second_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, second_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&second_image)
	preview_fill(&second_image, RGBA_Pixel{0, 255, 0, 255})

	images := []RGBA_Image{first_image, second_image}

	// When a two-column contact sheet is built
	sheet, sheet_err := preview_contact_sheet(images, 2, 4, 4, 1, RGBA_Pixel{0, 0, 0, 255})
	if !testing.expect_value(t, sheet_err, Preview_Error.None) {
		return
	}
	defer png_write_image_destroy(&sheet)

	// Then the sheet is padded around and between cells
	testing.expect_value(t, sheet.width, 11)
	testing.expect_value(t, sheet.height, 6)
	testing.expect_value(t, _preview_test_pixel(&sheet, 0, 0), RGBA_Pixel{0, 0, 0, 255})
	testing.expect_value(t, _preview_test_pixel(&sheet, 5, 2), RGBA_Pixel{0, 0, 0, 255})

	// And each image lands in its own cell
	testing.expect_value(t, _preview_test_pixel(&sheet, 1, 1), RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, _preview_test_pixel(&sheet, 4, 4), RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, _preview_test_pixel(&sheet, 6, 1), RGBA_Pixel{0, 255, 0, 255})
	testing.expect_value(t, _preview_test_pixel(&sheet, 9, 4), RGBA_Pixel{0, 255, 0, 255})
}

@(test)
preview_line_draws_a_bresenham_line :: proc(t: ^testing.T) {
	// Given a canvas filled with the background
	canvas, canvas_err := png_write_image_create(5, 5)
	if !testing.expect_value(t, canvas_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&canvas)
	background := RGBA_Pixel{10, 20, 30, 255}
	line := RGBA_Pixel{255, 0, 0, 255}
	preview_fill(&canvas, background)

	// When a diagonal line is drawn
	preview_line(&canvas, 0, 0, 4, 4, line)

	// Then the line pixels are set and the rest is unchanged
	testing.expect_value(t, _preview_test_pixel(&canvas, 0, 0), line)
	testing.expect_value(t, _preview_test_pixel(&canvas, 2, 2), line)
	testing.expect_value(t, _preview_test_pixel(&canvas, 4, 4), line)
	testing.expect_value(t, _preview_test_pixel(&canvas, 0, 4), background)
}

@(test)
preview_rect_fills_and_outline_draws_the_border :: proc(t: ^testing.T) {
	// Given two canvases filled with the background
	filled, filled_err := png_write_image_create(5, 5)
	if !testing.expect_value(t, filled_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&filled)
	outlined, outlined_err := png_write_image_create(5, 5)
	if !testing.expect_value(t, outlined_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&outlined)
	background := RGBA_Pixel{10, 20, 30, 255}
	foreground := RGBA_Pixel{200, 100, 50, 255}
	preview_fill(&filled, background)
	preview_fill(&outlined, background)

	// When one rectangle is filled and another is outlined
	preview_rect(&filled, 1, 1, 3, 3, foreground)
	preview_outline(&outlined, 1, 1, 3, 3, foreground)

	// Then the filled rectangle covers its interior
	testing.expect_value(t, _preview_test_pixel(&filled, 1, 1), foreground)
	testing.expect_value(t, _preview_test_pixel(&filled, 2, 2), foreground)
	testing.expect_value(t, _preview_test_pixel(&filled, 3, 3), foreground)
	testing.expect_value(t, _preview_test_pixel(&filled, 0, 0), background)

	// And the outline covers only the border
	testing.expect_value(t, _preview_test_pixel(&outlined, 1, 1), foreground)
	testing.expect_value(t, _preview_test_pixel(&outlined, 3, 1), foreground)
	testing.expect_value(t, _preview_test_pixel(&outlined, 1, 3), foreground)
	testing.expect_value(t, _preview_test_pixel(&outlined, 3, 3), foreground)
	testing.expect_value(t, _preview_test_pixel(&outlined, 2, 2), background)
}

@(test)
preview_blit_skips_fully_transparent_pixels :: proc(t: ^testing.T) {
	// Given a destination and a source with one transparent pixel
	destination, destination_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, destination_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&destination)
	source, source_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, source_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&source)
	background := RGBA_Pixel{10, 20, 30, 255}
	preview_fill(&destination, background)
	png_write_image_set(&source, 0, 0, RGBA_Pixel{255, 0, 0, 0})
	png_write_image_set(&source, 1, 0, RGBA_Pixel{0, 255, 0, 255})

	// When the source is blitted
	preview_blit(&destination, source, 0, 0)

	// Then the transparent pixel leaves the destination unchanged
	testing.expect_value(t, _preview_test_pixel(&destination, 0, 0), background)
	testing.expect_value(t, _preview_test_pixel(&destination, 1, 0), RGBA_Pixel{0, 255, 0, 255})
}

@(private)
_preview_test_pixel :: proc(image: ^RGBA_Image, x, y: int) -> RGBA_Pixel {
	color, ok := png_write_image_get(image, x, y)
	if !ok {
		return {}
	}
	return color
}
