#+build !js
package engine

import "base:runtime"
import "core:io"
import "core:os"

// _asset_error_from_os maps an OS read error to an asset error. The file reads
// live in asset_file_desktop.odin and asset_file_android.odin.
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
