package engine

import "base:runtime"
import "core:strings"

// A cached resource kind. Audio streams are left out: a stream owns one
// playback position, so sharing it between callers is wrong.
Asset_Kind :: enum {
	Texture,
	Shader,
	Audio_Clip,
	Audio_Sound,
}

// Asset_Cache_Key identifies one cached resource by kind and path.
Asset_Cache_Key :: struct {
	kind: Asset_Kind,
	path: string,
}

// Asset_Value holds any cached resource type.
Asset_Value :: union {
	Texture,
	Shader,
	Audio_Clip,
	Audio_Sound,
}

// Asset_Cache_Entry is one cached resource plus its reference count and destroy
// callback.
Asset_Cache_Entry :: struct {
	key:          Asset_Cache_Key,
	ref_count:    int,
	value:        Asset_Value,
	// Hash of the load options. A load with other options is rejected instead
	// of returning a resource built the wrong way.
	options_key:  u64,
	destroy:      proc(user_data: rawptr, value: Asset_Value),
	destroy_data: rawptr,
}

// An optional cache for path-based resources. One entry per path and kind, and
// the entry is freed when the last reference is released.
//
// Rules:
//
//   - Destroy the cache only after every load is released. `asset_cache_destroy`
//     frees whatever is left.
//   - Do not pass a cached handle to `texture_destroy`, `shader_destroy`,
//     `audio_clip_destroy`, `audio_sound_destroy`, or a texture atlas. Release it
//     through `asset_cache_release` instead.
//   - Do not mix a plain load and a cached load of the same path. The plain load
//     owns its resource and the cache owns its own.
//
// The cache is not thread safe. The engine runs its loading on one thread.
Asset_Cache :: struct {
	entries:   map[Asset_Cache_Key]Asset_Cache_Entry,
	allocator: runtime.Allocator,
}

// asset_cache_init creates an empty cache. Destroy it with asset_cache_destroy.
asset_cache_init :: proc(cache: ^Asset_Cache, allocator := context.allocator) {
	cache.entries = make(map[Asset_Cache_Key]Asset_Cache_Entry, allocator)
	cache.allocator = allocator
}

// asset_cache_destroy destroys every cached resource, frees the paths, and
// empties the cache.
asset_cache_destroy :: proc(cache: ^Asset_Cache) {
	for _, entry in cache.entries {
		entry.destroy(entry.destroy_data, entry.value)
		delete(entry.key.path, cache.allocator)
	}
	delete(cache.entries)
	cache.entries = nil
	cache.allocator = {}
}

// asset_cache_load_texture loads a texture through the cache. A path that is
// already cached returns the same texture and adds one reference. Release it
// with asset_cache_release when you are done.
//
// See docs/recipes/asset_load.md for the direct load shape.
@(require_results)
asset_cache_load_texture :: proc(
	cache: ^Asset_Cache,
	path: string,
	options: Texture_Load_Options = {},
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	loader_data := _Asset_Cache_Texture_Load {
		options = options,
	}
	ops := _Asset_Cache_Ops {
		load      = _asset_cache_load_texture,
		load_data = &loader_data,
		destroy   = _asset_cache_destroy_texture,
	}
	options_copy := options
	options_key := _asset_cache_hash(([^]u8)(rawptr(&options_copy))[:size_of(options_copy)])
	value, load_err := _asset_cache_acquire(cache, .Texture, path, ops, options_key)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}
	loaded, loaded_ok := value.(Texture)
	assert(loaded_ok, "asset cache: a texture entry holds another kind")
	return loaded, {}
}

// asset_cache_load_shader loads or reuses a shader from two file paths. Release
// it with asset_cache_release_shader.
@(require_results)
asset_cache_load_shader :: proc(
	cache: ^Asset_Cache,
	vertex_path: string,
	fragment_path: string,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	// A shader is two files, so its cache key is both paths. Use
	// `asset_cache_release_shader` to drop the reference.
	shader_path := _asset_cache_shader_path(vertex_path, fragment_path, context.temp_allocator)
	loader_data := _Asset_Cache_Shader_Load {
		vertex_path    = vertex_path,
		fragment_path  = fragment_path,
		layout_formats = layout_formats,
	}
	ops := _Asset_Cache_Ops {
		load      = _asset_cache_load_shader,
		load_data = &loader_data,
		destroy   = _asset_cache_destroy_shader,
	}
	options_key := _asset_cache_hash_pixel_formats(layout_formats)
	value, load_err := _asset_cache_acquire(cache, .Shader, shader_path, ops, options_key)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}
	loaded, loaded_ok := value.(Shader)
	assert(loaded_ok, "asset cache: a shader entry holds another kind")
	return loaded, {}
}

// asset_cache_load_audio_clip loads or reuses an audio clip. Release it with
// asset_cache_release and the .Audio_Clip kind.
@(require_results)
asset_cache_load_audio_clip :: proc(
	cache: ^Asset_Cache,
	path: string,
) -> (
	clip: Audio_Clip,
	err: Asset_Error,
) {
	ops := _Asset_Cache_Ops {
		load    = _asset_cache_load_audio_clip,
		destroy = _asset_cache_destroy_audio_clip,
	}
	value, load_err := _asset_cache_acquire(cache, .Audio_Clip, path, ops)
	if !asset_error_ok(load_err) {
		return Audio_Clip_None, load_err
	}
	loaded, loaded_ok := value.(Audio_Clip)
	assert(loaded_ok, "asset cache: an audio clip entry holds another kind")
	return loaded, {}
}

// asset_cache_load_audio_sound loads or reuses an audio sound. Release it with
// asset_cache_release and the .Audio_Sound kind.
@(require_results)
asset_cache_load_audio_sound :: proc(
	cache: ^Asset_Cache,
	path: string,
) -> (
	sound: Audio_Sound,
	err: Asset_Error,
) {
	ops := _Asset_Cache_Ops {
		load    = _asset_cache_load_audio_sound,
		destroy = _asset_cache_destroy_audio_sound,
	}
	value, load_err := _asset_cache_acquire(cache, .Audio_Sound, path, ops)
	if !asset_error_ok(load_err) {
		return Audio_Sound_None, load_err
	}
	loaded, loaded_ok := value.(Audio_Sound)
	assert(loaded_ok, "asset cache: an audio sound entry holds another kind")
	return loaded, {}
}

// Drops one reference. Returns true when this release freed the resource.
// Releasing a path that is not cached logs a warning and returns false.
//
// `.Shader` is rejected: call `asset_cache_release_shader` with both paths.
asset_cache_release :: proc(
	cache: ^Asset_Cache,
	path: string,
	kind: Asset_Kind,
) -> (
	released: bool,
) {
	if kind == .Shader {
		logger_warnf(
			"asset cache: release a shader with asset_cache_release_shader, not '%s'",
			path,
		)
		return false
	}
	return _asset_cache_release_key(cache, Asset_Cache_Key{kind = kind, path = path})
}

// asset_cache_release_shader drops one reference to a shader and returns true
// when it freed the resource.
asset_cache_release_shader :: proc(
	cache: ^Asset_Cache,
	vertex_path: string,
	fragment_path: string,
) -> (
	released: bool,
) {
	shader_path := _asset_cache_shader_path(vertex_path, fragment_path, context.temp_allocator)
	return _asset_cache_release_key(cache, Asset_Cache_Key{kind = .Shader, path = shader_path})
}

@(private)
_Asset_Cache_Ops :: struct {
	load:         proc(user_data: rawptr, path: string) -> (value: Asset_Value, err: Asset_Error),
	load_data:    rawptr,
	destroy:      proc(user_data: rawptr, value: Asset_Value),
	destroy_data: rawptr,
}

// Returns the cached value and adds one reference, or calls the loader and
// stores the result. A failed load is not cached, so the next call tries again.
@(private)
@(require_results)
_asset_cache_acquire :: proc(
	cache: ^Asset_Cache,
	kind: Asset_Kind,
	path: string,
	ops: _Asset_Cache_Ops,
	options_key: u64 = 0,
) -> (
	value: Asset_Value,
	err: Asset_Error,
) {
	lookup_key := Asset_Cache_Key {
		kind = kind,
		path = path,
	}
	if entry, found := cache.entries[lookup_key]; found {
		if entry.options_key != options_key {
			logger_warnf("asset cache: '%s' is already cached with other load options", path)
			return {}, Asset_Error{kind = .Option_Mismatch, path = path}
		}
		entry.ref_count += 1
		cache.entries[lookup_key] = entry
		return entry.value, {}
	}

	loaded, load_err := ops.load(ops.load_data, path)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}

	stored_key := Asset_Cache_Key {
		kind = kind,
		path = strings.clone(path, cache.allocator),
	}
	cache.entries[stored_key] = Asset_Cache_Entry {
		key          = stored_key,
		ref_count    = 1,
		value        = loaded,
		options_key  = options_key,
		destroy      = ops.destroy,
		destroy_data = ops.destroy_data,
	}
	return loaded, {}
}

@(private)
_asset_cache_release_key :: proc(cache: ^Asset_Cache, key: Asset_Cache_Key) -> (released: bool) {
	entry, found := cache.entries[key]
	if !found {
		logger_warnf("asset cache: release of an uncached %v '%s'", key.kind, key.path)
		return false
	}
	if entry.ref_count > 1 {
		entry.ref_count -= 1
		cache.entries[key] = entry
		return false
	}
	entry.destroy(entry.destroy_data, entry.value)
	// Look the entry up before the key string is freed, because the hash reads
	// the path bytes. Freeing first can miss the erase and free twice later.
	delete_key(&cache.entries, entry.key)
	delete(entry.key.path, cache.allocator)
	return true
}

// Joins the two shader paths into one cache key. The NUL separator cannot
// appear in a path, so two different pairs never share a key. The caller owns
// the result through `allocator`.
@(private)
_asset_cache_shader_path :: proc(
	vertex_path: string,
	fragment_path: string,
	allocator: runtime.Allocator,
) -> string {
	return strings.concatenate({vertex_path, "\x00", fragment_path}, allocator)
}

// FNV-1a over the option bytes. The option structs are plain values, so the
// hash covers every field without a hand-written comparison.
@(private)
_asset_cache_hash :: proc(data: []byte) -> u64 {
	hash: u64 = 0xcbf29ce484222325
	for byte in data {
		hash = (hash ~ u64(byte)) * 0x100000001b3
	}
	return hash
}

@(private)
_asset_cache_hash_pixel_formats :: proc(formats: []Pixel_Format) -> u64 {
	if len(formats) == 0 {
		return 0
	}
	bytes := ([^]u8)(raw_data(formats))[:len(formats) * size_of(Pixel_Format)]
	return _asset_cache_hash(bytes) ~ u64(len(formats))
}

@(private)
_Asset_Cache_Texture_Load :: struct {
	options: Texture_Load_Options,
}

@(private)
_Asset_Cache_Shader_Load :: struct {
	vertex_path:    string,
	fragment_path:  string,
	layout_formats: []Pixel_Format,
}

@(private)
@(require_results)
_asset_cache_load_texture :: proc(
	user_data: rawptr,
	path: string,
) -> (
	value: Asset_Value,
	err: Asset_Error,
) {
	loader_data := (^_Asset_Cache_Texture_Load)(user_data)
	texture, load_err := texture_load_from_file(path, loader_data.options)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}
	return Asset_Value(texture), {}
}

@(private)
@(require_results)
_asset_cache_load_shader :: proc(
	user_data: rawptr,
	path: string,
) -> (
	value: Asset_Value,
	err: Asset_Error,
) {
	loader_data := (^_Asset_Cache_Shader_Load)(user_data)
	shader, load_err := shader_load_from_file(
		loader_data.vertex_path,
		loader_data.fragment_path,
		loader_data.layout_formats,
	)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}
	return Asset_Value(shader), {}
}

@(private)
@(require_results)
_asset_cache_load_audio_clip :: proc(
	_: rawptr,
	path: string,
) -> (
	value: Asset_Value,
	err: Asset_Error,
) {
	clip, load_err := audio_clip_load_from_file(path)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}
	return Asset_Value(clip), {}
}

@(private)
@(require_results)
_asset_cache_load_audio_sound :: proc(
	_: rawptr,
	path: string,
) -> (
	value: Asset_Value,
	err: Asset_Error,
) {
	sound, load_err := audio_sound_load_from_file(path)
	if !asset_error_ok(load_err) {
		return {}, load_err
	}
	return Asset_Value(sound), {}
}

@(private)
_asset_cache_destroy_texture :: proc(_: rawptr, value: Asset_Value) {
	texture, texture_ok := value.(Texture)
	assert(texture_ok, "asset cache: a texture entry holds another kind")
	texture_destroy(texture)
}

@(private)
_asset_cache_destroy_shader :: proc(_: rawptr, value: Asset_Value) {
	shader, shader_ok := value.(Shader)
	assert(shader_ok, "asset cache: a shader entry holds another kind")
	shader_destroy(shader)
}

@(private)
_asset_cache_destroy_audio_clip :: proc(_: rawptr, value: Asset_Value) {
	clip, clip_ok := value.(Audio_Clip)
	assert(clip_ok, "asset cache: an audio clip entry holds another kind")
	audio_clip_destroy(clip)
}

@(private)
_asset_cache_destroy_audio_sound :: proc(_: rawptr, value: Asset_Value) {
	sound, sound_ok := value.(Audio_Sound)
	assert(sound_ok, "asset cache: an audio sound entry holds another kind")
	audio_sound_destroy(sound)
}
