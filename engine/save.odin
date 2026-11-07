package engine

import "core:encoding/json"
import "core:fmt"

// SAVE_ROOT_DEFAULT is the relative save root used when no override is set.
SAVE_ROOT_DEFAULT :: ".saves"
// SAVE_ROOT_ENV names the environment variable that overrides the save root.
SAVE_ROOT_ENV :: "ROBI2D_SAVE_ROOT"
// SAVE_DIR_FLAG is the command-line flag that overrides the save root.
SAVE_DIR_FLAG :: "--save-dir"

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

// save_write_file and save_read_file live in save_file.odin (desktop) and
// save_file_web.odin (web stub), because core:os is not available on js/wasm.

@(private)
_save_unmarshal_is_out_of_memory :: proc(err: json.Unmarshal_Error) -> bool {
	json_error, is_json_error := err.(json.Error)
	return is_json_error && json_error == .Out_Of_Memory
}
