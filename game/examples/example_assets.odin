package game

import "../../engine"
import "base:runtime"
import "core:os"

// The asset pack is relative to the repository root, where make run and the
// built binary start. A missing pack falls back to the shapes each scene draws.
EXAMPLE_ASSET_ROOT :: "assets/examples"
EXAMPLE_SHARED_ATLAS_IMAGE :: "assets/examples/shared/atlas.png"
EXAMPLE_SHARED_ATLAS_DESCRIPTOR :: "assets/examples/shared/atlas.json"
EXAMPLE_SHARED_UI_IMAGE :: "assets/examples/shared/ui.png"
EXAMPLE_SHARED_UI_DESCRIPTOR :: "assets/examples/shared/ui.json"
EXAMPLE_SHARED_BACKGROUND :: "assets/examples/shared/menu_background.png"
EXAMPLE_SHARED_MUSIC :: "assets/examples/shared/music/menu_loop.ogg"
EXAMPLE_SFX_CLICK :: "assets/examples/shared/sfx/click.wav"
EXAMPLE_SFX_PICKUP :: "assets/examples/shared/sfx/pickup.wav"
EXAMPLE_SFX_HIT :: "assets/examples/shared/sfx/hit.wav"
EXAMPLE_SFX_EXPLOSION :: "assets/examples/shared/sfx/explosion.wav"
EXAMPLE_BULLET_HEAVEN_ATLAS_IMAGE :: "assets/examples/bullet_heaven/atlas.png"
EXAMPLE_BULLET_HEAVEN_ATLAS_DESCRIPTOR :: "assets/examples/bullet_heaven/atlas.json"
EXAMPLE_BUNNYMARK_BUNNY :: "assets/examples/bunnymark/bunny.png"

// Example_Shared_Assets holds the pack resources that outlive scene switches.
// A flag is false when the resource is missing or the backend rejected it.
Example_Shared_Assets :: struct {
	atlas:          engine.Texture_Atlas,
	has_atlas:      bool,
	ui:             engine.Texture_Atlas,
	has_ui:         bool,
	background:     engine.Texture,
	has_background: bool,
	music:          engine.Audio_Sound,
	has_music:      bool,
	click:          engine.Audio_Clip,
	pickup:         engine.Audio_Clip,
	hit:            engine.Audio_Clip,
	explosion:      engine.Audio_Clip,
}

// example_load_atlas reads an atlas image and descriptor from disk.
example_load_atlas :: proc(
	image_path: string,
	descriptor_path: string,
	allocator: runtime.Allocator,
) -> (
	atlas: engine.Texture_Atlas,
	ok: bool,
) {
	image_bytes, image_error := os.read_entire_file(image_path, context.temp_allocator)
	if image_error != nil {
		engine.logger_warnf("asset: cannot read %s", image_path)
		return {}, false
	}
	descriptor_bytes, descriptor_error := os.read_entire_file(
		descriptor_path,
		context.temp_allocator,
	)
	if descriptor_error != nil {
		engine.logger_warnf("asset: cannot read %s", descriptor_path)
		return {}, false
	}
	if !engine.texture_atlas_init_with_descriptor(
		&atlas,
		image_bytes,
		descriptor_bytes,
		allocator,
	) {
		engine.logger_warnf("asset: cannot parse %s", descriptor_path)
		return {}, false
	}
	if atlas.texture == {} {
		// A headless or nil-backend run has no GPU. Keep the fallback path.
		engine.texture_atlas_destroy(&atlas)
		return {}, false
	}
	engine.texture_set_filter(atlas.texture, .Point)
	return atlas, true
}

// example_load_texture reads one pixel-art texture from disk.
example_load_texture :: proc(path: string) -> (texture: engine.Texture, ok: bool) {
	loaded, err := engine.texture_load_from_file(path)
	if !engine.asset_error_ok(err) {
		return {}, false
	}
	no_texture: engine.Texture
	if loaded == no_texture {
		return {}, false
	}
	engine.texture_set_filter(loaded, .Point)
	return loaded, true
}

// example_load_clip reads one sound effect.
example_load_clip :: proc(path: string) -> engine.Audio_Clip {
	clip, err := engine.audio_clip_load_from_file(path)
	if !engine.asset_error_ok(err) {
		return engine.Audio_Clip_None
	}
	return clip
}

// example_shared_assets_load reads the shared pack. A missing file leaves its
// flag false and the shell falls back to no art or no sound.
example_shared_assets_load :: proc(data: ^Example_Data, allocator: runtime.Allocator) {
	data.assets.atlas, data.assets.has_atlas = example_load_atlas(
		EXAMPLE_SHARED_ATLAS_IMAGE,
		EXAMPLE_SHARED_ATLAS_DESCRIPTOR,
		allocator,
	)
	data.assets.ui, data.assets.has_ui = example_load_atlas(
		EXAMPLE_SHARED_UI_IMAGE,
		EXAMPLE_SHARED_UI_DESCRIPTOR,
		allocator,
	)
	data.assets.background, data.assets.has_background = example_load_texture(
		EXAMPLE_SHARED_BACKGROUND,
	)

	click := example_load_clip(EXAMPLE_SFX_CLICK)
	pickup := example_load_clip(EXAMPLE_SFX_PICKUP)
	hit := example_load_clip(EXAMPLE_SFX_HIT)
	explosion := example_load_clip(EXAMPLE_SFX_EXPLOSION)
	data.assets.click = click
	data.assets.pickup = pickup
	data.assets.hit = hit
	data.assets.explosion = explosion

	music, music_error := engine.audio_sound_load_from_file(EXAMPLE_SHARED_MUSIC)
	if engine.asset_error_ok(music_error) {
		data.assets.music = music
		data.assets.has_music = true
		engine.audio_sound_set_bus(&data.assets.music, data.music_bus)
		engine.audio_sound_set_loop(&data.assets.music, true)
		engine.audio_sound_set_volume(&data.assets.music, 0.55)
		engine.audio_sound_play(data.assets.music)
	}
}

// example_shared_assets_destroy frees every shared pack resource.
example_shared_assets_destroy :: proc(data: ^Example_Data) {
	if data.assets.has_music {
		engine.audio_sound_stop(data.assets.music)
		engine.audio_sound_destroy(data.assets.music)
	}
	if data.assets.click != engine.Audio_Clip_None {
		engine.audio_clip_destroy(data.assets.click)
	}
	if data.assets.pickup != engine.Audio_Clip_None {
		engine.audio_clip_destroy(data.assets.pickup)
	}
	if data.assets.hit != engine.Audio_Clip_None {
		engine.audio_clip_destroy(data.assets.hit)
	}
	if data.assets.explosion != engine.Audio_Clip_None {
		engine.audio_clip_destroy(data.assets.explosion)
	}
	if data.assets.has_background {
		engine.texture_destroy(data.assets.background)
	}
	if data.assets.has_ui {
		engine.texture_atlas_destroy(&data.assets.ui)
	}
	if data.assets.has_atlas {
		engine.texture_atlas_destroy(&data.assets.atlas)
	}
	data.assets = {}
}

// example_play_sfx plays one clip through the sound-effects bus.
example_play_sfx :: proc(data: ^Example_Data, clip: engine.Audio_Clip, volume: f32 = 0.7) {
	if clip == engine.Audio_Clip_None {
		return
	}
	engine.audio_clip_play(clip, volume, 0, 1, data.sfx_bus)
}

// example_draw_shared_background_rect draws the background into one rect.
example_draw_shared_background_rect :: proc(data: ^Example_Data, destination: engine.Rect) {
	if !data.assets.has_background {
		return
	}
	engine.texture_draw_fit(
		data.assets.background,
		engine.texture_get_rect(data.assets.background),
		destination,
	)
}

// example_draw_shared_background covers the screen without stretching the art.
example_draw_shared_background :: proc(data: ^Example_Data) {
	if !data.assets.has_background {
		return
	}
	screen := engine.screen_get_size()
	texture_rect := engine.texture_get_rect(data.assets.background)
	if texture_rect.w <= 0 || texture_rect.h <= 0 {
		return
	}
	scale := max(screen.x / texture_rect.w, screen.y / texture_rect.h)
	size := engine.Vec2{texture_rect.w * scale, texture_rect.h * scale}
	example_draw_shared_background_rect(
		data,
		{(screen.x - size.x) / 2, (screen.y - size.y) / 2, size.x, size.y},
	)
}
