package engine

import k2 "../vendor/karl2d"

// Render_Texture is a texture you can draw into instead of the screen.
// Its texture field can be drawn like any other texture.
Render_Texture :: k2.Render_Texture

// render_texture_create allocates a render texture with the given size and mip level count.
// mip_levels must be between 1 and texture_get_max_mip_levels(width, height).
// Call texture_generate_mipmap on render_texture.texture after drawing to fill the extra levels.
// On failure it returns a zero Render_Texture and .Create_Failed.
@(require_results)
render_texture_create :: proc(
	width: int,
	height: int,
	mip_levels := 1,
) -> (
	render_texture: Render_Texture,
	err: Asset_Error,
) {
	created, ok := k2.create_render_texture(width, height, mip_levels)
	if !ok {
		return {}, Asset_Error{kind = .Create_Failed}
	}
	return created, {}
}

// render_texture_destroy frees the GPU texture and render target.
// Pending draws that use the render texture are flushed first.
render_texture_destroy :: proc(render_texture: Render_Texture) {
	k2.destroy_render_texture(render_texture)
}

// render_texture_set directs later draws into render_texture. Pass nil to draw
// to the screen again. An invalid render texture is ignored and the current
// target stays active.
//
// A render texture uses its own pixel space, so its content scale is 1. Use
// render_texture_set_scaled when the texture mirrors the window in logical
// pixels. Returning to the window restores the window scale.
render_texture_set :: proc(render_texture: Maybe(Render_Texture)) {
	if texture, ok := render_texture.?; ok {
		if !_render_texture_is_valid(texture) {
			return
		}
		k2.set_render_texture(texture)
		_screen_content_scale = 1
		k2.set_content_scale(1)
		return
	}
	k2.set_render_texture(nil)
	_screen_content_scale = 0
	k2.set_content_scale(0)
}

// render_texture_set_scaled directs later draws into render_texture and uses
// content_scale as the ratio between content units and texture pixels. Pass a
// positive scale. Bind a screen-sized post-process texture with the window
// scale so the scene camera keeps drawing in logical pixels.
render_texture_set_scaled :: proc(render_texture: Render_Texture, content_scale: f32) {
	assert(content_scale > 0, "render_texture_set_scaled needs a positive content scale")
	if !_render_texture_is_valid(render_texture) {
		return
	}
	k2.set_render_texture(render_texture)
	_screen_content_scale = content_scale
	k2.set_content_scale(content_scale)
}

// _render_texture_is_valid reports whether karl2d can bind the target. An
// invalid bind leaves the current target and content scale unchanged.
@(private)
_render_texture_is_valid :: proc(render_texture: Render_Texture) -> bool {
	return(
		render_texture.texture != TEXTURE_NONE &&
		render_texture.render_target != k2.RENDER_TARGET_NONE \
	)
}
