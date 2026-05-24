package engine

import "../vendor/clay"
import "base:runtime"
import "core:c"

UI_String :: clay.String
UI_String_Slice :: clay.StringSlice
UI_Vector2 :: clay.Vector2
UI_Dimensions :: clay.Dimensions
UI_Arena :: clay.Arena
UI_Bounding_Box :: clay.BoundingBox
UI_Color :: clay.Color
UI_Corner_Radius :: clay.CornerRadius
UI_Border_Data :: clay.BorderData
UI_Element_Id :: clay.ElementId
UI_Render_Command_Type :: clay.RenderCommandType
UI_Text_Element_Config :: clay.TextElementConfig
UI_Image_Element_Config :: clay.ImageElementConfig
UI_Custom_Element_Config :: clay.CustomElementConfig
UI_Border_Width :: clay.BorderWidth
UI_Border_Element_Config :: clay.BorderElementConfig
UI_Clip_Element_Config :: clay.ClipElementConfig
UI_Floating_Element_Config :: clay.FloatingElementConfig
UI_Text_Render_Data :: clay.TextRenderData
UI_Rectangle_Render_Data :: clay.RectangleRenderData
UI_Image_Render_Data :: clay.ImageRenderData
UI_Custom_Render_Data :: clay.CustomRenderData
UI_Border_Render_Data :: clay.BorderRenderData
UI_Render_Command_Data :: clay.RenderCommandData
UI_Render_Command :: clay.RenderCommand
UI_Scroll_Container_Data :: clay.ScrollContainerData
UI_Element_Data :: clay.ElementData
UI_Pointer_Data :: clay.PointerData
UI_Sizing :: clay.Sizing
UI_Padding :: clay.Padding
UI_Layout_Config :: clay.LayoutConfig
UI_Element_Declaration :: clay.ElementDeclaration

UI_Context :: clay.Context
UI_Error_Handler :: clay.ErrorHandler
UI_Error_Data :: clay.ErrorData
UI_Sizing_Axis :: clay.SizingAxis
UI_Array :: clay.ClayArray

UI_Text_Wrap_Mode :: clay.TextWrapMode
UI_Text_Alignment :: clay.TextAlignment
UI_Layout_Direction :: clay.LayoutDirection
UI_Layout_Alignment_X :: clay.LayoutAlignmentX
UI_Layout_Alignment_Y :: clay.LayoutAlignmentY
UI_Sizing_Type :: clay.SizingType

UI_Engine :: struct {
	min_memory_size: c.size_t,
	memory:          [^]u8,
	arena:           UI_Arena,
}

// Measure text function type
UI_Measure_Text_Function :: proc "c" (
	text: UI_String_Slice,
	config: ^UI_Text_Element_Config,
	user_data: rawptr,
) -> UI_Dimensions

// Helper procedures
ui_string_make :: proc(label: string) -> UI_String {
	return clay.MakeString(label)
}

ui_id :: proc(label: string, index: u32 = 0) -> UI_Element_Id {
	return clay.ID(label, index)
}

ui_id_local :: proc(label: string, index: u32 = 0) -> UI_Element_Id {
	return clay.ID_LOCAL(label, index)
}

ui_padding_all :: proc(all_padding: u16) -> UI_Padding {
	return clay.PaddingAll(all_padding)
}

ui_border_outside :: proc(width: u16) -> UI_Border_Width {
	return clay.BorderOutside(width)
}

ui_border_all :: proc(width: u16) -> UI_Border_Width {
	return clay.BorderAll(width)
}

ui_corner_radius_all :: proc(radius: f32) -> UI_Corner_Radius {
	return clay.CornerRadiusAll(radius)
}

ui_sizing_fit :: proc(size_min_max: [2]f32) -> UI_Sizing_Axis {
	return clay.SizingFit({min = size_min_max[0], max = size_min_max[1]})
}

ui_sizing_grow :: proc(size_min_max: [2]f32) -> UI_Sizing_Axis {
	return clay.SizingGrow({min = size_min_max[0], max = size_min_max[1]})
}

ui_sizing_fixed :: proc(size: f32) -> UI_Sizing_Axis {
	return clay.SizingFixed(size)
}

ui_sizing_percent :: proc(size_percent: f32) -> UI_Sizing_Axis {
	return clay.SizingPercent(size_percent)
}

ui_text_config :: proc(config: UI_Text_Element_Config) -> ^UI_Text_Element_Config {
	return clay.TextConfig(config)
}

// Core procedures
ui_engine_initialize :: proc(
	arena: UI_Arena,
	layout_dimensions: UI_Dimensions,
	error_handler: UI_Error_Handler,
) -> ^UI_Context {
	return clay.Initialize(arena, layout_dimensions, error_handler)
}

ui_layout_begin :: proc() {
	clay.BeginLayout()
}

ui_layout_end :: proc() -> UI_Array(UI_Render_Command) {
	return clay.EndLayout()
}

ui_layout_open_element :: proc() {
	clay._OpenElement()
}

ui_layout_close_element :: proc() {
	clay._CloseElement()
}

ui_layout_configure_open_element :: proc(config: UI_Element_Declaration) -> bool {
	return clay.ConfigureOpenElement(config)
}

// Deferred close element for use with defer
@(deferred_none = ui_layout_close_element)
ui :: proc() -> proc(config: UI_Element_Declaration) -> bool {
	ui_layout_open_element()
	return ui_layout_configure_open_element
}

// Text rendering
ui_text :: proc($text: string, config: ^UI_Text_Element_Config) {
	clay.Text(text, config)
}

ui_text_dynamic :: proc(text: string, config: ^UI_Text_Element_Config) {
	clay.TextDynamic(text, config)
}

// Query procedures
ui_pointer_is_hovered :: proc() -> bool {
	return clay.Hovered()
}

ui_pointer_is_over :: proc(id: UI_Element_Id) -> bool {
	return clay.PointerOver(id)
}

ui_element_get_data :: proc(id: UI_Element_Id) -> UI_Element_Data {
	return clay.GetElementData(id)
}

ui_element_get_scroll_data :: proc(id: UI_Element_Id) -> UI_Scroll_Container_Data {
	return clay.GetScrollContainerData(id)
}

ui_scroll_get_offset :: proc() -> UI_Vector2 {
	return clay.GetScrollOffset()
}

// Pointer state
ui_pointer_set_state :: proc(position: UI_Vector2, pointer_down: bool) {
	clay.SetPointerState(position, pointer_down)
}

// Scroll containers
ui_scroll_update_containers :: proc(
	enable_drag_scrolling: bool,
	scroll_delta: UI_Vector2,
	delta_time: f32,
) {
	clay.UpdateScrollContainers(enable_drag_scrolling, scroll_delta, delta_time)
}

// Layout dimensions
ui_layout_set_dimensions :: proc(dimensions: UI_Dimensions) {
	clay.SetLayoutDimensions(dimensions)
}

// Context management
ui_context_get :: proc() -> ^UI_Context {
	return clay.GetCurrentContext()
}

ui_context_set :: proc(ctx: ^UI_Context) {
	clay.SetCurrentContext(ctx)
}

// Debug mode
ui_debug_set_mode_enabled :: proc(enabled: bool) {
	clay.SetDebugModeEnabled(enabled)
}

ui_debug_is_mode_enabled :: proc() -> bool {
	return clay.IsDebugModeEnabled()
}

// Measure text function
ui_engine_set_measure_text_function :: proc(
	measure_text_function: UI_Measure_Text_Function,
	user_data: rawptr,
) {
	clay.SetMeasureTextFunction(measure_text_function, user_data)
}

// Create arena with capacity and memory
ui_engine_create_arena_with_capacity_and_memory :: proc(
	capacity: uint,
	offset: [^]u8,
) -> UI_Arena {
	return clay.CreateArenaWithCapacityAndMemory(capacity, offset)
}

// Get minimum memory size
ui_engine_min_memory_size :: proc() -> u32 {
	return clay.MinMemorySize()
}

// Element count limits
ui_engine_get_max_element_count :: proc() -> i32 {
	return clay.GetMaxElementCount()
}

ui_engine_set_max_element_count :: proc(max_element_count: i32) {
	clay.SetMaxElementCount(max_element_count)
}

ui_engine_get_max_measure_text_cache_word_count :: proc() -> i32 {
	return clay.GetMaxMeasureTextCacheWordCount()
}

ui_engine_set_max_measure_text_cache_word_count :: proc(max_measure_text_cache_word_count: i32) {
	clay.SetMaxMeasureTextCacheWordCount(max_measure_text_cache_word_count)
}

ui_engine_reset_measure_text_cache :: proc() {
	clay.ResetMeasureTextCache()
}

// Render command array access
ui_engine_render_command_array_get :: proc(
	array: ^UI_Array(UI_Render_Command),
	index: i32,
) -> ^UI_Render_Command {
	return clay.RenderCommandArray_Get(array, index)
}

ui_engine_error_handler :: proc "c" (ui_error_data: UI_Error_Data) {
	context = runtime.default_context()
	logger_errorf("ui_engine_error_handler %v", ui_error_data)
}

ui_engine_init :: proc(ui_engine: ^UI_Engine, game_state: Game_State) {
	ui_engine.min_memory_size = c.size_t(ui_engine_min_memory_size())
	ui_engine.memory = make([^]u8, ui_engine.min_memory_size)
	ui_engine.arena = ui_engine_create_arena_with_capacity_and_memory(
		ui_engine.min_memory_size,
		ui_engine.memory,
	)
	ui_engine_initialize(
		ui_engine.arena,
		{f32(game_state.screen.width), f32(game_state.screen.height)},
		{handler = ui_engine_error_handler},
	)
	ui_engine_set_measure_text_function(ui_engine_measure_text, nil)
}

ui_engine_destroy :: proc(ui_engine: UI_Engine) {
	free(ui_engine.memory)
}

ui_engine_update :: proc(game_state: Game_State) {
	ui_layout_set_dimensions({f32(game_state.screen.width), f32(game_state.screen.height)})
	ui_pointer_set_state(
		transmute(UI_Vector2)mouse_get_position(),
		mouse_button_went_down(.Left) ||
		mouse_button_went_down(.Right) ||
		mouse_button_went_down(.Middle),
	)
	ui_scroll_update_containers(
		false,
		UI_Vector2{0, mouse_get_wheel_delta()},
		engine_get_frame_time(),
	)
}
