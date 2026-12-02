extends AcceptDialog
signal module_changed

const UI = preload("res://scripts/workspace_ui.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")
const AbilityIcon = preload("res://scripts/ability_icon.gd")

var inventory: RefCounted
var research: RefCounted
var module_icon: AbilityIcon
var module_text: Label
var module_details: Label
var remove_button: Button
var cards: VBoxContainer

func _ready() -> void:
	title = "Garáž robota"
	exclusive = true
	ok_button_text = "Späť do hry"
	add_theme_stylebox_override("panel", UI.box(UI.BG, UI.EDGE, 18, 14, 2))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	add_child(body)
	var slot := UI.panel(body, UI.CANVAS, 12, 14)
	slot.set_drag_forwarding(Callable(), _can_drop_module, _drop_module)
	var active := UI.row(slot, 12)
	active.mouse_filter = Control.MOUSE_FILTER_IGNORE
	module_icon = AbilityIcon.new()
	module_icon.custom_minimum_size = Vector2(54, 54)
	module_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	active.add_child(module_icon)
	var info := UI.column(active, 4)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	module_text = UI.label(info, "", 17, UI.TEXT, true)
	module_details = UI.label(info, "", 13, UI.MUTED)
	remove_button = UI.button(active, "Odobrať")
	remove_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove_button.pressed.connect(_remove_module)
	UI.label(body, "Objav molekulu v kolekcii a odomkneš jej schopnosť.", 14, UI.MUTED)
	cards = UI.scroll_column(body)
	cards.get_parent().custom_minimum_size = Vector2(610, 340)

func show_for(stock: RefCounted, progress: RefCounted) -> void:
	inventory = stock
	research = progress
	_refresh()
	popup_centered(Vector2i(700, 535))

func _refresh() -> void:
	var id: String = inventory.robot_module
	var current: Dictionary = Abilities.MODULES.get(id, {})
	module_icon.update_display(id)
	module_text.text = current.get("name", "Prázdny slot")
	module_details.text = "Vyber schopnosť robota." if current.is_empty() else "Obnova %.1f s  ·  Medzerník" % Abilities.cooldown_for(current)
	remove_button.disabled = id.is_empty()
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	for item in research.catalog.substances:
		if Abilities.MODULES.has(item.id):
			_add_card(item, id)

func _add_card(item: Dictionary, equipped: String) -> void:
	var ability: Dictionary = Abilities.MODULES[item.id]
	var unlocked: bool = research.researched.has(item.id)
	var is_equipped: bool = item.id == equipped
	var button := UI.button(cards, "")
	button.name = item.id
	button.disabled = not unlocked or is_equipped
	button.custom_minimum_size.y = 68
	button.tooltip_text = ability.description if unlocked else "Odomkneš objavením %s v kolekcii." % item.display_formula
	if is_equipped:
		button.add_theme_stylebox_override("disabled", UI.box(UI.ACTIVE, UI.TEAL, 11, 9, 2))
	button.pressed.connect(_equip_module.bind(item.id))
	if unlocked and not is_equipped:
		button.set_drag_forwarding(_drag_ability.bind(item.id, button), Callable(), Callable())
	var row := UI.row(button, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.offset_right = -8
	row.offset_bottom = -8
	var icon := AbilityIcon.new()
	icon.custom_minimum_size = Vector2(46, 46)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.update_display(item.id, 0.0, 1.0, not unlocked)
	row.add_child(icon)
	var info := UI.column(row, 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.label(info, "%s  ·  %s" % [ability.name, item.display_formula], 15, UI.TEXT if unlocked else UI.MUTED, true)
	var description := UI.label(info, ability.description if unlocked else "Objav v kolekcii: " + str(item.name), 12, UI.MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var state := UI.label(row, "Nasadená" if is_equipped else "Nasadiť" if unlocked else "Zamknutá", 12, UI.MINT if unlocked else UI.MUTED)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _drag_ability(_position: Vector2, id: String, button: Button) -> Variant:
	var preview := AbilityIcon.new()
	preview.size = Vector2(52, 52)
	preview.update_display(id)
	button.set_drag_preview(preview)
	return {"garage": self, "id": id}

func _can_drop_module(_position: Vector2, data: Variant) -> bool:
	return (
		data is Dictionary and data.get("garage") == self
		and Abilities.MODULES.has(data.get("id", ""))
		and research.researched.has(data.id) and data.id != inventory.robot_module
	)

func _drop_module(position: Vector2, data: Variant) -> void:
	if _can_drop_module(position, data):
		_equip_module(data.id)

func _equip_module(id: String) -> void:
	if inventory.equip_robot_module(id, research.researched):
		_refresh()
		module_changed.emit()

func _remove_module() -> void:
	if inventory.unequip_robot_module():
		_refresh()
		module_changed.emit()
