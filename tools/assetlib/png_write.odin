// Package assetlib holds deterministic helpers for the Robi2D asset pipeline.
//
// The helpers add no timestamps or host-specific metadata. The same input
// produces the same bytes on every run.
package assetlib

import "base:runtime"
import "core:hash"
import "core:os"

// RGBA_Pixel is one 8-bit red, green, blue, and alpha pixel.
RGBA_Pixel :: [4]u8

// RGBA_Image is a top-down RGBA8 image.
//
// pixels holds width*height*4 bytes in row-major order. The caller owns the
// allocation. Pass the same allocator to png_write_image_destroy.
RGBA_Image :: struct {
	width:  int,
	height: int,
	pixels: []u8,
}

// Png_Write_Error names a recoverable PNG build or write failure.
Png_Write_Error :: enum {
	None,
	Invalid_Dimensions,
	Dimensions_Too_Large,
	Invalid_Pixels,
	Allocation_Failed,
	File_Write_Failed,
}

// PNG_WRITE_MAX_DIMENSION is the largest width or height the PNG format allows.
PNG_WRITE_MAX_DIMENSION :: (1 << 31) - 1

// png_write_error_string returns a short message for a PNG write error.
png_write_error_string :: proc(err: Png_Write_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Dimensions:
		return "invalid image dimensions"
	case .Dimensions_Too_Large:
		return "image dimensions exceed the PNG limit or overflow the pixel count"
	case .Invalid_Pixels:
		return "pixel buffer does not match the image size"
	case .Allocation_Failed:
		return "allocation failed"
	case .File_Write_Failed:
		return "file write failed"
	}
	return "unknown PNG write error"
}

// png_write_image_create allocates a zeroed RGBA8 image.
//
// The caller owns the result and frees it with png_write_image_destroy, using
// the same allocator. width and height must be positive and no larger than
// PNG_WRITE_MAX_DIMENSION, and width*height*4 must fit in an int.
png_write_image_create :: proc(
	width, height: int,
	allocator := context.allocator,
) -> (
	image: RGBA_Image,
	err: Png_Write_Error,
) {
	if width <= 0 || height <= 0 {
		return {}, .Invalid_Dimensions
	}
	if !_png_write_dimensions_fit(width, height) {
		return {}, .Dimensions_Too_Large
	}
	pixel_count := width * height * 4
	pixels, alloc_err := make([]u8, pixel_count, allocator)
	if alloc_err != nil {
		return {}, .Allocation_Failed
	}
	return RGBA_Image{width = width, height = height, pixels = pixels}, .None
}

// png_write_image_destroy frees an image made by png_write_image_create.
png_write_image_destroy :: proc(image: ^RGBA_Image, allocator := context.allocator) {
	if image == nil {
		return
	}
	delete(image.pixels, allocator)
	image^ = {}
}

// png_write_image_set writes one pixel and returns false when the point is out
// of bounds or the image buffer is too small.
png_write_image_set :: proc(image: ^RGBA_Image, x, y: int, color: RGBA_Pixel) -> bool {
	if image == nil || x < 0 || y < 0 || x >= image.width || y >= image.height {
		return false
	}
	index := (y * image.width + x) * 4
	if index < 0 || index + 4 > len(image.pixels) {
		return false
	}
	image.pixels[index + 0] = color[0]
	image.pixels[index + 1] = color[1]
	image.pixels[index + 2] = color[2]
	image.pixels[index + 3] = color[3]
	return true
}

// png_write_image_get reads one pixel. It returns false and a zero color when
// the point is out of bounds or the image buffer is too small.
png_write_image_get :: proc(image: ^RGBA_Image, x, y: int) -> (color: RGBA_Pixel, ok: bool) {
	if image == nil || x < 0 || y < 0 || x >= image.width || y >= image.height {
		return {}, false
	}
	index := (y * image.width + x) * 4
	if index < 0 || index + 4 > len(image.pixels) {
		return {}, false
	}
	return RGBA_Pixel {
			image.pixels[index + 0],
			image.pixels[index + 1],
			image.pixels[index + 2],
			image.pixels[index + 3],
		},
		true
}

// png_write_encode returns a complete PNG file in memory. The caller owns the
// result and frees it with the same allocator.
//
// The encoder writes 8-bit RGBA, no interlace, one IDAT chunk, and no
// metadata. The same pixels produce identical bytes. The encoder holds the
// filtered image, the zlib stream, and the output at once, so peak memory is
// roughly three times the pixel byte count. The caller must have room for all
// three buffers.
png_write_encode :: proc(
	image: RGBA_Image,
	allocator := context.allocator,
) -> (
	data: []u8,
	err: Png_Write_Error,
) {
	if image.width <= 0 || image.height <= 0 {
		return nil, .Invalid_Dimensions
	}
	if !_png_write_dimensions_fit(image.width, image.height) {
		return nil, .Dimensions_Too_Large
	}
	expected_size := image.width * image.height * 4
	if len(image.pixels) != expected_size {
		return nil, .Invalid_Pixels
	}

	raw, raw_err := make([]u8, image.height * (1 + image.width * 4), context.temp_allocator)
	if raw_err != nil {
		return nil, .Allocation_Failed
	}
	defer delete(raw, context.temp_allocator)
	stride := image.width * 4
	for y in 0 ..< image.height {
		row := y * (1 + stride)
		raw[row] = 0
		copy(raw[row + 1:row + 1 + stride], image.pixels[y * stride:(y + 1) * stride])
	}

	compressed, compress_err := _png_write_deflate_fixed(raw, allocator)
	if compress_err != .None {
		return nil, compress_err
	}
	defer delete(compressed, allocator)

	capacity := 8 + (12 + 13) + (12 + len(compressed)) + 12
	output, output_err := make([dynamic]u8, 0, capacity, allocator)
	if output_err != nil {
		return nil, .Allocation_Failed
	}

	append(&output, 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n')

	ihdr := [13]u8{}
	_png_write_store_u32be(ihdr[0:4], u32(image.width))
	_png_write_store_u32be(ihdr[4:8], u32(image.height))
	ihdr[8] = 8
	ihdr[9] = 6
	ihdr[10] = 0
	ihdr[11] = 0
	ihdr[12] = 0
	_png_write_chunk(&output, "IHDR", ihdr[:])
	_png_write_chunk(&output, "IDAT", compressed)
	_png_write_chunk(&output, "IEND", nil)

	return output[:], .None
}

// png_write_file encodes an image and writes it to path.
png_write_file :: proc(
	path: string,
	image: RGBA_Image,
	allocator := context.allocator,
) -> (
	ok: bool,
	err: Png_Write_Error,
) {
	data, encode_err := png_write_encode(image, allocator)
	if encode_err != .None {
		return false, encode_err
	}
	defer delete(data, allocator)

	write_err := os.write_entire_file(path, data)
	if write_err != nil {
		return false, .File_Write_Failed
	}
	return true, .None
}

@(private)
_png_write_dimensions_fit :: proc(width, height: int) -> bool {
	if width <= 0 || height <= 0 {
		return false
	}
	if width > PNG_WRITE_MAX_DIMENSION || height > PNG_WRITE_MAX_DIMENSION {
		return false
	}
	// Divide instead of multiplying so the check cannot overflow.
	return width <= max(int) / 4 / height
}

@(private)
_png_write_store_u32be :: proc(dst: []u8, value: u32) {
	dst[0] = u8(value >> 24)
	dst[1] = u8(value >> 16)
	dst[2] = u8(value >> 8)
	dst[3] = u8(value)
}

@(private)
_png_write_append_u32be :: proc(dst: ^[dynamic]u8, value: u32) {
	append(dst, u8(value >> 24), u8(value >> 16), u8(value >> 8), u8(value))
}

@(private)
_png_write_chunk :: proc(dst: ^[dynamic]u8, kind: [4]u8, data: []u8) {
	kind_copy := kind
	_png_write_append_u32be(dst, u32(len(data)))
	append(dst, kind[0], kind[1], kind[2], kind[3])
	append(dst, ..data)

	crc := hash.crc32(kind_copy[:])
	crc = hash.crc32(data, crc)
	_png_write_append_u32be(dst, crc)
}

@(private)
_Png_Write_Bit_Writer :: struct {
	bytes:  ^[dynamic]u8,
	buffer: u64,
	count:  uint,
}

@(private)
_png_write_bit_writer_put :: proc(writer: ^_Png_Write_Bit_Writer, value: u32, count: uint) {
	assert(count <= 16, "PNG deflate bit field is too wide")
	if count == 0 {
		return
	}
	mask := (u32(1) << count) - 1
	writer.buffer |= u64(value & mask) << writer.count
	writer.count += count
	for writer.count >= 8 {
		append(writer.bytes, u8(writer.buffer & 0xff))
		writer.buffer >>= 8
		writer.count -= 8
	}
}

@(private)
_png_write_bit_writer_flush :: proc(writer: ^_Png_Write_Bit_Writer) {
	if writer.count > 0 {
		append(writer.bytes, u8(writer.buffer & 0xff))
		writer.buffer = 0
		writer.count = 0
	}
}

@(private)
_png_write_reverse_bits :: proc(value: u16, count: uint) -> u32 {
	result: u32
	remaining := value
	for _ in 0 ..< count {
		result = (result << 1) | u32(remaining & 1)
		remaining >>= 1
	}
	return result
}

// _png_write_huffman_code writes a deflate Huffman code most significant bit
// first.
@(private)
_png_write_huffman_code :: proc(writer: ^_Png_Write_Bit_Writer, code: u16, count: uint) {
	_png_write_bit_writer_put(writer, _png_write_reverse_bits(code, count), count)
}

@(private)
_png_write_fixed_symbol :: proc(writer: ^_Png_Write_Bit_Writer, symbol: int) {
	code: u16
	bits: uint
	switch {
	case symbol <= 143:
		code = 0x30 + u16(symbol)
		bits = 8
	case symbol <= 255:
		code = 0x190 + u16(symbol - 144)
		bits = 9
	case symbol <= 279:
		code = u16(symbol - 256)
		bits = 7
	case:
		code = 0xc0 + u16(symbol - 280)
		bits = 8
	}
	_png_write_huffman_code(writer, code, bits)
}

@(private)
_PNG_WRITE_LENGTH_BASE := [29]int {
	3,
	4,
	5,
	6,
	7,
	8,
	9,
	10,
	11,
	13,
	15,
	17,
	19,
	23,
	27,
	31,
	35,
	43,
	51,
	59,
	67,
	83,
	99,
	115,
	131,
	163,
	195,
	227,
	258,
}

@(private)
_PNG_WRITE_LENGTH_EXTRA := [29]uint {
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	1,
	1,
	1,
	1,
	2,
	2,
	2,
	2,
	3,
	3,
	3,
	3,
	4,
	4,
	4,
	4,
	5,
	5,
	5,
	5,
	0,
}

@(private)
_PNG_WRITE_DISTANCE_BASE := [30]int {
	1,
	2,
	3,
	4,
	5,
	7,
	9,
	13,
	17,
	25,
	33,
	49,
	65,
	97,
	129,
	193,
	257,
	385,
	513,
	769,
	1025,
	1537,
	2049,
	3073,
	4097,
	6145,
	8193,
	12289,
	16385,
	24577,
}

@(private)
_PNG_WRITE_DISTANCE_EXTRA := [30]uint {
	0,
	0,
	0,
	0,
	1,
	1,
	2,
	2,
	3,
	3,
	4,
	4,
	5,
	5,
	6,
	6,
	7,
	7,
	8,
	8,
	9,
	9,
	10,
	10,
	11,
	11,
	12,
	12,
	13,
	13,
}

@(private)
_png_write_length_code :: proc(length: int) -> (code: int, extra_bits: uint, extra_value: u32) {
	if length == 258 {
		return 285, 0, 0
	}
	for base, index in _PNG_WRITE_LENGTH_BASE {
		extra := _PNG_WRITE_LENGTH_EXTRA[index]
		limit := base + (1 << extra)
		if length >= base && length < limit {
			return 257 + index, extra, u32(length - base)
		}
	}
	return 285, 0, 0
}

@(private)
_png_write_distance_code :: proc(
	distance: int,
) -> (
	code: int,
	extra_bits: uint,
	extra_value: u32,
) {
	for base, index in _PNG_WRITE_DISTANCE_BASE {
		extra := _PNG_WRITE_DISTANCE_EXTRA[index]
		limit := base + (1 << extra)
		if distance >= base && distance < limit {
			return index, extra, u32(distance - base)
		}
	}
	return 0, 0, 0
}

@(private)
_png_write_hash3 :: proc(data: []u8, pos: int) -> int {
	value := u32(data[pos]) << 16 | u32(data[pos + 1]) << 8 | u32(data[pos + 2])
	return int(((value * 2654435761) >> 16) & 0xffff)
}

@(private)
_png_write_find_match :: proc(
	data: []u8,
	pos, candidate: int,
	previous: []i32,
) -> (
	length: int,
	distance: int,
) {
	max_length := min(258, len(data) - pos)
	checked := 0
	current_candidate := candidate
	for current_candidate >= 0 &&
	    pos - current_candidate <= 32768 &&
	    length < max_length &&
	    checked < 64 {
		checked += 1
		if data[current_candidate + length] == data[pos + length] {
			current := 0
			for current < max_length && data[current_candidate + current] == data[pos + current] {
				current += 1
			}
			if current > length {
				length = current
				distance = pos - current_candidate
			}
		}
		current_candidate = int(previous[current_candidate])
	}
	return length, distance
}

@(private)
_png_write_emit_match :: proc(writer: ^_Png_Write_Bit_Writer, length, distance: int) {
	length_code, length_extra, length_value := _png_write_length_code(length)
	_png_write_fixed_symbol(writer, length_code)
	_png_write_bit_writer_put(writer, length_value, length_extra)

	distance_code, distance_extra, distance_value := _png_write_distance_code(distance)
	_png_write_huffman_code(writer, u16(distance_code), 5)
	_png_write_bit_writer_put(writer, distance_value, distance_extra)
}

// _png_write_deflate_fixed builds a deterministic zlib stream with one fixed
// Huffman deflate block. The core:compress/zlib package reads this stream but
// this Odin version has no deflate writer, so the encoder is local.
@(private)
_png_write_deflate_fixed :: proc(
	data: []u8,
	allocator: runtime.Allocator,
) -> (
	out: []u8,
	err: Png_Write_Error,
) {
	output, output_err := make([dynamic]u8, 0, len(data) * 2 + 64, allocator)
	if output_err != nil {
		return nil, .Allocation_Failed
	}
	append(&output, 0x78, 0x01)

	writer := _Png_Write_Bit_Writer {
		bytes = &output,
	}
	_png_write_bit_writer_put(&writer, 1, 1)
	_png_write_bit_writer_put(&writer, 1, 2)

	head, head_alloc_err := make([]i32, 1 << 16, context.temp_allocator)
	if head_alloc_err != nil {
		delete(output[:], allocator)
		return nil, .Allocation_Failed
	}
	defer delete(head, context.temp_allocator)
	for &value in head {
		value = -1
	}
	previous, previous_alloc_err := make([]i32, len(data), context.temp_allocator)
	if previous_alloc_err != nil {
		delete(output[:], allocator)
		return nil, .Allocation_Failed
	}
	defer delete(previous, context.temp_allocator)
	for &value in previous {
		value = -1
	}

	pos := 0
	for pos < len(data) {
		if pos + 2 >= len(data) {
			_png_write_fixed_symbol(&writer, int(data[pos]))
			pos += 1
			continue
		}

		hash_value := _png_write_hash3(data, pos)
		candidate := int(head[hash_value])
		previous[pos] = i32(candidate)
		head[hash_value] = i32(pos)

		length, distance := _png_write_find_match(data, pos, candidate, previous)
		if length >= 3 {
			_png_write_emit_match(&writer, length, distance)
			for offset in 1 ..< length {
				next := pos + offset
				if next + 2 < len(data) {
					next_hash := _png_write_hash3(data, next)
					previous[next] = head[next_hash]
					head[next_hash] = i32(next)
				}
			}
			pos += length
			continue
		}

		_png_write_fixed_symbol(&writer, int(data[pos]))
		pos += 1
	}

	_png_write_fixed_symbol(&writer, 256)
	_png_write_bit_writer_flush(&writer)

	adler := hash.adler32(data)
	append(&output, u8(adler >> 24), u8(adler >> 16), u8(adler >> 8), u8(adler))

	return output[:], .None
}
