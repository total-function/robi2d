#+build js
package engine

// save_write_file reports a write failure on web, because core:os is not
// available and the engine has no browser storage backend yet.
save_write_file :: proc(
	path: string,
	data: $T,
	version: u32,
	allocator := context.allocator,
) -> (
	err: Save_Error,
) {
	_ = data
	_ = version
	_ = allocator
	return Save_Error{kind = .Write_Failed, path = path}
}

// save_read_file reports a missing file on web and leaves `dst` at the zero
// value, so first run takes the normal default path.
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
	_ = current_version
	_ = allocator
	return 0, Save_Error{kind = .Not_Found, path = path}
}
