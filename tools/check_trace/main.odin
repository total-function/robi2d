// check_trace checks a play trace against a scenario's expect block.
//
// Usage: check_trace <trace.jsonl> <scenario.json>
//
// `final` compares the last frame. `min` requires every frame to be at or above
// the value. `max` requires every frame to be at or below the value. `reached`
// requires at least one frame to reach the value.
package main

import "core:os"

main :: proc() {
	os.exit(check_trace_run(os.args[1:]))
}
