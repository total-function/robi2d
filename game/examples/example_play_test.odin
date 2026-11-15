#+build !js
package game

import "core:testing"

@(test)
example_play_key_set_reads_names :: proc(t: ^testing.T) {
	// Given a list of key names
	// When the keys resolve
	keys := example_play_key_set([]string{"W", "Left"}, "test")

	// Then both keys are set
	testing.expect(t, .W in keys)
	testing.expect(t, .Left in keys)
}
