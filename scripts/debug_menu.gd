extends Control

signal open_requested
signal skip_boss_requested
signal stock_requested(item: Dictionary, amount: int)

const UI = preload("res://scripts/workspace_ui.gd")
const Experiment = preload("res://scripts/lab_experiment.gd")

var inventory: RefCounted
var research: RefCounted
var picker: OptionButton
var quantity: SpinBox
var skip_boss_button: Button
var add_button: Button
var stock_info: Label
var feedback: Label
var tools_tab: Button
var reactions_tab: Button
var tools_page: VBoxContainer
var reactions_page: ScrollContainer
var reaction_columns: GridContainer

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
	var layout := UI.column(panel, 12)
	UI.label(layout, "Vývojárske menu", 24, UI.TEXT, true)
	var tabs := UI.row(layout, 8)
	var group := ButtonGroup.new()
	tools_tab = UI.button(tabs, "Nástroje")
	reactions_tab = UI.button(tabs, "Reakcie")
	for tab in [tools_tab, reactions_tab]:
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools_tab.button_pressed = true
	tools_tab.pressed.connect(_switch_tab.bind(false))
	reactions_tab.pressed.connect(_switch_tab.bind(true))
	tools_page = UI.column(layout, 12)
	var lab := Experiment.new()
	_build_tools(tools_page, lab.catalog)
	_build_reactions(layout, lab)
	var close_button := UI.button(layout, "Zavrieť")
	close_button.pressed.connect(close)
	resized.connect(_resize_reactions)
	_resize_reactions()

func _build_tools(body: VBoxContainer, catalog: Dictionary) -> void:
	skip_boss_button = UI.button(body, "Preskočiť bossa")
	skip_boss_button.pressed.connect(skip_boss_requested.emit)

	UI.label(body, "Zásoba laboratória", 16, UI.MINT, true)
	picker = OptionButton.new()
	picker.fit_to_longest_item = false
	body.add_child(picker)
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

func _switch_tab(show_reactions: bool) -> void:
	tools_page.visible = not show_reactions
	reactions_page.visible = show_reactions

func _resize_reactions() -> void:
	reaction_columns.columns = 2 if size.x >= 870 else 1
	reactions_page.custom_minimum_size = Vector2(
		800 if reaction_columns.columns == 2 else 390, clampf(size.y - 215, 160, 482))

func _build_reactions(parent: Control, lab: Experiment) -> void:
	reactions_page = ScrollContainer.new()
	reactions_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	reactions_page.hide()
	parent.add_child(reactions_page)
	reaction_columns = GridContainer.new()
	reaction_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reaction_columns.add_theme_constant_override("h_separation", 14)
	reaction_columns.add_theme_constant_override("v_separation", 12)
	reactions_page.add_child(reaction_columns)
	var combustion := UI.column(reaction_columns, 12)
	var other := UI.column(reaction_columns, 12)
	combustion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	other.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# This isolated model lists all recipes, including those still locked in the campaign.
	lab.available_elements.append("C")
	for instrument_id in lab.catalog.instruments:
		var instrument: Dictionary = lab.catalog.instruments[instrument_id]
		if instrument.actions.is_empty():
			continue
		var column := combustion if instrument.station == "combustion" else other
		var group := UI.column(UI.panel(column, UI.CARD, 13, 14), 6)
		var header := UI.row(group, 8)
		var title := UI.label(header, instrument.name, 16, UI.MINT, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if instrument.actions.size() == 1:
			UI.label(header, lab.catalog.actions[instrument.actions[0]].name, 13, UI.MUTED)
		var shown := {}
		for id in lab.catalog.experiments:
			var recipe: Dictionary = lab.catalog.experiments[id]
			if recipe.apparatus != instrument_id or recipe.products.is_empty():
				continue
			var formula: String = recipe.get("equation", lab.quantities(recipe.reactants) + " → " + lab.quantities(recipe.products))
			var note := ""
			match id:
				"iron_rusting":
					formula = "4 Fe + 3 O₂ + 2n H₂O → 2 Fe₂O₃·nH₂O"
					note = "1 Fe + 1 H₂O · O₂ zo vzduchu · Zrýchliť čas"
				"peroxide_decomposition", "peroxide_uncatalyzed":
					note = "S katalyzátorom / bez katalyzátora"
				"magnesium_hydration", "carbonation":
					note = lab.catalog.actions[recipe.action].name
			if shown.has(formula):
				continue
			shown[formula] = true
			UI.label(group, formula, 17)
			if not note.is_empty():
				UI.label(group, note, 13, UI.MUTED)
			if id == "carbon_incomplete":
				# Oxygen ratios can yield both gases in a single run.
				lab.instrument_id = instrument_id
				var mix := lab.prepare(recipe.action, {"solid_carbon": 3, "oxygen": 2})
				if not mix.has("issue"):
					UI.label(group, lab.quantities(mix.consumed) + " → " + lab.quantities(mix.products), 17)

func open(stock: RefCounted, progress: RefCounted) -> void:
	inventory = stock
	research = progress
	refresh()
	get_tree().paused = true
	show()
	if reactions_page.visible:
		reactions_tab.grab_focus()
	else:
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
