package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

@(test)
test_integration_ui_render_empty_frame_does_not_crash :: proc(t: ^testing.T) {
	//Given
	setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	fake_state.batch_scissor = k2.Rect{1, 2, 3, 4}

	//When
	under_test.ui_render(ui)

	//Then
	testing.expect(t, fake_state.batch_scissor == nil, "expected scissor rect to be disabled")
}

@(test)
test_integration_ui_text_width_and_height_without_loaded_fonts :: proc(t: ^testing.T) {
	//Given
	setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)

	//When
	width := ui.ctx.text_width(ui.ctx.font, "hello world")
	height := ui.ctx.text_height(ui.ctx.font)

	//Then
	testing.expect_value(t, width, 0)
	testing.expect_value(t, height, 0)
}
