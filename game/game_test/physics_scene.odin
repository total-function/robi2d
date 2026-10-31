package game_test

import "../../engine"
import "base:runtime"
import "core:fmt"

PHYSICS_PIXELS_PER_METER :: 32
PHYSICS_GRAVITY :: engine.Vec2{0, 9.81 * PHYSICS_PIXELS_PER_METER}
PHYSICS_TILE_SIZE :: 32
PHYSICS_FLOOR_ROW :: 6
PHYSICS_FLOOR_TILE_MIN :: -30
PHYSICS_FLOOR_TILE_MAX :: 30

Physics_Tile :: enum {
	None,
	Solid,
}

Physics_Scene_Data :: struct {
	world_map:          engine.World_Map(Physics_Tile),
	solver:             engine.XPBD_Solver,
	spatial_hash:       engine.Spatial_Hash(int),
	cloth:              engine.XPBD_Body_Handle,
	rope:               engine.XPBD_Body_Handle,
	blob:               engine.XPBD_Body_Handle,
	blob_other:         engine.XPBD_Body_Handle,
	show_solver:        bool,
	camera_initialized: bool,
}

physics_tile_is_solid :: proc(tile: Physics_Tile) -> bool {
	return tile == .Solid
}

physics_scene_init :: proc(game_scene_data: ^Game_Scene_Data, allocator: runtime.Allocator) {
	data := &game_scene_data.(Physics_Scene_Data)
	engine.world_map_init(
		&data.world_map,
		engine.World_Map_Config(Physics_Tile) {
			tile_size = PHYSICS_TILE_SIZE,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
			allocator = allocator,
		},
	)
	for tile_x in PHYSICS_FLOOR_TILE_MIN ..= PHYSICS_FLOOR_TILE_MAX {
		engine.world_map_set(&data.world_map, {tile_x, PHYSICS_FLOOR_ROW}, .Solid)
	}

	engine.xpbd_solver_init(&data.solver, allocator)
	data.solver.gravity = PHYSICS_GRAVITY
	data.solver.damping = 0.999
	data.cloth = engine.xpbd_body_add_cloth(&data.solver, {-80, -180}, 8, 8, 14, true)
	data.rope = engine.xpbd_body_add_rope(&data.solver, {-300, -180}, {-300, -20}, 12, true)
	data.blob = engine.xpbd_body_add_blob(&data.solver, {100, -140}, 26, 12)
	data.blob_other = engine.xpbd_body_add_blob(&data.solver, {150, -140}, 26, 12)
	engine.spatial_hash_init(&data.spatial_hash, 32, len(data.solver.particles))
	data.show_solver = true
	data.camera_initialized = false
}

physics_scene_fixed_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_state: ^engine.Game_State,
	fixed_delta_time: f32,
) {
	data := &game_scene_data.(Physics_Scene_Data)
	engine.xpbd_solver_step(&data.solver, fixed_delta_time)
	engine.xpbd_solver_collide_tiles(&data.solver, &data.world_map, physics_tile_is_solid, 2)
	engine.xpbd_solver_collide_particles(&data.solver, &data.spatial_hash, 4)
}

physics_scene_update :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	data := &game_scene_data.(Physics_Scene_Data)
	if !data.camera_initialized {
		game_state.camera.target = {}
		game_state.camera.zoom = 1
		data.camera_initialized = true
	}
}

physics_scene_draw :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	data := &game_scene_data.(Physics_Scene_Data)
	engine.camera_begin(game_state.camera)

	for tile_x in PHYSICS_FLOOR_TILE_MIN ..= PHYSICS_FLOOR_TILE_MAX {
		tile, found := engine.world_map_get(&data.world_map, {tile_x, PHYSICS_FLOOR_ROW})
		if !found || tile != .Solid {
			continue
		}
		engine.shapes_draw_rectangle(
			engine.rect_create(
				{f32(tile_x * PHYSICS_TILE_SIZE), f32(PHYSICS_FLOOR_ROW * PHYSICS_TILE_SIZE)},
				{PHYSICS_TILE_SIZE, PHYSICS_TILE_SIZE},
			),
			engine.COLOR_DARK_BROWN,
		)
	}

	if data.show_solver {
		engine.xpbd_solver_draw(&data.solver, 2, engine.COLOR_RED, engine.COLOR_LIGHT_YELLOW)
	}

	engine.camera_end()
	physics_scene_draw_ui(game_state, data)
}

physics_scene_draw_ui :: proc(game_state: ^engine.Game_State, data: ^Physics_Scene_Data) {
	if engine.ui_hud_window(&game_state.ui.ctx, "Physics", {10, 10, 300, 200}, {.AUTO_SIZE}) {
		ctx := &game_state.ui.ctx
		engine.ui_label(ctx, fmt.tprintf("particles: %d", len(data.solver.particles)))
		engine.ui_label(ctx, fmt.tprintf("bodies: %d", len(data.solver.bodies)))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Show solver", &data.show_solver)
		engine.ui_label(ctx, "Gravity is 9.81 m/s at 32 pixels per meter.")
	}
}

physics_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data) {
	data := &game_scene_data.(Physics_Scene_Data)
	engine.spatial_hash_destroy(&data.spatial_hash)
	engine.xpbd_solver_destroy(&data.solver)
	engine.world_map_destroy(&data.world_map)
}

physics_scene_create :: proc() -> engine.Scene(Game_Scene_Data) {
	return {
		scene_data = Physics_Scene_Data{},
		scene_init = physics_scene_init,
		scene_update = physics_scene_update,
		scene_fixed_update = physics_scene_fixed_update,
		scene_draw = physics_scene_draw,
		scene_destroy = physics_scene_destroy,
	}
}
