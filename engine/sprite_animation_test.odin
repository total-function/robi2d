#+build !js
package engine

import "core:testing"

@(private)
_sprite_animation_test_sources := [2]Rect{{0, 0, 16, 16}, {16, 0, 16, 16}}
@(private)
_sprite_animation_test_origins := [2]Vec2{{0, 0}, {0, 0}}

@(private)
_sprite_animation_test_animation :: proc() -> Texture_Atlas_Animation {
	return {
		sources = _sprite_animation_test_sources[:],
		origins = _sprite_animation_test_origins[:],
		animation_type = .Forward,
		animation_speed = 10,
	}
}

@(test)
sprite_animation_player_starts_playing :: proc(t: ^testing.T) {
	// Given
	animation := _sprite_animation_test_animation()

	// When
	player := sprite_animation_player_init(animation)

	// Then
	testing.expect_value(t, player.playing, true)
	testing.expect_value(t, player.looping, true)
	testing.expect_value(t, player.frame, 0)
	testing.expect_value(t, player.elapsed, f32(0))
}

@(test)
sprite_animation_player_advances_frames :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation())

	// When
	frame_changed, finished := sprite_animation_player_update(&player, 0.1)

	// Then
	testing.expect_value(t, frame_changed, true)
	testing.expect_value(t, finished, false)
	testing.expect_value(t, player.frame, 1)
}

@(test)
sprite_animation_player_pauses_playback :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation())

	// When
	sprite_animation_player_pause(&player)
	_, finished := sprite_animation_player_update(&player, 1)

	// Then
	testing.expect_value(t, player.frame, 0)
	testing.expect_value(t, player.elapsed, f32(0))
	testing.expect_value(t, finished, false)
}

@(test)
sprite_animation_player_stop_resets_playback :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation())
	sprite_animation_player_update(&player, 0.1)

	// When
	sprite_animation_player_stop(&player)

	// Then
	testing.expect_value(t, player.playing, false)
	testing.expect_value(t, player.frame, 0)
	testing.expect_value(t, player.elapsed, f32(0))
}

@(test)
sprite_animation_player_loops_to_the_start :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation())

	// When
	_, finished := sprite_animation_player_update(&player, 0.25)

	// Then
	testing.expect_value(t, finished, false)
	testing.expectf(t, abs(player.elapsed - 0.05) < 0.001, "elapsed was %v", player.elapsed)
	testing.expect_value(t, player.frame, 0)
}

@(test)
sprite_animation_player_finishes_without_loop :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation(), .Once)

	// When
	_, finished := sprite_animation_player_update(&player, 0.25)

	// Then
	testing.expect_value(t, finished, true)
	testing.expect_value(t, player.finished, true)
	testing.expect_value(t, player.playing, false)
	testing.expect_value(t, player.frame, 1)
}

@(test)
sprite_animation_player_finish_fires_once :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation(), .Once)
	sprite_animation_player_update(&player, 0.25)

	// When
	_, finished := sprite_animation_player_update(&player, 0.1)

	// Then
	testing.expect_value(t, finished, false)
}

@(test)
sprite_animation_player_restart_clears_finished :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation(), .Once)
	sprite_animation_player_update(&player, 0.25)

	// When
	sprite_animation_player_restart(&player)

	// Then
	testing.expect_value(t, player.finished, false)
	testing.expect_value(t, player.playing, true)
	testing.expect_value(t, player.frame, 0)
	testing.expect_value(t, player.elapsed, f32(0))
}

@(test)
sprite_animation_player_set_animation_keeps_progress_when_requested :: proc(t: ^testing.T) {
	// Given a player that has advanced to frame 1
	player := sprite_animation_player_init(_sprite_animation_test_animation())
	sprite_animation_player_update(&player, 0.1)
	next_animation := _sprite_animation_test_animation()

	// When switching animation with .Keep_Progress
	sprite_animation_player_set_animation(&player, next_animation, .Keep_Progress)

	// Then the player keeps its frame and elapsed time
	testing.expect_value(t, player.frame, 1)
	testing.expectf(t, abs(player.elapsed - 0.1) < 0.001, "elapsed was %v", player.elapsed)

	// When switching animation with .Restart
	sprite_animation_player_set_animation(&player, next_animation, .Restart)

	// Then the player rewinds to frame 0
	testing.expect_value(t, player.frame, 0)
	testing.expect_value(t, player.elapsed, f32(0))
}

@(test)
sprite_animation_player_reports_the_current_frame :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(_sprite_animation_test_animation())
	sprite_animation_player_update(&player, 0.1)

	// When
	source := sprite_animation_player_frame_source(player)
	origin := sprite_animation_player_frame_origin(player)

	// Then
	testing.expect_value(t, source, Rect{16, 0, 16, 16})
	testing.expect_value(t, origin, Vec2{0, 0})
}

@(test)
sprite_animation_player_handles_an_empty_animation :: proc(t: ^testing.T) {
	// Given
	player := sprite_animation_player_init(Texture_Atlas_Animation{})

	// When
	_, finished := sprite_animation_player_update(&player, 0.1)
	source := sprite_animation_player_frame_source(player)

	// Then
	testing.expect_value(t, finished, true)
	testing.expect_value(t, player.playing, false)
	testing.expect_value(t, source, Rect{})
}
