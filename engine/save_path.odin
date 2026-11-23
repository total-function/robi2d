#+build !js
package engine

import "base:runtime"
import "core:fmt"
import "core:os"
import "core:path/filepath"

// save_path returns the path for an app file under the configured save root.
// The root comes from --save-dir, then ROBI2D_SAVE_ROOT, then .saves. The path
// uses `allocator`, which defaults to the temp allocator. The caller owns the
// returned path.
save_path :: proc(
	app_name: string,
	file_name: string,
	allocator := context.temp_allocator,
) -> (
	path: string,
	err: Save_Error,
) {
	root, root_owned := _save_root_from_config(allocator)
	if len(root) == 0 {
		root = SAVE_ROOT_DEFAULT
	}
	path, err = _save_path_join(root, app_name, file_name, allocator)
	if root_owned {
		delete(root, allocator)
	}
	return path, err
}

// _save_root_from_config returns the configured root. owned is true only for
// the environment clone, which the caller frees with allocator. A --save-dir
// value points into os.args, so it is not owned.
@(private)
_save_root_from_config :: proc(allocator: runtime.Allocator) -> (root: string, owned: bool) {
	if value, found := _save_arg_value(os.args, SAVE_DIR_FLAG); found {
		if len(value) > 0 {
			return value, false
		}
		fmt.eprintln("save: --save-dir needs a directory; using the next source")
	}
	if value, found := os.lookup_env(SAVE_ROOT_ENV, allocator); found {
		if len(value) > 0 {
			return value, true
		}
		delete(value, allocator)
	}
	return "", false
}

@(private)
_save_arg_value :: proc(args: []string, flag: string) -> (value: string, found: bool) {
	for index := 1; index < len(args); index += 1 {
		arg := args[index]
		if arg == flag {
			if index + 1 < len(args) {
				return args[index + 1], true
			}
			return "", true
		}
		if len(arg) > len(flag) && arg[:len(flag)] == flag && arg[len(flag)] == '=' {
			return arg[len(flag) + 1:], true
		}
	}
	return "", false
}

@(private)
_save_path_join :: proc(
	root: string,
	app_name: string,
	file_name: string,
	allocator: runtime.Allocator,
) -> (
	path: string,
	err: Save_Error,
) {
	joined, join_error := filepath.join({root, app_name, file_name}, allocator)
	if join_error != nil {
		return "", Save_Error{kind = .Out_Of_Memory}
	}
	return joined, {}
}
