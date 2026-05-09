package engine

import k2 "../vendor/karl2d"

Render_Texture :: k2.Render_Texture

render_texture_create :: proc(width: int, height: int) -> Render_Texture {
	return k2.create_render_texture(width, height)
}

render_texture_destroy :: proc(render_texture: Render_Texture) {
	k2.destroy_render_texture(render_texture)
}

render_texture_set :: proc(render_texture: Maybe(Render_Texture)) {
	k2.set_render_texture(render_texture)
}
