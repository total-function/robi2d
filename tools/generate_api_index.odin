// Generates docs/reference/api_index.md from the public procedures in package engine.
//
// Run it through the Makefile:
//
//	make api-index       writes docs/reference/api_index.md
//	make check-api-index fails when docs/reference/api_index.md is stale
//
// `make check` runs the stale check, so a public API change must regenerate
// the index in the same commit.
package main

import "core:fmt"
import "core:odin/ast"
import "core:odin/parser"
import "core:os"
import "core:slice"
import "core:strings"

DEFAULT_ENGINE_DIR :: "engine"
DEFAULT_OUTPUT :: "docs/reference/api_index.md"
INTENT_MAX_LENGTH :: 160

// Group is the task heading that a public procedure appears under.
Group :: enum {
	Engine,
	Scene,
	Input,
	Render,
	UI,
	Audio,
	Physics,
	World,
	Assets,
	Utility,
	Other,
}

GROUP_NAMES := [Group]string {
	.Engine  = "Engine",
	.Scene   = "Scene",
	.Input   = "Input",
	.Render  = "Render",
	.UI      = "UI",
	.Audio   = "Audio",
	.Physics = "Physics",
	.World   = "World",
	.Assets  = "Assets",
	.Utility = "Utility",
	.Other   = "Other",
}

// File_Group maps an engine file to its group. Add a file here when a new
// engine module lands. A file that is not listed goes to Other.
File_Group :: struct {
	file:  string,
	group: Group,
}

FILE_GROUPS := []File_Group {
	{"engine.odin", .Engine},
	{"engine_state.odin", .Engine},
	{"window.odin", .Engine},
	{"screen.odin", .Engine},
	{"screenshot.odin", .Engine},
	{"screenshot_capture.odin", .Engine},
	{"screenshot_platform.odin", .Engine},
	{"gif.odin", .Engine},
	{"cursor.odin", .Engine},
	{"debug.odin", .Engine},
	{"debug_posix.odin", .Engine},
	{"debug_windows.odin", .Engine},
	{"logger.odin", .Engine},
	{"scene.odin", .Scene},
	{"scene_manager.odin", .Scene},
	{"camera.odin", .Scene},
	{"post_process.odin", .Scene},
	{"input.odin", .Input},
	{"input_settings.odin", .Input},
	{"event.odin", .Input},
	{"keyboard.odin", .Input},
	{"mouse.odin", .Input},
	{"gamepad.odin", .Input},
	{"gamepad_vibration.odin", .Input},
	{"touch.odin", .Input},
	{"texture.odin", .Render},
	{"texture_atlas.odin", .Render},
	{"atlas.odin", .Render},
	{"sprite.odin", .Render},
	{"shader.odin", .Render},
	{"render_texture.odin", .Render},
	{"draw.odin", .Render},
	{"effects.odin", .Render},
	{"shapes.odin", .Render},
	{"image.odin", .Render},
	{"text.odin", .Render},
	{"color.odin", .Render},
	{"sprite_animation.odin", .Render},
	{"sprite_animation_state_machine.odin", .Render},
	{"ui_containers.odin", .UI},
	{"ui_core.odin", .UI},
	{"ui_engine.odin", .UI},
	{"ui_layout.odin", .UI},
	{"ui_nav.odin", .UI},
	{"ui_types.odin", .UI},
	{"ui_widgets.odin", .UI},
	{"audio_bus.odin", .Audio},
	{"audio_clip.odin", .Audio},
	{"audio_stream_file.odin", .Audio},
	{"audio_effect.odin", .Audio},
	{"audio_fade.odin", .Audio},
	{"audio_sound.odin", .Audio},
	{"audio_spatial.odin", .Audio},
	{"audio_stream.odin", .Audio},
	{"xpbd.odin", .Physics},
	{"collision.odin", .Physics},
	{"spatial_hash.odin", .Physics},
	{"particles.odin", .Physics},
	{"raycast.odin", .Physics},
	{"world_map.odin", .World},
	{"world_map_asset.odin", .World},
	{"world_map_render.odin", .World},
	{"dual_grid.odin", .World},
	{"minimap.odin", .World},
	{"pathfinding.odin", .World},
	{"asset.odin", .Assets},
	{"asset_file.odin", .Assets},
	{"asset_cache.odin", .Assets},
	{"save.odin", .Utility},
	{"save_file.odin", .Utility},
	{"arena.odin", .Utility},
	{"animation.odin", .Utility},
	{"ease.odin", .Utility},
	{"noise.odin", .Utility},
	{"object_pool.odin", .Utility},
	{"rand.odin", .Utility},
	{"rect.odin", .Utility},
	{"vec.odin", .Utility},
}

// Proc_Info is one row in the index.
Proc_Info :: struct {
	name:      string,
	group:     Group,
	signature: string,
	intent:    string,
}

main :: proc() {
	out_path := DEFAULT_OUTPUT
	check := false

	for argument in os.args[1:] {
		switch {
		case argument == "-check":
			check = true
		case argument == "-h" || argument == "--help":
			print_usage()
			return
		case strings.has_prefix(argument, "-out:"):
			out_path = argument[len("-out:"):]
			if out_path == "" {
				fmt.eprintln("api index: -out requires a path")
				os.exit(1)
			}
		case:
			fmt.eprintf("api index: unknown argument %q\n", argument)
			print_usage()
			os.exit(1)
		}
	}

	procs, parsed := collect_procs()
	if !parsed {
		os.exit(1)
	}
	output := build_index(procs[:])

	if check {
		if !check_index(output) {
			os.exit(1)
		}
		fmt.println("api index: docs/reference/api_index.md is up to date")
		return
	}

	if err := os.write_entire_file(out_path, output); err != nil {
		fmt.eprintf("api index: cannot write %q: %v\n", out_path, err)
		os.exit(1)
	}
	fmt.printf("api index: wrote %s (%d procs)\n", out_path, len(procs))
}

print_usage :: proc() {
	fmt.println("usage: generate_api_index [-out:path] [-check]")
	fmt.println("  -out:path  write the index to path (default docs/reference/api_index.md)")
	fmt.println("  -check     fail when the file on disk differs from the generated index")
}

// collect_procs parses the engine package and returns every public procedure in
// a stable order. Test files, private names, and test procedures are skipped.
collect_procs :: proc() -> (procs: [dynamic]Proc_Info, ok: bool) {
	pkg, parsed := parser.parse_package_from_path(DEFAULT_ENGINE_DIR)
	if !parsed {
		fmt.eprintf("api index: cannot parse %s\n", DEFAULT_ENGINE_DIR)
		return procs, false
	}

	for _, file in pkg.files {
		file_name := base_name(file.fullpath)
		if strings.has_suffix(file_name, "_test.odin") {
			continue
		}
		// Web stubs repeat the desktop names. The index documents the desktop
		// signature, so skip a file that only builds for js/wasm.
		head := file.src
		if len(head) > 200 {
			head = head[:200]
		}
		if strings.contains(head, "#+build js") {
			continue
		}
		group := group_for_file(file_name)

		for declaration in file.decls {
			value_declaration, is_value := declaration.derived_stmt.(^ast.Value_Decl)
			if !is_value ||
			   len(value_declaration.names) != 1 ||
			   len(value_declaration.values) != 1 {
				continue
			}
			proc_literal, is_proc := value_declaration.values[0].derived_expr.(^ast.Proc_Lit)
			if !is_proc {
				continue
			}
			ident, is_ident := value_declaration.names[0].derived_expr.(^ast.Ident)
			if !is_ident || ident.name == "" || ident.name[0] == '_' {
				continue
			}
			if has_attribute(file.src, value_declaration.attributes, "test") {
				continue
			}

			type_start := proc_literal.type.pos.offset
			type_end := proc_literal.type.end.offset
			if type_start < 0 || type_end > len(file.src) || type_start >= type_end {
				continue
			}
			signature := collapse_whitespace(file.src[type_start:type_end])
			append(
				&procs,
				Proc_Info {
					name = ident.name,
					group = group,
					signature = fmt.aprintf("%s :: %s", ident.name, signature),
					intent = doc_intent(value_declaration.docs),
				},
			)
		}
	}

	return procs, true
}

group_for_file :: proc(file_name: string) -> Group {
	for entry in FILE_GROUPS {
		if entry.file == file_name {
			return entry.group
		}
	}
	return .Other
}

base_name :: proc(path: string) -> string {
	if index := strings.last_index_byte(path, '/'); index >= 0 {
		return path[index + 1:]
	}
	if index := strings.last_index_byte(path, '\\'); index >= 0 {
		return path[index + 1:]
	}
	return path
}

has_attribute :: proc(
	source: string,
	attributes: [dynamic]^ast.Attribute,
	needle: string,
) -> bool {
	for attribute in attributes {
		start := attribute.pos.offset
		end := attribute.end.offset
		if start < 0 || end > len(source) || start >= end {
			continue
		}
		if strings.contains(source[start:end], needle) {
			return true
		}
	}
	return false
}

// doc_intent joins the leading `//` lines until the first sentence ends, a
// blank comment line stops the paragraph, or the length cap is reached. It
// returns one line with collapsed whitespace. A sentence cut by the cap ends
// with "...".
doc_intent :: proc(docs: ^ast.Comment_Group) -> string {
	if docs == nil {
		return ""
	}

	builder := strings.builder_make(context.temp_allocator)
	scan_start := 0

	for token in docs.list {
		text := token.text
		line: string
		if strings.has_prefix(text, "//") {
			line = strings.trim_space(text[2:])
		} else if strings.has_prefix(text, "/*") {
			body := text[2:]
			if end := strings.index(body, "*/"); end >= 0 {
				body = body[:end]
			}
			line = collapse_whitespace(body)
		} else {
			continue
		}

		if line == "" {
			if strings.builder_len(builder) > 0 {
				break
			}
			continue
		}

		if strings.builder_len(builder) > 0 {
			strings.write_byte(&builder, ' ')
		}
		strings.write_string(&builder, line)
		joined := strings.to_string(builder)

		if end, found := sentence_end(joined, scan_start); found {
			return joined[:end]
		}
		if len(joined) >= INTENT_MAX_LENGTH {
			return cap_intent(joined)
		}
		scan_start = len(joined)
	}

	return strings.to_string(builder)
}

// sentence_end finds the first period, question mark, or colon followed by a
// space or the end of the text. A terminator inside a backtick code span is
// skipped, because it is part of an example rather than the sentence.
sentence_end :: proc(text: string, start: int) -> (end: int, found: bool) {
	in_code := false
	index := 0
	for index < len(text) {
		character := text[index]
		if character == '`' {
			in_code = !in_code
			index += 1
			continue
		}
		if index >= start &&
		   !in_code &&
		   (character == '.' || character == '?' || character == ':') {
			if index + 1 == len(text) || text[index + 1] == ' ' {
				return index + 1, true
			}
		}
		index += 1
	}
	return 0, false
}

// cap_intent cuts text to the intent length at a rune boundary and appends "...".
cap_intent :: proc(text: string) -> string {
	if len(text) <= INTENT_MAX_LENGTH {
		return text
	}

	cut := INTENT_MAX_LENGTH
	for cut > 0 && (text[cut] & 0xC0) == 0x80 {
		cut -= 1
	}

	builder := strings.builder_make(context.temp_allocator)
	strings.write_string(&builder, strings.trim_right_space(text[:cut]))
	strings.write_string(&builder, "...")
	return strings.to_string(builder)
}

collapse_whitespace :: proc(text: string) -> string {
	builder := strings.builder_make(context.temp_allocator)
	pending_space := false
	for character in text {
		if character == ' ' || character == '\t' || character == '\n' || character == '\r' {
			pending_space = true
			continue
		}
		if pending_space && strings.builder_len(builder) > 0 {
			strings.write_byte(&builder, ' ')
		}
		pending_space = false
		strings.write_rune(&builder, character)
	}
	return strings.to_string(builder)
}

build_index :: proc(procs: []Proc_Info) -> string {
	builder := strings.builder_make(context.temp_allocator)

	fmt.sbprintln(&builder, "# Engine API index")
	fmt.sbprintln(&builder)
	fmt.sbprintln(
		&builder,
		"Generated from the `engine/` package by `tools/generate_api_index.odin`. Do not edit this file by hand.",
	)
	fmt.sbprintln(
		&builder,
		"Run `make api-index` after a public API change. `make check` fails when this file is stale.",
	)
	fmt.sbprintln(&builder)
	fmt.sbprintln(
		&builder,
		"Each public procedure appears once. The intent column is the first sentence of its doc comment, cut at about 160 characters.",
	)
	fmt.sbprintln(&builder)

	for group in Group {
		group_procs: [dynamic]Proc_Info
		for proc_info in procs {
			if proc_info.group == group {
				append(&group_procs, proc_info)
			}
		}
		if len(group_procs) == 0 {
			continue
		}
		slice.sort_by(group_procs[:], proc(a, b: Proc_Info) -> bool {
			return a.name < b.name
		})

		fmt.sbprintf(&builder, "## %s\n\n", GROUP_NAMES[group])
		fmt.sbprintln(&builder, "| Signature | Intent |")
		fmt.sbprintln(&builder, "|---|---|")
		for proc_info in group_procs {
			fmt.sbprintf(
				&builder,
				"| `%s` | %s |\n",
				escape_markdown(proc_info.signature),
				escape_markdown(proc_info.intent),
			)
		}
		fmt.sbprintln(&builder)
	}

	return strings.to_string(builder)
}

escape_markdown :: proc(text: string) -> string {
	builder := strings.builder_make(context.temp_allocator)
	for character in text {
		if character == '|' {
			strings.write_byte(&builder, '\\')
		}
		strings.write_rune(&builder, character)
	}
	return strings.to_string(builder)
}

check_index :: proc(expected: string) -> bool {
	contents, read_error := os.read_entire_file(DEFAULT_OUTPUT, context.temp_allocator)
	if read_error != nil {
		fmt.eprintf("api index: cannot read %s: %v\n", DEFAULT_OUTPUT, read_error)
		return false
	}
	// A Windows checkout can turn LF into CRLF. Compare the text, not the
	// line endings.
	found, _ := strings.replace_all(string(contents), "\r\n", "\n", context.temp_allocator)
	expected_lf, _ := strings.replace_all(expected, "\r\n", "\n", context.temp_allocator)
	if found == expected_lf {
		return true
	}

	offset := 0
	line := 1
	for offset < len(found) && offset < len(expected_lf) && found[offset] == expected_lf[offset] {
		if found[offset] == '\n' {
			line += 1
		}
		offset += 1
	}

	fmt.eprintf("api index: %s is stale at line %d\n", DEFAULT_OUTPUT, line)
	fmt.eprintf("  expected: %s\n", line_at(expected_lf, offset))
	fmt.eprintf("  found:    %s\n", line_at(found, offset))
	fmt.eprintln("run `make api-index` to regenerate the file")
	return false
}

line_at :: proc(text: string, offset: int) -> string {
	position := min(offset, len(text))
	start := position
	for start > 0 && text[start - 1] != '\n' {
		start -= 1
	}
	end := position
	for end < len(text) && text[end] != '\n' {
		end += 1
	}
	return text[start:end]
}
