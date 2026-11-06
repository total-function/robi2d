#+build !js
package engine

import "core:os"

// _audio_stream_check_file opens and closes the file, so a missing file is
// reported before the decoder runs.
@(private)
_audio_stream_check_file :: proc(filename: string) -> (err: Asset_Error, ok: bool) {
	file, open_err := os.open(filename)
	if open_err != nil {
		return _asset_error_from_os(filename, open_err), false
	}
	os.close(file)
	return {}, true
}
