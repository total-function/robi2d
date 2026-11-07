package game

import "../../engine"
import "base:runtime"

// The asset pack is embedded at build time. An unknown path falls back to the
// shapes each scene draws.
EXAMPLE_SHARED_ATLAS_IMAGE :: "assets/examples/shared/atlas.png"
EXAMPLE_SHARED_ATLAS_DESCRIPTOR :: "assets/examples/shared/atlas.json"
EXAMPLE_SHARED_UI_IMAGE :: "assets/examples/shared/ui.png"
EXAMPLE_SHARED_UI_DESCRIPTOR :: "assets/examples/shared/ui.json"
EXAMPLE_SHARED_BACKGROUND :: "assets/examples/shared/menu_background.png"
EXAMPLE_LAUNCHER_MUSIC :: "assets/examples/shared/music/launcher.ogg"
EXAMPLE_BULLET_HEAVEN_MUSIC :: "assets/examples/bullet_heaven/music.ogg"
EXAMPLE_AUTO_CHESS_MUSIC :: "assets/examples/auto_chess/music.ogg"
EXAMPLE_TRIALS_MUSIC :: "assets/examples/trials/music.ogg"
EXAMPLE_FACTORY_MUSIC :: "assets/examples/factory/music.ogg"
EXAMPLE_RTS_MUSIC :: "assets/examples/rts/music.ogg"
EXAMPLE_COLONY_MUSIC :: "assets/examples/colony/music.ogg"
EXAMPLE_FOUR_X_MUSIC :: "assets/examples/four_x/music.ogg"
EXAMPLE_BUNNYMARK_MUSIC :: "assets/examples/bunnymark/music.ogg"
EXAMPLE_SFX_CLICK :: "assets/examples/shared/sfx/click.wav"
EXAMPLE_SFX_PICKUP :: "assets/examples/shared/sfx/pickup.wav"
EXAMPLE_SFX_HIT :: "assets/examples/shared/sfx/hit.wav"
EXAMPLE_SFX_EXPLOSION :: "assets/examples/shared/sfx/explosion.wav"
EXAMPLE_TRIALS_ATLAS_IMAGE :: "assets/examples/trials/atlas.png"
EXAMPLE_TRIALS_ATLAS_DESCRIPTOR :: "assets/examples/trials/atlas.json"
EXAMPLE_BULLET_HEAVEN_ATLAS_IMAGE :: "assets/examples/bullet_heaven/atlas.png"
EXAMPLE_BULLET_HEAVEN_ATLAS_DESCRIPTOR :: "assets/examples/bullet_heaven/atlas.json"
EXAMPLE_BUNNYMARK_BUNNY :: "assets/examples/bunnymark/bunny.png"

// example_asset_bytes returns the embedded bytes for one asset path.
@(private)
example_asset_bytes :: proc(path: string) -> ([]u8, bool) {
	switch path {
	case EXAMPLE_SHARED_ATLAS_IMAGE:
		return #load("../../assets/examples/shared/atlas.png"), true
	case EXAMPLE_SHARED_ATLAS_DESCRIPTOR:
		return #load("../../assets/examples/shared/atlas.json"), true
	case EXAMPLE_SHARED_UI_IMAGE:
		return #load("../../assets/examples/shared/ui.png"), true
	case EXAMPLE_SHARED_UI_DESCRIPTOR:
		return #load("../../assets/examples/shared/ui.json"), true
	case EXAMPLE_SHARED_BACKGROUND:
		return #load("../../assets/examples/shared/menu_background.png"), true
	case EXAMPLE_LAUNCHER_MUSIC:
		return #load("../../assets/examples/shared/music/launcher.ogg"), true
	case EXAMPLE_BULLET_HEAVEN_MUSIC:
		return #load("../../assets/examples/bullet_heaven/music.ogg"), true
	case EXAMPLE_AUTO_CHESS_MUSIC:
		return #load("../../assets/examples/auto_chess/music.ogg"), true
	case EXAMPLE_TRIALS_MUSIC:
		return #load("../../assets/examples/trials/music.ogg"), true
	case EXAMPLE_FACTORY_MUSIC:
		return #load("../../assets/examples/factory/music.ogg"), true
	case EXAMPLE_RTS_MUSIC:
		return #load("../../assets/examples/rts/music.ogg"), true
	case EXAMPLE_COLONY_MUSIC:
		return #load("../../assets/examples/colony/music.ogg"), true
	case EXAMPLE_FOUR_X_MUSIC:
		return #load("../../assets/examples/four_x/music.ogg"), true
	case EXAMPLE_BUNNYMARK_MUSIC:
		return #load("../../assets/examples/bunnymark/music.ogg"), true
	case EXAMPLE_SFX_CLICK:
		return #load("../../assets/examples/shared/sfx/click.wav"), true
	case EXAMPLE_SFX_PICKUP:
		return #load("../../assets/examples/shared/sfx/pickup.wav"), true
	case EXAMPLE_SFX_HIT:
		return #load("../../assets/examples/shared/sfx/hit.wav"), true
	case EXAMPLE_SFX_EXPLOSION:
		return #load("../../assets/examples/shared/sfx/explosion.wav"), true
	case EXAMPLE_TRIALS_ATLAS_IMAGE:
		return #load("../../assets/examples/trials/atlas.png"), true
	case EXAMPLE_TRIALS_ATLAS_DESCRIPTOR:
		return #load("../../assets/examples/trials/atlas.json"), true
	case EXAMPLE_BULLET_HEAVEN_ATLAS_IMAGE:
		return #load("../../assets/examples/bullet_heaven/atlas.png"), true
	case EXAMPLE_BULLET_HEAVEN_ATLAS_DESCRIPTOR:
		return #load("../../assets/examples/bullet_heaven/atlas.json"), true
	case EXAMPLE_BUNNYMARK_BUNNY:
		return #load("../../assets/examples/bunnymark/bunny.png"), true
	}
	return nil, false
}

// Example_Shared_Assets holds the pack resources that outlive scene switches.
// A flag is false when the resource is missing or the backend rejected it.
Example_Shared_Assets :: struct {
	atlas:          engine.Texture_Atlas,
	has_atlas:      bool,
	ui:             engine.Texture_Atlas,
	has_ui:         bool,
	background:     engine.Texture,
	has_background: bool,
	music:          [Example_Id]engine.Audio_Sound,
	has_music:      [Example_Id]bool,
	active_music:   Maybe(Example_Id),
	click:          engine.Audio_Clip,
	pickup:         engine.Audio_Clip,
	hit:            engine.Audio_Clip,
	explosion:      engine.Audio_Clip,
}

// example_load_atlas reads an atlas image and descriptor from the asset pack.
example_load_atlas :: proc(
	image_path: string,
	descriptor_path: string,
	allocator: runtime.Allocator,
) -> (
	atlas: engine.Texture_Atlas,
	ok: bool,
) {
	image_bytes, image_ok := example_asset_bytes(image_path)
	if !image_ok {
		engine.logger_warnf("asset: cannot read %s", image_path)
		return {}, false
	}
	descriptor_bytes, descriptor_ok := example_asset_bytes(descriptor_path)
	if !descriptor_ok {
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

// example_load_texture loads one pixel-art texture from the asset pack.
example_load_texture :: proc(path: string) -> (texture: engine.Texture, ok: bool) {
	bytes, found := example_asset_bytes(path)
	if !found {
		return {}, false
	}
	loaded, err := engine.texture_load_from_bytes(bytes)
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

// example_load_clip loads one sound effect from the asset pack.
example_load_clip :: proc(path: string) -> engine.Audio_Clip {
	bytes, found := example_asset_bytes(path)
	if !found {
		return engine.Audio_Clip_None
	}
	clip, err := engine.audio_clip_load_from_bytes(bytes)
	if !engine.asset_error_ok(err) {
		return engine.Audio_Clip_None
	}
	return clip
}

// example_shared_assets_load reads the shared pack. A missing entry leaves its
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

	for id in Example_Id {
		music_bytes, found := example_asset_bytes(example_music_path(id))
		if !found {
			continue
		}
		sound, music_error := engine.audio_sound_load_from_bytes(music_bytes)
		if !engine.asset_error_ok(music_error) {
			continue
		}
		data.assets.music[id] = sound
		data.assets.has_music[id] = true
		engine.audio_sound_set_bus(&data.assets.music[id], data.music_bus)
		engine.audio_sound_set_loop(&data.assets.music[id], true)
		engine.audio_sound_set_volume(&data.assets.music[id], id == .Launcher ? 0.45 : 0.55)
	}
}

// example_music_path returns the track for one scene id. Every scene has its
// own loop, including the wave 2 and 3 placeholders.
example_music_path :: proc(id: Example_Id) -> string {
	switch id {
	case .Launcher:
		return EXAMPLE_LAUNCHER_MUSIC
	case .Bullet_Heaven:
		return EXAMPLE_BULLET_HEAVEN_MUSIC
	case .Auto_Chess:
		return EXAMPLE_AUTO_CHESS_MUSIC
	case .Trials:
		return EXAMPLE_TRIALS_MUSIC
	case .Bunnymark:
		return EXAMPLE_BUNNYMARK_MUSIC
	case .Factory:
		return EXAMPLE_FACTORY_MUSIC
	case .Rts:
		return EXAMPLE_RTS_MUSIC
	case .Colony:
		return EXAMPLE_COLONY_MUSIC
	case .Four_X:
		return EXAMPLE_FOUR_X_MUSIC
	}
	return EXAMPLE_LAUNCHER_MUSIC
}

// example_music_update starts the track for the current scene and stops the
// previous one. It is cheap to call every frame.
example_music_update :: proc(data: ^Example_Data) {
	current, has_scene := data.scene_manager.current_scene_id.?
	if !has_scene {
		return
	}
	if active, has_active := data.assets.active_music.?; has_active && active == current {
		return
	}
	if active, has_active := data.assets.active_music.?;
	   has_active && data.assets.has_music[active] {
		engine.audio_sound_stop(data.assets.music[active])
	}
	data.assets.active_music = current
	if data.assets.has_music[current] {
		engine.logger_infof("music: %v", current)
		engine.audio_sound_play(data.assets.music[current])
	}
}

// example_shared_assets_destroy frees every shared pack resource.
example_shared_assets_destroy :: proc(data: ^Example_Data) {
	for id in Example_Id {
		if data.assets.has_music[id] {
			engine.audio_sound_stop(data.assets.music[id])
			engine.audio_sound_destroy(data.assets.music[id])
		}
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
