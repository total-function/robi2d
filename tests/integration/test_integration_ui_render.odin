package tests_integration

import "core:testing"

import under_test "../../engine"

// `ui_render` calls `window_get_scale`, and karl2d beta-4 keeps the platform backend in the
// package constant `pf`, so the test can no longer substitute a fake platform. Testing
// `ui_render` now needs a real window. See tests/integration/k2_fake.odin.

@(test)
test_integration_ui_text_width_and_height_without_loaded_fonts :: proc(t: ^testing.T) {
	//Given
	setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)

	//When
	width := ui.ctx.text_width(ui.ctx.font, "hello world", ui.ctx.font_size)
	height := ui.ctx.text_height(ui.ctx.font, ui.ctx.font_size)

	//Then
	testing.expect_value(t, width, 0)
	testing.expect_value(t, height, 0)
}
