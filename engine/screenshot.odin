package engine

import "core:fmt"
import "core:strconv"
import "core:strings"

// SCREENSHOT_DEFAULT_FRAME is the frame captured when `--shot` is given without
// `--shot-frame`. It gives the scene a moment to settle.
SCREENSHOT_DEFAULT_FRAME :: 30

// Screenshot_Args holds the command line screenshot request.
// `frames` is the number of consecutive frames to capture starting at `frame`.
Screenshot_Args :: struct {
	path:    string,
	frame:   int,
	frames:  int,
	enabled: bool,
}

// screenshot_parse_args reads `--shot <path>`, `--shot-frame <n>`, and
// `--shot-frames <count>` from the process arguments. Unknown arguments are
// ignored. A missing `--shot-frame` uses SCREENSHOT_DEFAULT_FRAME, and a
// missing `--shot-frames` defaults to 1. Pass `args` only for tests; the
// default reads the process arguments, which are empty on web.
screenshot_parse_args :: proc(args: []string = nil) -> Screenshot_Args {
	arguments := args
	if arguments == nil {
		arguments = _screenshot_process_args()
	}
	result := Screenshot_Args {
		frame  = SCREENSHOT_DEFAULT_FRAME,
		frames = 1,
	}
	index := 1
	for index < len(arguments) {
		switch arguments[index] {
		case "--shot":
			if index + 1 < len(arguments) {
				result.path = arguments[index + 1]
				index += 1
			}
		case "--shot-frame":
			if index + 1 < len(arguments) {
				if frame, ok := strconv.parse_int(arguments[index + 1]); ok {
					result.frame = max(frame, 1)
				}
				index += 1
			}
		case "--shot-frames":
			if index + 1 < len(arguments) {
				if frames, ok := strconv.parse_int(arguments[index + 1]); ok {
					result.frames = max(frames, 1)
				}
				index += 1
			}
		}
		index += 1
	}
	result.enabled = result.path != ""
	return result
}

// screenshot_sequence_path formats the output path for frame `index` (0-based)
// in a sequence of `total_frames`. A single-frame capture (`total_frames <= 1`)
// returns `base_path` unchanged. A multi-frame capture inserts `_XXXX` before
// `.png`, or appends `_XXXX.png` when `base_path` ends with `/`. The caller
// owns a newly formatted path through `allocator`.
screenshot_sequence_path :: proc(
	base_path: string,
	index: int,
	total_frames: int,
	allocator := context.temp_allocator,
) -> string {
	if total_frames <= 1 || len(base_path) == 0 {
		return base_path
	}
	frame_number := max(index, 0) + 1
	if strings.has_suffix(base_path, "/") {
		return fmt.aprintf("%sframe_%04d.png", base_path, frame_number, allocator = allocator)
	}
	if strings.has_suffix(base_path, ".png") {
		stem := base_path[:len(base_path) - 4]
		return fmt.aprintf("%s_%04d.png", stem, frame_number, allocator = allocator)
	}
	return fmt.aprintf("%s_%04d.png", base_path, frame_number, allocator = allocator)
}
