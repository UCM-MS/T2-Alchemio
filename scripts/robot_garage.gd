extends Control

signal return_requested
signal new_collection_requested
signal module_changed

const UI = preload("res://scripts/workspace_ui.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")
const AbilityIcon = preload("res://scripts/ability_icon.gd")
const Collector = preload("res://scripts/collector.gd")
const CARD_SIZE := Vector2(94, 98)
const CARD_GAP := 8

var inventory: RefCounted
var research: RefCounted
var back_button: Button
var next_button: Button
var slot: PanelContainer
var slot_icon: AbilityIcon
var slot_label: Label
var remove_button: Button
var robot_view: Control
var robot: Collector
var detail_name: Label
var detail_description: Label
var detail_hint: Label
var cards: HBoxContainer
var card_window: Control
var previous_cards: Button
var next_cards: Button
var card_page := 0
var page_count := 1
var tiles := {}
var inspected_id := ""

func _ready() -> void:
	theme = UI.theme()
	var background := ColorRect.new()
	background.color = UI.BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var page := UI.page(self)
	var margins := page.get_parent() as MarginContainer
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", 56)
	margins.add_theme_constant_override("margin_right", 56)
	var header := UI.row(page, 16)
	back_button = UI.button(header, "← Laboratórium")
	back_button.custom_minimum_size = Vector2(158, 44)
	back_button.pressed.connect(return_requested.emit)
	var title := UI.label(header, "Garáž robota", 26, UI.TEXT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var bench := UI.panel(page, UI.CANVAS, 24, 24)
	bench.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bench.add_theme_stylebox_override("panel", UI.box(UI.CANVAS, Color.TRANSPARENT, 24, 24, 0))
	var work := UI.row(bench, 20)
	_build_slot(work)
	robot_view = Control.new()
	robot_view.custom_minimum_size = Vector2(180, 230)
	robot_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	robot_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	robot_view.draw.connect(_draw_blueprint)
	work.add_child(robot_view)
	robot = Collector.new()
	robot_view.add_child(robot)
	robot.bag.hide()
	robot_view.resized.connect(_layout_robot)

	var details := UI.column(work, 12)
	details.custom_minimum_size.x = 280
	details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	detail_name = UI.label(details, "", 25, UI.TEXT, true)
	detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_description = UI.label(details, "", 16, UI.TEXT)
	detail_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_hint = UI.label(details, "", 14, UI.MINT)
	detail_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var shelf := UI.column(page, 8)
	var shelf_header := UI.row(shelf, 12)
	UI.label(shelf_header, "Schopnosti", 16, UI.TEXT, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(shelf_header, "Potiahni odomknutú schopnosť do slotu.", 14, UI.MUTED)
	var navigation := UI.row(shelf, CARD_GAP)
	previous_cards = UI.button(navigation, "←")
	previous_cards.tooltip_text = "Predchádzajúce karty"
	card_window = Control.new()
	card_window.clip_contents = true
	card_window.custom_minimum_size = CARD_SIZE
	card_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_child(card_window)
	cards = UI.row(card_window, CARD_GAP)
	cards.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	next_cards = UI.button(navigation, "→")
	next_cards.tooltip_text = "Ďalšie karty"
	for arrow in [previous_cards, next_cards]:
		arrow.custom_minimum_size = Vector2(38, 42)
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	previous_cards.pressed.connect(_turn_cards.bind(-1))
	next_cards.pressed.connect(_turn_cards.bind(1))
	card_window.resized.connect(_layout_cards)
	next_button = UI.button(page, "Nový zber  →")
	next_button.custom_minimum_size = Vector2(170, 44)
	next_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	next_button.pressed.connect(new_collection_requested.emit)
	UI.primary(next_button)

func _build_slot(parent: Control) -> void:
	var mount := UI.column(parent, 10)
	mount.custom_minimum_size.x = 174
	mount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var caption := UI.label(mount, "Slot schopnosti", 16, UI.MINT, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot = UI.panel(mount, UI.BG, 12, 18)
	slot.name = "AbilitySlot"
	slot.custom_minimum_size.y = 148
	slot.set_drag_forwarding(Callable(), _can_drop_module, _drop_module)
	var contents := UI.column(slot, 8)
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.alignment = BoxContainer.ALIGNMENT_CENTER
	slot_icon = AbilityIcon.new()
	slot_icon.custom_minimum_size = Vector2(74, 74)
	slot_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	contents.add_child(slot_icon)
	slot_label = UI.label(contents, "", 14, UI.TEXT, true)
	slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	remove_button = UI.button(mount, "Odobrať")
	remove_button.pressed.connect(_remove_module)

func show_for(stock: RefCounted, progress: RefCounted, back_text: String, can_start_collection: bool) -> void:
	inventory = stock
	research = progress
	back_button.text = back_text
	next_button.visible = can_start_collection
	if tiles.is_empty():
		for item in research.catalog.substances:
			if Abilities.MODULES.has(item.id):
				_add_card(item)
	_show_details(inventory.robot_module)
	_refresh()
	show()
	_layout_cards()
	_layout_robot()
	back_button.grab_focus()

func _add_card(item: Dictionary) -> void:
	var id: String = item.id
	var button := UI.button(cards, "")
	button.name = id
	button.custom_minimum_size = CARD_SIZE
	button.pressed.connect(_show_details.bind(id))
	button.mouse_entered.connect(_show_details.bind(id))
	button.focus_entered.connect(_show_details.bind(id))
	button.set_drag_forwarding(_drag_ability.bind(id, button), Callable(), Callable())
	var contents := UI.column(button, 4)
	contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.alignment = BoxContainer.ALIGNMENT_CENTER
	var icon := AbilityIcon.new()
	icon.custom_minimum_size = Vector2(54, 54)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	contents.add_child(icon)
	var formula := UI.label(contents, item.display_formula, 13, UI.MUTED, true)
	formula.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tiles[id] = {"button": button, "icon": icon, "formula": item.display_formula}

func _turn_cards(step: int) -> void:
	card_page = posmod(card_page + step, page_count)
	_layout_cards()

func _layout_cards() -> void:
	var per_page := maxi(1, floori((card_window.size.x + CARD_GAP) / (CARD_SIZE.x + CARD_GAP)))
	page_count = maxi(1, ceili(float(cards.get_child_count()) / per_page))
	card_page = mini(card_page, page_count - 1)
	var first := card_page * per_page
	for index in cards.get_child_count():
		cards.get_child(index).visible = index >= first and index < first + per_page
	previous_cards.disabled = page_count == 1
	next_cards.disabled = page_count == 1

func _refresh() -> void:
	var id: String = inventory.robot_module
	var ability: Dictionary = Abilities.MODULES.get(id, {})
	slot_icon.update_display(id)
	slot_label.text = ability.get("name", "Prázdny slot")
	remove_button.disabled = id.is_empty()
	robot.set_ability_equipment(ability.get("mode", ""))
	_update_slot_outline()
	for module_id in tiles:
		var tile: Dictionary = tiles[module_id]
		var unlocked: bool = research.researched.has(module_id)
		var equipped: bool = id == module_id
		var button: Button = tile.button
		tile.icon.update_display(module_id, 0.0, 1.0, not unlocked)
		button.tooltip_text = Abilities.MODULES[module_id].name
		button.mouse_default_cursor_shape = Control.CURSOR_DRAG if unlocked and not equipped else Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal", UI.box(UI.ACTIVE if equipped else UI.PANEL, UI.TEAL if equipped else UI.EDGE, 16, 8, 2 if equipped else 1))

func _show_details(id: String) -> void:
	inspected_id = id
	var ability: Dictionary = Abilities.MODULES.get(id, {})
	detail_name.text = ability.get("name", "Vyber schopnosť")
	detail_description.text = ability.get("description", "Schopnosť odomkneš objavením príslušnej molekuly.")
	detail_hint.visible = not ability.is_empty()
	if ability.is_empty():
		return
	if research.researched.has(id):
		detail_hint.text = "Obnova %.1f s  ·  Medzerník" % Abilities.cooldown_for(ability)
	else:
		detail_hint.text = "Odomkneš objavením %s." % tiles[id].formula

func _layout_robot() -> void:
	var radius := _blueprint_radius()
	robot.position = robot_view.size * 0.5
	robot.drawing_scale = maxf(radius / 37.0, 0.1)
	robot.queue_redraw()
	robot_view.queue_redraw()

func _blueprint_radius() -> float:
	return minf(robot_view.size.x, robot_view.size.y) * 0.39

func _draw_blueprint() -> void:
	var center := robot_view.size * 0.5
	var radius := _blueprint_radius()
	var tint := Color(UI.TEAL, 0.27)
	robot_view.draw_circle(center, radius, Color(UI.TEAL, 0.055), true, -1.0, true)
	robot_view.draw_arc(center, radius, 0, TAU, 96, tint, 1.5, true)
	robot_view.draw_arc(center, radius * 0.82, 0, TAU, 96, Color(UI.TEAL, 0.15), 1.0, true)
	var left := center - Vector2(radius, 0)
	robot_view.draw_line(Vector2(-20, center.y), left, tint, 1.5, true)
	robot_view.draw_circle(left, 3.5, UI.TEAL, true, -1.0, true)
	for direction in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		var tick_end: Vector2 = center + direction * radius
		robot_view.draw_line(tick_end, tick_end + direction * 11.0, tint, 1.5, true)

func _drag_ability(_position: Vector2, id: String, button: Button) -> Variant:
	var data := {"garage": self, "id": id}
	if not _can_drop_module(Vector2.ZERO, data):
		return null
	var preview := AbilityIcon.new()
	preview.size = Vector2(52, 52)
	preview.update_display(id)
	button.set_drag_preview(preview)
	return data

func _can_drop_module(_position: Vector2, data: Variant) -> bool:
	return (
		visible and data is Dictionary and data.get("garage") == self
		and Abilities.MODULES.has(data.get("id", ""))
		and research.researched.has(data.id) and data.id != inventory.robot_module
	)

func _drop_module(position: Vector2, data: Variant) -> void:
	if _can_drop_module(position, data) and inventory.equip_robot_module(data.id, research.researched):
		_show_details(data.id)
		_refresh()
		module_changed.emit()

func _remove_module() -> void:
	if inventory.unequip_robot_module():
		_show_details(inspected_id)
		_refresh()
		module_changed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN or what == NOTIFICATION_DRAG_END:
		if visible and is_instance_valid(slot):
			_update_slot_outline(what == NOTIFICATION_DRAG_BEGIN and _can_drop_module(Vector2.ZERO, get_viewport().gui_get_drag_data()))

func _update_slot_outline(targeted := false) -> void:
	var border := UI.MINT if targeted else (UI.EDGE if inventory.robot_module.is_empty() else UI.TEAL)
	slot.add_theme_stylebox_override("panel", UI.box(UI.BG, border, 18, 12, 3 if targeted else 2))

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return_requested.emit()
