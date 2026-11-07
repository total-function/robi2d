// Prints an object-pool entity for a Robi2D game package.
//
// Run it through the Odin toolchain:
//
//	odin run tools/generate_entity.odin -file -- <EntityName> [field:type ...]
//
// The program writes to stdout only. Put the output in your game package
// beside main.odin, then add fields to the struct as the entity grows.
// Example:
//
//	odin run tools/generate_entity.odin -file -- Bullet position:engine.Vec2 speed:f32
package main

import "core:fmt"
import "core:os"
import "core:strings"

// ENTITY_NAME_MAX_WORDS is the longest entity name the generator accepts.
ENTITY_NAME_MAX_WORDS :: 8

main :: proc() {
	if len(os.args) < 2 {
		_generate_entity_print_usage()
		os.exit(1)
	}

	type_name, proc_prefix, name_ok := _generate_entity_split_name(os.args[1])
	if !name_ok {
		fmt.eprintf("generate_entity: %q is not a valid entity name\n", os.args[1])
		os.exit(1)
	}

	fields: [dynamic]string
	defer delete(fields)
	if !_generate_entity_collect_fields(os.args[2:], &fields) {
		os.exit(1)
	}

	_generate_entity_print_entity(type_name, proc_prefix, fields[:])
}

@(private = "file")
_generate_entity_print_usage :: proc() {
	fmt.println(
		"usage: odin run tools/generate_entity.odin -file -- <EntityName> [field:type ...]",
	)
	fmt.println("  EntityName  entity name in any case, for example Bullet or enemy_bullet")
	fmt.println("  field:type  optional extra struct field, for example speed:f32")
	fmt.println("Prints object-pool entity boilerplate to stdout.")
}

// _generate_entity_collect_fields validates each name:type argument and stores
// it as a struct field line. The type text is copied unchanged.
@(private = "file")
_generate_entity_collect_fields :: proc(args: []string, fields: ^[dynamic]string) -> bool {
	for arg in args {
		colon := strings.index_byte(arg, ':')
		if colon <= 0 || colon + 1 >= len(arg) {
			fmt.eprintf("generate_entity: %q is not name:type\n", arg)
			return false
		}
		name := arg[:colon]
		if !_generate_entity_valid_field_name(name) {
			fmt.eprintf("generate_entity: %q is not a valid field name\n", name)
			return false
		}
		field := strings.concatenate({name, ": ", arg[colon + 1:]}, context.temp_allocator)
		append(fields, field)
	}
	return true
}

@(private = "file")
_generate_entity_valid_field_name :: proc(name: string) -> bool {
	if len(name) == 0 {
		return false
	}
	first := name[0]
	if !_generate_entity_is_alpha(first) && first != '_' {
		return false
	}
	for index in 1 ..< len(name) {
		character := name[index]
		if _generate_entity_is_alpha(character) ||
		   (character >= '0' && character <= '9') ||
		   character == '_' {
			continue
		}
		return false
	}
	return true
}

// _generate_entity_split_name turns an entity name into an Ada_Case type name
// and a snake_case procedure prefix. "EnemyBullet", "enemy_bullet", and
// "enemy bullet" all give "Enemy_Bullet" and "enemy_bullet".
@(private = "file")
_generate_entity_split_name :: proc(
	input: string,
) -> (
	type_name: string,
	proc_prefix: string,
	ok: bool,
) {
	words: [ENTITY_NAME_MAX_WORDS]string
	word_count := 0
	word_start := -1

	for index in 0 ..< len(input) {
		character := input[index]
		if !_generate_entity_is_word_byte(character) {
			if word_start >= 0 {
				if word_count == len(words) {
					return "", "", false
				}
				words[word_count] = input[word_start:index]
				word_count += 1
				word_start = -1
			}
			continue
		}
		if word_start < 0 {
			word_start = index
			continue
		}

		previous := input[index - 1]
		next_is_lower := index + 1 < len(input) && _generate_entity_is_lower(input[index + 1])
		splits_camel :=
			_generate_entity_is_upper(character) &&
			(_generate_entity_is_lower(previous) ||
					(previous >= '0' && previous <= '9') ||
					(_generate_entity_is_upper(previous) && next_is_lower))
		if splits_camel {
			if word_count == len(words) {
				return "", "", false
			}
			words[word_count] = input[word_start:index]
			word_count += 1
			word_start = index
		}
	}

	if word_start >= 0 {
		if word_count == len(words) {
			return "", "", false
		}
		words[word_count] = input[word_start:]
		word_count += 1
	}

	if word_count == 0 || !_generate_entity_is_alpha(words[0][0]) {
		return "", "", false
	}

	type_builder := strings.builder_make(context.temp_allocator)
	prefix_builder := strings.builder_make(context.temp_allocator)

	for word, index in words[:word_count] {
		if index > 0 {
			strings.write_byte(&type_builder, '_')
			strings.write_byte(&prefix_builder, '_')
		}

		first := word[0]
		if _generate_entity_is_lower(first) {
			first -= 'a' - 'A'
		}
		strings.write_byte(&type_builder, first)
		strings.write_string(&type_builder, word[1:])

		for character_index in 0 ..< len(word) {
			lower := word[character_index]
			if _generate_entity_is_upper(lower) {
				lower += 'a' - 'A'
			}
			strings.write_byte(&prefix_builder, lower)
		}
	}

	return strings.to_string(type_builder), strings.to_string(prefix_builder), true
}

@(private = "file")
_generate_entity_is_word_byte :: proc(character: byte) -> bool {
	return _generate_entity_is_alpha(character) || (character >= '0' && character <= '9')
}

@(private = "file")
_generate_entity_is_alpha :: proc(character: byte) -> bool {
	return (character >= 'a' && character <= 'z') || (character >= 'A' && character <= 'Z')
}

@(private = "file")
_generate_entity_is_upper :: proc(character: byte) -> bool {
	return character >= 'A' && character <= 'Z'
}

@(private = "file")
_generate_entity_is_lower :: proc(character: byte) -> bool {
	return character >= 'a' && character <= 'z'
}

@(private = "file")
_generate_entity_print_entity :: proc(type_name: string, proc_prefix: string, fields: []string) {
	fmt.printf(
		`// %[0]s is one entity stored in a %[0]s_Pool.
// Generated by tools/generate_entity.odin.
package game

import "../../engine"
import "base:runtime"

// %[0]s is one live %[1]s. The pool overwrites handle when you add it.
%[0]s :: struct {{
	handle:   %[0]s_Handle,
	position: engine.Vec2,
`,
		type_name,
		proc_prefix,
	)
	for field in fields {
		fmt.printf("\t%s,\n", field)
	}
	fmt.printf(
		`}}

// %[0]s_Handle identifies one %[1]s in a %[0]s_Pool.
%[0]s_Handle :: engine.Object_Handle

// %[0]s_Pool stores %[1]s values and hands out a handle for each one.
%[0]s_Pool :: engine.Object_Pool(%[0]s, %[0]s_Handle)

// %[1]s_pool_init creates an empty pool. Call %[1]s_pool_destroy when done.
%[1]s_pool_init :: proc(pool: ^%[0]s_Pool, allocator: runtime.Allocator) {{
	engine.object_pool_init(pool, allocator)
}}

// %[1]s_pool_destroy frees the pool storage. It does not run cleanup on entries.
%[1]s_pool_destroy :: proc(pool: ^%[0]s_Pool) {{
	engine.object_pool_destroy(pool)
}}

// %[1]s_pool_add copies entity into the pool and returns its handle.
%[1]s_pool_add :: proc(
	pool: ^%[0]s_Pool,
	entity: %[0]s,
) -> (
	handle: %[0]s_Handle,
	err: runtime.Allocator_Error,
) {{
	return engine.object_pool_add(pool, entity)
}}

// %[1]s_pool_remove frees one entity. A stale handle returns found = false.
%[1]s_pool_remove :: proc(
	pool: ^%[0]s_Pool,
	handle: %[0]s_Handle,
) -> (
	found: bool,
	err: runtime.Allocator_Error,
) {{
	return engine.object_pool_remove(pool, handle)
}}

// %[1]s_pool_update walks every live entity. Put per-frame logic in the loop.
%[1]s_pool_update :: proc(pool: ^%[0]s_Pool, delta_time: f32) {{
	it := engine.object_pool_iterator_make(pool)
	for entity in engine.object_pool_iterate(&it) {{
		_ = entity
		_ = delta_time
	}}
}}
`,
		type_name,
		proc_prefix,
	)
}
