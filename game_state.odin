package kill_the_sun_prot

import k2 "karl2d"

Camera :: k2.Camera

Game_State :: struct {
	screen_size: Vec2,
	frame_time:  f32,
    mouse_screen_position: Vec2,
	mouse_world_position:  Vec2,
    camera: Camera
}

game_state: Game_State

game_state_update :: proc() {
	game_state.screen_size = Vec2{f32(k2.get_screen_width()), f32(k2.get_screen_height())}
    game_state.frame_time = k2.get_frame_time()
    game_state.mouse_screen_position = k2.get_mouse_position()
    game_state.mouse_world_position = k2.screen_to_world(k2.get_mouse_position(), game_state.camera)
}
