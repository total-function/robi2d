package engine

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:io"
import "core:os"

// Why a save or load failed. The zero value means success.
Save_Error_Kind :: enum {
	None,
	Not_Found,
	Invalid_Data,
	Version_Too_New,
	Read_Failed,
	Write_Failed,
	Out_Of_Memory,
}

// A failed save or load. The zero value means success.
//
// `path` points at the string the save call received, so it stays valid only
// while that string lives. Copy it when the error outlives the call.
// `saved_version` and `current_version` are set for `Version_Too_New`, so the
// message can name both versions.
Save_Error :: struct {
	kind:            Save_Error_Kind,
	path:            string,
	saved_version:   u32,
	current_version: u32,
}

// Save_Envelope is the JSON shape written to disk. `version` says which layout
// the `data` field uses, and `data` holds the game type.
Save_Envelope :: struct($T: typeid) {
	// version is the game's data version. The engine compares it with the
	// current version passed to save_decode.
	version: u32,
	// data is the game-owned value.
	data:    T,
}

// save_error_ok returns true when the save or load succeeded.
save_error_ok :: proc(err: Save_Error) -> bool {
	return err.kind == .None
}

// save_error_format writes a one-line message such as
// `save "settings.json": file does not exist` into `buf` and returns the
// written slice. A version error names the saved and supported versions.
save_error_format :: proc(err: Save_Error, buf: []u8) -> string {
	if save_error_ok(err) {
		return ""
	}
	if len(err.path) == 0 {
		if err.kind == .Version_Too_New {
			return fmt.bprintf(
				buf,
				"save data: version %d is newer than supported version %d",
				err.saved_version,
				err.current_version,
			)
		}
		return fmt.bprintf(buf, "%s", _save_error_kind_text(err.kind))
	}
	if err.kind == .Version_Too_New {
		return fmt.bprintf(
			buf,
			"save %q: version %d is newer than supported version %d",
			err.path,
			err.saved_version,
			err.current_version,
		)
	}
	return fmt.bprintf(buf, "save %q: %s", err.path, _save_error_kind_text(err.kind))
}

@(private)
_save_error_kind_text :: proc(kind: Save_Error_Kind) -> string {
	switch kind {
	case .None:
		return "no error"
	case .Not_Found:
		return "file does not exist"
	case .Invalid_Data:
		return "invalid save data"
	case .Version_Too_New:
		return "version is newer than supported"
	case .Read_Failed:
		return "file cannot be read"
	case .Write_Failed:
		return "file cannot be written"
	case .Out_Of_Memory:
		return "out of memory"
	}
	return "unknown error"
}

// save_encode wraps `data` in a Save_Envelope with `version` and returns the
// JSON bytes. The caller owns the bytes and frees them with `delete(bytes,
// allocator)` using the same allocator. Pass a caller allocator when the bytes
// must outlive the current frame.
save_encode :: proc(
	data: $T,
	version: u32,
	allocator := context.allocator,
) -> (
	bytes: []byte,
	err: Save_Error,
) {
	envelope := Save_Envelope(T) {
		version = version,
		data    = data,
	}
	encoded, marshal_error := json.marshal(envelope, allocator = allocator)
	if marshal_error != nil {
		return nil, Save_Error{kind = .Invalid_Data}
	}
	return encoded, {}
}

// save_decode reads a Save_Envelope from `bytes` and copies its data into
// `dst`. The returned version is the saved version, so the game can migrate
// older data. A saved version newer than `current_version` fails with
// `Version_Too_New`, and `dst` stays at the zero value on every failure.
//
// If T holds strings or slices, unmarshal allocates them from `allocator`. The
// caller owns those fields and frees them with the same allocator.
save_decode :: proc(
	bytes: []byte,
	dst: ^$T,
	current_version: u32,
	allocator := context.allocator,
) -> (
	saved_version: u32,
	err: Save_Error,
) {
	assert(dst != nil, "save_decode: dst is nil")
	dst^ = {}

	envelope: Save_Envelope(T)
	unmarshal_error := json.unmarshal(bytes, &envelope, allocator = allocator)
	if unmarshal_error != nil {
		dst^ = {}
		if _save_unmarshal_is_out_of_memory(unmarshal_error) {
			return 0, Save_Error{kind = .Out_Of_Memory}
		}
		return 0, Save_Error{kind = .Invalid_Data}
	}

	if envelope.version > current_version {
		dst^ = {}
		return envelope.version, Save_Error{kind = .Version_Too_New, saved_version = envelope.version, current_version = current_version}
	}

	dst^ = envelope.data
	return envelope.version, {}
}

// save_write_file encodes `data` with `version` and writes it to `path`. The
// game chooses the path. The bytes are freed before returning, so the caller
// keeps nothing.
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

	if write_error := os.write_entire_file(path, bytes); write_error != nil {
		return Save_Error{kind = _save_error_kind_from_os(write_error, .Write_Failed), path = path}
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
_save_unmarshal_is_out_of_memory :: proc(err: json.Unmarshal_Error) -> bool {
	json_error, is_json_error := err.(json.Error)
	return is_json_error && json_error == .Out_Of_Memory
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
