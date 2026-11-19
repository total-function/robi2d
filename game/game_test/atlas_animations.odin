package game_test

import "../../engine"
import "base:runtime"

// The asset pack atlas holds animation frames as named tiles. The pack
// descriptor has no animation entries, so the demo builds each named animation
// from its frame tiles at load time.

game_test_imp_walk_frames := [?]string{"imp_0", "imp_1", "imp_2", "imp_3", "imp_4"}
game_test_imp_idle_frames := [?]string{"imp_0", "imp_2"}
game_test_imp_attack_frames := [?]string{"imp_0", "imp_1", "imp_2", "imp_3"}
game_test_water_drop_frames := [?]string{"water_0", "water_1"}
game_test_spinner_frames := [?]string{"spinner_0", "spinner_1", "spinner_2", "spinner_3"}
game_test_flag_red_frames := [?]string{"flag_0", "flag_1"}

game_test_animation :: proc(
	atlas: engine.Texture_Atlas,
	name: string,
	allocator: runtime.Allocator,
) -> (
	animation: engine.Texture_Atlas_Animation,
	found: bool,
) {
	frames: []string
	mode: engine.Texture_Atlas_Animation_Type = .Forward
	speed: f32 = 8
	switch name {
	case "imp_blue_walk":
		frames = game_test_imp_walk_frames[:]
		mode = .Forward
		speed = 6
	case "imp_blue_idle":
		frames = game_test_imp_idle_frames[:]
		mode = .Ping_Pong_Forward
		speed = 3
	case "imp_blue_attack":
		frames = game_test_imp_attack_frames[:]
		mode = .Forward
		speed = 12
	case "water_drop":
		frames = game_test_water_drop_frames[:]
		mode = .Ping_Pong_Forward
		speed = 2
	case "spinner":
		frames = game_test_spinner_frames[:]
		mode = .Forward
		speed = 8
	case "flag_red":
		frames = game_test_flag_red_frames[:]
		mode = .Ping_Pong_Forward
		speed = 2
	case:
		return {}, false
	}

	sources := make([]engine.Rect, len(frames), allocator)
	origins := make([]engine.Vec2, len(frames), allocator)
	for frame_name, i in frames {
		tile, tile_found := engine.texture_atlas_get_tile(atlas, frame_name)
		if !tile_found {
			return {}, false
		}
		sources[i] = tile.source
		origins[i] = tile.origin
	}
	return engine.Texture_Atlas_Animation {
			sources = sources,
			origins = origins,
			animation_type = mode,
			animation_speed = speed,
		},
		true
}
