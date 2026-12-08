package engine

import "core:fmt"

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

// asset_error_ok returns true when the load or create succeeded.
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

// Reads and OS error helpers live in asset_file_desktop.odin,
// asset_file_android.odin, and asset_file_web.odin, because core:os is not
// available on js/wasm and Android reads APK assets under `/android_asset`.
