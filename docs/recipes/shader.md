# Shader recipe

`engine/shader.odin` wraps the karl2d shader compiler and loader. Runtime
compilation is the default. Precompiled `.k2shader` files are optional.

## Compile and load

```odin
shader, err := engine.shader_load_from_file("assets/effect.vert", "assets/effect.frag")
if !engine.asset_error_ok(err) {
	message_buf: [256]u8
	engine.logger_errorf(
		"effect: %s",
		engine.asset_error_format(err, message_buf[:]),
	)
	if log := engine.shader_get_last_error(); len(log) > 0 {
		engine.logger_errorf("effect compiler: %s", log)
	}
	return
}
defer engine.shader_destroy(shader)

engine.shader_set(shader)
defer engine.shader_set(nil)
```

A missing or unreadable file sets the `Asset_Error` path and kind. Use
`asset_error_format` for that text. A compile or link failure sets
`shader_get_last_error`; show that text too when it is not empty.

`shader_load_from_file` and `shader_load_from_bytes` compile and load in one
call. To keep the two steps apart, use `shader_compile_from_file` or
`shader_compile_from_bytes` and then `shader_load_compiled`. The caller owns the
compiled bytes and frees them with
`delete(([]u8)(compiled), allocator)`.

If one file holds both stages, pass the same path for the vertex and fragment
arguments.

## Includes

`shader_compile_from_bytes` can resolve `#include` lines with a
`Shader_Include_Resolver`. The resolver receives the joined path and an
allocator, and returns the file bytes:

```odin
resolve :: proc(filename: string, allocator: runtime.Allocator) -> ([]u8, bool) {
	if filename != "common.glsl" {
		return nil, false
	}
	bytes := make([]u8, len(COMMON_GLSL), allocator)
	copy(bytes, COMMON_GLSL)
	return bytes, true
}

compiled, err := engine.shader_compile_from_bytes(
	engine.vertex_source,
	engine.fragment_source,
	resolve,
)
```

`shader_compile_from_file` resolves includes relative to the source file.

## Constants

Look up a constant by name, then write a typed value:

```odin
location, found := engine.shader_get_constant_location(shader, "tint")
if found {
	engine.shader_set_color(shader, location, engine.COLOR_RED)
}
```

`shader_set_mat4` writes a matrix. `shader_set_float_array` and
`shader_set_mat4_array` write std140 arrays at the stride that the compiler
reports. An array call flushes queued draws when needed, so later draws see the
new values.

## Precompiled files

Run the optional target after you add `assets/shaders/<name>.vert` and
`assets/shaders/<name>.frag`:

```sh
make shaders
```

It runs `vendor/karl2d/shader_compiler` for each pair and writes
`assets/shaders/compiled/<name>.k2shader`. Load one with:

```odin
shader, err := engine.shader_load_precompiled_from_file("assets/shaders/compiled/effect.k2shader")
```

A karl2d tag change needs a shader rebuild, because the compiled file format is
tied to the shader compiler version. Run `make shaders` again after a vendor
sync and commit the new files.
