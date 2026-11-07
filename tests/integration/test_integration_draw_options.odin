package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// The old draw procs and the *_with_options procs must queue the same vertex
// bytes. The fake renderer keeps the CPU vertex buffer, so the test compares the
// bytes before each flush.

@(private)
_setup_draw_options_fake :: proc() {
	setup_fake_k2(1, {0, 0})
	fake_state.current_shader = k2.Shader {
		vertex_size = 16,
	}
	fake_state.vertex_buffer_cpu = make([]u8, 4096)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
}

@(private)
_free_draw_options_fake :: proc() {
	delete(fake_state.vertex_buffer_cpu)
	delete(fake_state.batch_draw_calls)
	fake_state.vertex_buffer_cpu = nil
	fake_state.batch_draw_calls = nil
	fake_state.vertex_buffer_cpu_used = 0
}

@(private)
_draw_options_snapshot :: proc() -> []u8 {
	count := fake_state.vertex_buffer_cpu_used
	snapshot := make([]u8, count)
	copy(snapshot, fake_state.vertex_buffer_cpu[:count])
	return snapshot
}

@(private)
_expect_same_vertices :: proc(t: ^testing.T, old, new: []u8) {
	testing.expect_value(t, len(new), len(old))
	if len(new) != len(old) {
		return
	}
	for index in 0 ..< len(old) {
		testing.expectf(t, new[index] == old[index], "vertex byte %d differs", index)
	}
}

@(test)
shapes_draw_rectangle_with_options_matches_the_old_path :: proc(t: ^testing.T) {
	// Given
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	rect := under_test.Rect{0, 0, 40, 20}
	origin := under_test.Vec2{5, 5}
	rotation := f32(0.3)

	// When the old call runs
	under_test.shapes_draw_rectangle(rect, under_test.COLOR_RED, origin, rotation)
	old := _draw_options_snapshot()
	defer delete(old)
	under_test.draw_flush()

	// And the options call runs
	under_test.shapes_draw_rectangle_with_options(
		rect,
		under_test.COLOR_RED,
		{origin = origin, rotation = rotation},
	)
	new := _draw_options_snapshot()
	defer delete(new)

	// Then both queue the same vertices
	_expect_same_vertices(t, old, new)
}

@(test)
texture_draw_with_options_matches_the_old_path :: proc(t: ^testing.T) {
	// Given
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	texture := under_test.Texture {
		handle = k2.Texture_Handle{idx = 1},
		width = 8,
		height = 8,
	}
	position := under_test.Vec2{10, 20}
	origin := under_test.Vec2{2, 3}
	rotation := f32(0.25)
	tint := under_test.Color{255, 0, 0, 200}

	// When the old call runs
	under_test.texture_draw(texture, position, origin, rotation, tint)
	old := _draw_options_snapshot()
	defer delete(old)
	under_test.draw_flush()

	// And the options call runs
	under_test.texture_draw_with_options(
		texture,
		position,
		{origin = origin, rotation = rotation, tint = tint},
	)
	new := _draw_options_snapshot()
	defer delete(new)

	// Then both queue the same vertices
	_expect_same_vertices(t, old, new)
}

@(test)
sprite_draw_with_options_matches_the_old_path :: proc(t: ^testing.T) {
	// Given
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	sprite := under_test.Sprite {
		texture = under_test.Texture{handle = k2.Texture_Handle{idx = 1}, width = 8, height = 8},
		source = {0, 0, 8, 8},
	}
	position := under_test.Vec2{10, 20}
	scale := f32(2)
	rotation := f32(0.5)
	tint := under_test.Color{0, 255, 0, 255}

	// When the old call runs
	under_test.sprite_draw(sprite, position, scale, rotation, tint)
	old := _draw_options_snapshot()
	defer delete(old)
	under_test.draw_flush()

	// And the options call runs
	under_test.sprite_draw_with_options(
		sprite,
		position,
		scale,
		{rotation = rotation, tint = tint},
	)
	new := _draw_options_snapshot()
	defer delete(new)

	// Then both queue the same vertices
	_expect_same_vertices(t, old, new)
}
