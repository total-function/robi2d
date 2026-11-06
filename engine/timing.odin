package engine

import "core:time"

// FRAME_STATS_WINDOW is the number of frames Frame_Stats averages.
FRAME_STATS_WINDOW :: #config(FRAME_STATS_WINDOW, 120)

// Frame_Stats keeps a rolling window of frame times. Add one sample per frame
// with frame_stats_add, then read frame_stats_average or frame_stats_fps.
Frame_Stats :: struct {
	samples: [FRAME_STATS_WINDOW]f32,
	index:   int,
	count:   int,
	total:   f32,
}

// frame_stats_add adds one frame time in seconds. Zero and negative values are
// ignored, so a paused or headless frame does not skew the average.
frame_stats_add :: proc(stats: ^Frame_Stats, delta_time: f32) {
	if !(delta_time > 0) {
		return
	}
	if stats.count == FRAME_STATS_WINDOW {
		stats.total -= stats.samples[stats.index]
	} else {
		stats.count += 1
	}
	stats.samples[stats.index] = delta_time
	stats.total += delta_time
	stats.index = (stats.index + 1) % FRAME_STATS_WINDOW
}

// frame_stats_average returns the mean frame time in seconds, or zero when no
// sample has been added.
frame_stats_average :: proc(stats: ^Frame_Stats) -> f32 {
	if stats.count == 0 {
		return 0
	}
	return stats.total / f32(stats.count)
}

// frame_stats_fps returns the average frames per second, or zero when no
// sample has been added.
frame_stats_fps :: proc(stats: ^Frame_Stats) -> f32 {
	average := frame_stats_average(stats)
	if average <= 0 {
		return 0
	}
	return 1 / average
}

// Scoped_Timer measures the time between scoped_timer_begin and
// scoped_timer_end. Use it with defer:
//
//	timer := scoped_timer_begin("physics")
//	defer scoped_timer_end(&timer)
Scoped_Timer :: struct {
	label: string,
	start: time.Tick,
}

// scoped_timer_begin starts a timer with a short label for the log line.
scoped_timer_begin :: proc(label: string) -> Scoped_Timer {
	return {label = label, start = time.tick_now()}
}

// scoped_timer_seconds returns the seconds elapsed since the timer started.
scoped_timer_seconds :: proc(timer: Scoped_Timer) -> f64 {
	return time.duration_seconds(time.tick_diff(timer.start, time.tick_now()))
}

// scoped_timer_end logs the elapsed time at debug level and clears the label.
// It is safe to call twice.
scoped_timer_end :: proc(timer: ^Scoped_Timer) {
	if timer.label == "" {
		return
	}
	logger_debugf("%s took %.3f ms", timer.label, scoped_timer_seconds(timer^) * 1000)
	timer^ = {}
}
