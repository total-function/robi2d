package main

import "core:os"
import "core:path/filepath"
import "core:strings"

// fake_ffmpeg stands in for ffmpeg in the assetlib tests.
//
// The encoder command passes the output path as its last argument. The file
// name selects the behavior:
//   *_ok      copies source.ogg from its own directory to the output
//   *_fail    exits with status 1
//   *_garbage writes junk and exits with status 0
//
// The tests copy this binary into a temp directory under one of those names and
// put source.ogg beside it. That keeps each test isolated, so the tests still
// run in parallel.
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
		source_path, join_err := os.join_path(
			{filepath.dir(os.args[0]), "source.ogg"},
			context.temp_allocator,
		)
		if join_err != nil {
			os.exit(2)
		}
		data, read_err := os.read_entire_file(source_path, context.allocator)
		if read_err != nil {
			os.exit(2)
		}
		defer delete(data)
		if os.write_entire_file(out, data) != nil {
			os.exit(2)
		}
	}
}
