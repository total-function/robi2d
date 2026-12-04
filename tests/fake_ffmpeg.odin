package main

import "core:os"
import "core:path/filepath"
import "core:strings"

// fake_ffmpeg stands in for ffmpeg in the assetlib tests.
//
// The file name selects the behavior:
//   *_ok      writes a small valid Ogg page
//   *_fail    exits with status 1
//   *_garbage writes junk and exits with status 0
//
// `make test-tools` builds one binary per mode. The tests run them directly, so
// no test copies an executable while another test forks.
main :: proc() {
	if len(os.args) < 2 {
		os.exit(2)
	}
	name := strings.to_lower(filepath.base(os.args[0]))
	out := os.args[len(os.args) - 1]
	switch {
	case strings.contains(name, "fail"):
		os.exit(1)
	case strings.contains(name, "garbage"):
		if os.write_entire_file(out, []byte{'g', 'a', 'r', 'b', 'a', 'g', 'e'}) != nil {
			os.exit(2)
		}
	case:
		// One Ogg page with a junk serial, a junk checksum, and a four-byte
		// body. audio_write_ogg_file sets the fixed serial and every CRC, so
		// the exact bytes here do not matter as long as the page structure is
		// valid.
		page := [32]u8 {
			'O',
			'g',
			'g',
			'S',
			0,
			2,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0,
			0xAA,
			0xBB,
			0xCC,
			0xDD,
			1,
			0,
			0,
			0,
			0x11,
			0x22,
			0x33,
			0x44,
			1,
			4,
			1,
			2,
			3,
			4,
		}
		if os.write_entire_file(out, page[:]) != nil {
			os.exit(2)
		}
	}
}
