package assetlib

import "core:image/png"
import "core:os"
import "core:slice"
import "core:testing"

@(test)
png_encode_round_trips_pixels_and_is_deterministic :: proc(t: ^testing.T) {
	// Given a small image with several colors
	image, create_err := png_write_image_create(4, 3)
	if !testing.expect_value(t, create_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)
	for y in 0 ..< image.height {
		for x in 0 ..< image.width {
			color := RGBA_Pixel{u8(x * 40), u8(y * 60), u8((x + y) * 20), 255}
			png_write_image_set(&image, x, y, color)
		}
	}

	// When the image is encoded twice
	first, first_err := png_write_encode(image)
	if !testing.expect_value(t, first_err, Png_Write_Error.None) {
		return
	}
	defer delete(first)
	second, second_err := png_write_encode(image)
	if !testing.expect_value(t, second_err, Png_Write_Error.None) {
		return
	}
	defer delete(second)

	// Then the bytes match
	testing.expect(t, slice.equal(first, second), "the same pixels produced different bytes")

	// And the PNG decodes back to the same pixels
	decoded, decode_err := png.load_from_bytes(first)
	if !testing.expect(t, decode_err == nil, "PNG decode failed") {
		return
	}
	defer png.destroy(decoded)

	testing.expect_value(t, decoded.width, 4)
	testing.expect_value(t, decoded.height, 3)
	testing.expect_value(t, decoded.channels, 4)
	testing.expect(
		t,
		slice.equal(decoded.pixels.buf[:], image.pixels),
		"decoded pixels differ from the source pixels",
	)
}

@(test)
png_write_rejects_bad_dimensions_and_pixel_counts :: proc(t: ^testing.T) {
	// Given a zero width
	image, create_err := png_write_image_create(0, 4)

	// Then creation fails and returns no image
	testing.expect_value(t, create_err, Png_Write_Error.Invalid_Dimensions)
	testing.expect_value(t, image.width, 0)
	testing.expect_value(t, len(image.pixels), 0)

	// When a size is over the PNG dimension limit
	_, too_wide_err := png_write_image_create(PNG_WRITE_MAX_DIMENSION + 1, 1)

	// Then creation fails with the typed error
	testing.expect_value(t, too_wide_err, Png_Write_Error.Dimensions_Too_Large)

	// When the pixel count would overflow an int
	_, overflow_err := png_write_encode(
		RGBA_Image{width = PNG_WRITE_MAX_DIMENSION, height = PNG_WRITE_MAX_DIMENSION},
	)

	// Then encoding fails before it allocates or writes a header
	testing.expect_value(t, overflow_err, Png_Write_Error.Dimensions_Too_Large)

	// And a buffer that is the wrong length is rejected
	pixels: [15]u8
	_, pixels_err := png_write_encode(RGBA_Image{width = 2, height = 2, pixels = pixels[:]})
	testing.expect_value(t, pixels_err, Png_Write_Error.Invalid_Pixels)
}

@(test)
png_write_encode_round_trips_a_single_pixel :: proc(t: ^testing.T) {
	// Given a 1x1 image
	image, create_err := png_write_image_create(1, 1)
	if !testing.expect_value(t, create_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)
	want := RGBA_Pixel{12, 34, 56, 78}
	png_write_image_set(&image, 0, 0, want)

	// When the image is encoded
	data, encode_err := png_write_encode(image)
	if !testing.expect_value(t, encode_err, Png_Write_Error.None) {
		return
	}
	defer delete(data)

	// Then the PNG decodes to the same pixel
	decoded, decode_err := png.load_from_bytes(data)
	if !testing.expect(t, decode_err == nil, "PNG decode failed") {
		return
	}
	defer png.destroy(decoded)

	testing.expect_value(t, decoded.width, 1)
	testing.expect_value(t, decoded.height, 1)
	testing.expect(t, slice.equal(decoded.pixels.buf[:], image.pixels))
}

@(test)
png_write_encode_handles_a_long_match_at_a_far_distance :: proc(t: ^testing.T) {
	// Given an image whose bottom half repeats its top half. The repeat sits
	// 32720 bytes away, close to the 32768-byte deflate window, so the encoder
	// exercises a long match at a far distance.
	width := 102
	height := 160
	half := height / 2
	image, create_err := png_write_image_create(width, height)
	if !testing.expect_value(t, create_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	for y in 0 ..< height {
		source_y := y % half
		for x in 0 ..< width {
			value := u8((x * 37 + source_y * 53 + x * source_y * 7) % 256)
			png_write_image_set(
				&image,
				x,
				y,
				RGBA_Pixel{value, u8((int(value) * 3) % 256), u8((int(value) * 5) % 256), 255},
			)
		}
	}

	// When the image is encoded
	data, encode_err := png_write_encode(image)
	if !testing.expect_value(t, encode_err, Png_Write_Error.None) {
		return
	}
	defer delete(data)

	// Then the repeated half is compressed and the bytes decode unchanged
	testing.expect(t, len(data) < len(image.pixels), "the long match did not compress the image")
	decoded, decode_err := png.load_from_bytes(data)
	if !testing.expect(t, decode_err == nil, "PNG decode failed") {
		return
	}
	defer png.destroy(decoded)
	testing.expect(t, slice.equal(decoded.pixels.buf[:], image.pixels))
}
@(test)
png_write_file_writes_the_encoded_bytes :: proc(t: ^testing.T) {
	// Given a temp path and a tiny image
	directory, directory_err := os.make_directory_temp(
		"",
		"robi2d_assetlib_png_write_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return
	}
	defer os.remove_all(directory)
	path, join_err := os.join_path({directory, "image.png"}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the temp path") {
		return
	}

	image, create_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, create_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)
	png_write_image_set(&image, 0, 0, RGBA_Pixel{255, 0, 0, 255})
	png_write_image_set(&image, 1, 1, RGBA_Pixel{0, 255, 0, 255})

	// When the image is written to a file
	ok, write_err := png_write_file(path, image)
	testing.expect(t, ok, "png_write_file failed")
	testing.expect_value(t, write_err, Png_Write_Error.None)

	// Then the file holds the deterministic encoding
	written, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the written PNG") {
		return
	}
	defer delete(written, context.temp_allocator)

	encoded, encode_err := png_write_encode(image)
	if !testing.expect_value(t, encode_err, Png_Write_Error.None) {
		return
	}
	defer delete(encoded)

	testing.expect(t, slice.equal(written, encoded), "file bytes differ from the encoder output")
}
