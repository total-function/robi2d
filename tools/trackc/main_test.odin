package main

import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import "core:testing"

// _TRACKC_TEST_CLEAN is a four-row song at 240 bpm with one channel.
//
// Four rows at 240 bpm and four rows per beat last 0.25 s, so the render holds
// 11025 stereo frames.
@(private = "file")
_TRACKC_TEST_CLEAN :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 0.5, "pan": 0}
  ],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["..."],
    ["E-4 .. .."],
    ["OFF .. .."]
  ]}
}`

// _TRACKC_TEST_CLIPPING sums two full-volume centered channels, so the stereo
// samples reach about 1.414.
@(private = "file")
_TRACKC_TEST_CLIPPING :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"},
    {"name": "bass", "instrument": "bass"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0},
    {"id": "bass", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}
  ],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64", "C-4 02 64"],
    ["...", "..."],
    ["...", "..."],
    ["OFF .. ..", "OFF .. .."]
  ]}
}`

// _TRACKC_TEST_SILENT renders a note with an instrument volume of zero.
@(private = "file")
_TRACKC_TEST_SILENT :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 0, "pan": 0}
  ],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["..."],
    ["E-4 .. .."],
    ["OFF .. .."]
  ]}
}`

// _TRACKC_TEST_BAD_ROW holds a note letter that does not exist.
@(private = "file")
_TRACKC_TEST_BAD_ROW :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "sine"}
  ],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["Z-4 .. .."]
  ]}
}`

// _TRACKC_TEST_MISSING_INSTRUMENT names an instrument that is not declared.
@(private = "file")
_TRACKC_TEST_MISSING_INSTRUMENT :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "ghost"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "sine"}
  ],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["OFF .. .."]
  ]}
}`

// _Trackc_Test_Run holds one captured command run.
@(private = "file")
_Trackc_Test_Run :: struct {
	status:       int,
	output:       string,
	error_output: string,
}

// _Trackc_Test_Wav holds the header fields the tests check.
@(private = "file")
_Trackc_Test_Wav :: struct {
	channels:    int,
	sample_rate: int,
	data_size:   int,
}

@(private = "file")
_trackc_test_temp :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private = "file")
_trackc_test_path :: proc(t: ^testing.T, directory, relative: string) -> string {
	joined, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the test path") {
		return ""
	}
	return joined
}

@(private = "file")
_trackc_test_write :: proc(t: ^testing.T, directory, name, text: string) -> string {
	path := _trackc_test_path(t, directory, name)
	if path == "" {
		return ""
	}
	if write_err := os.write_entire_file(path, text); write_err != nil {
		testing.expectf(t, false, "cannot write %s", name)
		return ""
	}
	return path
}

@(private = "file")
_trackc_test_read :: proc(t: ^testing.T, path: string) -> string {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the captured output") {
		return ""
	}
	return string(data)
}

// _trackc_test_run runs one command with captured output streams.
//
// Every call gets its own temp directory, so a test may run several commands.
@(private = "file")
_trackc_test_run :: proc(t: ^testing.T, arguments: []string) -> _Trackc_Test_Run {
	result := _Trackc_Test_Run{}
	directory := _trackc_test_temp(t, "robi2d_trackc_run_*")
	if directory == "" {
		return result
	}
	defer os.remove_all(directory)

	output_path := _trackc_test_path(t, directory, "stdout.txt")
	error_path := _trackc_test_path(t, directory, "stderr.txt")
	if output_path == "" || error_path == "" {
		return result
	}
	output_file, output_err := os.open(output_path, {.Write, .Create, .Trunc})
	if !testing.expect(t, output_err == nil, "cannot open the captured output") {
		return result
	}
	error_file, error_err := os.open(error_path, {.Write, .Create, .Trunc})
	if !testing.expect(t, error_err == nil, "cannot open the captured errors") {
		os.close(output_file)
		return result
	}

	result.status = _trackc_run_streams(arguments, output_file, error_file)
	os.close(output_file)
	os.close(error_file)
	result.output = _trackc_test_read(t, output_path)
	result.error_output = _trackc_test_read(t, error_path)
	return result
}

// _trackc_test_read_wav reads the PCM16 header fields of a written WAV file.
@(private = "file")
_trackc_test_read_wav :: proc(t: ^testing.T, path: string) -> (wav: _Trackc_Test_Wav, ok: bool) {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the WAV file") {
		return {}, false
	}
	if !testing.expect(t, len(data) >= 44, "the WAV file is too short") {
		return {}, false
	}
	if !testing.expect(t, string(data[0:4]) == "RIFF", "the WAV file has no RIFF header") {
		return {}, false
	}
	if !testing.expect(t, string(data[8:12]) == "WAVE", "the WAV file has no WAVE header") {
		return {}, false
	}
	wav = _Trackc_Test_Wav {
		channels    = int(u16(data[22]) | (u16(data[23]) << 8)),
		sample_rate = int(
			u32(data[24]) | (u32(data[25]) << 8) | (u32(data[26]) << 16) | (u32(data[27]) << 24),
		),
		data_size   = int(
			u32(data[40]) | (u32(data[41]) << 8) | (u32(data[42]) << 16) | (u32(data[43]) << 24),
		),
	}
	return wav, true
}

// _trackc_test_wav_peak returns the largest absolute PCM16 sample in a WAV file.
@(private = "file")
_trackc_test_wav_peak :: proc(t: ^testing.T, path: string) -> f64 {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the WAV file") {
		return 0
	}
	peak := 0.0
	for index := 44; index + 1 < len(data); index += 2 {
		sample := i16(u16(data[index]) | (u16(data[index + 1]) << 8))
		value := math.abs(f64(sample) / 32768.0)
		if value > peak {
			peak = value
		}
	}
	return peak
}

@(test)
trackc_help_succeeds :: proc(t: ^testing.T) {
	// Given the top-level help and every command help
	// When each runs
	// Then each succeeds and prints a usage line
	arguments := [][]string {
		{"--help"},
		{"build", "--help"},
		{"check", "--help"},
		{"preview", "--help"},
	}
	for case_arguments in arguments {
		run := _trackc_test_run(t, case_arguments)
		testing.expect_value(t, run.status, EXIT_OK)
		testing.expect(
			t,
			strings.contains(run.output, "usage:"),
			"the help text has no usage line",
		)
	}
}

@(test)
trackc_run_reports_a_missing_command :: proc(t: ^testing.T) {
	// Given an empty command line
	// When the public entry point runs
	// Then it returns the usage status
	testing.expect_value(t, trackc_run([]string{}), EXIT_USAGE)
}

@(test)
trackc_run_rejects_bad_usage :: proc(t: ^testing.T) {
	// Given bad command lines
	cases := [][]string {
		{"unknown"},
		{"build", "--out", "out.wav"},
		{"build", "--song", "song.song.json"},
		{"build", "--song", "song.song.json", "--out", "out.wav", "--format"},
		{"build", "--song", "song.song.json", "--out", "out.wav", "--format", "ogg"},
		{"build", "--song", "song.song.json", "--out", "out"},
		{"build", "--song", "song.song.json", "--out", "out.wav", "--bogus"},
		{"build", "--song", "song.song.json", "--out", "out.wav", "--name", "stem"},
		{"check", "--song", "song.song.json", "--out", "out.wav"},
		{"check", "--song", "song.song.json", "--no-normalize"},
		{"check", "--song", "song.song.json", "--report", "song.song.json"},
		{"preview", "--song", "song.song.json", "--out", "dir", "--name", "a/b"},
		{"preview", "--song", "song.song.json", "--out", "dir", "--name", ".."},
		{"preview", "--song", "song.song.json", "--out", "dir", "--name", "a\\b"},
		{"preview", "--song", "song.song.json", "--out", "dir", "--name", "/abs"},
		{"preview", "--song", "song.song.json", "--out", "dir", "--report", "r.json"},
	}

	// When each runs
	// Then each is a usage error
	for arguments in cases {
		run := _trackc_test_run(t, arguments)
		testing.expectf(
			t,
			run.status == EXIT_USAGE,
			"expected a usage error for %v, got %d",
			arguments,
			run.status,
		)
	}
}

@(test)
trackc_build_accepts_matching_formats :: proc(t: ^testing.T) {
	// Given a build with an explicit format that matches the output suffix
	// When the source is missing
	// Then the format passes the usage check and the run fails on the source
	run := _trackc_test_run(
		t,
		[]string {
			"build",
			"--song",
			"/robi2d_missing_song.song.json",
			"--out",
			"/robi2d_missing_song.ogg",
			"--format",
			"ogg",
		},
	)
	testing.expect_value(t, run.status, EXIT_FAIL)
}

@(test)
trackc_build_writes_a_stereo_wav :: proc(t: ^testing.T) {
	// Given a clean four-row song and an output directory
	directory := _trackc_test_temp(t, "robi2d_trackc_build_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clean.song.json", _TRACKC_TEST_CLEAN)
	if song_path == "" {
		return
	}
	out_path := _trackc_test_path(t, directory, "build.wav")
	if out_path == "" {
		return
	}

	// When the song is built as WAV
	run := _trackc_test_run(t, []string{"build", "--song", song_path, "--out", out_path})

	// Then the build succeeds and prints the analysis report
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(t, strings.contains(run.output, "trackc: build ok"), "the summary is missing")
	testing.expect(t, strings.contains(run.output, "peak"), "the report is missing")
	testing.expect(t, !strings.contains(run.error_output, "warning"), "a warning was printed")

	// And the file is stereo 44100 Hz with the four-row duration
	testing.expect(t, os.is_file(out_path), "the WAV file is missing")
	wav, wav_ok := _trackc_test_read_wav(t, out_path)
	if !wav_ok {
		return
	}
	testing.expect_value(t, wav.channels, 2)
	testing.expect_value(t, wav.sample_rate, 44100)
	frames := wav.data_size / (wav.channels * 2)
	testing.expect_value(t, frames, 11025)
	duration := f64(frames) / f64(wav.sample_rate)
	testing.expectf(t, math.abs(duration - 0.25) < 1e-6, "the duration is %v", duration)
}

@(test)
trackc_build_warns_about_a_clipped_source :: proc(t: ^testing.T) {
	// Given a song whose raw render clips
	directory := _trackc_test_temp(t, "robi2d_trackc_clip_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clip.song.json", _TRACKC_TEST_CLIPPING)
	if song_path == "" {
		return
	}
	out_path := _trackc_test_path(t, directory, "clip.wav")
	if out_path == "" {
		return
	}

	// When the song is built
	run := _trackc_test_run(t, []string{"build", "--song", song_path, "--out", out_path})

	// Then the build succeeds, the file exists, and a warning names the clipping
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(t, os.is_file(out_path), "the WAV file is missing")
	testing.expect(t, strings.contains(run.output, "warning"), "the warning line is missing")
	testing.expect(t, strings.contains(run.output, "clips"), "the warning does not name clipping")
}

@(test)
trackc_build_warns_about_a_silent_source :: proc(t: ^testing.T) {
	// Given a song whose raw render is silent
	directory := _trackc_test_temp(t, "robi2d_trackc_silent_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "silent.song.json", _TRACKC_TEST_SILENT)
	if song_path == "" {
		return
	}
	out_path := _trackc_test_path(t, directory, "silent.wav")
	if out_path == "" {
		return
	}

	// When the song is built
	run := _trackc_test_run(t, []string{"build", "--song", song_path, "--out", out_path})

	// Then the build succeeds, the file exists, and a warning names the silence
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(t, os.is_file(out_path), "the WAV file is missing")
	testing.expect(t, strings.contains(run.output, "warning"), "the warning line is missing")
	testing.expect(t, strings.contains(run.output, "silent"), "the warning does not name silence")
}

@(test)
trackc_build_writes_a_valid_report :: proc(t: ^testing.T) {
	// Given a clean song, a WAV output, and a report output
	directory := _trackc_test_temp(t, "robi2d_trackc_report_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clean.song.json", _TRACKC_TEST_CLEAN)
	if song_path == "" {
		return
	}
	out_path := _trackc_test_path(t, directory, "build.wav")
	report_path := _trackc_test_path(t, directory, "report.json")
	if out_path == "" || report_path == "" {
		return
	}

	// When the song is built with a JSON report
	run := _trackc_test_run(
		t,
		[]string{"build", "--song", song_path, "--out", out_path, "--report", report_path},
	)

	// Then the build succeeds and the report is valid JSON with a peak
	testing.expect_value(t, run.status, EXIT_OK)
	data, read_err := os.read_entire_file(report_path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "the report file is missing") {
		return
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = context.temp_allocator)
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	if !testing.expect(t, unmarshal_err == nil, "the report JSON is not valid") {
		return
	}
	peak, peak_found := fields["peak"]
	testing.expect(t, peak_found, "the report JSON has no peak field")
	_, peak_is_number := peak.(json.Float)
	testing.expect(t, peak_is_number, "the peak field is not a number")
	_, silent_found := fields["silent"]
	testing.expect(t, silent_found, "the report JSON has no silent field")
}

@(test)
trackc_build_does_not_write_before_a_parse_error :: proc(t: ^testing.T) {
	// Given a song with a bad row and a missing output file
	directory := _trackc_test_temp(t, "robi2d_trackc_badrow_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "bad.song.json", _TRACKC_TEST_BAD_ROW)
	if song_path == "" {
		return
	}
	out_path := _trackc_test_path(t, directory, "bad.wav")
	if out_path == "" {
		return
	}

	// When the song is built
	run := _trackc_test_run(t, []string{"build", "--song", song_path, "--out", out_path})

	// Then the build fails, the diagnostic names the bad note, and no file is written
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(t, strings.contains(run.error_output, "bad note"), "the diagnostic is missing")
	testing.expect(t, !os.is_file(out_path), "the build wrote a file before the parse")
}

@(test)
trackc_check_accepts_a_clean_song :: proc(t: ^testing.T) {
	// Given a clean song
	directory := _trackc_test_temp(t, "robi2d_trackc_check_ok_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clean.song.json", _TRACKC_TEST_CLEAN)
	if song_path == "" {
		return
	}

	// When the song is checked
	run := _trackc_test_run(t, []string{"check", "--song", song_path})

	// Then the check succeeds and prints the report and the final line
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(t, strings.contains(run.output, "peak"), "the report is missing")
	testing.expect(
		t,
		strings.contains(run.output, "trackc: check ok"),
		"the success line is missing",
	)
}

@(test)
trackc_check_rejects_a_clipped_song :: proc(t: ^testing.T) {
	// Given a song whose raw render clips
	directory := _trackc_test_temp(t, "robi2d_trackc_check_clip_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clip.song.json", _TRACKC_TEST_CLIPPING)
	if song_path == "" {
		return
	}

	// When the song is checked
	run := _trackc_test_run(t, []string{"check", "--song", song_path})

	// Then the check fails and names the clipping
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(t, strings.contains(run.error_output, "clips"), "the clipping is not named")
}

@(test)
trackc_check_rejects_a_silent_song :: proc(t: ^testing.T) {
	// Given a song whose raw render is silent
	directory := _trackc_test_temp(t, "robi2d_trackc_check_silent_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "silent.song.json", _TRACKC_TEST_SILENT)
	if song_path == "" {
		return
	}

	// When the song is checked
	run := _trackc_test_run(t, []string{"check", "--song", song_path})

	// Then the check fails and names the silence
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(t, strings.contains(run.error_output, "silent"), "the silence is not named")
}

@(test)
trackc_check_reports_a_bad_row :: proc(t: ^testing.T) {
	// Given a song with a bad row
	directory := _trackc_test_temp(t, "robi2d_trackc_check_row_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "bad.song.json", _TRACKC_TEST_BAD_ROW)
	if song_path == "" {
		return
	}

	// When the song is checked
	run := _trackc_test_run(t, []string{"check", "--song", song_path})

	// Then the check fails and the diagnostic names the bad note
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(t, strings.contains(run.error_output, "bad note"), "the diagnostic is missing")
}

@(test)
trackc_check_reports_a_missing_instrument :: proc(t: ^testing.T) {
	// Given a song whose channel names an instrument that does not exist
	directory := _trackc_test_temp(t, "robi2d_trackc_check_inst_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(
		t,
		directory,
		"missing.song.json",
		_TRACKC_TEST_MISSING_INSTRUMENT,
	)
	if song_path == "" {
		return
	}

	// When the song is checked
	run := _trackc_test_run(t, []string{"check", "--song", song_path})

	// Then the check fails and the diagnostic names the missing instrument
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(t, strings.contains(run.error_output, "ghost"), "the instrument is not named")
}

@(test)
trackc_check_reports_a_missing_file :: proc(t: ^testing.T) {
	// Given a song path that does not exist
	// When the check runs
	// Then it fails and reports the read failure
	run := _trackc_test_run(t, []string{"check", "--song", "/robi2d_missing_song.song.json"})
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(
		t,
		strings.contains(run.error_output, "read failed"),
		"the read failure is not named",
	)
}

@(test)
trackc_preview_writes_both_images :: proc(t: ^testing.T) {
	// Given a clean song and an output directory that does not exist yet
	directory := _trackc_test_temp(t, "robi2d_trackc_preview_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clean.song.json", _TRACKC_TEST_CLEAN)
	if song_path == "" {
		return
	}
	preview_dir := _trackc_test_path(t, directory, "preview")
	if preview_dir == "" {
		return
	}

	// When the song is previewed without a name
	run := _trackc_test_run(t, []string{"preview", "--song", song_path, "--out", preview_dir})

	// Then both images exist under the source base name
	testing.expect_value(t, run.status, EXIT_OK)
	wave_path := _trackc_test_path(t, preview_dir, "clean.wave.png")
	piano_path := _trackc_test_path(t, preview_dir, "clean.piano.png")
	if wave_path == "" || piano_path == "" {
		return
	}
	testing.expect(t, os.is_file(wave_path), "the waveform image is missing")
	testing.expect(t, os.is_file(piano_path), "the piano roll image is missing")

	// And the printed paths name both files
	testing.expect(
		t,
		strings.contains(run.output, "clean.wave.png"),
		"the waveform path is missing",
	)
	testing.expect(
		t,
		strings.contains(run.output, "clean.piano.png"),
		"the piano roll path is missing",
	)
}

@(test)
trackc_preview_reports_a_missing_file :: proc(t: ^testing.T) {
	// Given a preview of a song path that does not exist
	// When the preview runs
	// Then it fails
	run := _trackc_test_run(
		t,
		[]string {
			"preview",
			"--song",
			"/robi2d_missing_song.song.json",
			"--out",
			"/robi2d_missing_preview",
		},
	)
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(
		t,
		strings.contains(run.error_output, "preview failed"),
		"the failure line is missing",
	)
}

@(test)
trackc_rejects_a_report_that_reaches_the_same_file :: proc(t: ^testing.T) {
	// Given a song, an output, and report paths that reach them through ./ or ../
	directory := _trackc_test_temp(t, "robi2d_trackc_report_alias_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_path(t, directory, "song.song.json")
	out_path := _trackc_test_path(t, directory, "out.wav")
	dot_song := _trackc_test_path(t, directory, "./song.song.json")
	dotdot_out := _trackc_test_path(t, directory, "sub/../out.wav")
	if song_path == "" || out_path == "" || dot_song == "" || dotdot_out == "" {
		return
	}
	cases := [][]string {
		{"check", "--song", song_path, "--report", song_path},
		{"build", "--song", song_path, "--out", out_path, "--report", out_path},
		{"build", "--song", song_path, "--out", out_path, "--report", dot_song},
		{"build", "--song", song_path, "--out", out_path, "--report", dotdot_out},
	}

	// When each runs
	// Then each is a usage error
	for arguments in cases {
		run := _trackc_test_run(t, arguments)
		testing.expectf(
			t,
			run.status == EXIT_USAGE,
			"expected a usage error for %v, got %d",
			arguments,
			run.status,
		)
		testing.expect(
			t,
			strings.contains(run.error_output, "--report must not be"),
			"the report path was not named",
		)
	}
}

@(test)
trackc_no_normalize_keeps_the_raw_peak :: proc(t: ^testing.T) {
	// Given a clean song whose raw peak is 0.5
	directory := _trackc_test_temp(t, "robi2d_trackc_no_normalize_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_write(t, directory, "clean.song.json", _TRACKC_TEST_CLEAN)
	if song_path == "" {
		return
	}
	normalized_path := _trackc_test_path(t, directory, "normalized.wav")
	raw_path := _trackc_test_path(t, directory, "raw.wav")
	if normalized_path == "" || raw_path == "" {
		return
	}

	// When the song is built with and without normalization
	normalized_run := _trackc_test_run(
		t,
		[]string{"build", "--song", song_path, "--out", normalized_path},
	)
	raw_run := _trackc_test_run(
		t,
		[]string{"build", "--song", song_path, "--out", raw_path, "--no-normalize"},
	)

	// Then the default build reaches the normalize peak and the raw build stays
	// below it
	testing.expect_value(t, normalized_run.status, EXIT_OK)
	testing.expect_value(t, raw_run.status, EXIT_OK)
	normalized_peak := _trackc_test_wav_peak(t, normalized_path)
	raw_peak := _trackc_test_wav_peak(t, raw_path)
	testing.expectf(
		t,
		math.abs(normalized_peak - 0.6) < 0.02,
		"the normalized peak is %v",
		normalized_peak,
	)
	testing.expectf(t, raw_peak > 0.3 && raw_peak < 0.5, "the raw peak is %v", raw_peak)
	testing.expectf(
		t,
		raw_peak < normalized_peak,
		"raw peak %v is not below normalized peak %v",
		raw_peak,
		normalized_peak,
	)
	testing.expect(
		t,
		strings.contains(raw_run.output, "normalize: off"),
		"the summary does not name the raw mode",
	)
}

@(private = "file")
_TRACKC_TEST_SF2_SONG :: `{
	"version": 1,
	"name": "sf2-test",
	"bpm": 240,
	"rows_per_beat": 4,
	"channels": [
		{"name": "lead", "instrument": "lead"}
	],
	"instruments": [
		{"id": "lead", "kind": "sf2", "bank": BANK, "program": PROGRAM, "volume": 0.5}
	],
	"orders": ["a"],
	"patterns": {"a": [
		["C-4 01 64"],
		["..."],
		["OFF .. .."]
	]}
}`

@(private = "file")
_trackc_test_sf2_song :: proc(t: ^testing.T, directory: string, bank, program: int) -> string {
	text, _ := strings.replace_all(
		_TRACKC_TEST_SF2_SONG,
		"BANK",
		fmt.aprintf("%d", bank, allocator = context.temp_allocator),
		context.temp_allocator,
	)
	text, _ = strings.replace_all(
		text,
		"PROGRAM",
		fmt.aprintf("%d", program, allocator = context.temp_allocator),
		context.temp_allocator,
	)
	return _trackc_test_write(t, directory, "sf2.song.json", text)
}

@(private = "file")
_trackc_test_put_u8 :: proc(data: ^[dynamic]u8, value: u8) {
	_ = append(data, value)
}

@(private = "file")
_trackc_test_put_u16 :: proc(data: ^[dynamic]u8, value: u16) {
	_trackc_test_put_u8(data, u8(value))
	_trackc_test_put_u8(data, u8(value >> 8))
}

@(private = "file")
_trackc_test_put_u32 :: proc(data: ^[dynamic]u8, value: u32) {
	_trackc_test_put_u8(data, u8(value))
	_trackc_test_put_u8(data, u8(value >> 8))
	_trackc_test_put_u8(data, u8(value >> 16))
	_trackc_test_put_u8(data, u8(value >> 24))
}

@(private = "file")
_trackc_test_put_tag :: proc(data: ^[dynamic]u8, tag: string) {
	for index in 0 ..< len(tag) {
		_trackc_test_put_u8(data, tag[index])
	}
}

@(private = "file")
_trackc_test_put_name :: proc(data: ^[dynamic]u8, name: string) {
	for index in 0 ..< 20 {
		value: u8
		if index < len(name) {
			value = name[index]
		}
		_trackc_test_put_u8(data, value)
	}
}

@(private = "file")
_trackc_test_begin_chunk :: proc(data: ^[dynamic]u8, id: string) -> int {
	_trackc_test_put_tag(data, id)
	offset := len(data^)
	_trackc_test_put_u32(data, 0)
	return offset
}

@(private = "file")
_trackc_test_end_chunk :: proc(data: ^[dynamic]u8, offset: int) {
	size := len(data^) - offset - 4
	data^[offset + 0] = u8(size)
	data^[offset + 1] = u8(size >> 8)
	data^[offset + 2] = u8(size >> 16)
	data^[offset + 3] = u8(size >> 24)
	if size % 2 != 0 {
		_trackc_test_put_u8(data, 0)
	}
}

// _trackc_test_font_bytes builds a one-preset synthetic SoundFont.
@(private = "file")
_trackc_test_font_bytes :: proc() -> []u8 {
	data: [dynamic]u8
	defer delete(data)
	pcm := [12]i16{0, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000, 1100}

	_trackc_test_put_tag(&data, "RIFF")
	riff_size_offset := len(data)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_put_tag(&data, "sfbk")

	info_size := _trackc_test_begin_chunk(&data, "LIST")
	_trackc_test_put_tag(&data, "INFO")
	ifil_size := _trackc_test_begin_chunk(&data, "ifil")
	_trackc_test_put_u16(&data, 2)
	_trackc_test_put_u16(&data, 1)
	_trackc_test_end_chunk(&data, ifil_size)
	inam_size := _trackc_test_begin_chunk(&data, "INAM")
	_trackc_test_put_tag(&data, "Test Font")
	_trackc_test_put_u8(&data, 0)
	_trackc_test_end_chunk(&data, inam_size)
	_trackc_test_end_chunk(&data, info_size)

	sdta_size := _trackc_test_begin_chunk(&data, "LIST")
	_trackc_test_put_tag(&data, "sdta")
	smpl_size := _trackc_test_begin_chunk(&data, "smpl")
	for value in pcm {
		_trackc_test_put_u16(&data, u16(value))
	}
	_trackc_test_end_chunk(&data, smpl_size)
	_trackc_test_end_chunk(&data, sdta_size)

	pdta_size := _trackc_test_begin_chunk(&data, "LIST")
	_trackc_test_put_tag(&data, "pdta")

	phdr_size := _trackc_test_begin_chunk(&data, "phdr")
	_trackc_test_put_name(&data, "Piano")
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_put_name(&data, "EOP")
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 1)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_put_u32(&data, 0)
	_trackc_test_end_chunk(&data, phdr_size)

	pbag_size := _trackc_test_begin_chunk(&data, "pbag")
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 1)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_end_chunk(&data, pbag_size)

	pmod_size := _trackc_test_begin_chunk(&data, "pmod")
	// One zero terminal modulator record.
	for _ in 0 ..< 10 {
		_trackc_test_put_u8(&data, 0)
	}
	_trackc_test_end_chunk(&data, pmod_size)

	pgen_size := _trackc_test_begin_chunk(&data, "pgen")
	_trackc_test_put_u16(&data, 41)
	_trackc_test_put_u16(&data, 0)
	// One zero terminal generator record.
	for _ in 0 ..< 4 {
		_trackc_test_put_u8(&data, 0)
	}
	_trackc_test_end_chunk(&data, pgen_size)

	inst_size := _trackc_test_begin_chunk(&data, "inst")
	_trackc_test_put_name(&data, "Piano")
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_name(&data, "EOI")
	_trackc_test_put_u16(&data, 1)
	_trackc_test_end_chunk(&data, inst_size)

	ibag_size := _trackc_test_begin_chunk(&data, "ibag")
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 2)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_end_chunk(&data, ibag_size)

	imod_size := _trackc_test_begin_chunk(&data, "imod")
	// One zero terminal modulator record.
	for _ in 0 ..< 10 {
		_trackc_test_put_u8(&data, 0)
	}
	_trackc_test_end_chunk(&data, imod_size)

	igen_size := _trackc_test_begin_chunk(&data, "igen")
	_trackc_test_put_u16(&data, 53)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 54)
	_trackc_test_put_u16(&data, 1)
	// One zero terminal generator record.
	for _ in 0 ..< 4 {
		_trackc_test_put_u8(&data, 0)
	}
	_trackc_test_end_chunk(&data, igen_size)

	shdr_size := _trackc_test_begin_chunk(&data, "shdr")
	_trackc_test_put_name(&data, "Piano")
	_trackc_test_put_u32(&data, 2)
	_trackc_test_put_u32(&data, 10)
	_trackc_test_put_u32(&data, 4)
	_trackc_test_put_u32(&data, 8)
	_trackc_test_put_u32(&data, 44100)
	_trackc_test_put_u8(&data, 60)
	_trackc_test_put_u8(&data, 0)
	_trackc_test_put_u16(&data, 0)
	_trackc_test_put_u16(&data, 1)
	_trackc_test_put_name(&data, "EOS")
	for _ in 0 ..< 26 {
		_trackc_test_put_u8(&data, 0)
	}
	_trackc_test_end_chunk(&data, shdr_size)

	_trackc_test_end_chunk(&data, pdta_size)

	riff_size := u32(len(data) - 8)
	data[riff_size_offset + 0] = u8(riff_size)
	data[riff_size_offset + 1] = u8(riff_size >> 8)
	data[riff_size_offset + 2] = u8(riff_size >> 16)
	data[riff_size_offset + 3] = u8(riff_size >> 24)

	result := make([]u8, len(data), context.temp_allocator)
	copy(result, data[:])
	return result
}

@(private = "file")
_trackc_test_font_file :: proc(t: ^testing.T, directory, name: string) -> string {
	data := _trackc_test_font_bytes()
	path := _trackc_test_path(t, directory, name)
	if !testing.expect(t, os.write_entire_file(path, data) == nil, "cannot write the font") {
		return ""
	}
	return path
}

@(private = "file")
_trackc_test_report_fields :: proc(
	t: ^testing.T,
	path: string,
) -> (
	fields: map[string]json.Value,
	ok: bool,
) {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "the report file is missing") {
		return nil, false
	}
	if !testing.expect(
		t,
		json.unmarshal(data, &fields, allocator = context.temp_allocator) == nil,
		"the report JSON is not valid",
	) {
		return nil, false
	}
	return fields, true
}

@(test)
trackc_build_with_a_soundfont_records_the_font :: proc(t: ^testing.T) {
	// Given an sf2 song, a synthetic font, and a report path
	directory := _trackc_test_temp(t, "robi2d_trackc_font_build_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 0)
	font_path := _trackc_test_font_file(t, directory, "Test_Font.sf2")
	out_path := _trackc_test_path(t, directory, "build.wav")
	report_path := _trackc_test_path(t, directory, "report.json")
	if song_path == "" || font_path == "" || out_path == "" || report_path == "" {
		return
	}

	// When the song is built with the font
	run := _trackc_test_run(
		t,
		[]string {
			"build",
			"--song",
			song_path,
			"--out",
			out_path,
			"--soundfont",
			font_path,
			"--report",
			report_path,
		},
	)

	// Then the build succeeds and the report header names the font
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(
		t,
		strings.contains(run.output, "soundfont: Test_Font.sf2"),
		"the report header does not name the font",
	)
	testing.expect(t, strings.contains(run.output, "sha256 "), "the hash prefix is missing")

	// And the JSON report holds the font name and hash
	fields, fields_ok := _trackc_test_report_fields(t, report_path)
	if !fields_ok {
		return
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	name_value, name_found := fields["soundfont"]
	name, name_ok := name_value.(json.String)
	testing.expect(t, name_found && name_ok, "the report has no soundfont name")
	if name_found && name_ok {
		testing.expect_value(t, string(name), "Test_Font.sf2")
	}
	hash_value, hash_found := fields["soundfont_sha256"]
	hash, hash_ok := hash_value.(json.String)
	testing.expect(t, hash_found && hash_ok, "the report has no soundfont hash")
	if hash_found && hash_ok {
		testing.expect_value(t, len(string(hash)), 64)
	}
}

@(test)
trackc_build_without_a_soundfont_warns_and_falls_back :: proc(t: ^testing.T) {
	// Given an sf2 song and no font in the environment
	os.unset_env("ROBI2D_SOUNDFONT")
	defer os.unset_env("ROBI2D_SOUNDFONT")
	directory := _trackc_test_temp(t, "robi2d_trackc_font_fallback_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 0)
	out_path := _trackc_test_path(t, directory, "build.wav")
	if song_path == "" || out_path == "" {
		return
	}

	// When the song is built without a font
	run := _trackc_test_run(t, []string{"build", "--song", song_path, "--out", out_path})

	// Then one warning names the fallback and the build succeeds
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(
		t,
		strings.contains(run.output, "warning: no soundfont"),
		"the fallback warning is missing",
	)
	testing.expect(
		t,
		strings.contains(run.output, "oscillator fallback"),
		"the warning does not name the fallback",
	)
	testing.expect(
		t,
		!strings.contains(run.output, "soundfont: "),
		"the report names a font that was not loaded",
	)
}

@(test)
trackc_build_require_soundfont_fails :: proc(t: ^testing.T) {
	// Given an sf2 song and no font
	os.unset_env("ROBI2D_SOUNDFONT")
	defer os.unset_env("ROBI2D_SOUNDFONT")
	directory := _trackc_test_temp(t, "robi2d_trackc_font_require_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 0)
	out_path := _trackc_test_path(t, directory, "build.wav")
	if song_path == "" || out_path == "" {
		return
	}

	// When the build requires a font
	run := _trackc_test_run(
		t,
		[]string{"build", "--song", song_path, "--out", out_path, "--require-soundfont"},
	)

	// Then the build fails and names the requirement
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(
		t,
		strings.contains(run.error_output, "needs a soundfont"),
		"the required font is not named",
	)
}

@(test)
trackc_build_rejects_a_missing_preset :: proc(t: ^testing.T) {
	// Given a song that asks for a preset the font does not hold
	directory := _trackc_test_temp(t, "robi2d_trackc_font_preset_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 1)
	font_path := _trackc_test_font_file(t, directory, "Test_Font.sf2")
	out_path := _trackc_test_path(t, directory, "build.wav")
	if song_path == "" || font_path == "" || out_path == "" {
		return
	}

	// When the song is built with the font
	run := _trackc_test_run(
		t,
		[]string{"build", "--song", song_path, "--out", out_path, "--soundfont", font_path},
	)

	// Then the missing preset fails the build
	testing.expect_value(t, run.status, EXIT_FAIL)
	testing.expect(t, strings.contains(run.error_output, "no preset"), "the preset is not named")
	testing.expect(
		t,
		strings.contains(run.error_output, "bank 0 program 1"),
		"the bank and program are not named",
	)
}

@(test)
trackc_check_report_includes_the_soundfont :: proc(t: ^testing.T) {
	// Given an sf2 song, a font, and a report path
	directory := _trackc_test_temp(t, "robi2d_trackc_font_check_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 0)
	font_path := _trackc_test_font_file(t, directory, "Test_Font.sf2")
	report_path := _trackc_test_path(t, directory, "report.json")
	if song_path == "" || font_path == "" || report_path == "" {
		return
	}

	// When the song is checked with the font
	run := _trackc_test_run(
		t,
		[]string{"check", "--song", song_path, "--soundfont", font_path, "--report", report_path},
	)

	// Then the check succeeds and the report JSON holds the font fields
	testing.expect_value(t, run.status, EXIT_OK)
	fields, fields_ok := _trackc_test_report_fields(t, report_path)
	if !fields_ok {
		return
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	_, name_found := fields["soundfont"]
	_, hash_found := fields["soundfont_sha256"]
	testing.expect(t, name_found, "the report has no soundfont name")
	testing.expect(t, hash_found, "the report has no soundfont hash")
}

@(test)
trackc_uses_the_environment_soundfont :: proc(t: ^testing.T) {
	// Given a font in ROBI2D_SOUNDFONT
	directory := _trackc_test_temp(t, "robi2d_trackc_font_env_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 0)
	font_path := _trackc_test_font_file(t, directory, "Test_Font.sf2")
	out_path := _trackc_test_path(t, directory, "build.wav")
	if song_path == "" || font_path == "" || out_path == "" {
		return
	}
	if !testing.expect(
		t,
		os.set_env("ROBI2D_SOUNDFONT", font_path) == nil,
		"cannot set the font env",
	) {
		return
	}
	defer os.unset_env("ROBI2D_SOUNDFONT")

	// When the song is built without --soundfont
	run := _trackc_test_run(t, []string{"build", "--song", song_path, "--out", out_path})

	// Then the environment font is used
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(
		t,
		strings.contains(run.output, "soundfont: Test_Font.sf2"),
		"the environment font is not named",
	)
}

@(test)
trackc_preview_uses_the_soundfont :: proc(t: ^testing.T) {
	// Given an sf2 song, a font, and a preview directory
	directory := _trackc_test_temp(t, "robi2d_trackc_font_preview_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	song_path := _trackc_test_sf2_song(t, directory, 0, 0)
	font_path := _trackc_test_font_file(t, directory, "Test_Font.sf2")
	preview_dir := _trackc_test_path(t, directory, "preview")
	if song_path == "" || font_path == "" || preview_dir == "" {
		return
	}

	// When the song is previewed with the font
	run := _trackc_test_run(
		t,
		[]string{"preview", "--song", song_path, "--out", preview_dir, "--soundfont", font_path},
	)

	// Then the preview succeeds and names the font
	testing.expect_value(t, run.status, EXIT_OK)
	testing.expect(
		t,
		strings.contains(run.output, "soundfont: Test_Font.sf2"),
		"the preview summary does not name the font",
	)
}

@(test)
trackc_run_rejects_bad_soundfont_usage :: proc(t: ^testing.T) {
	// Given a soundfont flag without a value
	// When it runs
	// Then it is a usage error
	run := _trackc_test_run(
		t,
		[]string{"build", "--song", "song.song.json", "--out", "out.wav", "--soundfont"},
	)
	testing.expect_value(t, run.status, EXIT_USAGE)
}

@(test)
trackc_rejects_contradictory_soundfont_flags :: proc(t: ^testing.T) {
	// Given every command with --fallback-osc and --require-soundfont
	// When each runs
	// Then each is a usage error that names the contradiction
	commands := []string{"build", "check", "preview"}
	for command in commands {
		run := _trackc_test_run(
			t,
			[]string{command, "--song", "song.song.json", "--fallback-osc", "--require-soundfont"},
		)
		testing.expectf(
			t,
			run.status == EXIT_USAGE,
			"expected a usage error for %s, got %d",
			command,
			run.status,
		)
		testing.expect(
			t,
			strings.contains(
				run.error_output,
				"--fallback-osc cannot be used with --require-soundfont",
			),
			"the fallback and require conflict is not named",
		)
	}

	// And every command with --soundfont and --fallback-osc
	// When each runs
	// Then each is a usage error that names the contradiction
	for command in commands {
		run := _trackc_test_run(
			t,
			[]string {
				command,
				"--song",
				"song.song.json",
				"--soundfont",
				"font.sf2",
				"--fallback-osc",
			},
		)
		testing.expectf(
			t,
			run.status == EXIT_USAGE,
			"expected a usage error for %s, got %d",
			command,
			run.status,
		)
		testing.expect(
			t,
			strings.contains(run.error_output, "--soundfont cannot be used with --fallback-osc"),
			"the font and fallback conflict is not named",
		)
	}
}
