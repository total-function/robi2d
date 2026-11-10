package assetlib

import "base:runtime"
import "core:math"
import "core:os"

// Wav_Write_Error names a recoverable WAV build or write failure.
Wav_Write_Error :: enum {
	None,
	Invalid_Sample_Rate,
	Invalid_Channels,
	Invalid_Sample_Count,
	Invalid_Sample,
	Allocation_Failed,
	File_Write_Failed,
}

// wav_write_error_string returns a short message for a WAV write error.
wav_write_error_string :: proc(err: Wav_Write_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Sample_Rate:
		return "sample rate must be greater than zero"
	case .Invalid_Channels:
		return "channels must be one or two"
	case .Invalid_Sample_Count:
		return "sample count does not fill whole frames"
	case .Invalid_Sample:
		return "float sample is not finite"
	case .Allocation_Failed:
		return "allocation failed"
	case .File_Write_Failed:
		return "file write failed"
	}
	return "unknown WAV write error"
}

// wav_write_float writes interleaved float samples as PCM16.
//
// The valid input range is -1.0 to 1.0. Each finite sample is clamped to that
// range, multiplied by 32767, then truncated toward zero. A non-finite sample
// (NaN or infinity) returns .Invalid_Sample without touching the file. Channels
// must be 1 or 2. The caller passes stereo samples interleaved left then right.
wav_write_float :: proc(
	path: string,
	samples: []f32,
	sample_rate, channels: int,
	allocator := context.allocator,
) -> (
	ok: bool,
	err: Wav_Write_Error,
) {
	if !_wav_write_valid_format(sample_rate, channels, len(samples)) {
		return false, _wav_write_format_error(sample_rate, channels, len(samples))
	}
	for sample in samples {
		if !_wav_write_sample_finite(sample) {
			return false, .Invalid_Sample
		}
	}
	data, data_err := _wav_write_allocate_file(len(samples) * 2, allocator)
	if data_err != .None {
		return false, data_err
	}
	defer delete(data, allocator)

	offset := _wav_write_header(data, sample_rate, channels, len(samples) * 2)
	for sample in samples {
		clamped := clamp(sample, -1.0, 1.0)
		value := i16(math.trunc_f32(clamped * 32767.0))
		_wav_write_store_i16le(data[offset:], value)
		offset += 2
	}

	write_err := os.write_entire_file(path, data)
	if write_err != nil {
		return false, .File_Write_Failed
	}
	return true, .None
}

// wav_write_i16 writes interleaved signed 16-bit samples as PCM16.
//
// Channels must be 1 or 2. The caller passes stereo samples interleaved left
// then right.
wav_write_i16 :: proc(
	path: string,
	samples: []i16,
	sample_rate, channels: int,
	allocator := context.allocator,
) -> (
	ok: bool,
	err: Wav_Write_Error,
) {
	if !_wav_write_valid_format(sample_rate, channels, len(samples)) {
		return false, _wav_write_format_error(sample_rate, channels, len(samples))
	}
	data, data_err := _wav_write_allocate_file(len(samples) * 2, allocator)
	if data_err != .None {
		return false, data_err
	}
	defer delete(data, allocator)

	offset := _wav_write_header(data, sample_rate, channels, len(samples) * 2)
	for sample in samples {
		_wav_write_store_i16le(data[offset:], sample)
		offset += 2
	}

	write_err := os.write_entire_file(path, data)
	if write_err != nil {
		return false, .File_Write_Failed
	}
	return true, .None
}

@(private)
_wav_write_valid_format :: proc(sample_rate, channels, sample_count: int) -> bool {
	return sample_rate > 0 && (channels == 1 || channels == 2) && sample_count % channels == 0
}

@(private)
_wav_write_sample_finite :: proc(sample: f32) -> bool {
	return !math.is_nan(sample) && !math.is_inf(sample)
}

@(private)
_wav_write_format_error :: proc(sample_rate, channels, sample_count: int) -> Wav_Write_Error {
	if sample_rate <= 0 {
		return .Invalid_Sample_Rate
	}
	if channels != 1 && channels != 2 {
		return .Invalid_Channels
	}
	if sample_count % channels != 0 {
		return .Invalid_Sample_Count
	}
	return .None
}

@(private)
_wav_write_allocate_file :: proc(
	data_size: int,
	allocator: runtime.Allocator,
) -> (
	data: []u8,
	err: Wav_Write_Error,
) {
	result, alloc_err := make([]u8, 44 + data_size, allocator)
	if alloc_err != nil {
		return nil, .Allocation_Failed
	}
	return result, .None
}

@(private)
_wav_write_header :: proc(data: []u8, sample_rate, channels, data_size: int) -> int {
	block_align := channels * 2
	byte_rate := sample_rate * block_align

	copy(data[0:4], "RIFF")
	_wav_write_store_u32le(data[4:8], u32(36 + data_size))
	copy(data[8:12], "WAVE")
	copy(data[12:16], "fmt ")
	_wav_write_store_u32le(data[16:20], 16)
	_wav_write_store_u16le(data[20:22], 1)
	_wav_write_store_u16le(data[22:24], u16(channels))
	_wav_write_store_u32le(data[24:28], u32(sample_rate))
	_wav_write_store_u32le(data[28:32], u32(byte_rate))
	_wav_write_store_u16le(data[32:34], u16(block_align))
	_wav_write_store_u16le(data[34:36], 16)
	copy(data[36:40], "data")
	_wav_write_store_u32le(data[40:44], u32(data_size))
	return 44
}

@(private)
_wav_write_store_u16le :: proc(dst: []u8, value: u16) {
	dst[0] = u8(value)
	dst[1] = u8(value >> 8)
}

@(private)
_wav_write_store_u32le :: proc(dst: []u8, value: u32) {
	dst[0] = u8(value)
	dst[1] = u8(value >> 8)
	dst[2] = u8(value >> 16)
	dst[3] = u8(value >> 24)
}

@(private)
_wav_write_store_i16le :: proc(dst: []u8, value: i16) {
	bits := u16(value)
	dst[0] = u8(bits)
	dst[1] = u8(bits >> 8)
}
