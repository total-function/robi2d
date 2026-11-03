package game

import "core:testing"

@(test)
main_scene_wires_every_callback :: proc(t: ^testing.T) {
	// When the template creates its scene
	scene := main_scene_create()

	// Then every lifecycle callback is set
	testing.expect(t, scene.scene_init != nil, "expected scene_init")
	testing.expect(t, scene.scene_update != nil, "expected scene_update")
	testing.expect(t, scene.scene_draw != nil, "expected scene_draw")
	testing.expect(t, scene.scene_destroy != nil, "expected scene_destroy")
}
