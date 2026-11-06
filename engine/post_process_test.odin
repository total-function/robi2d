#+build !js
package engine

import "core:testing"

@(private)
_post_process_test_uniform_count: int

@(private)
_post_process_test_uniform :: proc(_: ^Post_Process_Pass) {
	_post_process_test_uniform_count += 1
}

@(test)
post_process_add_pass_returns_the_new_index :: proc(t: ^testing.T) {
	// Given an empty pass list
	post_process: Post_Process
	post_process.passes = make([dynamic]Post_Process_Pass)
	defer delete(post_process.passes)

	// When two passes are added
	first := post_process_add_pass(&post_process, {enabled = true})
	second := post_process_add_pass(&post_process, {enabled = false})

	// Then the indices follow the list order
	testing.expect_value(t, first, 0)
	testing.expect_value(t, second, 1)
	testing.expect_value(t, len(post_process.passes), 2)
	testing.expect_value(t, post_process.passes[1].enabled, false)
}

@(test)
post_process_resize_when_not_initialized_returns_false :: proc(t: ^testing.T) {
	// Given a post process that has no render textures
	post_process: Post_Process

	// When
	resized := post_process_resize(&post_process, 640, 480)

	// Then
	testing.expect_value(t, resized, false)
}

@(test)
post_process_draw_when_not_initialized_does_not_run_passes :: proc(t: ^testing.T) {
	// Given a pass list with a counter, on a post process without textures
	_post_process_test_uniform_count = 0
	post_process: Post_Process
	post_process.passes = make([dynamic]Post_Process_Pass)
	defer delete(post_process.passes)
	post_process_add_pass(&post_process, {enabled = true, uniforms = _post_process_test_uniform})

	// When drawing without a successful init
	post_process_draw(&post_process)

	// Then the shader path did not run
	testing.expect_value(t, _post_process_test_uniform_count, 0)
}

@(test)
post_process_destroy_on_zero_value_is_safe :: proc(t: ^testing.T) {
	// Given
	post_process: Post_Process

	// When
	post_process_destroy(&post_process)

	// Then
	testing.expect_value(t, post_process.initialized, false)
	testing.expect_value(t, len(post_process.passes), 0)
}
