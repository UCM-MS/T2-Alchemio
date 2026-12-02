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
const NAV := Color("#111f2c")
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

static func menu_button(parent: Control) -> Button:
	var node := button(parent, "Menu")
	node.name = "MenuButton"
	node.tooltip_text = "Otvoriť menu (Esc)"
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return node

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

static func stock_card_style() -> StyleBoxFlat:
	var style := box(Color("#214354"), Color("#3d6575"), 15, 11, 2)
	style.shadow_color = Color(0.01, 0.04, 0.07, 0.78)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 3)
	return style

static func divider(parent: Control) -> void:
	var rule := ColorRect.new()
	rule.color = EDGE
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)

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
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 26)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(margin)
	return column(margin, 18)

static func nav(parent: Control, active: String, show_menu := false) -> Dictionary:
	var bar := panel(parent, NAV, 12, 0)
	bar.custom_minimum_size.y = 70
	var style := box(NAV, EDGE, 0, 12, 0)
	style.border_width_bottom = 2
	bar.add_theme_stylebox_override("panel", style)
	var strip := row(bar, 16)
	var brand := label(strip, "ALCHEMIO", 24, TEXT, true)
	var tabs := {}
	if show_menu:
		var actions := row(strip, 8)
		tabs["Menu"] = menu_button(actions)
		tabs["Pomoc"] = button(actions, "Pomoc")
		tabs["Pomoc"].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var space := Control.new()
		space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		space.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(space)
	else:
		brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for title in ["Hracia plocha", "Skladanie", "Laboratórium", "Kolekcia"]:
		var tab := button(strip, title.to_upper())
		tab.add_theme_font_size_override("font_size", 15)
		tab.custom_minimum_size.y = 44
		tab.flat = true
		tab.disabled = true
		if title == active:
			tab.flat = false
			tab.add_theme_stylebox_override("disabled", box(Color("#205b60"), TEAL, 15, 9, 2))
			tab.add_theme_color_override("font_disabled_color", TEXT)
		tabs[title] = tab
	return tabs

static func heading(parent: Control, kicker: String, title: String) -> Label:
	var stack := column(parent, 2)
	label(stack, kicker, 14, TEAL)
	return label(stack, title, 36, TEXT, true)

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
	return MINT

static func pigment(symbol: String) -> Color:
	match symbol:
		"H", "H₂": return Color("#56636d")
		"O", "O₂": return Color("#542f39")
		"C": return Color("#303c47")
		"Mg", "MgO": return Color("#27423a")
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
