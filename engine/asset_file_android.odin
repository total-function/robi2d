#+build linux:android
package engine

import "core:os"
import "core:strings"

// Reads a whole file from the APK assets or from the app files directory. The
// APK assets live under `/android_asset`, so try that root first, then the
// plain path. The caller owns `data` and frees it with the same `allocator`.
@(private)
@(require_results)
_asset_read_file :: proc(
	path: string,
	allocator := context.temp_allocator,
) -> (
	data: []byte,
	err: Asset_Error,
) {
	asset_path, join_error := strings.concatenate(
		{ANDROID_ASSET_ROOT, "/", path},
		context.temp_allocator,
	)
	if join_error == nil {
		contents, os_err := os.read_entire_file(asset_path, allocator)
		if os_err == nil {
			return contents, {}
		}
	}

	contents, os_err := os.read_entire_file(path, allocator)
	if os_err != nil {
		return nil, _asset_error_from_os(path, os_err)
	}
	return contents, {}
}

@(private)
ANDROID_ASSET_ROOT :: "/android_asset"
