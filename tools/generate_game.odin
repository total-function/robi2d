// Creates a new game directory from the starter template.
//
// Run it through the Odin toolchain:
//
//	odin run tools/generate_game.odin -file -- <game_name>
//
// `make new GAME=<game_name>` calls this tool. It refuses to replace an
// existing directory and copies every file under `game/_template`.
package main

import "core:fmt"
import "core:os"

// GAME_TEMPLATE_DIR is the starter game that every new game copies.
GAME_TEMPLATE_DIR :: "game/_template"
// GAME_PARENT_DIR holds every game, including the template and the demo.
GAME_PARENT_DIR :: "game"
// GAME_NAME_MAX is the longest game name the generator accepts.
GAME_NAME_MAX :: 48

main :: proc() {
	if len(os.args) != 2 {
		if len(os.args) > 2 {
			fmt.eprintln("generate_game: pass exactly one game name")
		}
		_generate_game_print_usage()
		os.exit(1)
	}

	game_name := os.args[1]
	if !_generate_game_valid_name(game_name) {
		fmt.eprintf("generate_game: %q is not a valid game name\n", game_name)
		fmt.eprintln("Use letters, digits, and underscores; start with a letter.")
		os.exit(1)
	}

	target, join_err := os.join_path({GAME_PARENT_DIR, game_name}, context.temp_allocator)
	if join_err != nil {
		fmt.eprintf("generate_game: cannot build the target path: %v\n", join_err)
		os.exit(1)
	}

	if os.exists(target) {
		fmt.eprintf("generate_game: %s already exists; pick another name\n", target)
		os.exit(1)
	}

	if !_generate_game_copy_directory(GAME_TEMPLATE_DIR, target) {
		os.exit(1)
	}

	fmt.printf("Created %s from %s.\n", target, GAME_TEMPLATE_DIR)
	fmt.printf("Build it with: make build GAME=%s\n", game_name)
	fmt.printf("Run it with:   make run GAME=%s\n", game_name)
}

@(private = "file")
_generate_game_print_usage :: proc() {
	fmt.println("usage: odin run tools/generate_game.odin -file -- <game_name>")
	fmt.println("  game_name  lowercase name for game/<game_name>")
	fmt.println("Creates a game from game/_template.")
}

// _generate_game_valid_name accepts a plain directory name. A dot is rejected,
// so a name cannot walk out of game/.
@(private = "file")
_generate_game_valid_name :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > GAME_NAME_MAX {
		return false
	}
	first := name[0]
	if !_generate_game_is_alpha(first) && first != '_' {
		return false
	}
	for index in 0 ..< len(name) {
		character := name[index]
		if _generate_game_is_alpha(character) ||
		   (character >= '0' && character <= '9') ||
		   character == '_' {
			continue
		}
		return false
	}
	return true
}

@(private = "file")
_generate_game_is_alpha :: proc(character: byte) -> bool {
	return (character >= 'a' && character <= 'z') || (character >= 'A' && character <= 'Z')
}

// _generate_game_copy_directory copies source into target. It creates target
// first, then walks every entry. A copy stops at the first error.
@(private = "file")
_generate_game_copy_directory :: proc(source, target: string) -> bool {
	if err := os.mkdir_all(target); err != nil {
		fmt.eprintf("generate_game: cannot create %s: %v\n", target, err)
		return false
	}

	entries, read_err := os.read_all_directory_by_path(source, context.temp_allocator)
	if read_err != nil {
		fmt.eprintf("generate_game: cannot read %s: %v\n", source, read_err)
		return false
	}

	for entry in entries {
		source_path, source_join_err := os.join_path({source, entry.name}, context.temp_allocator)
		if source_join_err != nil {
			fmt.eprintf("generate_game: cannot build a source path: %v\n", source_join_err)
			return false
		}
		target_path, target_join_err := os.join_path({target, entry.name}, context.temp_allocator)
		if target_join_err != nil {
			fmt.eprintf("generate_game: cannot build a target path: %v\n", target_join_err)
			return false
		}

		switch entry.type {
		case .Directory:
			if !_generate_game_copy_directory(source_path, target_path) {
				return false
			}
		case .Regular, .Symlink, .Undetermined:
			data, data_err := os.read_entire_file(source_path, context.temp_allocator)
			if data_err != nil {
				fmt.eprintf("generate_game: cannot read %s: %v\n", source_path, data_err)
				return false
			}
			if write_err := os.write_entire_file(target_path, data); write_err != nil {
				fmt.eprintf("generate_game: cannot write %s: %v\n", target_path, write_err)
				return false
			}
		case .Named_Pipe, .Socket, .Block_Device, .Character_Device:
			fmt.eprintf("generate_game: %s is not a regular file or directory\n", source_path)
			return false
		}
	}
	return true
}
