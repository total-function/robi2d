package engine

// Default colors
UI_WIDGET_DEFAULT_TEXT_COLOR :: UI_Color{255, 255, 255, 255}
UI_WIDGET_DEFAULT_BACKGROUND_COLOR :: UI_Color{60, 60, 60, 255}
UI_WIDGET_DEFAULT_HOVER_COLOR :: UI_Color{80, 80, 80, 255}
UI_WIDGET_DEFAULT_PRESS_COLOR :: UI_Color{40, 40, 40, 255}
UI_WIDGET_DEFAULT_BORDER_COLOR :: UI_Color{100, 100, 100, 255}
UI_WIDGET_DEFAULT_CHECKED_COLOR :: UI_Color{100, 150, 255, 255}
UI_WIDGET_DEFAULT_SECONDARY_TEXT :: UI_Color{200, 200, 200, 255}

// UI Widget: Label
// Renders a simple text label
ui_widget_label :: proc(
	text: string,
	font_size: u16 = 16,
	text_color: UI_Color = UI_WIDGET_DEFAULT_TEXT_COLOR,
	padding: u16 = 8,
) {
	if ui()(
	{
		layout = UI_Layout_Config {
			padding = ui_padding_all(padding),
			sizing = UI_Sizing {
				width = ui_sizing_grow({0, 9999}),
				height = ui_sizing_fit({f32(font_size), f32(font_size)}),
			},
		},
	},
	) {
		ui_text_dynamic(
			text,
			ui_text_config(
				UI_Text_Element_Config {
					fontSize = font_size,
					textColor = text_color,
					textAlignment = .Left,
				},
			),
		)
	}
}

// UI Widget: Checkbox
// Renders a checkbox with label and tracks checked state
ui_widget_checkbox :: proc(
	label: string,
	checked: ^bool,
	id: UI_Element_Id,
	font_size: u16 = 16,
	text_color: UI_Color = UI_WIDGET_DEFAULT_TEXT_COLOR,
	box_size: f32 = 20,
	padding: u16 = 8,
	border_width: u16 = 2,
	border_color: UI_Color = UI_WIDGET_DEFAULT_TEXT_COLOR,
	background_color: UI_Color = UI_WIDGET_DEFAULT_BACKGROUND_COLOR,
	hover_color: UI_Color = UI_WIDGET_DEFAULT_HOVER_COLOR,
	checked_color: UI_Color = UI_WIDGET_DEFAULT_CHECKED_COLOR,
) {
	is_hovered := ui_pointer_is_over(id)
	is_clicked := is_hovered && ui_pointer_is_hovered()

	// Update state on click
	if is_clicked {
		checked^ = !checked^
	}

	box_background_color := background_color
	if is_hovered {
		box_background_color = hover_color
	}
	if checked^ {
		box_background_color = checked_color
	}

	if ui()(
	{
		id = id,
		layout = UI_Layout_Config {
			padding = ui_padding_all(padding),
			sizing = UI_Sizing {
				width = ui_sizing_grow({0, 9999}),
				height = ui_sizing_fixed(box_size + f32(padding) * 2),
			},
			layoutDirection = .LeftToRight,
		},
	},
	) {
		// Checkbox box
		if ui()(
		{
			layout = UI_Layout_Config {
				sizing = UI_Sizing {
					width = ui_sizing_fixed(box_size),
					height = ui_sizing_fixed(box_size),
				},
			},
			backgroundColor = box_background_color,
			border = UI_Border_Element_Config {
				width = ui_border_all(border_width),
				color = border_color,
			},
		},
		) {
			if checked^ {
				// Draw checkmark
				if ui()(
				{
					layout = UI_Layout_Config {
						sizing = UI_Sizing {
							width = ui_sizing_fixed(box_size - 8),
							height = ui_sizing_fixed(box_size - 8),
						},
					},
				},
				) {
				}
			}
		}

		// Label
		if ui()(
		{
			layout = UI_Layout_Config {
				padding = ui_padding_all(padding / 2),
				sizing = UI_Sizing {
					width = ui_sizing_grow({0, 9999}),
					height = ui_sizing_fixed(box_size),
				},
			},
		},
		) {
			ui_text_dynamic(
				label,
				ui_text_config(
					UI_Text_Element_Config {
						fontSize = font_size,
						textColor = text_color,
						textAlignment = .Left,
					},
				),
			)
		}
	}
}

// Dropdown state for hover callback
UI_Widget_Dropdown_State :: struct {
	clicked: bool,
	is_open: bool,
}

// Internal dropdown hover callback
_ui_widget_dropdown_on_hover :: proc "c" (
	id: UI_Element_Id,
	pointer_data: UI_Pointer_Data,
	user_data: rawptr,
) {
	dropdown_state := (^UI_Widget_Dropdown_State)(user_data)
	if pointer_data.state == .PressedThisFrame {
		dropdown_state.clicked = true
	}
}

// UI Widget: Dropdown
// Renders a dropdown selector with options
ui_widget_dropdown :: proc(
	label: string,
	options: []string,
	selected_index: ^int,
	id: UI_Element_Id,
	font_size: u16 = 16,
	text_color: UI_Color = UI_WIDGET_DEFAULT_TEXT_COLOR,
	secondary_text_color: UI_Color = UI_WIDGET_DEFAULT_SECONDARY_TEXT,
	background_color: UI_Color = UI_WIDGET_DEFAULT_BACKGROUND_COLOR,
	border_width: u16 = 1,
	border_color: UI_Color = UI_WIDGET_DEFAULT_BORDER_COLOR,
	height: f32 = 32,
	padding: u16 = 8,
	item_height: f32 = 28,
	item_background_color: UI_Color = UI_WIDGET_DEFAULT_BACKGROUND_COLOR,
	item_hover_color: UI_Color = UI_WIDGET_DEFAULT_HOVER_COLOR,
) -> bool {
	dropdown_state: UI_Widget_Dropdown_State

	if ui()(
	{
		id = id,
		layout = UI_Layout_Config {
			padding = ui_padding_all(padding),
			sizing = UI_Sizing {
				width = ui_sizing_grow({0, 9999}),
				height = ui_sizing_fixed(height),
			},
			layoutDirection = .LeftToRight,
		},
		backgroundColor = background_color,
		border = UI_Border_Element_Config {
			width = ui_border_all(border_width),
			color = border_color,
		},
	},
	) {
		ui_pointer_on_hover(_ui_widget_dropdown_on_hover, &dropdown_state)

		// Toggle open state on click
		if dropdown_state.clicked {
			dropdown_state.is_open = !dropdown_state.is_open
		}

		// Label text
		if len(label) > 0 {
			if ui()(
			{
				layout = UI_Layout_Config {
					padding = ui_padding_all(padding / 2),
					sizing = UI_Sizing {
						width = ui_sizing_grow({0, 9999}),
						height = ui_sizing_fixed(height - f32(padding) * 2),
					},
				},
			},
			) {
				ui_text_dynamic(
					label,
					ui_text_config(
						UI_Text_Element_Config {
							fontSize = font_size,
							textColor = text_color,
							textAlignment = .Left,
						},
					),
				)
			}
		}

		// Selected value text
		idx := selected_index^
		if idx >= 0 && idx < len(options) {
			if ui()(
			{
				layout = UI_Layout_Config {
					padding = ui_padding_all(padding / 2),
					sizing = UI_Sizing {
						width = ui_sizing_grow({0, 9999}),
						height = ui_sizing_fixed(height - f32(padding) * 2),
					},
				},
			},
			) {
				ui_text_dynamic(
					options[idx],
					ui_text_config(
						UI_Text_Element_Config {
							fontSize = font_size,
							textColor = secondary_text_color,
							textAlignment = .Right,
						},
					),
				)
			}
		}
	}


	// Render dropdown items when open
	if dropdown_state.is_open && len(options) > 0 {
		if ui()(
		{
			id = ui_id_local("DropdownMenu"),
			floating = ui_floating(
				z_index = 100,
				element_attachment = .LeftTop,
				parent_attachment = .LeftBottom,
				pointer_capture_mode = .Capture,
			),
			layout = UI_Layout_Config {
				layoutDirection = .TopToBottom,
				sizing = UI_Sizing {
					width = ui_sizing_grow({0, 9999}),
					height = ui_sizing_fit({0, f32(len(options)) * item_height}),
				},
			},
			backgroundColor = background_color,
			border = UI_Border_Element_Config {
				width = ui_border_all(border_width),
				color = border_color,
			},
		},
		) {
			for option, i in options {
				item_id := ui_id_local("DropdownItem", u32(i))
				item_is_hovered := ui_pointer_is_over(item_id)

				if ui()(
				{
					id = item_id,
					layout = UI_Layout_Config {
						padding = ui_padding_all(padding / 2),
						sizing = UI_Sizing {
							width = ui_sizing_grow({0, 9999}),
							height = ui_sizing_fixed(item_height),
						},
					},
					backgroundColor = item_is_hovered ? item_hover_color : item_background_color,
				},
				) {
					item_state: UI_Widget_Dropdown_State
					ui_pointer_on_hover(_ui_widget_dropdown_on_hover, &item_state)

					// Handle item selection - close dropdown
					if item_state.clicked {
						selected_index^ = i
						dropdown_state.is_open = false
					}

					// Highlight selected item
					is_selected := i == selected_index^
					item_text_color := is_selected ? secondary_text_color : text_color

					ui_text_dynamic(
						option,
						ui_text_config(
							UI_Text_Element_Config {
								fontSize = font_size,
								textColor = item_text_color,
								textAlignment = .Left,
							},
						),
					)
				}
			}
		}
	}

	return dropdown_state.clicked
}

// Button state for hover callback
UI_Widget_Button_State :: struct {
	clicked: bool,
}

// Internal button hover callback
_ui_widget_button_on_hover :: proc "c" (
	id: UI_Element_Id,
	pointer_data: UI_Pointer_Data,
	user_data: rawptr,
) {
	button_state := (^UI_Widget_Button_State)(user_data)
	if pointer_data.state == .PressedThisFrame {
		button_state.clicked = true
	}
}

// UI Widget: Button
// Renders a clickable button with text
ui_widget_button :: proc(
	text: string,
	id: UI_Element_Id,
	font_size: u16 = 16,
	text_color: UI_Color = UI_WIDGET_DEFAULT_TEXT_COLOR,
	background_color: UI_Color = UI_WIDGET_DEFAULT_BACKGROUND_COLOR,
	hover_color: UI_Color = UI_WIDGET_DEFAULT_HOVER_COLOR,
	border_width: u16 = 1,
	border_color: UI_Color = UI_WIDGET_DEFAULT_BORDER_COLOR,
	min_width: f32 = 80,
	height: f32 = 32,
	padding: u16 = 16,
) -> bool {
	is_hovered := ui_pointer_is_over(id)

	current_color := background_color
	if is_hovered {
		current_color = hover_color
	}

	button_state: UI_Widget_Button_State

	if ui()(
	{
		id = id,
		layout = UI_Layout_Config {
			padding = ui_padding_all(padding),
			sizing = UI_Sizing {
				width = ui_sizing_fixed(min_width),
				height = ui_sizing_fixed(height),
			},
		},
		backgroundColor = current_color,
		border = UI_Border_Element_Config {
			width = ui_border_all(border_width),
			color = border_color,
		},
	},
	) {
		ui_pointer_on_hover(_ui_widget_button_on_hover, &button_state)

		ui_text_dynamic(
			text,
			ui_text_config(
				UI_Text_Element_Config {
					fontSize = font_size,
					textColor = text_color,
					textAlignment = .Center,
				},
			),
		)
	}

	return button_state.clicked
}
