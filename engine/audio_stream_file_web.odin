#+build js
package engine

// _audio_stream_check_file skips the file probe on web. karl2d's web file
// system is a stub, so the load call reports the failure.
@(private)
_audio_stream_check_file :: proc(filename: string) -> (err: Asset_Error, ok: bool) {
	_ = filename
	return {}, true
}
