extends "res://scripts/flask_drop_target.gd"
## One entry per solid. The inventory sample is the only source of portion counts.

signal portion_removed(id: String, all: bool)

const UI = preload("res://scripts/workspace_ui.gd")
const AMBER := Color("ffce88")
const COLORS := {
	"Fe": Color("a6b0bd"), "S": Color("ffdb49"), "Mg": Color("dae4ef"),
	"solid_carbon": Color("354251"), "iron_sulfide": Color("222c32"),
	"rust": Color("ce7549"), "magnesium_oxide": Color("fffdf5"),
	"magnesium_hydroxide": Color("d3f0fa"),
}

var experiment: RefCounted
var rows := {}
var contents := Control.new()
var picker := MenuButton.new()
var scroll: ScrollContainer
var list: VBoxContainer
var empty: Label
var solids := {}
var dragging := false

func _ready() -> void:
	add_child(contents)
	contents.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	contents.mouse_filter = MOUSE_FILTER_IGNORE
	var header := UI.row(contents, 4)
	header.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	header.offset_left = 10
	header.offset_right = -8
	header.offset_top = 6
	header.mouse_filter = MOUSE_FILTER_IGNORE
	var title := UI.label(header, "Miska na zmes", 15, AMBER, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(picker)
	picker.text = "+ Pridať"
	picker.flat = false
	picker.add_theme_font_size_override("font_size", 14)
	picker.custom_minimum_size = Vector2(76, 30)
	picker.add_theme_stylebox_override("normal", UI.box(UI.CARD, UI.EDGE, 8, 4))
	var popup := picker.get_popup()
	popup.add_theme_stylebox_override("panel", UI.box(UI.CARD, UI.EDGE, 10, 8))
	popup.add_theme_stylebox_override("hover", UI.box(UI.ACTIVE, UI.ACCENT, 6, 2))
	popup.add_theme_color_override("font_color", UI.TEXT)
	popup.add_theme_color_override("font_hover_color", UI.MINT)
	popup.add_theme_constant_override("v_separation", 9)
	popup.index_pressed.connect(_pick)
	list = UI.scroll_column(contents)
	list.add_theme_constant_override("separation", 6)
	scroll = list.get_parent()
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	scroll.offset_top = 104
	scroll.offset_bottom = -7
	scroll.offset_left = 7
	scroll.offset_right = -7
	scroll.follow_focus = true
	empty = UI.label(contents, "", 14, UI.MUTED)
	empty.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	empty.offset_top = 95
	empty.offset_left = 10
	empty.offset_right = -10
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for id in experiment.phases:
		if experiment.phases[id] == "solid":
			accepted_substances.append(id)
			_make_row(id)
	resized.connect(queue_redraw)

func _pick(index: int) -> void:
	var id: String = picker.get_popup().get_item_metadata(index)
	if can_load.call(id) and inventory.stock.get(id, 0) > 0:
		portion_dropped.emit(id)

func _step_button(parent: Control, symbol: String, hint: String) -> Button:
	var button := UI.button(parent, symbol)
	button.custom_minimum_size = Vector2(29, 35)
	button.tooltip_text = hint
	button.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "disabled", "hover", "pressed"]:
		var fill := UI.CARD if state in ["normal", "disabled"] else UI.ACTIVE
		button.add_theme_stylebox_override(state, UI.box(fill, UI.EDGE, 7, 0))
	return button

func _make_row(id: String) -> void:
	var row := UI.row(list, 3)
	var color: Color = COLORS.get(id, UI.TEXT)
	if color.get_luminance() < 0.45:
		color = color.lightened(0.55)
	var formula := UI.label(row, experiment.formulas[id], 14, color, true)
	formula.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	formula.size_flags_horizontal = SIZE_EXPAND_FILL
	var minus := _step_button(row, "−", "Vrátiť jednu porciu")
	var count := UI.label(row, "", 14)
	count.custom_minimum_size.x = 32
	count.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var plus := _step_button(row, "+", "Pridať jednu porciu")
	var remove := _step_button(row, "×", "Vrátiť všetky porcie tejto látky")
	minus.pressed.connect(portion_removed.emit.bind(id, false))
	plus.pressed.connect(portion_dropped.emit.bind(id))
	remove.pressed.connect(portion_removed.emit.bind(id, true))
	rows[id] = {"row": row, "minus": minus, "count": count, "plus": plus, "remove": remove}

func refresh(data: Dictionary) -> void:
	var busy: bool = experiment.is_running() or not inventory.outlets.is_empty()
	var popup := picker.get_popup()
	popup.clear()
	for id in accepted_substances:
		var entry: Dictionary = rows[id]
		entry.row.visible = inventory.sample.has(id)
		var stock: int = inventory.stock[id]
		if stock > 0:
			popup.add_item("%s   × %d" % [experiment.formulas[id], stock])
			popup.set_item_metadata(popup.item_count - 1, id)
		if entry.row.visible:
			var n: int = inventory.sample[id]
			entry.count.text = str(n)
			entry.row.tooltip_text = "%s × %d" % [experiment.formulas[id], n]
			entry.count.add_theme_color_override("font_color", AMBER if data.excess.has(id) else UI.TEXT)
			entry.plus.disabled = busy or stock == 0
			entry.minus.disabled = busy
			entry.remove.disabled = busy
	picker.disabled = busy or popup.item_count == 0
	var previous := solids
	solids = {}
	for id in inventory.sample:
		if id in accepted_substances:
			solids[id] = inventory.sample[id]
			if not previous.has(id):
				list.move_child(rows[id].row, -1)
				var bar := scroll.get_v_scroll_bar()
				if not bar.changed.is_connected(_show_last_row):
					bar.changed.connect(_show_last_row, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	scroll.visible = not solids.is_empty()
	empty.visible = solids.is_empty()
	empty.text = "Prázdna miska" if busy else "Potiahni sem tuhé látky alebo klikni na ich karty."
	queue_redraw()

func _show_last_row() -> void:
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and is_visible_in_tree() and inventory != null:
		var data: Variant = get_viewport().gui_get_drag_data()
		dragging = data is Dictionary and data.get("inventory") == inventory and data.get("id") in accepted_substances and can_load.call(data.id)
		# While dragging, the whole dish (including its list) is a single drop area.
		contents.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
		queue_redraw()
	elif what == NOTIFICATION_DRAG_END:
		contents.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
		dragging = false
		queue_redraw()

func _draw() -> void:
	var edge := UI.MINT if highlighted else (AMBER if dragging or not solids.is_empty() else UI.EDGE)
	draw_style_box(UI.box(UI.ACTIVE if highlighted else UI.PANEL, edge, 16, 0, 2 if dragging else 1), Rect2(Vector2.ZERO, size))
	var center := Vector2(size.x * 0.5, 58)
	var radius := minf(75, size.x * 0.38)
	draw_set_transform(center, 0, Vector2(radius / 75, 1))
	draw_style_box(UI.box(Color("7994a3"), Color("a7bfcb"), 5, 0), Rect2(-31, 31, 62, 9))
	var bowl := PackedVector2Array()
	for i in 41:
		var a := PI * i / 40.0
		bowl.append(Vector2(75 * cos(a), 35 * sin(a)))
	draw_colored_polygon(bowl, Color("9db6c3"))
	draw_polyline(bowl, Color("cee1eb"), 1.6, true)
	draw_polyline(PackedVector2Array([Vector2(-61, 11), Vector2(-51, 20), Vector2(-39, 25)]), Color("e6f4f6"), 3, true)
	draw_set_transform(center, 0, Vector2(radius / 75, 0.19))
	draw_circle(Vector2.ZERO, 75, Color("d5e8ee"), true, -1, true)
	draw_circle(Vector2.ZERO, 68, Color("526f7e"), true, -1, true)
	draw_set_transform(center, 0, Vector2(radius / 75, 1))
	if not solids.is_empty():
		_draw_mixture()
	draw_set_transform(Vector2.ZERO)

func _draw_mixture() -> void:
	# Bounded, stable grain positions even when a player has a large stock.
	var total := 0
	for n in solids.values():
		total += int(n)
	var seed_index := 0
	for id in solids:
		var share := float(solids[id]) / total
		var amount := maxi(5, roundi(share * minf(120, 35 + total * 14)))
		var tint: Color = COLORS.get(id, UI.TEXT)
		for j in amount:
			seed_index += 1
			var a := seed_index * 2.4
			var r := sqrt(fmod(seed_index * 0.41421356, 1.0))
			var point := Vector2(59 * cos(a) * r, 9 * sin(a) * r - minf(total * 1.7, 9) * (1 - r))
			var color := tint.darkened(0.055 * (seed_index % 5))
			if id == "Fe" or id == "Mg":
				var d := Vector2.from_angle(a * 2.3) * (4.0 if id == "Mg" else 2.5)
				draw_line(point - d, point + d, color, 3.2 if id == "Mg" else 2, true)
			else:
				draw_circle(point, 3.5 if id == "solid_carbon" else 2.1, color, true, -1, true)
