extends Control

signal open_requested
signal skip_boss_requested
signal stock_requested(item: Dictionary, amount: int)

const UI = preload("res://scripts/workspace_ui.gd")

var inventory: RefCounted
var research: RefCounted
var picker: OptionButton
var quantity: SpinBox
var skip_boss_button: Button
var add_button: Button
var stock_info: Label
var feedback: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UI.theme()
	hide()

	var dim := ColorRect.new()
	dim.color = Color("#060e18bd")
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UI.panel(center, UI.PANEL, 22, 18)
	panel.custom_minimum_size.x = 416
	var body := UI.column(panel, 12)
	UI.label(body, "Vývojárske menu", 24, UI.TEXT, true)
	skip_boss_button = UI.button(body, "Preskočiť bossa")
	skip_boss_button.pressed.connect(skip_boss_requested.emit)

	UI.label(body, "Zásoba laboratória", 16, UI.MINT, true)
	picker = OptionButton.new()
	picker.fit_to_longest_item = false
	body.add_child(picker)
	var catalog := AlphaCatalog.load_data()
	var items := AlphaCatalog.stock_items(catalog)
	for atoms_only in [true, false]:
		picker.add_separator("Prvky" if atoms_only else "Látky")
		for item in items:
			var is_element: bool = item.get("is_atom", false) or item.id == "solid_carbon"
			if is_element != atoms_only:
				continue
			picker.add_item("%s · %s" % [item.display_formula, item.name])
			picker.set_item_metadata(picker.item_count - 1, item)
			if item.id == "H":
				picker.select(picker.item_count - 1)
	picker.item_selected.connect(func(_index: int):
		feedback.text = ""
		refresh()
	)
	var actions := UI.row(body, 8)
	quantity = SpinBox.new()
	quantity.min_value = 1
	quantity.max_value = 999
	quantity.value = 1
	quantity.custom_minimum_size.x = 100
	actions.add_child(quantity)
	add_button = UI.button(actions, "Pridať do zásoby")
	add_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.primary(add_button)
	add_button.pressed.connect(func():
		quantity.apply()
		stock_requested.emit(picker.get_item_metadata(picker.selected), int(quantity.value))
	)
	stock_info = UI.label(body, "", 13, UI.MUTED)
	feedback = UI.label(body, "", 13, UI.MINT)
	var close_button := UI.button(body, "Zavrieť")
	close_button.pressed.connect(close)

func open(stock: RefCounted, progress: RefCounted) -> void:
	inventory = stock
	research = progress
	refresh()
	get_tree().paused = true
	show()
	picker.grab_focus()

func close() -> void:
	hide()
	get_tree().paused = false

func refresh(message := "") -> void:
	var item: Dictionary = picker.get_item_metadata(picker.selected)
	var note := ""
	if "C" in item.atoms and "C" not in research.available_elements:
		note = " · Odomkne uhlík"
	elif not inventory.shop_unlocked() and item.atoms.any(func(symbol): return inventory.shop_offers.has(symbol)):
		note = " · Odomkne obchod"
	stock_info.text = "V zásobe: %d%s" % [inventory.stock[item.id], note]
	feedback.text = message
	skip_boss_button.disabled = research.boss_wreck.is_finite()
	skip_boss_button.text = "Boss preskočený alebo porazený" if skip_boss_button.disabled else "Preskočiť bossa"

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var shortcut: bool = event.physical_keycode == KEY_F10 and event.ctrl_pressed and event.shift_pressed
	if visible and (shortcut or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()
	elif shortcut:
		get_viewport().set_input_as_handled()
		open_requested.emit()
