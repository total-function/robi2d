#+build js
package engine

// _asset_read_file reports an unreadable file on web, because core:os is not
// available and karl2d has no file system there. Assets that use #load still
// work, because their bytes are embedded at build time.
@(private)
@(require_results)
_asset_read_file :: proc(
	path: string,
	allocator := context.temp_allocator,
) -> (
	data: []byte,
	err: Asset_Error,
) {
	_ = allocator
	return nil, Asset_Error{kind = .File_Unreadable, path = path}
}
