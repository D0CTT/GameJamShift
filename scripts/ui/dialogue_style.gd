extends RefCounted

static func build(parent: Node, panel_name: String, speaker_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.anchor_left = 0.18
	panel.anchor_right = 0.82
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_top = -170.0
	panel.offset_bottom = -42.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate.a = 0.0
	panel.hide()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("0c1c17ef")
	frame.border_color = Color("b99a58")
	frame.set_border_width_all(1)
	frame.border_width_bottom = 3
	frame.set_corner_radius_all(9)
	frame.content_margin_left = 24.0
	frame.content_margin_right = 24.0
	frame.content_margin_top = 10.0
	frame.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", frame)
	parent.add_child(panel)
	var stack := VBoxContainer.new()
	stack.name = "Content"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 4)
	panel.add_child(stack)
	var speaker := Label.new()
	speaker.name = "Speaker"
	speaker.text = speaker_name
	speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speaker.add_theme_font_size_override("font_size", 19)
	speaker.add_theme_color_override("font_color", Color("e5bf76"))
	stack.add_child(speaker)
	var line := Label.new()
	line.name = "Line"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 30)
	line.add_theme_color_override("font_color", Color("fff0d1"))
	line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	line.add_theme_constant_override("shadow_offset_x", 2)
	line.add_theme_constant_override("shadow_offset_y", 2)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(line)
	var accent := ColorRect.new()
	accent.color = Color("a83d45")
	accent.custom_minimum_size.y = 2.0
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(accent)
	return panel
