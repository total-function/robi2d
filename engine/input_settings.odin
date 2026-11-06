package engine

import "core:fmt"
import "core:strings"

// input_map_encode writes one "Action<TAB>binding" line per binding.
// `action_name` must return a stable name and true. It returns false when an
// action or binding cannot be encoded.
//
// The caller owns the returned slice and every string in it. Free them with
// `input_map_lines_destroy`.
input_map_encode :: proc(
	input_action_map: Input_Action_Map($Action),
	action_name: proc(action: Action) -> (string, bool),
	allocator := context.allocator,
) -> (
	[]string,
	bool,
) {
	line_count := 0
	for entry in input_action_map.actions {
		line_count += len(entry.bindings)
	}
	out := make([dynamic]string, 0, line_count, allocator)

	for entry in input_action_map.actions {
		name, name_ok := action_name(entry.action)
		if !name_ok {
			partial := out[:]
			input_map_lines_destroy(&partial, allocator)
			return nil, false
		}
		for binding in entry.bindings {
			text, text_ok := input_binding_to_string(binding, allocator)
			if !text_ok {
				partial := out[:]
				input_map_lines_destroy(&partial, allocator)
				return nil, false
			}
			line := fmt.aprintf("%s\t%s", name, text, allocator = allocator)
			delete(text, allocator)
			append(&out, line)
		}
	}
	return out[:], true
}

// input_map_decode replaces the bindings of every action named in `lines` with
// the saved bindings. Actions that no line names keep their current bindings, so
// defaults survive an older or partial file. Malformed lines are skipped with a
// warning. `action_from_name` resolves an action name and returns false when it
// is unknown.
//
// It returns true when at least one binding loaded.
input_map_decode :: proc(
	lines: []string,
	input_action_map: ^Input_Action_Map($Action),
	action_from_name: proc(name: string) -> (Action, bool),
) -> (
	loaded: bool,
) {
	seen := make([dynamic]Action, 0, 8, context.temp_allocator)
	defer delete(seen)

	for raw_line in lines {
		line := strings.trim_space(raw_line)
		if len(line) == 0 {
			continue
		}
		separator := strings.index(line, "\t")
		if separator < 0 {
			separator = strings.index(line, " ")
		}
		if separator < 0 {
			logger_warnf("input settings: line has no separator: %s", line)
			continue
		}
		action_text := line[:separator]
		binding_text := strings.trim_space(line[separator + 1:])

		action, action_ok := action_from_name(action_text)
		if !action_ok {
			logger_warnf("input settings: unknown action '%s'", action_text)
			continue
		}
		binding, binding_ok := input_binding_from_string(binding_text)
		if !binding_ok {
			logger_warnf("input settings: invalid binding '%s'", binding_text)
			continue
		}

		already_seen := false
		for existing in seen {
			if existing == action {
				already_seen = true
				break
			}
		}
		if !already_seen {
			input_clear_bindings(input_action_map, action)
			append(&seen, action)
		}
		input_bind(input_action_map, action, binding)
		loaded = true
	}
	return loaded
}

// input_map_lines_destroy frees lines from `input_map_encode` and clears the
// slice.
input_map_lines_destroy :: proc(lines: ^[]string, allocator := context.allocator) {
	for line in lines^ {
		delete(line, allocator)
	}
	delete(lines^, allocator)
	lines^ = nil
}
