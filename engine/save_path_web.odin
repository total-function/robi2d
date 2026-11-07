#+build js
package engine

import "core:strings"

// save_path builds the default save path on web. Saves still fail because the
// engine has no browser storage backend yet.
save_path :: proc(
	app_name: string,
	file_name: string,
	allocator := context.temp_allocator,
) -> (
	path: string,
	err: Save_Error,
) {
	joined, join_error := strings.concatenate(
		{SAVE_ROOT_DEFAULT, "/", app_name, "/", file_name},
		allocator,
	)
	if join_error != nil {
		return "", Save_Error{kind = .Out_Of_Memory}
	}
	return joined, {}
}
