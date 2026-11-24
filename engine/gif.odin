package engine

import "base:runtime"
import "core:strings"

// GIF_DEFAULT_FPS is the playback frame rate written by gif_recorder_begin when
// fps is zero or negative.
GIF_DEFAULT_FPS :: 30
// GIF_CAPTURE_DEFAULT_DOWNSCALE is the default downsampling factor used by
// gif_recorder_capture_frame (1 means full resolution).
GIF_CAPTURE_DEFAULT_DOWNSCALE :: 1

// _GIF_MIN_CODE_SIZE is the 8-bit LZW root code size for a 256-color palette.
@(private)
_GIF_MIN_CODE_SIZE :: 8
// _GIF_CLEAR_CODE resets the LZW dictionary back to the 256 root symbols.
@(private)
_GIF_CLEAR_CODE :: 256
// _GIF_END_CODE marks the end of the LZW code stream for one frame.
@(private)
_GIF_END_CODE :: 257
// _GIF_FIRST_CODE is the first dictionary entry assigned after a clear code.
@(private)
_GIF_FIRST_CODE :: 258
// _GIF_MAX_CODE is the largest 12-bit LZW code allowed by GIF89a.
@(private)
_GIF_MAX_CODE :: 4095
// _GIF_HASH_BITS sizes the open-addressed LZW hash table (8192 entries, 64 KB).
@(private)
_GIF_HASH_BITS :: 13
@(private)
_GIF_HASH_SIZE :: 1 << _GIF_HASH_BITS
@(private)
_GIF_HASH_MASK :: _GIF_HASH_SIZE - 1

// Gif_Async_Status reports the state of a background GIF encode and file write
// started by gif_recorder_write_file_async.
Gif_Async_Status :: enum i32 {
	Idle,
	Running,
	Succeeded,
	Failed,
}

// Gif_Recorder buffers animated GIF89a frames and encodes them into a GIF89a
// byte stream. Start a capture with gif_recorder_begin, add frames with
// gif_recorder_add_frame or gif_recorder_capture_frame, then save with
// gif_recorder_write_file (or gif_recorder_write_file_async) or read
// gif_recorder_bytes. Free the buffer with gif_recorder_destroy.
Gif_Recorder :: struct {
	width:           int,
	height:          int,
	delay_centisecs: u16,
	frame_count:     int,
	encoded_frames:  int,
	raw_pixels:      [dynamic]Color,
	bytes:           [dynamic]u8,
	async_status:    Gif_Async_Status,
	async_thread:    rawptr,
	async_path_len:  int,
	async_path:      [256]u8,
	allocator:       runtime.Allocator,
}

// _Gif_Lzw_Hash_Entry is one 8-byte slot in the 64 KB LZW hash table.
@(private)
_Gif_Lzw_Hash_Entry :: struct {
	generation: u16,
	code:       u16,
	key:        u32,
}

// _Gif_Lzw_State packs variable-width LZW codes into 255-byte GIF sub-blocks
// using a generation-stamped 64 KB hash table that resets in O(1).
@(private)
_Gif_Lzw_State :: struct {
	table:      [_GIF_HASH_SIZE]_Gif_Lzw_Hash_Entry,
	generation: u16,
	next_code:  int,
	code_size:  u32,
	bit_buffer: u32,
	bit_count:  u32,
	sub_block:  [255]u8,
	sub_len:    int,
}

// gif_path_is_gif returns true when path ends with `.gif` or `.GIF`.
gif_path_is_gif :: proc(path: string) -> bool {
	return strings.has_suffix(path, ".gif") || strings.has_suffix(path, ".GIF")
}

// gif_recorder_begin initializes recorder for a width by height animation at
// fps frames per second and writes the GIF89a header, global 256-color table,
// and Netscape loop extension. It returns false when width or height is outside
// 1..=65535. Destroy the recorder with gif_recorder_destroy.
gif_recorder_begin :: proc(
	recorder: ^Gif_Recorder,
	width: int,
	height: int,
	fps: int = GIF_DEFAULT_FPS,
	allocator := context.allocator,
) -> bool {
	gif_recorder_destroy(recorder)
	if width <= 0 || height <= 0 || width > 65535 || height > 65535 {
		return false
	}
	effective_fps := fps > 0 ? fps : GIF_DEFAULT_FPS
	delay := max((100 + effective_fps / 2) / effective_fps, 1)

	recorder.width = width
	recorder.height = height
	recorder.delay_centisecs = u16(min(delay, 65535))
	recorder.frame_count = 0
	recorder.encoded_frames = 0
	recorder.allocator = allocator
	recorder.raw_pixels = make([dynamic]Color, 0, width * height, allocator)
	recorder.bytes = make([dynamic]u8, 0, 4096, allocator)

	// GIF89a header.
	append(&recorder.bytes, 'G', 'I', 'F', '8', '9', 'a')
	// Logical screen descriptor: width, height, packed (GCT=1, 8-bit, 256 entries), bg=0, aspect=0.
	_gif_append_u16_le(&recorder.bytes, u16(width))
	_gif_append_u16_le(&recorder.bytes, u16(height))
	append(&recorder.bytes, 0xF7, 0x00, 0x00)

	// Global Color Table: 216 entries (6x6x6 RGB cube) + 40 grayscale ramps = 256 entries.
	_gif_append_global_palette(&recorder.bytes)

	// Netscape 2.0 application extension for infinite looping.
	append(
		&recorder.bytes,
		0x21,
		0xFF,
		0x0B,
		'N',
		'E',
		'T',
		'S',
		'C',
		'A',
		'P',
		'E',
		'2',
		'.',
		'0',
		0x03,
		0x01,
		0x00,
		0x00,
		0x00,
	)
	return true
}

// gif_recorder_destroy waits for any background write to finish, frees the
// raw and encoded buffers, and zeroes recorder.
gif_recorder_destroy :: proc(recorder: ^Gif_Recorder) {
	_gif_recorder_wait_async(recorder)
	if recorder.raw_pixels != nil {
		delete(recorder.raw_pixels)
	}
	if recorder.bytes != nil {
		delete(recorder.bytes)
	}
	recorder^ = {}
}

// gif_recorder_add_frame stages one width * height RGBA frame into recorder so
// the frame loop does not stall on LZW compression. Pending frames are LZW
// encoded when gif_recorder_bytes, gif_recorder_write_file, or
// gif_recorder_write_file_async runs. It returns false when recorder has not
// been started or pixels is too short.
gif_recorder_add_frame :: proc(recorder: ^Gif_Recorder, pixels: []Color) -> bool {
	pixel_count := recorder.width * recorder.height
	if pixel_count <= 0 || len(recorder.bytes) == 0 || len(pixels) < pixel_count {
		return false
	}
	if len(recorder.bytes) > 0 && recorder.bytes[len(recorder.bytes) - 1] == 0x3B {
		pop(&recorder.bytes)
	}
	append(&recorder.raw_pixels, ..pixels[:pixel_count])
	recorder.frame_count += 1
	return true
}

// gif_recorder_bytes encodes any staged frames and returns the completed GIF89a
// file bytes, ending with the `0x3B` trailer byte. The returned slice is
// borrowed from recorder and stays valid until the next frame is added or
// gif_recorder_destroy runs. It returns nil when no frame has been recorded.
gif_recorder_bytes :: proc(recorder: ^Gif_Recorder) -> []u8 {
	if recorder.frame_count <= 0 || len(recorder.bytes) == 0 {
		return nil
	}
	_gif_encode_pending_frames(recorder)
	if recorder.bytes[len(recorder.bytes) - 1] != 0x3B {
		append(&recorder.bytes, 0x3B)
	}
	return recorder.bytes[:]
}

@(private)
_gif_encode_pending_frames :: proc(recorder: ^Gif_Recorder) {
	pixel_count := recorder.width * recorder.height
	if pixel_count <= 0 || recorder.encoded_frames >= recorder.frame_count {
		return
	}
	if len(recorder.bytes) > 0 && recorder.bytes[len(recorder.bytes) - 1] == 0x3B {
		pop(&recorder.bytes)
	}

	state: _Gif_Lzw_State
	unencoded_start := recorder.encoded_frames
	for frame_index in unencoded_start ..< recorder.frame_count {
		raw_index := frame_index - unencoded_start
		start := raw_index * pixel_count
		end := start + pixel_count
		if end > len(recorder.raw_pixels) {
			break
		}
		frame_pixels := recorder.raw_pixels[start:end]

		// Graphic Control Extension: disposal = 1 (do not dispose), no transparency, frame delay.
		append(&recorder.bytes, 0x21, 0xF9, 0x04, 0x04)
		_gif_append_u16_le(&recorder.bytes, recorder.delay_centisecs)
		append(&recorder.bytes, 0x00, 0x00)

		// Image Descriptor: left=0, top=0, width, height, no local color table.
		append(&recorder.bytes, 0x2C)
		_gif_append_u16_le(&recorder.bytes, 0)
		_gif_append_u16_le(&recorder.bytes, 0)
		_gif_append_u16_le(&recorder.bytes, u16(recorder.width))
		_gif_append_u16_le(&recorder.bytes, u16(recorder.height))
		append(&recorder.bytes, 0x00)

		// LZW minimum code size and compressed image data sub-blocks.
		append(&recorder.bytes, u8(_GIF_MIN_CODE_SIZE))
		_gif_encode_lzw_frame(&state, &recorder.bytes, frame_pixels, recorder.width)
		append(&recorder.bytes, 0x00)
		recorder.encoded_frames += 1
	}
	clear(&recorder.raw_pixels)
}

@(private)
_gif_append_u16_le :: proc(dst: ^[dynamic]u8, value: u16) {
	append(dst, u8(value & 0xFF), u8((value >> 8) & 0xFF))
}

// _gif_append_global_palette writes a 256-color table: indices 0..215 are a
// 6x6x6 RGB cube, and indices 216..255 are a 40-step grayscale ramp for smooth
// dark UI and shadow tones.
@(private)
_gif_append_global_palette :: proc(dst: ^[dynamic]u8) {
	levels := [6]u8{0, 51, 102, 153, 204, 255}
	for red in levels {
		for green in levels {
			for blue in levels {
				append(dst, red, green, blue)
			}
		}
	}
	for step in 0 ..< 40 {
		gray := u8((step * 255 + 19) / 39)
		append(dst, gray, gray, gray)
	}
}

// _gif_quantize_pixel maps an RGBA pixel to the closest entry in the 256-color
// global palette, using a 2x2 Bayer offset to reduce banding on gradients.
@(private)
_gif_quantize_pixel :: proc(color: Color, x, y: int) -> u8 {
	r := int(color.r)
	g := int(color.g)
	b := int(color.b)

	// Near-neutral pixels check the 40-step grayscale ramp for a closer match.
	max_channel := max(r, max(g, b))
	min_channel := min(r, min(g, b))
	if max_channel - min_channel <= 10 {
		luma := (r * 77 + g * 150 + b * 29 + 128) >> 8
		gray_index := (luma * 39 + 127) / 255
		return u8(216 + clamp(gray_index, 0, 39))
	}

	bayer_2x2 := [4]int{-12, 4, 12, -4}
	dither := bayer_2x2[((y & 1) << 1) | (x & 1)]
	rq := clamp((r + dither + 25) / 51, 0, 5)
	gq := clamp((g + dither + 25) / 51, 0, 5)
	bq := clamp((b + dither + 25) / 51, 0, 5)
	return u8(rq * 36 + gq * 6 + bq)
}

// _gif_lzw_reset_table advances the generation stamp so the 64 KB hash table
// clears in O(1) without zeroing memory, except when the 16-bit counter wraps.
@(private)
_gif_lzw_reset_table :: proc(state: ^_Gif_Lzw_State) {
	state.generation += 1
	if state.generation == 0 {
		for &entry in state.table {
			entry.generation = 0
		}
		state.generation = 1
	}
	state.next_code = _GIF_FIRST_CODE
	state.code_size = _GIF_MIN_CODE_SIZE + 1
}

@(private)
_gif_lzw_emit_code :: proc(state: ^_Gif_Lzw_State, dst: ^[dynamic]u8, code: int) {
	state.bit_buffer |= u32(code) << state.bit_count
	state.bit_count += state.code_size
	for state.bit_count >= 8 {
		state.sub_block[state.sub_len] = u8(state.bit_buffer & 0xFF)
		state.sub_len += 1
		if state.sub_len == 255 {
			append(dst, 255)
			append(dst, ..state.sub_block[:])
			state.sub_len = 0
		}
		state.bit_buffer >>= 8
		state.bit_count -= 8
	}
}

@(private)
_gif_lzw_flush :: proc(state: ^_Gif_Lzw_State, dst: ^[dynamic]u8) {
	if state.bit_count > 0 {
		state.sub_block[state.sub_len] = u8(state.bit_buffer & 0xFF)
		state.sub_len += 1
		state.bit_buffer = 0
		state.bit_count = 0
	}
	if state.sub_len > 0 {
		append(dst, u8(state.sub_len))
		append(dst, ..state.sub_block[:state.sub_len])
		state.sub_len = 0
	}
}

@(private)
_gif_encode_lzw_frame :: proc(
	state: ^_Gif_Lzw_State,
	dst: ^[dynamic]u8,
	pixels: []Color,
	width: int,
) {
	state.bit_buffer = 0
	state.bit_count = 0
	state.sub_len = 0
	_gif_lzw_reset_table(state)
	_gif_lzw_emit_code(state, dst, _GIF_CLEAR_CODE)

	prefix := u32(_gif_quantize_pixel(pixels[0], 0, 0))
	row_width := max(width, 1)
	for index in 1 ..< len(pixels) {
		x := index % row_width
		y := index / row_width
		symbol := u32(_gif_quantize_pixel(pixels[index], x, y))
		key := (prefix << 8) | symbol
		slot := ((key * 0x1E35A7BD) >> (32 - _GIF_HASH_BITS)) & _GIF_HASH_MASK

		found := false
		for {
			entry := &state.table[slot]
			if entry.generation != state.generation {
				break
			}
			if entry.key == key {
				prefix = u32(entry.code)
				found = true
				break
			}
			slot = (slot + 1) & _GIF_HASH_MASK
		}
		if found {
			continue
		}

		_gif_lzw_emit_code(state, dst, int(prefix))
		if state.next_code <= _GIF_MAX_CODE {
			state.table[slot] = _Gif_Lzw_Hash_Entry {
				generation = state.generation,
				code       = u16(state.next_code),
				key        = key,
			}
			if state.next_code == (1 << state.code_size) && state.code_size < 12 {
				state.code_size += 1
			}
			state.next_code += 1
		} else {
			_gif_lzw_emit_code(state, dst, _GIF_CLEAR_CODE)
			_gif_lzw_reset_table(state)
		}
		prefix = symbol
	}

	_gif_lzw_emit_code(state, dst, int(prefix))
	_gif_lzw_emit_code(state, dst, _GIF_END_CODE)
	_gif_lzw_flush(state, dst)
}
