package engine

import "core:strconv"

// SCREENSHOT_DEFAULT_FRAME is the frame captured when `--shot` is given without
// `--shot-frame`. It gives the scene a moment to settle.
SCREENSHOT_DEFAULT_FRAME :: 30

// Screenshot_Args holds the command line screenshot request.
Screenshot_Args :: struct {
	path:    string,
	frame:   int,
	enabled: bool,
}

// screenshot_parse_args reads `--shot <path>` and `--shot-frame <n>` from the
// process arguments. Unknown arguments are ignored. A missing `--shot-frame`
// uses SCREENSHOT_DEFAULT_FRAME. Pass `args` only for tests; the default reads
// the process arguments, which are empty on web.
screenshot_parse_args :: proc(args: []string = nil) -> Screenshot_Args {
	arguments := args
	if arguments == nil {
		arguments = _screenshot_process_args()
	}
	result := Screenshot_Args {
		frame = SCREENSHOT_DEFAULT_FRAME,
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
		}
		index += 1
	}
	result.enabled = result.path != ""
	return result
}
