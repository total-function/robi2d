package engine

import k2 "../vendor/karl2d"

Render_Texture :: k2.Render_Texture

render_texture_create :: proc(
	width: int,
	height: int,
) -> (
	render_texture: Render_Texture,
	err: Asset_Error,
) {
	created, ok := k2.create_render_texture(width, height)
	if !ok {
		return {}, Asset_Error{kind = .Create_Failed}
	}
	return created, {}
}

render_texture_destroy :: proc(render_texture: Render_Texture) {
	k2.destroy_render_texture(render_texture)
}

render_texture_set :: proc(render_texture: Maybe(Render_Texture)) {
	k2.set_render_texture(render_texture)
}
