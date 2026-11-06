#+build !js
package engine

import "core:math"
import "core:testing"

@(test)
fade_alpha_interpolates_between_the_end_values :: proc(t: ^testing.T) {
	// Given a one-second fade from clear to opaque
	fade: Fade
	fade_start(&fade, COLOR_BLACK, 0, 1, 1)

	// When half the duration passes
	fade_update(&fade, 0.5)

	// Then the alpha is halfway between the ends
	testing.expectf(t, abs(fade_alpha(fade) - 0.5) < 0.0001, "alpha was %v", fade_alpha(fade))
	testing.expect_value(t, fade_finished(fade), false)
}

@(test)
fade_reaches_the_end_value :: proc(t: ^testing.T) {
	// Given a one-second fade from opaque to clear
	fade: Fade
	fade_start(&fade, COLOR_BLACK, 1, 0, 1)

	// When the frame covers the full duration
	fade_update(&fade, 1)

	// Then the fade is finished at the end alpha
	testing.expect_value(t, fade_finished(fade), true)
	testing.expect_value(t, fade_alpha(fade), f32(0))
}

@(test)
fade_zero_duration_jumps_to_the_end_value :: proc(t: ^testing.T) {
	// Given a fade with no duration
	fade: Fade
	fade_start(&fade, COLOR_BLACK, 0, 1, 0)

	// When it is read before any update
	// Then it already finished at the target alpha
	testing.expect_value(t, fade_finished(fade), true)
	testing.expect_value(t, fade_alpha(fade), f32(1))
}

@(test)
fade_stays_finite_with_zero_and_negative_delta_time :: proc(t: ^testing.T) {
	// Given a running fade
	fade: Fade
	fade_start(&fade, COLOR_BLACK, 0, 1, 1)

	// When update gets zero and negative deltas
	fade_update(&fade, 0)
	fade_update(&fade, -1)

	// Then the alpha is finite and unchanged
	testing.expect(t, !math.is_nan(fade_alpha(fade)))
	testing.expect(t, !math.is_inf(fade_alpha(fade)))
	testing.expect_value(t, fade_alpha(fade), f32(0))
}

@(test)
fade_equal_alphas_finish_at_once :: proc(t: ^testing.T) {
	// Given a fade whose ends are equal
	fade: Fade
	fade_start(&fade, COLOR_BLACK, 0.5, 0.5, 2)

	// When it is read before any update
	// Then it is already finished
	testing.expect_value(t, fade_finished(fade), true)
	testing.expect_value(t, fade_alpha(fade), f32(0.5))
}
