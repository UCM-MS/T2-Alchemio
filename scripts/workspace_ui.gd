extends RefCounted

const BG := Color("#0e1b28")
const PANEL := Color("#132733")
const CANVAS := Color("#112633")
const CARD := Color("#193340")
const EDGE := Color("#2c4e5e")
const TEXT := Color("#e1e6e8")
const MUTED := Color("#9aaeb8")
const MINT := Color("#92f0d6")
const ACCENT := Color("#36b999")
const ACTIVE := Color("#20473f")
const TEAL := Color("#52d8c6")
const RARE := Color("#d3b6ff")
const RARE_PANEL := Color("#332547")
const FONT = preload("res://assets/fonts/NotoSans.ttf")

static func box(fill: Color, border: Color, radius: int, padding: int, width := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.corner_detail = 16
	style.set_content_margin_all(padding)
	return style

static func theme() -> Theme:
	var skin := Theme.new()
	skin.default_font = FONT
	skin.default_font_size = 15
	for kind in ["Button", "OptionButton", "LineEdit"]:
		skin.set_stylebox("normal", kind, box(CARD, EDGE, 11, 9))
		skin.set_stylebox("hover", kind, box(Color("#233b45"), Color("#486876"), 11, 9))
		skin.set_stylebox("pressed", kind, box(ACTIVE, ACCENT, 11, 9))
		skin.set_stylebox("disabled", kind, box(PANEL, EDGE, 11, 9))
		var focus := box(Color.TRANSPARENT, MINT, 11, 0, 2)
		focus.draw_center = false
		skin.set_stylebox("focus", kind, focus)
		skin.set_color("font_color", kind, TEXT)
		skin.set_color("font_disabled_color", kind, MUTED.darkened(0.14))
		skin.set_color("font_pressed_color", kind, MINT)
	skin.set_color("font_color", "Label", TEXT)
	return skin

static func label(parent: Control, value: String, points: int, color := TEXT, bold := false) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", points)
	node.add_theme_color_override("font_color", color)
	if bold:
		var face := FontVariation.new()
		face.base_font = FONT
		face.variation_embolden = 0.65
		node.add_theme_font_override("font", face)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

static func button(parent: Control, value: String) -> Button:
	var node := Button.new()
	node.text = value
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(node)
	return node

static func game_actions(parent: Control) -> Dictionary:
	var actions := row(parent, 8)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var menu := button(actions, "Menu")
	menu.name = "MenuButton"
	menu.tooltip_text = "Otvoriť menu (Esc)"
	menu.custom_minimum_size = Vector2(76, 44)
	var help := button(actions, "?")
	help.name = "HelpButton"
	help.tooltip_text = "Pomoc"
	help.add_theme_font_size_override("font_size", 20)
	var collection := button(actions, "")
	collection.name = "CollectionButton"
	collection.tooltip_text = "Kolekcia"
	collection.draw.connect(func(): _draw_book(collection))
	for control in [menu, help, collection]:
		control.custom_minimum_size.y = 44
		var radius := 22
		control.add_theme_stylebox_override("normal", box(PANEL, Color.TRANSPARENT, radius, 6, 0))
		control.add_theme_stylebox_override("hover", box(CARD, EDGE, radius, 6))
		control.add_theme_stylebox_override("pressed", box(ACTIVE, ACCENT, radius, 6))
		control.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, MINT, radius, 0, 2))
	help.custom_minimum_size.x = 44
	collection.custom_minimum_size.x = 44
	return {"row": actions, "menu": menu, "help": help, "collection": collection}

static func _draw_book(control: Button) -> void:
	var center := control.size / 2.0
	var outline := PackedVector2Array([
		Vector2(0, -6), Vector2(-4, -8), Vector2(-11, -8), Vector2(-11, 6),
		Vector2(-5, 6), Vector2(0, 8), Vector2(5, 6), Vector2(11, 6),
		Vector2(11, -8), Vector2(4, -8), Vector2(0, -6),
	])
	for index in outline.size():
		outline[index] += center
	var color := MUTED if control.disabled else TEXT
	control.draw_polyline(outline, color, 1.8, true)
	control.draw_line(center + Vector2(0, -6), center + Vector2(0, 8), color, 1.8, true)

static func primary(node: Button) -> void:
	node.add_theme_stylebox_override("normal", box(Color("#1c6267"), TEAL, 13, 9, 2))
	node.add_theme_stylebox_override("hover", box(Color("#287b7d"), MINT, 13, 9, 2))
	node.add_theme_stylebox_override("pressed", box(Color("#164b50"), TEAL, 13, 9, 2))
	node.add_theme_color_override("font_color", TEXT)
	node.add_theme_color_override("font_hover_color", Color.WHITE)

static func confirmation(parent: Node, heading: String, message: String, accept_label: String) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	style_menu_dialog(dialog)
	dialog.title = heading
	dialog.dialog_text = message
	dialog.ok_button_text = accept_label
	dialog.cancel_button_text = "Zrušiť"
	parent.add_child(dialog)
	return dialog

static func style_menu_dialog(dialog: AcceptDialog) -> void:
	dialog.exclusive = true
	dialog.unresizable = true
	var frame := box(PANEL, EDGE, 12, 0)
	frame.expand_margin_top = 35.0
	frame.expand_margin_left = 1.0
	frame.expand_margin_right = 1.0
	frame.expand_margin_bottom = 1.0
	dialog.add_theme_stylebox_override("embedded_border", frame)
	dialog.add_theme_stylebox_override("embedded_unfocused_border", frame)
	dialog.add_theme_stylebox_override("panel", box(PANEL, EDGE, 0, 14, 0))
	dialog.add_theme_constant_override("buttons_min_height", 36)

static func exit_confirmation(parent: Node, message := "") -> ConfirmationDialog:
	if OS.has_feature("web"):
		message += ("\n" if not message.is_empty() else "") + "Hru znova spustíš obnovením stránky."
	var dialog := confirmation(parent, "Ukončiť hru?", message, "Ukončiť hru")
	dialog.confirmed.connect(func(): parent.get_tree().quit())
	return dialog

static func popup_confirmation(dialog: ConfirmationDialog) -> void:
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()

static func draw_icon_lock(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_circle(center, radius, Color(0.02, 0.05, 0.09, 0.76), true, -1.0, true)
	var lock_color := Color("e1e9f4")
	canvas.draw_arc(center + Vector2(0, -2), 5, PI, TAU, 16, lock_color, 2, true)
	canvas.draw_rect(Rect2(center + Vector2(-7, -2), Vector2(14, 11)), lock_color)

static func column(parent: Control, gap: int) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	parent.add_child(node)
	return node

static func row(parent: Control, gap: int) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	parent.add_child(node)
	return node

static func panel(parent: Control, fill := PANEL, padding := 16, radius := 22) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", box(fill, EDGE, radius, padding, 2))
	parent.add_child(node)
	return node

static func page(parent: Control) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 26)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(margin)
	return column(margin, 18)

static func scroll_column(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var content := column(scroll, 7)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return content

static func tint(symbol: String) -> Color:
	match symbol:
		"H", "H₂": return Color("#e0e3e5")
		"O", "O₂": return Color("#ff7474")
		"C": return Color("#bac3cd")
		"Mg", "MgO": return Color("#a6dfb0")
		"S": return Color("#f0db83")
		"Fe": return Color("#e6a680")
	return MINT

static func pigment(symbol: String) -> Color:
	match symbol:
		"H", "H₂": return Color("#56636d")
		"O", "O₂": return Color("#542f39")
		"C": return Color("#303c47")
		"Mg", "MgO": return Color("#27423a")
		"S": return Color("#484027")
		"Fe": return Color("#483432")
	return ACTIVE

static func badge(parent: Control, symbol: String, diameter: int) -> Label:
	var node := label(parent, symbol, maxi(12, int(diameter * 0.39 / maxf(1, symbol.length() / 2.3))), tint(symbol), true)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	node.custom_minimum_size = Vector2(diameter, diameter)
	node.add_theme_stylebox_override("normal", box(pigment(symbol), tint(symbol).darkened(0.2), diameter / 2, 0))
	return node
