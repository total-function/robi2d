#+build !js
package game

import "core:testing"
import "robi2d:engine"

@(private)
_expect_scene_callbacks :: proc(
	t: ^testing.T,
	scene: engine.Scene(Game_Scene_Data, Game_Data),
	name: string,
) {
	testing.expectf(t, scene.scene_init != nil, "%s scene_init", name)
	testing.expectf(t, scene.scene_update != nil, "%s scene_update", name)
	testing.expectf(t, scene.scene_draw != nil, "%s scene_draw", name)
	testing.expectf(t, scene.scene_destroy != nil, "%s scene_destroy", name)
}

@(test)
template_wires_every_scene_callback :: proc(t: ^testing.T) {
	_expect_scene_callbacks(t, menu_scene_create(), "menu")
	_expect_scene_callbacks(t, play_scene_create(), "play")
}
