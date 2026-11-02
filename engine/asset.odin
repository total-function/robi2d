package engine

import "base:runtime"
import "core:fmt"
import "core:io"
import "core:os"

// Why a load or create failed. Callers branch on the kind, for example to show
// "missing asset" or "please restart" to the player.
Asset_Error_Kind :: enum {
	None,
	File_Not_Found,
	File_Unreadable,
	Out_Of_Memory,
	Invalid_Data,
	Create_Failed,
	// Option_Mismatch: the cache already holds this path with other load options.
	Option_Mismatch,
}

// A failed load or create. The zero value means success.
//
// `path` points at the string the load call received, so it stays valid only
// while that string lives. Copy it when the error outlives the call.
Asset_Error :: struct {
	kind: Asset_Error_Kind,
	path: string,
}

asset_error_ok :: proc(err: Asset_Error) -> bool {
	return err.kind == .None
}

// Writes a one-line message such as `load "player.png": file does not exist`
// into `buf` and returns the written slice.
asset_error_format :: proc(err: Asset_Error, buf: []u8) -> string {
	if asset_error_ok(err) {
		return ""
	}
	if len(err.path) == 0 {
		return fmt.bprintf(buf, "%s", _asset_error_kind_text(err.kind))
	}
	return fmt.bprintf(buf, "load %q: %s", err.path, _asset_error_kind_text(err.kind))
}

@(private)
_asset_error_kind_text :: proc(kind: Asset_Error_Kind) -> string {
	switch kind {
	case .None:
		return "no error"
	case .File_Not_Found:
		return "file does not exist"
	case .File_Unreadable:
		return "file cannot be read"
	case .Out_Of_Memory:
		return "out of memory"
	case .Invalid_Data:
		return "invalid file data"
	case .Create_Failed:
		return "resource creation failed"
	case .Option_Mismatch:
		return "path is cached with other load options"
	}
	return "unknown error"
}

// Reads a whole file and maps the OS error to an asset error. The caller owns
// `data` and frees it with the same `allocator`.
@(private)
@(require_results)
_asset_read_file :: proc(
	path: string,
	allocator := context.temp_allocator,
) -> (
	data: []byte,
	err: Asset_Error,
) {
	contents, os_err := os.read_entire_file(path, allocator)
	if os_err != nil {
		return nil, _asset_error_from_os(path, os_err)
	}
	return contents, {}
}

@(private)
@(require_results)
_asset_error_from_os :: proc(path: string, os_err: os.Error) -> Asset_Error {
	kind := Asset_Error_Kind.File_Unreadable
	switch e in os_err {
	case os.General_Error:
		kind = .File_Not_Found if e == .Not_Exist else .File_Unreadable
	case runtime.Allocator_Error:
		kind = .Out_Of_Memory if e == .Out_Of_Memory else .File_Unreadable
	case os.Platform_Error, io.Error:
	}
	return Asset_Error{kind = kind, path = path}
}
