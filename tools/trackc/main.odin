// trackc builds, checks, and previews tracker songs.
//
// Usage:
//
//	trackc build --song <file> --out <file> [--format wav|ogg] [--report <file>] [--no-normalize]
//	trackc check --song <file> [--report <file>]
//	trackc preview --song <file> --out <dir> [--name <stem>]
//	trackc --help
//	trackc <command> --help
//
// A song is a .song.json tracker source. build renders it to a stereo WAV or
// OGG file and prints the analysis report. check renders it and fails on
// clipping, silence, or a DC offset. preview writes a waveform and a piano roll
// PNG under the output directory.
//
// Exit codes: 0 on success, 1 on a build, check, or preview failure, and 2 on a
// usage error.
//
// The tool is one file, so its helper procedures use the trackc prefix instead
// of the main.odin file prefix.
package main

import "core:fmt"
import "core:os"
import "core:strings"

import assetlib "../assetlib"

// EXIT_OK is the status for a successful command.
EXIT_OK :: 0

// EXIT_FAIL is the status for a build, check, or preview failure.
EXIT_FAIL :: 1

// EXIT_USAGE is the status for a bad command line.
EXIT_USAGE :: 2

// _Trackc_Arguments is one parsed command line.
//
// command is empty when the user asked for the top-level help. format holds
// "wav" or "ogg" for a build after the parser resolves it from the flag or the
// output suffix. no_normalize writes the raw render peak. soundfont names a font
// file, fallback_osc skips the font, and require_soundfont turns the fallback
// warning into an error.
@(private = "file")
_Trackc_Arguments :: struct {
	command:           string,
	help:              bool,
	song:              string,
	out:               string,
	format:            string,
	report:            string,
	name:              string,
	no_normalize:      bool,
	soundfont:         string,
	fallback_osc:      bool,
	require_soundfont: bool,
}

main :: proc() {
	os.exit(trackc_run(os.args[1:]))
}

// trackc_run parses the command line and runs one command.
//
// It returns the process exit status: EXIT_OK, EXIT_FAIL, or EXIT_USAGE.
trackc_run :: proc(arguments: []string) -> int {
	return _trackc_run_streams(arguments, os.stdout, os.stderr)
}

// _trackc_run_streams runs one command with explicit output streams.
//
// The tests use it to capture the printed report and diagnostics. output holds
// the report and warnings, and error_output holds usage and error messages.
@(private)
_trackc_run_streams :: proc(arguments: []string, output, error_output: ^os.File) -> int {
	parsed, parsed_ok := _trackc_parse(arguments, error_output)
	if !parsed_ok {
		_trackc_print_usage(error_output)
		return EXIT_USAGE
	}
	if parsed.help {
		if parsed.command == "" {
			_trackc_print_usage(output)
			return EXIT_OK
		}
		_trackc_print_command_usage(output, parsed.command)
		return EXIT_OK
	}

	switch parsed.command {
	case "build":
		return _trackc_run_build(parsed, output, error_output)
	case "check":
		return _trackc_run_check(parsed, output, error_output)
	case "preview":
		return _trackc_run_preview(parsed, output, error_output)
	}
	return EXIT_USAGE
}

@(private = "file")
_trackc_parse :: proc(
	arguments: []string,
	error_output: ^os.File,
) -> (
	parsed: _Trackc_Arguments,
	ok: bool,
) {
	if len(arguments) == 0 {
		fmt.fprintln(error_output, "trackc: a command is required")
		return parsed, false
	}

	first := arguments[0]
	if first == "--help" || first == "-h" {
		parsed.help = true
		return parsed, true
	}
	if first != "build" && first != "check" && first != "preview" {
		fmt.fprintf(error_output, "trackc: unknown command %q\n", first)
		return parsed, false
	}
	parsed.command = first

	index := 1
	for index < len(arguments) {
		argument := arguments[index]
		switch {
		case argument == "--help" || argument == "-h":
			parsed.help = true
			return parsed, true
		case argument == "--no-normalize":
			if parsed.command != "build" {
				fmt.fprintln(error_output, "trackc: --no-normalize is only valid for build")
				return parsed, false
			}
			parsed.no_normalize = true
			index += 1
		case argument == "--fallback-osc":
			parsed.fallback_osc = true
			index += 1
		case argument == "--require-soundfont":
			parsed.require_soundfont = true
			index += 1
		case argument == "--soundfont" || strings.has_prefix(argument, "--soundfont="):
			value, next_index, value_ok := _trackc_option_value(
				arguments,
				index,
				"--soundfont",
				error_output,
			)
			if !value_ok {
				return parsed, false
			}
			parsed.soundfont = value
			index = next_index + 1
		case argument == "--song" || strings.has_prefix(argument, "--song="):
			value, next_index, value_ok := _trackc_option_value(
				arguments,
				index,
				"--song",
				error_output,
			)
			if !value_ok {
				return parsed, false
			}
			parsed.song = value
			index = next_index + 1
		case argument == "--out" || strings.has_prefix(argument, "--out="):
			value, next_index, value_ok := _trackc_option_value(
				arguments,
				index,
				"--out",
				error_output,
			)
			if !value_ok {
				return parsed, false
			}
			parsed.out = value
			index = next_index + 1
		case argument == "--format" || strings.has_prefix(argument, "--format="):
			value, next_index, value_ok := _trackc_option_value(
				arguments,
				index,
				"--format",
				error_output,
			)
			if !value_ok {
				return parsed, false
			}
			if value != "wav" && value != "ogg" {
				fmt.fprintf(error_output, "trackc: --format must be wav or ogg, not %q\n", value)
				return parsed, false
			}
			parsed.format = value
			index = next_index + 1
		case argument == "--report" || strings.has_prefix(argument, "--report="):
			value, next_index, value_ok := _trackc_option_value(
				arguments,
				index,
				"--report",
				error_output,
			)
			if !value_ok {
				return parsed, false
			}
			parsed.report = value
			index = next_index + 1
		case argument == "--name" || strings.has_prefix(argument, "--name="):
			value, next_index, value_ok := _trackc_option_value(
				arguments,
				index,
				"--name",
				error_output,
			)
			if !value_ok {
				return parsed, false
			}
			parsed.name = value
			index = next_index + 1
		case:
			fmt.fprintf(error_output, "trackc: unknown argument %q\n", argument)
			return parsed, false
		}
	}

	return _trackc_validate(parsed, error_output)
}

@(private = "file")
_trackc_option_value :: proc(
	arguments: []string,
	index: int,
	name: string,
	error_output: ^os.File,
) -> (
	value: string,
	next_index: int,
	ok: bool,
) {
	argument := arguments[index]
	if argument != name {
		value = argument[len(name) + 1:]
		next_index = index
	} else {
		if index + 1 >= len(arguments) {
			fmt.fprintf(error_output, "trackc: %s needs a value\n", name)
			return "", index, false
		}
		value = arguments[index + 1]
		next_index = index + 1
	}
	if value == "" {
		fmt.fprintf(error_output, "trackc: %s needs a value\n", name)
		return "", next_index, false
	}
	return value, next_index, true
}

// _trackc_validate checks the options of one command and resolves the build
// format from the flag or the output suffix.
@(private = "file")
_trackc_validate :: proc(
	parsed: _Trackc_Arguments,
	error_output: ^os.File,
) -> (
	validated: _Trackc_Arguments,
	ok: bool,
) {
	validated = parsed
	if parsed.fallback_osc && parsed.require_soundfont {
		fmt.fprintln(
			error_output,
			"trackc: --fallback-osc cannot be used with --require-soundfont",
		)
		return validated, false
	}
	if parsed.soundfont != "" && parsed.fallback_osc {
		fmt.fprintln(error_output, "trackc: --soundfont cannot be used with --fallback-osc")
		return validated, false
	}
	switch parsed.command {
	case "build":
		if parsed.song == "" {
			fmt.fprintln(error_output, "trackc: build needs --song")
			return validated, false
		}
		if parsed.out == "" {
			fmt.fprintln(error_output, "trackc: build needs --out")
			return validated, false
		}
		if parsed.name != "" {
			fmt.fprintln(error_output, "trackc: build does not take --name")
			return validated, false
		}
		format, format_ok := _trackc_build_format(parsed.out, parsed.format)
		if !format_ok {
			_trackc_print_format_error(parsed.out, parsed.format, error_output)
			return validated, false
		}
		validated.format = format
	case "check":
		if parsed.song == "" {
			fmt.fprintln(error_output, "trackc: check needs --song")
			return validated, false
		}
		if parsed.out != "" {
			fmt.fprintln(error_output, "trackc: check does not take --out")
			return validated, false
		}
		if parsed.format != "" {
			fmt.fprintln(error_output, "trackc: check does not take --format")
			return validated, false
		}
		if parsed.name != "" {
			fmt.fprintln(error_output, "trackc: check does not take --name")
			return validated, false
		}
	case "preview":
		if parsed.song == "" {
			fmt.fprintln(error_output, "trackc: preview needs --song")
			return validated, false
		}
		if parsed.out == "" {
			fmt.fprintln(error_output, "trackc: preview needs --out")
			return validated, false
		}
		if parsed.report != "" {
			fmt.fprintln(error_output, "trackc: preview does not take --report")
			return validated, false
		}
		if parsed.format != "" {
			fmt.fprintln(error_output, "trackc: preview does not take --format")
			return validated, false
		}
		if parsed.name != "" && !_trackc_name_is_safe(parsed.name) {
			fmt.fprintln(error_output, "trackc: --name must be a file stem with no path separator")
			return validated, false
		}
	}
	if parsed.report != "" {
		if _trackc_same_file(parsed.report, parsed.song) {
			fmt.fprintln(error_output, "trackc: --report must not be the song source")
			return validated, false
		}
		if parsed.out != "" && _trackc_same_file(parsed.report, parsed.out) {
			fmt.fprintln(error_output, "trackc: --report must not be the output file")
			return validated, false
		}
	}
	return validated, true
}

// _trackc_build_format picks the build format.
//
// A .wav or .ogg suffix names the format. An explicit --format must agree with
// that suffix. A path with another suffix cannot agree, so it is a usage error.
// A path with no suffix needs an explicit --format.
@(private = "file")
_trackc_build_format :: proc(out, explicit: string) -> (format: string, ok: bool) {
	suffix_format, suffix_ok := _trackc_format_from_suffix(out)
	if explicit != "" {
		if suffix_ok {
			return explicit, explicit == suffix_format
		}
		return explicit, !_trackc_has_suffix(out)
	}
	if !suffix_ok {
		return "", false
	}
	return suffix_format, true
}

@(private = "file")
_trackc_format_from_suffix :: proc(path: string) -> (format: string, ok: bool) {
	if strings.has_suffix(path, ".wav") {
		return "wav", true
	}
	if strings.has_suffix(path, ".ogg") {
		return "ogg", true
	}
	return "", false
}

// _trackc_has_suffix reports whether the last path element has an extension.
//
// A leading dot names a hidden file, not an extension.
@(private = "file")
_trackc_has_suffix :: proc(path: string) -> bool {
	_, file := os.split_path(path)
	return strings.last_index_byte(file, '.') > 0
}

@(private = "file")
_trackc_print_format_error :: proc(out, explicit: string, error_output: ^os.File) {
	if explicit == "" {
		fmt.fprintf(
			error_output,
			"trackc: cannot infer the format from %q; use --format wav or --format ogg\n",
			out,
		)
		return
	}
	fmt.fprintf(error_output, "trackc: --format %s does not match the output %q\n", explicit, out)
}

// _trackc_name_is_safe reports whether a preview stem stays inside out_dir.
@(private = "file")
_trackc_name_is_safe :: proc(name: string) -> bool {
	if name == "" || name == "." || name == ".." {
		return false
	}
	if strings.contains(name, "/") || strings.contains(name, "\\") {
		return false
	}
	return true
}

// _trackc_resolve_path returns an absolute cleaned path.
//
// It works on a path that does not exist yet, because the usage check runs
// before the source is read. A failed resolve returns ok false.
@(private = "file")
_trackc_resolve_path :: proc(path: string) -> (resolved: string, ok: bool) {
	cleaned, clean_err := os.clean_path(path, context.temp_allocator)
	if clean_err != nil {
		return "", false
	}
	if os.is_absolute_path(cleaned) {
		return cleaned, true
	}
	working, working_err := os.get_working_directory(context.temp_allocator)
	if working_err != nil {
		return "", false
	}
	joined, join_err := os.join_path({working, cleaned}, context.temp_allocator)
	if join_err != nil {
		return "", false
	}
	return joined, true
}

// _trackc_same_file reports whether two paths reach the same file.
//
// Both paths are cleaned and made absolute first, so "./x" and "a/../x" match
// "x". The call compares the paths, not the file contents, so neither file
// needs to exist.
@(private = "file")
_trackc_same_file :: proc(a, b: string) -> bool {
	if a == "" || b == "" {
		return false
	}
	resolved_a, a_ok := _trackc_resolve_path(a)
	resolved_b, b_ok := _trackc_resolve_path(b)
	if !a_ok || !b_ok {
		return false
	}
	return os.are_paths_identical(resolved_a, resolved_b)
}

// _trackc_default_name returns the source base name with .song.json removed.
@(private = "file")
_trackc_default_name :: proc(path: string) -> string {
	_, file := os.split_path(path)
	if strings.has_suffix(file, ".song.json") {
		return file[:len(file) - len(".song.json")]
	}
	return file
}

// _trackc_load parses one song and prints its diagnostics.
//
// The caller owns the returned song and report. A failed load returns a zero
// song and a report that holds the diagnostics.
@(private = "file")
_trackc_load :: proc(
	path: string,
	output, error_output: ^os.File,
) -> (
	song: assetlib.Song,
	report: assetlib.Report,
	err: assetlib.Song_Error,
	ok: bool,
) {
	report = assetlib.report_init(context.allocator)
	loaded, load_err := assetlib.song_load_file(path, &report)
	song = loaded
	_trackc_print_report(&report, output, error_output)
	if load_err != .None {
		if !assetlib.report_has_errors(&report) {
			fmt.fprintf(
				error_output,
				"trackc: %s: %s\n",
				path,
				assetlib.song_error_string(load_err),
			)
		}
		return song, report, load_err, false
	}
	return song, report, .None, true
}

@(private = "file")
_Trackc_Soundfont :: struct {
	font:   assetlib.Sf2_Font,
	loaded: bool,
	// name and sha256 are clones owned by the caller's allocator.
	name:   string,
	sha256: string,
}

// _trackc_open_soundfont resolves and loads the font for one command.
//
// The order is --fallback-osc, --soundfont, then ROBI2D_SOUNDFONT. A song that
// uses sf2 with no font prints one warning and uses the oscillator fallback,
// unless --require-soundfont is set. A loaded font is checked against every sf2
// instrument preset. The returned name and sha256 are cloned with allocator.
// The caller frees the result with _trackc_release_soundfont, and passes that
// helper the same allocator.
@(private = "file")
_trackc_open_soundfont :: proc(
	parsed: _Trackc_Arguments,
	song: ^assetlib.Song,
	output, error_output: ^os.File,
	allocator := context.allocator,
) -> (
	result: _Trackc_Soundfont,
	ok: bool,
) {
	path := ""
	if !parsed.fallback_osc {
		if parsed.soundfont != "" {
			path = parsed.soundfont
		} else {
			path = os.get_env("ROBI2D_SOUNDFONT", context.temp_allocator)
		}
	}
	if path == "" {
		if assetlib.song_uses_sf2(song) {
			if parsed.require_soundfont {
				fmt.fprintln(
					error_output,
					"trackc: the song needs a soundfont; pass --soundfont or set ROBI2D_SOUNDFONT",
				)
				return {}, false
			}
			fmt.fprintln(output, "trackc: warning: no soundfont, using the oscillator fallback")
		}
		return {}, true
	}

	report := assetlib.report_init(context.allocator)
	defer assetlib.report_destroy(&report)
	font, font_err := assetlib.sf2_load_file(path, &report, allocator)
	if font_err != .None {
		_trackc_print_report(&report, output, error_output)
		fmt.fprintf(
			error_output,
			"trackc: cannot load soundfont %s: %s\n",
			path,
			assetlib.sf2_error_string(font_err),
		)
		return {}, false
	}
	result = _Trackc_Soundfont {
		font   = font,
		loaded = true,
	}
	font_ok := assetlib.song_render_font_check(song, &result.font, &report)
	_trackc_print_report(&report, output, error_output)
	if !font_ok {
		_trackc_release_soundfont(&result, allocator)
		return {}, false
	}
	digest, hash_err := assetlib.manifest_sha256_file(path, allocator)
	if hash_err != .None {
		_trackc_release_soundfont(&result, allocator)
		fmt.fprintf(error_output, "trackc: cannot hash soundfont %s\n", path)
		return {}, false
	}
	result.sha256 = digest
	name, name_err := strings.clone(os.base(path), allocator)
	if name_err != nil {
		_trackc_release_soundfont(&result, allocator)
		fmt.fprintln(error_output, "trackc: cannot allocate the soundfont name")
		return {}, false
	}
	result.name = name
	return result, true
}

// _trackc_release_soundfont frees the font and its metadata.
//
// It frees the name and sha256 with allocator and then destroys the font. The
// call is safe on a zero value.
@(private = "file")
_trackc_release_soundfont :: proc(soundfont: ^_Trackc_Soundfont, allocator := context.allocator) {
	delete(soundfont.name, allocator)
	delete(soundfont.sha256, allocator)
	if soundfont.loaded {
		assetlib.sf2_destroy(&soundfont.font)
	}
	soundfont^ = {}
}

@(private = "file")
_trackc_soundfont_summary :: proc(soundfont: _Trackc_Soundfont, output: ^os.File) {
	if !soundfont.loaded {
		return
	}
	prefix := soundfont.sha256
	if len(prefix) > 12 {
		prefix = prefix[:12]
	}
	fmt.fprintf(output, "  soundfont: %s sha256 %s\n", soundfont.name, prefix)
}

@(private = "file")
_trackc_run_build :: proc(parsed: _Trackc_Arguments, output, error_output: ^os.File) -> int {
	song, load_report, load_err, load_ok := _trackc_load(parsed.song, output, error_output)
	defer assetlib.song_destroy(&song)
	defer assetlib.report_destroy(&load_report)
	if !load_ok {
		if !assetlib.report_has_errors(&load_report) {
			fmt.fprintf(
				error_output,
				"trackc: build failed: %s\n",
				assetlib.song_error_string(load_err),
			)
		}
		return EXIT_FAIL
	}

	soundfont, soundfont_ok := _trackc_open_soundfont(
		parsed,
		&song,
		output,
		error_output,
		context.allocator,
	)
	defer _trackc_release_soundfont(&soundfont, context.allocator)
	if !soundfont_ok {
		return EXIT_FAIL
	}

	render: assetlib.Song_Render
	render_err: assetlib.Song_Render_Error
	if soundfont.loaded {
		render, render_err = assetlib.song_render_sf2(&song, &soundfont.font)
	} else {
		render, render_err = assetlib.song_render(&song)
	}
	defer assetlib.song_render_destroy(&render)
	if render_err != .None {
		fmt.fprintf(
			error_output,
			"trackc: build failed: %s\n",
			assetlib.song_render_error_string(render_err),
		)
		return EXIT_FAIL
	}

	check, check_err := assetlib.song_check_analyze(&song, &render)
	defer assetlib.song_check_report_destroy(&check)
	if check_err == .Invalid_Source || check_err == .Allocation_Failed {
		fmt.fprintf(
			error_output,
			"trackc: build failed: %s\n",
			assetlib.song_check_error_string(check_err),
		)
		return EXIT_FAIL
	}
	if soundfont.loaded {
		if !assetlib.song_check_report_set_soundfont(&check, soundfont.name, soundfont.sha256) {
			fmt.fprintln(error_output, "trackc: build failed: allocation failed")
			return EXIT_FAIL
		}
	}
	assetlib.song_check_report_print(&check, output)

	raw_clipped := check.clipped_samples > 0
	raw_silent := check.silent
	raw_dc_offset := check_err == .Dc_Offset
	if !parsed.no_normalize {
		assetlib.audio_normalize(render.samples, f32(assetlib.AUDIO_NORMALIZE_PEAK))
	}

	written := false
	write_err := assetlib.Audio_Error.None
	switch parsed.format {
	case "wav":
		written, write_err = assetlib.song_render_write_wav(parsed.out, &render)
	case "ogg":
		written, write_err = assetlib.song_render_write_ogg(parsed.out, &render)
	}
	if !written {
		fmt.fprintf(
			error_output,
			"trackc: build failed: %s\n",
			assetlib.audio_error_string(write_err),
		)
		return EXIT_FAIL
	}

	if raw_clipped {
		fmt.fprintln(output, "trackc: warning: the raw render clips")
	}
	if raw_silent {
		fmt.fprintln(output, "trackc: warning: the raw render is silent")
	}
	if raw_dc_offset {
		fmt.fprintln(output, "trackc: warning: the raw render has a DC offset")
	}

	if parsed.report != "" {
		if !_trackc_write_report(parsed.report, &check, error_output) {
			return EXIT_FAIL
		}
	}

	fmt.fprintln(output, "trackc: build ok")
	fmt.fprintf(output, "  song:   %s\n", parsed.song)
	fmt.fprintf(output, "  out:    %s\n", parsed.out)
	fmt.fprintf(output, "  format: %s\n", parsed.format)
	if parsed.no_normalize {
		fmt.fprintln(output, "  normalize: off")
	} else {
		fmt.fprintf(output, "  normalize: peak %.3f\n", assetlib.AUDIO_NORMALIZE_PEAK)
	}
	if parsed.report != "" {
		fmt.fprintf(output, "  report: %s\n", parsed.report)
	}
	return EXIT_OK
}

@(private = "file")
_trackc_run_check :: proc(parsed: _Trackc_Arguments, output, error_output: ^os.File) -> int {
	song, load_report, load_err, load_ok := _trackc_load(parsed.song, output, error_output)
	defer assetlib.song_destroy(&song)
	defer assetlib.report_destroy(&load_report)
	if !load_ok {
		fmt.fprintf(
			error_output,
			"trackc: check failed: %s\n",
			assetlib.song_error_string(load_err),
		)
		return EXIT_FAIL
	}

	soundfont, soundfont_ok := _trackc_open_soundfont(
		parsed,
		&song,
		output,
		error_output,
		context.allocator,
	)
	defer _trackc_release_soundfont(&soundfont, context.allocator)
	if !soundfont_ok {
		return EXIT_FAIL
	}

	render: assetlib.Song_Render
	render_err: assetlib.Song_Render_Error
	if soundfont.loaded {
		render, render_err = assetlib.song_render_sf2(&song, &soundfont.font)
	} else {
		render, render_err = assetlib.song_render(&song)
	}
	defer assetlib.song_render_destroy(&render)
	if render_err != .None {
		fmt.fprintf(
			error_output,
			"trackc: check failed: %s\n",
			assetlib.song_render_error_string(render_err),
		)
		return EXIT_FAIL
	}

	check, check_err := assetlib.song_check_analyze(&song, &render)
	defer assetlib.song_check_report_destroy(&check)
	if check_err == .Invalid_Source || check_err == .Allocation_Failed {
		fmt.fprintf(
			error_output,
			"trackc: check failed: %s\n",
			assetlib.song_check_error_string(check_err),
		)
		return EXIT_FAIL
	}
	if soundfont.loaded {
		if !assetlib.song_check_report_set_soundfont(&check, soundfont.name, soundfont.sha256) {
			fmt.fprintln(error_output, "trackc: check failed: allocation failed")
			return EXIT_FAIL
		}
	}
	assetlib.song_check_report_print(&check, output)

	if parsed.report != "" {
		if !_trackc_write_report(parsed.report, &check, error_output) {
			fmt.fprintln(error_output, "trackc: check failed: the report file was not written")
			return EXIT_FAIL
		}
	}
	if check_err != .None {
		fmt.fprintf(
			error_output,
			"trackc: check failed: %s\n",
			assetlib.song_check_error_string(check_err),
		)
		return EXIT_FAIL
	}
	fmt.fprintf(output, "trackc: check ok: %s\n", parsed.song)
	return EXIT_OK
}

@(private = "file")
_trackc_run_preview :: proc(parsed: _Trackc_Arguments, output, error_output: ^os.File) -> int {
	song, load_report, load_err, load_ok := _trackc_load(parsed.song, output, error_output)
	defer assetlib.song_destroy(&song)
	defer assetlib.report_destroy(&load_report)
	if !load_ok {
		fmt.fprintf(
			error_output,
			"trackc: preview failed: %s\n",
			assetlib.song_error_string(load_err),
		)
		return EXIT_FAIL
	}

	soundfont, soundfont_ok := _trackc_open_soundfont(
		parsed,
		&song,
		output,
		error_output,
		context.allocator,
	)
	defer _trackc_release_soundfont(&soundfont, context.allocator)
	if !soundfont_ok {
		return EXIT_FAIL
	}

	render: assetlib.Song_Render
	render_err: assetlib.Song_Render_Error
	if soundfont.loaded {
		render, render_err = assetlib.song_render_sf2(&song, &soundfont.font)
	} else {
		render, render_err = assetlib.song_render(&song)
	}
	defer assetlib.song_render_destroy(&render)
	if render_err != .None {
		fmt.fprintf(
			error_output,
			"trackc: preview failed: %s\n",
			assetlib.song_render_error_string(render_err),
		)
		return EXIT_FAIL
	}

	name := parsed.name
	if name == "" {
		name = _trackc_default_name(parsed.song)
	}
	preview_report, preview_err := assetlib.song_preview_write(&song, &render, parsed.out, name)
	defer assetlib.report_destroy(&preview_report)
	_trackc_print_report(&preview_report, output, error_output)
	if preview_err != .None {
		if !assetlib.report_has_errors(&preview_report) {
			fmt.fprintf(
				error_output,
				"trackc: preview failed: %s\n",
				assetlib.song_preview_error_string(preview_err),
			)
		}
		return EXIT_FAIL
	}

	wave_path, wave_ok := _trackc_preview_path(parsed.out, name, assetlib.SONG_PREVIEW_WAVE_SUFFIX)
	piano_path, piano_ok := _trackc_preview_path(
		parsed.out,
		name,
		assetlib.SONG_PREVIEW_PIANO_SUFFIX,
	)
	if !wave_ok || !piano_ok {
		fmt.fprintln(error_output, "trackc: preview wrote the files but the paths failed")
		return EXIT_FAIL
	}
	fmt.fprintln(output, "trackc: preview ok")
	_trackc_soundfont_summary(soundfont, output)
	fmt.fprintf(output, "  wave:  %s\n", wave_path)
	fmt.fprintf(output, "  piano: %s\n", piano_path)
	return EXIT_OK
}

@(private = "file")
_trackc_preview_path :: proc(out_dir, name, suffix: string) -> (path: string, ok: bool) {
	file_name := fmt.aprintf("%s%s", name, suffix, allocator = context.temp_allocator)
	joined, join_err := os.join_path({out_dir, file_name}, context.temp_allocator)
	if join_err != nil {
		return "", false
	}
	return joined, true
}

// _trackc_write_report writes the analysis report as pretty JSON.
//
// The call creates the parent directory when it is missing. It returns false
// after printing an error message.
@(private = "file")
_trackc_write_report :: proc(
	path: string,
	report: ^assetlib.Song_Check_Report,
	error_output: ^os.File,
) -> bool {
	data, data_ok := assetlib.song_check_report_json(report)
	if !data_ok {
		fmt.fprintf(error_output, "trackc: cannot build the report JSON for %s\n", path)
		return false
	}
	defer delete(data)

	if directory, _ := os.split_path(path); directory != "" {
		if make_err := os.make_directory_all(directory);
		   make_err != nil && !os.is_directory(directory) {
			fmt.fprintf(error_output, "trackc: cannot create %s\n", directory)
			return false
		}
	}
	if write_err := os.write_entire_file(path, data); write_err != nil {
		fmt.fprintf(error_output, "trackc: cannot write %s\n", path)
		return false
	}
	return true
}

// _trackc_print_report prints every diagnostic in source order.
//
// A warning goes to output and an error goes to error_output.
@(private = "file")
_trackc_print_report :: proc(report: ^assetlib.Report, output, error_output: ^os.File) {
	for &diagnostic in report.diagnostics {
		_trackc_print_diagnostic(&diagnostic, output, error_output)
	}
}

// _trackc_print_diagnostic prints one diagnostic as:
//
//	<severity>: <file>: <field>: <message>
//
// An empty file or field is left out, together with its separator.
@(private = "file")
_trackc_print_diagnostic :: proc(
	diagnostic: ^assetlib.Report_Diagnostic,
	output, error_output: ^os.File,
) {
	severity := "error"
	file := error_output
	if diagnostic.severity == .Warning {
		severity = "warning"
		file = output
	}

	fmt.fprintf(file, "%s: ", severity)
	if diagnostic.file != "" {
		fmt.fprint(file, diagnostic.file)
		if diagnostic.field != "" {
			fmt.fprint(file, ": ")
		}
	}
	if diagnostic.field != "" {
		fmt.fprint(file, diagnostic.field)
	}
	if diagnostic.file != "" || diagnostic.field != "" {
		fmt.fprint(file, ": ")
	}
	fmt.fprint(file, diagnostic.message)
	if diagnostic.expected.present {
		fmt.fprintf(file, " (expected: %s)", diagnostic.expected.text)
	}
	if diagnostic.actual.present {
		fmt.fprintf(file, " (actual: %s)", diagnostic.actual.text)
	}
	fmt.fprintln(file)
}

@(private = "file")
_trackc_print_usage :: proc(file: ^os.File) {
	fmt.fprintln(file, "trackc builds, checks, and previews tracker songs")
	fmt.fprintln(file)
	fmt.fprintln(file, "usage:")
	fmt.fprintln(
		file,
		"  trackc build --song <file> --out <file> [--format wav|ogg] [--report <file>] [--no-normalize]",
	)
	fmt.fprintln(
		file,
		"               [--soundfont <path>] [--fallback-osc | --require-soundfont]",
	)
	fmt.fprintln(file, "  trackc check --song <file> [--report <file>]")
	fmt.fprintln(
		file,
		"               [--soundfont <path>] [--fallback-osc | --require-soundfont]",
	)
	fmt.fprintln(file, "  trackc preview --song <file> --out <dir> [--name <stem>]")
	fmt.fprintln(
		file,
		"               [--soundfont <path>] [--fallback-osc | --require-soundfont]",
	)
	fmt.fprintln(file, "  trackc --help")
	fmt.fprintln(file, "  trackc <command> --help")
	fmt.fprintln(file)
	fmt.fprintln(file, "commands:")
	fmt.fprintln(file, "  build    Render a song to a stereo WAV or OGG file")
	fmt.fprintln(file, "  check    Render a song and report clipping, silence, or a DC offset")
	fmt.fprintln(file, "  preview  Write a waveform PNG and a piano roll PNG")
	fmt.fprintln(file)
	fmt.fprintln(file, "options:")
	fmt.fprintln(file, "  --song <file>    Source .song.json file")
	fmt.fprintln(file, "  --out <path>     Output file for build, output directory for preview")
	fmt.fprintln(file, "  --format <kind>  wav or ogg. Defaults to the output suffix")
	fmt.fprintln(file, "  --report <file>  Write the analysis report as JSON")
	fmt.fprintln(file, "  --name <stem>    Preview file stem. Defaults to the source base name")
	fmt.fprintln(
		file,
		"  --no-normalize   Write the raw render peak instead of normalizing to 0.6",
	)
	fmt.fprintln(file, "  --soundfont <path>  Load this SF2 and play sf2 instruments")
	fmt.fprintln(file, "  --fallback-osc      Play sf2 instruments with the oscillator fallback.")
	fmt.fprintln(file, "                      Cannot be combined with --soundfont")
	fmt.fprintln(file, "  --require-soundfont Fail when a song needs a font and none is given.")
	fmt.fprintln(file, "                      Cannot be combined with --fallback-osc")
	fmt.fprintln(file, "  -h, --help       Show help")
	fmt.fprintln(file)
	fmt.fprintln(file, "exit codes:")
	fmt.fprintln(file, "  0  success")
	fmt.fprintln(file, "  1  build, check, or preview failed")
	fmt.fprintln(file, "  2  usage error")
}

@(private = "file")
_trackc_print_command_usage :: proc(file: ^os.File, command: string) {
	switch command {
	case "build":
		fmt.fprintln(
			file,
			"usage: trackc build --song <file> --out <file> [--format wav|ogg] [--report <file>] [--no-normalize]",
		)
		fmt.fprintln(file, "       [--soundfont <path>] [--fallback-osc | --require-soundfont]")
		fmt.fprintln(file)
		fmt.fprintln(file, "Render <song> as stereo 44100 Hz audio and print the analysis report.")
		fmt.fprintln(file, "The format comes from the --format flag or the .wav or .ogg output")
		fmt.fprintln(
			file,
			"suffix. The samples are normalized to peak 0.6 unless --no-normalize is",
		)
		fmt.fprintln(file, "given. A clipped or silent raw render still writes the file and")
		fmt.fprintln(file, "prints a warning.")
		fmt.fprintln(file, "--soundfont loads an SF2 font. Without one, sf2 instruments use their")
		fmt.fprintln(
			file,
			"oscillator fallback and print a warning. --require-soundfont fails instead.",
		)
	case "check":
		fmt.fprintln(
			file,
			"usage: trackc check --song <file> [--report <file>] [--soundfont <path>] [--fallback-osc | --require-soundfont]",
		)
		fmt.fprintln(file)
		fmt.fprintln(file, "Render <song> and print the analysis report. The check fails on")
		fmt.fprintln(file, "clipping, silence, a DC offset, a parse error, or a render error.")
		fmt.fprintln(file, "Warnings are printed and do not fail the check.")
		fmt.fprintln(file, "--soundfont loads an SF2 font. Without one, sf2 instruments use their")
		fmt.fprintln(
			file,
			"oscillator fallback and print a warning. --require-soundfont fails instead.",
		)
	case "preview":
		fmt.fprintln(
			file,
			"usage: trackc preview --song <file> --out <dir> [--name <stem>] [--soundfont <path>] [--fallback-osc | --require-soundfont]",
		)
		fmt.fprintln(file)
		fmt.fprintln(file, "Write <dir>/<stem>.wave.png and <dir>/<stem>.piano.png.")
		fmt.fprintln(file, "<stem> defaults to the source base name with .song.json removed.")
		fmt.fprintln(file, "--soundfont loads an SF2 font. Without one, sf2 instruments use their")
		fmt.fprintln(
			file,
			"oscillator fallback and print a warning. --require-soundfont fails instead.",
		)
	}
}
