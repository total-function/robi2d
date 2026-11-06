#+build !js
package engine

import "core:testing"

@(test)
frame_stats_average_and_fps_use_the_window :: proc(t: ^testing.T) {
	// Given three frames of the same length
	stats: Frame_Stats
	frame_stats_add(&stats, 1.0 / 60.0)
	frame_stats_add(&stats, 1.0 / 60.0)
	frame_stats_add(&stats, 1.0 / 60.0)

	// Then the average is that frame time and the fps is its inverse
	testing.expect(t, abs(frame_stats_average(&stats) - 1.0 / 60.0) < 0.0001)
	testing.expect(t, abs(frame_stats_fps(&stats) - 60.0) < 0.01)
}

@(test)
frame_stats_drops_old_samples_when_the_window_is_full :: proc(t: ^testing.T) {
	// Given a full window of 10 ms frames
	stats: Frame_Stats
	for _ in 0 ..< FRAME_STATS_WINDOW {
		frame_stats_add(&stats, 0.010)
	}

	// When one 20 ms frame replaces the oldest sample
	frame_stats_add(&stats, 0.020)

	// Then the average moves by one sample, not by the whole window
	expected := (f32(FRAME_STATS_WINDOW - 1) * 0.010 + 0.020) / f32(FRAME_STATS_WINDOW)
	testing.expect(t, abs(frame_stats_average(&stats) - expected) < 0.0001)
}

@(test)
frame_stats_ignores_zero_and_negative_times :: proc(t: ^testing.T) {
	// Given a stats window with only invalid samples
	stats: Frame_Stats
	frame_stats_add(&stats, 0)
	frame_stats_add(&stats, -1)

	// Then no sample was counted
	testing.expect_value(t, stats.count, 0)
	testing.expect_value(t, frame_stats_average(&stats), f32(0))
	testing.expect_value(t, frame_stats_fps(&stats), f32(0))
}

@(test)
scoped_timer_reports_a_non_negative_elapsed_time :: proc(t: ^testing.T) {
	// Given a running timer
	timer := scoped_timer_begin("test")

	// Then the elapsed time is valid and the second end call is safe
	testing.expect(t, scoped_timer_seconds(timer) >= 0)
	scoped_timer_end(&timer)
	scoped_timer_end(&timer)
	testing.expect_value(t, timer.label, "")
}
