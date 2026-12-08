#+build !js
#+build !linux:android
package engine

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
