// assetc builds, checks, and previews asset packs.
//
// Usage:
//
//	assetc build --source <source_dir> --out <pack_dir> [--no-palette-copy] [--root <path>]
//	assetc check --pack <pack_dir>
//	assetc preview --pack <pack_dir> --out <preview_dir>
//	assetc --help
//	assetc <command> --help
//
// The command reads a source pack that holds pack.json, a palette, one or more
// .vec.json sheets, and optional .rig.json rigs. It writes a built pack that
// holds manifest.json, report.json, the atlas, the standalone images, and the
// compiled rigs.
//
// Exit codes: 0 on success, 1 on a build, check, or preview failure, and 2 on a
// usage error.
//
// The tool is one file, so its helper procedures use the assetc prefix instead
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

// _Assetc_Arguments is one parsed command line.
//
// command is empty when the user asked for the top-level help. copy_palette
// defaults to true, so a build copies the palette unless the flag turns it off.
// root overrides the manifest root field for a build. soundfont loads a
// SoundFont for a build or verifies one for a check. soundfont_license and
// fallback_osc apply to a build only.
@(private = "file")
_Assetc_Arguments :: struct {
	command:           string,
	help:              bool,
	source:            string,
	out:               string,
	pack:              string,
	root:              string,
	copy_palette:      bool,
	soundfont:         string,
	soundfont_license: string,
	fallback_osc:      bool,
}

main :: proc() {
	os.exit(assetc_run(os.args[1:]))
}

// assetc_run parses the command line and runs one command.
assetc_run :: proc(arguments: []string) -> int {
	parsed, parsed_ok := _assetc_parse(arguments)
	if !parsed_ok {
		_assetc_print_usage(os.stderr)
		return EXIT_USAGE
	}
	if parsed.help {
		if parsed.command == "" {
			_assetc_print_usage(os.stdout)
			return EXIT_OK
		}
		_assetc_print_command_usage(os.stdout, parsed.command)
		return EXIT_OK
	}

	switch parsed.command {
	case "build":
		return _assetc_run_build(
			parsed.source,
			parsed.out,
			parsed.copy_palette,
			parsed.root,
			parsed.soundfont,
			parsed.soundfont_license,
			parsed.fallback_osc,
		)
	case "check":
		return _assetc_run_check(parsed.pack, parsed.soundfont)
	case "preview":
		return _assetc_run_preview(parsed.pack, parsed.out)
	}
	return EXIT_USAGE
}

@(private = "file")
_assetc_parse :: proc(arguments: []string) -> (parsed: _Assetc_Arguments, ok: bool) {
	parsed.copy_palette = true
	if len(arguments) == 0 {
		fmt.eprintln("assetc: a command is required")
		return parsed, false
	}

	first := arguments[0]
	if first == "--help" || first == "-h" {
		parsed.help = true
		return parsed, true
	}
	if first != "build" && first != "check" && first != "preview" {
		fmt.eprintf("assetc: unknown command %q\n", first)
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
		case argument == "--no-palette-copy":
			if parsed.command != "build" {
				fmt.eprintln("assetc: --no-palette-copy is only valid for build")
				return parsed, false
			}
			parsed.copy_palette = false
			index += 1
		case argument == "--source" || strings.has_prefix(argument, "--source="):
			value, next_index, value_ok := _assetc_option_value(arguments, index, "--source")
			if !value_ok {
				return parsed, false
			}
			parsed.source = value
			index = next_index + 1
		case argument == "--out" || strings.has_prefix(argument, "--out="):
			value, next_index, value_ok := _assetc_option_value(arguments, index, "--out")
			if !value_ok {
				return parsed, false
			}
			parsed.out = value
			index = next_index + 1
		case argument == "--pack" || strings.has_prefix(argument, "--pack="):
			value, next_index, value_ok := _assetc_option_value(arguments, index, "--pack")
			if !value_ok {
				return parsed, false
			}
			parsed.pack = value
			index = next_index + 1
		case argument == "--root" || strings.has_prefix(argument, "--root="):
			if parsed.command != "build" {
				fmt.eprintln("assetc: --root is only valid for build")
				return parsed, false
			}
			value, next_index, value_ok := _assetc_option_value(arguments, index, "--root")
			if !value_ok {
				return parsed, false
			}
			parsed.root = value
			index = next_index + 1
		case argument == "--soundfont" || strings.has_prefix(argument, "--soundfont="):
			if parsed.command != "build" && parsed.command != "check" {
				fmt.eprintln("assetc: --soundfont is only valid for build and check")
				return parsed, false
			}
			value, next_index, value_ok := _assetc_option_value(arguments, index, "--soundfont")
			if !value_ok {
				return parsed, false
			}
			parsed.soundfont = value
			index = next_index + 1
		case argument == "--soundfont-license" ||
		     strings.has_prefix(argument, "--soundfont-license="):
			if parsed.command != "build" {
				fmt.eprintln("assetc: --soundfont-license is only valid for build")
				return parsed, false
			}
			value, next_index, value_ok := _assetc_option_value(
				arguments,
				index,
				"--soundfont-license",
			)
			if !value_ok {
				return parsed, false
			}
			parsed.soundfont_license = value
			index = next_index + 1
		case argument == "--fallback-osc":
			if parsed.command != "build" {
				fmt.eprintln("assetc: --fallback-osc is only valid for build")
				return parsed, false
			}
			parsed.fallback_osc = true
			index += 1
		case:
			fmt.eprintf("assetc: unknown argument %q\n", argument)
			return parsed, false
		}
	}

	switch parsed.command {
	case "build":
		if parsed.source == "" {
			fmt.eprintln("assetc: build needs --source")
			return parsed, false
		}
		if parsed.out == "" {
			fmt.eprintln("assetc: build needs --out")
			return parsed, false
		}
		if parsed.pack != "" {
			fmt.eprintln("assetc: build does not take --pack")
			return parsed, false
		}
		if parsed.soundfont_license != "" && parsed.soundfont == "" {
			fmt.eprintln("assetc: --soundfont-license needs --soundfont")
			return parsed, false
		}
		if parsed.soundfont != "" && parsed.fallback_osc {
			fmt.eprintln("assetc: --soundfont cannot be used with --fallback-osc")
			return parsed, false
		}
	case "check":
		if parsed.pack == "" {
			fmt.eprintln("assetc: check needs --pack")
			return parsed, false
		}
		if parsed.source != "" || parsed.out != "" {
			fmt.eprintln("assetc: check takes only --pack")
			return parsed, false
		}
	case "preview":
		if parsed.pack == "" {
			fmt.eprintln("assetc: preview needs --pack")
			return parsed, false
		}
		if parsed.out == "" {
			fmt.eprintln("assetc: preview needs --out")
			return parsed, false
		}
		if parsed.source != "" {
			fmt.eprintln("assetc: preview does not take --source")
			return parsed, false
		}
	}
	return parsed, true
}

@(private = "file")
_assetc_option_value :: proc(
	arguments: []string,
	index: int,
	name: string,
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
			fmt.eprintf("assetc: %s needs a value\n", name)
			return "", index, false
		}
		value = arguments[index + 1]
		next_index = index + 1
	}
	if value == "" {
		fmt.eprintf("assetc: %s needs a value\n", name)
		return "", next_index, false
	}
	return value, next_index, true
}

@(private = "file")
_assetc_run_build :: proc(
	source_dir, out_dir: string,
	copy_palette: bool,
	root, soundfont_path, soundfont_license: string,
	fallback_osc: bool,
) -> int {
	pack, load_report, load_err := assetlib.asset_pack_load(source_dir)
	defer assetlib.asset_pack_destroy(&pack)
	defer assetlib.report_destroy(&load_report)

	_assetc_print_report(&load_report, os.stdout)
	if load_err != .None {
		if !assetlib.report_has_errors(&load_report) {
			fmt.eprintf("assetc: build failed: %s\n", assetlib.asset_pack_error_string(load_err))
		}
		return EXIT_FAIL
	}

	options := assetlib.Asset_Build_Options {
		out_dir           = out_dir,
		copy_palette      = copy_palette,
		root              = root,
		soundfont_path    = soundfont_path,
		soundfont_license = soundfont_license,
		fallback_osc      = fallback_osc,
	}
	build_report, build_err := assetlib.asset_build(&pack, options)
	defer assetlib.report_destroy(&build_report)

	_assetc_print_report(&build_report, os.stdout)
	if build_err != .None {
		if !assetlib.report_has_errors(&build_report) {
			fmt.eprintf("assetc: build failed: %s\n", assetlib.asset_build_error_string(build_err))
		}
		return EXIT_FAIL
	}
	if assetlib.report_has_errors(&build_report) {
		return EXIT_FAIL
	}

	_assetc_print_build_summary(&pack, source_dir, out_dir, copy_palette)
	if soundfont_path != "" && !fallback_osc {
		_assetc_print_soundfont_summary(soundfont_path)
	}
	warnings := assetlib.report_warning_count(&build_report)
	if warnings > 0 {
		fmt.printf("  warnings: %d\n", warnings)
	}
	return EXIT_OK
}

// _assetc_print_soundfont_summary prints the font base name and hash prefix.
@(private = "file")
_assetc_print_soundfont_summary :: proc(path: string) {
	digest, hash_err := assetlib.manifest_sha256_file(path)
	if hash_err != .None {
		return
	}
	defer delete(digest)
	prefix := digest
	if len(prefix) > 12 {
		prefix = prefix[:12]
	}
	fmt.printf("  soundfont: %s sha256 %s\n", os.base(path), prefix)
}

@(private = "file")
_assetc_print_build_summary :: proc(
	pack: ^assetlib.Asset_Pack_Source,
	source_dir, out_dir: string,
	copy_palette: bool,
) {
	atlas_sheets := 0
	image_sheets := 0
	atlas_parts := 0
	for sheet in pack.sheets {
		if sheet.output == "" {
			atlas_sheets += 1
			atlas_parts += len(sheet.parts)
		} else {
			image_sheets += 1
		}
	}

	fmt.println("assetc: build ok")
	fmt.printf("  source: %s\n", source_dir)
	fmt.printf("  pack:   %s\n", out_dir)
	fmt.printf("  sheets: %d atlas, %d image\n", atlas_sheets, image_sheets)
	fmt.printf("  atlas parts: %d\n", atlas_parts)
	fmt.printf("  rigs:   %d\n", len(pack.rigs))
	palette_state := "not copied"
	if copy_palette {
		palette_state = "copied"
	}
	fmt.printf("  palette: %s\n", palette_state)
}

@(private = "file")
_assetc_run_check :: proc(pack_dir, soundfont_path: string) -> int {
	options := assetlib.Asset_Check_Options {
		check_audio_levels = true,
		soundfont_path     = soundfont_path,
	}
	report, err := assetlib.asset_check(pack_dir, options)
	defer assetlib.report_destroy(&report)

	_assetc_print_report(&report, os.stdout)
	if err != .None {
		if !assetlib.report_has_errors(&report) {
			fmt.eprintf("assetc: check failed: %s\n", assetlib.asset_check_error_string(err))
		}
		return EXIT_FAIL
	}
	if assetlib.report_has_errors(&report) {
		return EXIT_FAIL
	}

	warnings := assetlib.report_warning_count(&report)
	if warnings > 0 {
		fmt.printf("assetc: check ok: %s (%d warnings)\n", pack_dir, warnings)
	} else {
		fmt.printf("assetc: check ok: %s\n", pack_dir)
	}
	return EXIT_OK
}

@(private = "file")
_assetc_run_preview :: proc(pack_dir, out_dir: string) -> int {
	report, err := assetlib.asset_preview(pack_dir, out_dir)
	defer assetlib.report_destroy(&report)

	_assetc_print_report(&report, os.stdout)
	if err != .None {
		if !assetlib.report_has_errors(&report) {
			fmt.eprintf("assetc: preview failed: %s\n", assetlib.asset_preview_error_string(err))
		}
		return EXIT_FAIL
	}
	if assetlib.report_has_errors(&report) {
		return EXIT_FAIL
	}

	sprites_path, sprites_err := os.join_path(
		{out_dir, assetlib.ASSET_PREVIEW_SPRITES_FILE},
		context.temp_allocator,
	)
	index_path, index_err := os.join_path(
		{out_dir, assetlib.ASSET_PREVIEW_JSON_FILE},
		context.temp_allocator,
	)
	if sprites_err != nil || index_err != nil {
		fmt.eprintln("assetc: preview wrote the files but the paths could not be built")
		return EXIT_FAIL
	}
	fmt.println("assetc: preview ok")
	fmt.printf("  sprites: %s\n", sprites_path)
	fmt.printf("  index:   %s\n", index_path)
	return EXIT_OK
}

// _assetc_print_report prints every diagnostic in source order.
//
// A warning goes to output. An error goes to stderr.
@(private = "file")
_assetc_print_report :: proc(report: ^assetlib.Report, output: ^os.File) {
	for &diagnostic in report.diagnostics {
		_assetc_print_diagnostic(&diagnostic, output)
	}
}

// _assetc_print_diagnostic prints one diagnostic as:
//
//	<severity>: <file>: <field>: <message>
//
// An empty file or field is left out, together with its separator. A warning
// goes to output and an error goes to stderr.
@(private = "file")
_assetc_print_diagnostic :: proc(diagnostic: ^assetlib.Report_Diagnostic, output: ^os.File) {
	severity := "error"
	file := os.stderr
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
_assetc_print_usage :: proc(file: ^os.File) {
	fmt.fprintln(file, "assetc builds, checks, and previews asset packs")
	fmt.fprintln(file)
	fmt.fprintln(file, "usage:")
	fmt.fprintln(
		file,
		"  assetc build --source <source_dir> --out <pack_dir> [--no-palette-copy] [--root <path>]",
	)
	fmt.fprintln(
		file,
		"                [--soundfont <path> [--soundfont-license <text>] | --fallback-osc]",
	)
	fmt.fprintln(file, "  assetc check --pack <pack_dir> [--soundfont <path>]")
	fmt.fprintln(file, "  assetc preview --pack <pack_dir> --out <preview_dir>")
	fmt.fprintln(file, "  assetc --help")
	fmt.fprintln(file, "  assetc <command> --help")
	fmt.fprintln(file)
	fmt.fprintln(file, "commands:")
	fmt.fprintln(file, "  build    Read a source pack and write a built pack")
	fmt.fprintln(file, "  check    Verify a built pack against its manifest")
	fmt.fprintln(file, "  preview  Write a contact sheet, a preview index, a pose sheet and")
	fmt.fprintln(file, "           animation strips per rig, and waveform and spectrogram")
	fmt.fprintln(file, "           views for music")
	fmt.fprintln(file)
	fmt.fprintln(file, "options:")
	fmt.fprintln(file, "  --source <dir>     Source pack directory that holds pack.json")
	fmt.fprintln(file, "  --out <dir>        Build output directory or preview directory")
	fmt.fprintln(file, "  --pack <dir>       Built pack directory that holds manifest.json")
	fmt.fprintln(
		file,
		"  --root <path>      Manifest root for a build. Defaults to the output path",
	)
	fmt.fprintln(file, "                     relative to the working directory, or \".\" when the")
	fmt.fprintln(
		file,
		"                     output is outside it. The path must be pack-relative.",
	)
	fmt.fprintln(file, "  --no-palette-copy  Do not copy the palette into the built pack")
	fmt.fprintln(
		file,
		"  --soundfont <path> Load a SoundFont for a build, or verify one for a check",
	)
	fmt.fprintln(file, "  --soundfont-license <text>  Manifest license label for the SoundFont")
	fmt.fprintln(file, "  --fallback-osc     Render sf2 instruments with their oscillator fields")
	fmt.fprintln(file, "  -h, --help         Show help")
	fmt.fprintln(file)
	fmt.fprintln(file, "exit codes:")
	fmt.fprintln(file, "  0  success")
	fmt.fprintln(file, "  1  build, check, or preview failed")
	fmt.fprintln(file, "  2  usage error")
}

@(private = "file")
_assetc_print_command_usage :: proc(file: ^os.File, command: string) {
	switch command {
	case "build":
		fmt.fprintln(
			file,
			"usage: assetc build --source <source_dir> --out <pack_dir> [--no-palette-copy] [--root <path>]",
		)
		fmt.fprintln(
			file,
			"       [--soundfont <path> [--soundfont-license <text>] | --fallback-osc]",
		)
		fmt.fprintln(file)
		fmt.fprintln(
			file,
			"Read <source_dir>/pack.json, the palette, every sheet, every rig, and every",
		)
		fmt.fprintln(file, "audio entry it lists. Write a pack to <pack_dir> with manifest.json,")
		fmt.fprintln(file, "report.json, the atlas, images, compiled rigs, and audio files.")
		fmt.fprintln(
			file,
			"The build replaces <pack_dir> only after every file is written. The palette",
		)
		fmt.fprintln(file, "is copied unless --no-palette-copy is given. An existing README.md")
		fmt.fprintln(file, "in <pack_dir> is kept.")
		fmt.fprintln(
			file,
			"--root sets the manifest root field. It must be pack-relative. Without it,",
		)
		fmt.fprintln(
			file,
			"the root is the output path relative to the working directory, or \".\" when",
		)
		fmt.fprintln(file, "the output is outside it.")
		fmt.fprintln(
			file,
			"--soundfont loads one SoundFont, checks every sf2 instrument preset, and",
		)
		fmt.fprintln(file, "records the font name and SHA-256 in the manifest. Without a font, a")
		fmt.fprintln(file, "song that uses sf2 fails unless --fallback-osc is given.")
	case "check":
		fmt.fprintln(file, "usage: assetc check --pack <pack_dir> [--soundfont <path>]")
		fmt.fprintln(file)
		fmt.fprintln(
			file,
			"Verify <pack_dir> against manifest.json. Every listed file must exist and",
		)
		fmt.fprintln(
			file,
			"match its hash. A PNG or JSON asset must be valid. Warnings are printed",
		)
		fmt.fprintln(file, "and do not fail the check.")
		fmt.fprintln(
			file,
			"--soundfont hashes the font and compares it with the manifest soundfont",
		)
		fmt.fprintln(file, "hash. Without it, a manifest soundfont hash is not verified.")
	case "preview":
		fmt.fprintln(file, "usage: assetc preview --pack <pack_dir> --out <preview_dir>")
		fmt.fprintln(file)
		fmt.fprintln(file, "Write <preview_dir>/sprites.png, a contact sheet,")
		fmt.fprintln(file, "<preview_dir>/preview.json, a cell index, one")
		fmt.fprintln(file, "<preview_dir>/<rig>_poses.png pose sheet per compiled rig,")
		fmt.fprintln(file, "and one <preview_dir>/<rig>_<animation>_strip.png animation")
		fmt.fprintln(file, "strip per rig animation.")
		fmt.fprintln(
			file,
			"Write waveform and spectrogram views for music under <preview_dir>/audio.",
		)
	}
}
