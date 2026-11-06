#+build !js
package engine

import "base:runtime"
import "core:io"
import "core:os"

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
