#+build !js
package engine

import "base:runtime"
import "core:fmt"
import "core:io"
import "core:os"
import "core:path/filepath"

// save_write_file encodes `data` with `version` and writes it to `path`. The
// game chooses the path. The bytes are freed before returning, so the caller
// keeps nothing.
//
// The write is atomic: it writes `path.tmp` first, then renames it over `path`.
// A crash during the write leaves the old file intact.
save_write_file :: proc(
	path: string,
	data: $T,
	version: u32,
	allocator := context.allocator,
) -> (
	err: Save_Error,
) {
	bytes, encode_error := save_encode(data, version, allocator)
	if !save_error_ok(encode_error) {
		encode_error.path = path
		return encode_error
	}
	defer delete(bytes, allocator)

	parent := filepath.dir(path)
	if len(parent) > 0 && parent != "." {
		if directory_error := os.make_directory_all(parent);
		   directory_error != nil && directory_error != .Exist {
			return Save_Error {
				kind = _save_error_kind_from_os(directory_error, .Write_Failed),
				path = path,
			}
		}
	}

	temporary_path := fmt.tprintf("%s.tmp", path)
	if write_error := os.write_entire_file(temporary_path, bytes); write_error != nil {
		_ = os.remove(temporary_path)
		return Save_Error{kind = _save_error_kind_from_os(write_error, .Write_Failed), path = path}
	}
	if rename_error := os.rename(temporary_path, path); rename_error != nil {
		_ = os.remove(temporary_path)
		return Save_Error {
			kind = _save_error_kind_from_os(rename_error, .Write_Failed),
			path = path,
		}
	}
	return {}
}

// save_read_file reads `path` and decodes it into `dst`. A missing file returns
// `Not_Found` and leaves `dst` at the zero value. It does not assert. The
// returned version is the saved version, so the game can migrate older data.
// The game chooses the path, and the read buffer is freed before returning.
save_read_file :: proc(
	path: string,
	dst: ^$T,
	current_version: u32,
	allocator := context.allocator,
) -> (
	saved_version: u32,
	err: Save_Error,
) {
	assert(dst != nil, "save_read_file: dst is nil")
	dst^ = {}

	contents, read_error := os.read_entire_file(path, allocator)
	if read_error != nil {
		return 0, Save_Error {
			kind = _save_error_kind_from_os(read_error, .Read_Failed),
			path = path,
		}
	}
	defer delete(contents, allocator)

	decoded_version, decode_error := save_decode(contents, dst, current_version, allocator)
	if !save_error_ok(decode_error) {
		dst^ = {}
		decode_error.path = path
		return decoded_version, decode_error
	}
	return decoded_version, {}
}

@(private)
_save_error_kind_from_os :: proc(err: os.Error, fallback: Save_Error_Kind) -> Save_Error_Kind {
	switch variant in err {
	case os.General_Error:
		return .Not_Found if variant == .Not_Exist else fallback
	case runtime.Allocator_Error:
		return .Out_Of_Memory if variant == .Out_Of_Memory else fallback
	case os.Platform_Error, io.Error:
	}
	return fallback
}
