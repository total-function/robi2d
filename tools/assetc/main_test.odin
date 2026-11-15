package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

import assetlib "../assetlib"

@(private = "file")
_ASSETC_TEST_PALETTE :: `{
	"colors": [
		{"name": "ink", "hex": "#10101C"},
		{"name": "red", "hex": "#C7444A"}
	]
}`

@(private = "file")
_ASSETC_TEST_SHEET :: `{
	"version": 1,
	"name": "shared_ui",
	"output": "shared/ui.png",
	"parts": [{
		"name": "badge",
		"size": [8, 8],
		"pivot": [4, 4],
		"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:ink"}]
	}]
}`

@(private = "file")
_ASSETC_TEST_PACK :: `{
	"version": 1,
	"name": "test",
	"palette": "palette.json",
	"atlas": {
		"image": "shared/atlas.png",
		"descriptor": "shared/atlas.json",
		"max_width": 256,
		"max_height": 256,
		"padding": 1
	},
	"sheets": ["shared/ui.vec.json"]
}`

@(private = "file")
_assetc_test_temp :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private = "file")
_assetc_test_join :: proc(t: ^testing.T, directory, relative: string) -> string {
	joined, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the test path") {
		return ""
	}
	return joined
}

@(private = "file")
_assetc_test_write :: proc(t: ^testing.T, directory, relative, text: string) -> bool {
	full_path := _assetc_test_join(t, directory, relative)
	if full_path == "" {
		return false
	}
	parent, _ := os.split_path(full_path)
	if parent != "" {
		if make_err := os.make_directory_all(parent); make_err != nil && !os.is_directory(parent) {
			testing.expectf(t, false, "cannot create the directory for %s", relative)
			return false
		}
	}
	if write_err := os.write_entire_file(full_path, text); write_err != nil {
		testing.expectf(t, false, "cannot write %s", relative)
		return false
	}
	return true
}

@(private = "file")
_assetc_test_source :: proc(t: ^testing.T, pattern: string) -> string {
	source_dir := _assetc_test_temp(t, pattern)
	if source_dir == "" {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "palette.json", _ASSETC_TEST_PALETTE) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "shared/ui.vec.json", _ASSETC_TEST_SHEET) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "pack.json", _ASSETC_TEST_PACK) {
		return ""
	}
	return source_dir
}

@(test)
assetc_run_help_succeeds :: proc(t: ^testing.T) {
	// Given the top-level and build help flags
	// When each runs
	// Then both succeed
	testing.expect_value(t, assetc_run([]string{"--help"}), EXIT_OK)
	testing.expect_value(t, assetc_run([]string{"build", "--help"}), EXIT_OK)
}

@(test)
assetc_run_rejects_bad_usage :: proc(t: ^testing.T) {
	// Given no command, an unknown command, and missing required options
	// When each runs
	// Then each is a usage error
	testing.expect_value(t, assetc_run([]string{}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"unknown"}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"build", "--source", "source"}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"check"}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"preview", "--pack", "pack"}), EXIT_USAGE)
}

@(test)
assetc_run_builds_checks_and_previews_a_pack :: proc(t: ^testing.T) {
	// Given a source pack and two output directories
	source_dir := _assetc_test_source(t, "robi2d_assetc_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	preview_dir := _assetc_test_temp(t, "robi2d_assetc_preview_*")
	if preview_dir == "" {
		return
	}
	defer os.remove_all(preview_dir)

	// When the pack is built without the palette, checked, and previewed
	// Then every command succeeds
	testing.expect_value(
		t,
		assetc_run(
			[]string{"build", "--source", source_dir, "--out", pack_dir, "--no-palette-copy"},
		),
		EXIT_OK,
	)
	testing.expect_value(t, assetc_run([]string{"check", "--pack", pack_dir}), EXIT_OK)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", pack_dir, "--out", preview_dir}),
		EXIT_OK,
	)
}

@(test)
assetc_run_reports_a_missing_input :: proc(t: ^testing.T) {
	// Given a missing source and a missing pack
	// When each command runs
	// Then each reports a failure exit code
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"build",
				"--source",
				"/rob2d_missing_source",
				"--out",
				"/tmp/robi2d_assetc_out",
			},
		),
		EXIT_FAIL,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", "/robi2d_missing_pack"}),
		EXIT_FAIL,
	)
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"preview",
				"--pack",
				"/robi2d_missing_pack",
				"--out",
				"/tmp/robi2d_assetc_preview",
			},
		),
		EXIT_FAIL,
	)
}

@(private = "file")
_ASSETC_TEST_SF2_SONG :: `{
	"version": 1,
	"name": "sf2-test",
	"bpm": 240,
	"rows_per_beat": 4,
	"instruments": [
		{"id": "lead", "kind": "sf2", "bank": BANK, "program": PROGRAM, "volume": 0.5}
	],
	"channels": [
		{"name": "lead", "instrument": "lead"}
	],
	"orders": ["a"],
	"patterns": {"a": [
		["C-4 01 64"],
		["..."],
		["OFF .. .."]
	]}
}`

@(private = "file")
_assetc_test_sf2_song :: proc(bank, program: int) -> string {
	text, _ := strings.replace_all(
		_ASSETC_TEST_SF2_SONG,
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
	return text
}

@(private = "file")
_ASSETC_TEST_AUDIO :: `{
	"version": 1,
	"sample_rate": 22050,
	"sfx": [],
	"music": [
		{"path": "shared/music/launch.ogg", "song": "audio/songs/launch.song.json"}
	]
}`

@(private = "file")
_ASSETC_TEST_AUDIO_PACK :: `{
	"version": 1,
	"name": "test",
	"palette": "palette.json",
	"atlas": {
		"image": "shared/atlas.png",
		"descriptor": "shared/atlas.json",
		"max_width": 256,
		"max_height": 256,
		"padding": 1
	},
	"sheets": ["shared/ui.vec.json"],
	"audio": "audio/audio.json"
}`

@(private = "file")
_assetc_test_sf2_source :: proc(t: ^testing.T, pattern: string, bank, program: int) -> string {
	source_dir := _assetc_test_temp(t, pattern)
	if source_dir == "" {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "palette.json", _ASSETC_TEST_PALETTE) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "shared/ui.vec.json", _ASSETC_TEST_SHEET) {
		return ""
	}
	if !_assetc_test_write(
		t,
		source_dir,
		"audio/songs/launch.song.json",
		_assetc_test_sf2_song(bank, program),
	) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "audio/audio.json", _ASSETC_TEST_AUDIO) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "pack.json", _ASSETC_TEST_AUDIO_PACK) {
		return ""
	}
	return source_dir
}

@(private = "file")
_assetc_test_put_u8 :: proc(data: ^[dynamic]u8, value: u8) {
	_ = append(data, value)
}

@(private = "file")
_assetc_test_put_u16 :: proc(data: ^[dynamic]u8, value: u16) {
	_assetc_test_put_u8(data, u8(value))
	_assetc_test_put_u8(data, u8(value >> 8))
}

@(private = "file")
_assetc_test_put_u32 :: proc(data: ^[dynamic]u8, value: u32) {
	_assetc_test_put_u8(data, u8(value))
	_assetc_test_put_u8(data, u8(value >> 8))
	_assetc_test_put_u8(data, u8(value >> 16))
	_assetc_test_put_u8(data, u8(value >> 24))
}

@(private = "file")
_assetc_test_put_tag :: proc(data: ^[dynamic]u8, tag: string) {
	for index in 0 ..< len(tag) {
		_assetc_test_put_u8(data, tag[index])
	}
}

@(private = "file")
_assetc_test_put_name :: proc(data: ^[dynamic]u8, name: string) {
	for index in 0 ..< 20 {
		value: u8
		if index < len(name) {
			value = name[index]
		}
		_assetc_test_put_u8(data, value)
	}
}

@(private = "file")
_assetc_test_begin_chunk :: proc(data: ^[dynamic]u8, id: string) -> int {
	_assetc_test_put_tag(data, id)
	offset := len(data^)
	_assetc_test_put_u32(data, 0)
	return offset
}

@(private = "file")
_assetc_test_end_chunk :: proc(data: ^[dynamic]u8, offset: int) {
	size := len(data^) - offset - 4
	data^[offset + 0] = u8(size)
	data^[offset + 1] = u8(size >> 8)
	data^[offset + 2] = u8(size >> 16)
	data^[offset + 3] = u8(size >> 24)
	if size % 2 != 0 {
		_assetc_test_put_u8(data, 0)
	}
}

// _assetc_test_font_bytes builds a one-preset synthetic SoundFont.
@(private = "file")
_assetc_test_font_bytes :: proc() -> []u8 {
	data: [dynamic]u8
	defer delete(data)
	// A 441 Hz sawtooth long enough to survive OGG encoding. The short ramp in
	// the parser fixture is fine for sample checks but too short for a peak
	// decode.
	pcm: [4096]i16
	for index in 0 ..< len(pcm) {
		pcm[index] = i16(((index % 100) - 50) * 200)
	}

	_assetc_test_put_tag(&data, "RIFF")
	riff_size_offset := len(data)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_tag(&data, "sfbk")

	info_size := _assetc_test_begin_chunk(&data, "LIST")
	_assetc_test_put_tag(&data, "INFO")
	ifil_size := _assetc_test_begin_chunk(&data, "ifil")
	_assetc_test_put_u16(&data, 2)
	_assetc_test_put_u16(&data, 1)
	_assetc_test_end_chunk(&data, ifil_size)
	inam_size := _assetc_test_begin_chunk(&data, "INAM")
	_assetc_test_put_tag(&data, "Test Font")
	_assetc_test_put_u8(&data, 0)
	_assetc_test_end_chunk(&data, inam_size)
	_assetc_test_end_chunk(&data, info_size)

	sdta_size := _assetc_test_begin_chunk(&data, "LIST")
	_assetc_test_put_tag(&data, "sdta")
	smpl_size := _assetc_test_begin_chunk(&data, "smpl")
	for value in pcm {
		_assetc_test_put_u16(&data, u16(value))
	}
	_assetc_test_end_chunk(&data, smpl_size)
	_assetc_test_end_chunk(&data, sdta_size)

	pdta_size := _assetc_test_begin_chunk(&data, "LIST")
	_assetc_test_put_tag(&data, "pdta")

	phdr_size := _assetc_test_begin_chunk(&data, "phdr")
	_assetc_test_put_name(&data, "Piano")
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_name(&data, "EOP")
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 1)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_u32(&data, 0)
	_assetc_test_end_chunk(&data, phdr_size)

	pbag_size := _assetc_test_begin_chunk(&data, "pbag")
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 1)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_end_chunk(&data, pbag_size)

	pmod_size := _assetc_test_begin_chunk(&data, "pmod")
	// One zero terminal modulator record.
	for _ in 0 ..< 10 {
		_assetc_test_put_u8(&data, 0)
	}
	_assetc_test_end_chunk(&data, pmod_size)

	pgen_size := _assetc_test_begin_chunk(&data, "pgen")
	_assetc_test_put_u16(&data, 41)
	_assetc_test_put_u16(&data, 0)
	// One zero terminal generator record.
	for _ in 0 ..< 4 {
		_assetc_test_put_u8(&data, 0)
	}
	_assetc_test_end_chunk(&data, pgen_size)

	inst_size := _assetc_test_begin_chunk(&data, "inst")
	_assetc_test_put_name(&data, "Piano")
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_name(&data, "EOI")
	_assetc_test_put_u16(&data, 1)
	_assetc_test_end_chunk(&data, inst_size)

	ibag_size := _assetc_test_begin_chunk(&data, "ibag")
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 2)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_end_chunk(&data, ibag_size)

	imod_size := _assetc_test_begin_chunk(&data, "imod")
	// One zero terminal modulator record.
	for _ in 0 ..< 10 {
		_assetc_test_put_u8(&data, 0)
	}
	_assetc_test_end_chunk(&data, imod_size)

	igen_size := _assetc_test_begin_chunk(&data, "igen")
	_assetc_test_put_u16(&data, 53)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 54)
	_assetc_test_put_u16(&data, 1)
	// One zero terminal generator record.
	for _ in 0 ..< 4 {
		_assetc_test_put_u8(&data, 0)
	}
	_assetc_test_end_chunk(&data, igen_size)

	shdr_size := _assetc_test_begin_chunk(&data, "shdr")
	_assetc_test_put_name(&data, "Piano")
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_u32(&data, u32(len(pcm)))
	_assetc_test_put_u32(&data, 0)
	_assetc_test_put_u32(&data, u32(len(pcm)))
	_assetc_test_put_u32(&data, 44100)
	_assetc_test_put_u8(&data, 60)
	_assetc_test_put_u8(&data, 0)
	_assetc_test_put_u16(&data, 0)
	_assetc_test_put_u16(&data, 1)
	_assetc_test_put_name(&data, "EOS")
	for _ in 0 ..< 26 {
		_assetc_test_put_u8(&data, 0)
	}
	_assetc_test_end_chunk(&data, shdr_size)

	_assetc_test_end_chunk(&data, pdta_size)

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
_assetc_test_font_file :: proc(t: ^testing.T, directory, name: string) -> string {
	data := _assetc_test_font_bytes()
	path := _assetc_test_join(t, directory, name)
	if !testing.expect(t, os.write_entire_file(path, data) == nil, "cannot write the font") {
		return ""
	}
	return path
}

@(test)
assetc_run_build_sf2_without_a_font_fails :: proc(t: ^testing.T) {
	// Given a source pack whose song uses an sf2 instrument
	source_dir := _assetc_test_sf2_source(t, "robi2d_assetc_sf2_no_font_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_sf2_no_font_out_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When it is built without a font
	status := assetc_run([]string{"build", "--source", source_dir, "--out", pack_dir})

	// Then the build fails and tells the reader which flags to pass
	testing.expect_value(t, status, EXIT_FAIL)
	testing.expect(
		t,
		!os.is_file(_assetc_test_join(t, pack_dir, "manifest.json")),
		"the failed build wrote a manifest",
	)
}

@(test)
assetc_run_build_sf2_falls_back_to_the_oscillator :: proc(t: ^testing.T) {
	// Given a source pack whose song uses an sf2 instrument
	source_dir := _assetc_test_sf2_source(t, "robi2d_assetc_sf2_fallback_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_sf2_fallback_out_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When it is built with the oscillator fallback
	status := assetc_run(
		[]string{"build", "--source", source_dir, "--out", pack_dir, "--fallback-osc"},
	)

	// Then the build succeeds and the manifest has no soundfont object
	testing.expect_value(t, status, EXIT_OK)
	manifest, manifest_err := assetlib.manifest_load(
		_assetc_test_join(t, pack_dir, "manifest.json"),
	)
	if !testing.expect_value(t, manifest_err, assetlib.Manifest_Error.None) {
		return
	}
	defer assetlib.manifest_destroy(&manifest)
	testing.expect_value(t, manifest.soundfont.name, "")
}

@(test)
assetc_run_build_records_the_soundfont :: proc(t: ^testing.T) {
	// Given a source pack whose song uses an sf2 instrument and a synthetic font
	source_dir := _assetc_test_sf2_source(t, "robi2d_assetc_sf2_font_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	font_dir := _assetc_test_temp(t, "robi2d_assetc_sf2_font_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _assetc_test_font_file(t, font_dir, "Test_Font.sf2")
	if font_path == "" {
		return
	}
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_sf2_font_out_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When it is built with the font and a license
	status := assetc_run(
		[]string {
			"build",
			"--source",
			source_dir,
			"--out",
			pack_dir,
			"--soundfont",
			font_path,
			"--soundfont-license",
			"MIT",
		},
	)

	// Then the manifest records the base name, hash, and license
	testing.expect_value(t, status, EXIT_OK)
	manifest, manifest_err := assetlib.manifest_load(
		_assetc_test_join(t, pack_dir, "manifest.json"),
	)
	if !testing.expect_value(t, manifest_err, assetlib.Manifest_Error.None) {
		return
	}
	defer assetlib.manifest_destroy(&manifest)
	digest, digest_err := assetlib.manifest_sha256_file(font_path)
	if !testing.expect_value(t, digest_err, assetlib.Manifest_Error.None) {
		return
	}
	defer delete(digest)
	testing.expect_value(t, manifest.soundfont.name, "Test_Font.sf2")
	testing.expect_value(t, manifest.soundfont.sha256, digest)
	testing.expect_value(t, manifest.soundfont.license, "MIT")
}

@(test)
assetc_run_check_verifies_the_soundfont_hash :: proc(t: ^testing.T) {
	// Given a pack built with a font
	source_dir := _assetc_test_sf2_source(t, "robi2d_assetc_check_font_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	font_dir := _assetc_test_temp(t, "robi2d_assetc_check_font_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _assetc_test_font_file(t, font_dir, "Test_Font.sf2")
	if font_path == "" {
		return
	}
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_check_font_out_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !testing.expect_value(
		t,
		assetc_run(
			[]string{"build", "--source", source_dir, "--out", pack_dir, "--soundfont", font_path},
		),
		EXIT_OK,
	) {
		return
	}

	// When the pack is checked with the matching font
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", pack_dir, "--soundfont", font_path}),
		EXIT_OK,
	)

	// And the font changes, the check fails
	if !testing.expect(
		t,
		os.write_entire_file(font_path, "different font bytes") == nil,
		"cannot change the font file",
	) {
		return
	}
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", pack_dir, "--soundfont", font_path}),
		EXIT_FAIL,
	)
}

@(test)
assetc_run_check_warns_without_a_soundfont_path :: proc(t: ^testing.T) {
	// Given a pack built with a font
	source_dir := _assetc_test_sf2_source(t, "robi2d_assetc_check_warn_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	font_dir := _assetc_test_temp(t, "robi2d_assetc_check_warn_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _assetc_test_font_file(t, font_dir, "Test_Font.sf2")
	if font_path == "" {
		return
	}
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_check_warn_out_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !testing.expect_value(
		t,
		assetc_run(
			[]string{"build", "--source", source_dir, "--out", pack_dir, "--soundfont", font_path},
		),
		EXIT_OK,
	) {
		return
	}

	// When the pack is checked without a font
	// Then the warning does not fail the check
	testing.expect_value(t, assetc_run([]string{"check", "--pack", pack_dir}), EXIT_OK)
}

@(test)
assetc_run_rejects_soundfont_flags_on_wrong_commands :: proc(t: ^testing.T) {
	// Given soundfont flags on commands that do not take them
	// When each runs
	// Then each is a usage error
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", "pack", "--fallback-osc"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", "pack", "--soundfont-license", "MIT"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", "pack", "--out", "out", "--soundfont", "font"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"build", "--source", "source", "--out", "out", "--soundfont"}),
		EXIT_USAGE,
	)
}

@(test)
assetc_run_rejects_contradictory_soundfont_flags :: proc(t: ^testing.T) {
	// Given a build with a license and no font
	// When it runs
	// Then it is a usage error
	testing.expect_value(
		t,
		assetc_run(
			[]string{"build", "--source", "source", "--out", "out", "--soundfont-license", "MIT"},
		),
		EXIT_USAGE,
	)

	// Given a build with a font and the oscillator fallback
	// When it runs
	// Then it is a usage error
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"build",
				"--source",
				"source",
				"--out",
				"out",
				"--soundfont",
				"font.sf2",
				"--fallback-osc",
			},
		),
		EXIT_USAGE,
	)
}

@(private = "file")
_ASSETC_TEST_ATLAS_SHEET :: `{
	"version": 1,
	"name": "shared_atlas",
	"parts": [{
		"name": "badge",
		"size": [8, 8],
		"pivot": [4, 4],
		"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:ink"}]
	}]
}`

@(private = "file")
_ASSETC_TEST_RIG :: `{
	"version": 1,
	"name": "hero",
	"art": "shared/atlas.vec.json",
	"output": "shared/hero.rig.json",
	"bones": [{"name": "root"}],
	"slots": [{"part": "badge", "bone": "root"}],
	"animations": {
		"wave": {
			"duration": 1,
			"loop": true,
			"tracks": {
				"root": {
					"rotate": [
						{"time": 0, "value": 0},
						{"time": 1, "value": 10}
					]
				}
			}
		}
	}
}`

@(private = "file")
_ASSETC_TEST_RIG_PACK :: `{
	"version": 1,
	"name": "test",
	"palette": "palette.json",
	"atlas": {
		"image": "shared/atlas.png",
		"descriptor": "shared/atlas.json",
		"max_width": 256,
		"max_height": 256,
		"padding": 1
	},
	"sheets": ["shared/atlas.vec.json"],
	"rigs": ["shared/hero.rig.json"]
}`

@(test)
assetc_run_builds_checks_and_previews_a_rig_pack :: proc(t: ^testing.T) {
	// Given a source pack with one atlas sheet and one rig
	source_dir := _assetc_test_temp(t, "robi2d_assetc_rig_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_assetc_test_write(t, source_dir, "palette.json", _ASSETC_TEST_PALETTE) {
		return
	}
	if !_assetc_test_write(t, source_dir, "shared/atlas.vec.json", _ASSETC_TEST_ATLAS_SHEET) {
		return
	}
	if !_assetc_test_write(t, source_dir, "shared/hero.rig.json", _ASSETC_TEST_RIG) {
		return
	}
	if !_assetc_test_write(t, source_dir, "pack.json", _ASSETC_TEST_RIG_PACK) {
		return
	}
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_rig_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	preview_dir := _assetc_test_temp(t, "robi2d_assetc_rig_preview_*")
	if preview_dir == "" {
		return
	}
	defer os.remove_all(preview_dir)

	// When the pack is built, checked, and previewed
	// Then every command succeeds
	testing.expect_value(
		t,
		assetc_run([]string{"build", "--source", source_dir, "--out", pack_dir}),
		EXIT_OK,
	)
	testing.expect_value(t, assetc_run([]string{"check", "--pack", pack_dir}), EXIT_OK)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", pack_dir, "--out", preview_dir}),
		EXIT_OK,
	)

	// And the compiled rig and pose sheet are present
	testing.expect(
		t,
		os.is_file(_assetc_test_join(t, pack_dir, "shared/hero.rig.json")),
		"the compiled rig is missing",
	)
	testing.expect(
		t,
		os.is_file(_assetc_test_join(t, preview_dir, "hero_poses.png")),
		"the pose sheet is missing",
	)
}

@(test)
assetc_run_build_accepts_a_manifest_root :: proc(t: ^testing.T) {
	// Given a source pack and an output directory
	source_dir := _assetc_test_source(t, "robi2d_assetc_root_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_root_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When the build sets a manifest root
	// Then the build succeeds and the manifest carries the root
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"build",
				"--source",
				source_dir,
				"--out",
				pack_dir,
				"--root",
				"assets/examples/pack",
			},
		),
		EXIT_OK,
	)
	manifest, manifest_err := assetlib.manifest_load(
		_assetc_test_join(t, pack_dir, "manifest.json"),
	)
	if !testing.expect_value(t, manifest_err, assetlib.Manifest_Error.None) {
		return
	}
	defer assetlib.manifest_destroy(&manifest)
	testing.expect_value(t, manifest.root, "assets/examples/pack")
}

@(test)
assetc_run_rejects_a_bad_root_argument :: proc(t: ^testing.T) {
	// Given a build without a root value and a root on another command
	// When each runs
	// Then each is a usage error
	testing.expect_value(
		t,
		assetc_run([]string{"build", "--source", "source", "--out", "out", "--root"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", "pack", "--root", "assets"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", "pack", "--out", "out", "--root", "assets"}),
		EXIT_USAGE,
	)
}
