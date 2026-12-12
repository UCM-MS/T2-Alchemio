extends MarginContainer
signal progress_changed
signal menu_requested
signal garage_requested
signal experiment_completed(id: String, products: Dictionary)

const UI = preload("res://scripts/workspace_ui.gd")
const WasteBin = preload("res://scripts/laboratory_bin.gd")
const ReagentCard = preload("res://scripts/reagent_card.gd")
const Apparatus = preload("res://scripts/laboratory_apparatus.gd")
const SolidStand = preload("res://scripts/magnesium_apparatus.gd")
const MassBalance = preload("res://scripts/mass_balance.gd")
const DiscoveryPanel = preload("res://scripts/discovery_panel.gd")
const HelpDialog = preload("res://scripts/help_dialog.gd")
const Experiment = preload("res://scripts/lab_experiment.gd")

var experiment = Experiment.new()
var inventory: RefCounted
var research: RefCounted
var waste_bin: Control
var flask: Control
var solid_stand: SolidStand
var balance: MassBalance
var notebook := preload("res://scripts/measurement_notebook.gd").new()
var notebook_button: Button
var settings: VBoxContainer
var sample_scroll: ScrollContainer
var weigh_actions: HBoxContainer
var record_button: Button
var unload_button: Button
var help_dialog: AcceptDialog
var discovery: AcceptDialog
var station_buttons := {}
var station := "combustion"
var selected_instruments := {}
var instrument_select: OptionButton
var heat_button: Button
var cool_button: Button
var action_buttons := {}
var equation_label: Label
var temperature_label: Label
var stand_heat_bar: ProgressBar
var process_notice: Label
var result_message := ""
var output_row: HFlowContainer
var outlet_buttons := {}
var research_button: Button
var collection_button: Button
var rows: Dictionary = {}
var sample_label: Label
var return_button: Button
var empty_label: Label
var cards_area: ScrollContainer
var progress_label: Label
var progress_bar: ProgressBar
var goals_label: Label
var garage_button: Button

func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var page := UI.page(scroll)
	page.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var header := UI.row(page, 12)
	var actions := UI.game_actions(header)
	actions.menu.pressed.connect(func(): menu_requested.emit())
	collection_button = actions.collection
	collection_button.pressed.connect(func(): discovery.show_collection())
	notebook_button = UI.button(header, "Zápisník")
	notebook_button.pressed.connect(notebook.open)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var progress := UI.column(header, 4)
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_label = UI.label(progress, "", 14, UI.MUTED)
	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size = Vector2(150, 6)
	progress_bar.show_percentage = false
	progress_bar.add_theme_stylebox_override("background", UI.box(UI.EDGE, UI.EDGE, 3, 0))
	progress_bar.add_theme_stylebox_override("fill", UI.box(UI.ACCENT, UI.ACCENT, 3, 0))
	progress.add_child(progress_bar)
	discovery = DiscoveryPanel.new()
	add_child(discovery)
	var help: Button = actions.help
	help_dialog = HelpDialog.new()
	var dialog = help_dialog
	add_child(dialog)

	help.pressed.connect(func(): dialog.open("Ako používať laboratórium", "\n\n".join([
		"POKUS\nVyber Kvapaliny alebo Spaľovanie a potom prístroj. Klikni na kartu látky alebo ju potiahni na stojan. Každá karta pridá jednu porciu. Výsledok závisí od vzorky a použitého nástroja.",
		"VÝSLEDOK\nPo pokuse odober produkty z výstupov. Vrátiť obsah presunie do zásoby aj zvyšné reaktanty. Pri zmene prístroja sa všetok obsah vráti do zásoby.",
		"ĎALŠIE POKUSY\nNa plynovom horáku vyskúšaj 2 CO a O₂. Na stojane porovnaj síru s O₂ a síru s Fe. V kadičke spoj MgO s vodou a zrýchli čas. Vzniknutý Mg(OH)₂ potom zahrej na stojane.",
		"RÝCHLOSŤ REAKCIE\nDo kadičky vlož 2 H₂O₂ a zvoľ rozklad bez katalyzátora. Odober produkty. Pokus zopakuj s ďalšími 2 H₂O₂ a katalyzátorom. Porovnaj časy a množstvo kyslíka.",
		"ČASOZBER\nHodiny ukazujú približný čas pozorovania za konkrétnych podmienok. Reakcia môže pokračovať aj po skončení pozorovania. V hre dostaneš produkty podľa rovnice.",
		"VÁŽENIE\nNa váhy polož ľubovoľné látky. Jedna porcia predstavuje jeden mol. Zapíš hmotnosť, urob pokus na inom prístroji a odváž všetky produkty vrátane plynov aj zvyšných látok. Zapíš druhé meranie a v zápisníku porovnaj hmotnosti a počty atómov.",
		"POSTUP\nUhlík odomkne prvé úspešné spaľovanie vodíka a prvá elektrolýza vody. V druhej etape dokonči oba pokusy s tuhým uhlíkom a over vplyv CO₂ na vodu. Doplnkové pokusy môžeš skúšať kedykoľvek po ich sprístupnení.",
		"ULOŽENIE\nZásoba, objavy a dokončené pokusy sa ukladajú. Po načítaní sú všetky porcie späť v zásobe."
	])))
	var station_row := UI.row(page, 10)
	var station_group := ButtonGroup.new()
	var stations := {"combustion": "Spaľovanie", "liquid": "Kvapaliny a roztoky", "weighing": "Váženie"}
	for id in stations:
		var button := Button.new()
		button.text = stations[id]
		button.custom_minimum_size = Vector2(210, 44)
		button.toggle_mode = true
		button.button_group = station_group
		button.pressed.connect(_select_station.bind(id))
		station_row.add_child(button)
		station_buttons[id] = button
	var workspace := UI.row(page, 26)
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tray := UI.column(workspace, 10)
	tray.custom_minimum_size.x = 230
	UI.label(tray, "Zásoba látok", 16, UI.TEXT, true)
	empty_label = UI.label(tray, "Prázdna zásoba", 14, UI.MUTED)
	var cards := UI.scroll_column(tray)
	cards_area = cards.get_parent()
	waste_bin = WasteBin.new()
	tray.add_child(waste_bin)
	waste_bin.portion_dropped.connect(_discard_stock)
	var center := UI.column(workspace, 8)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var instrument_view := Control.new()
	instrument_view.custom_minimum_size = Vector2(300, 174)
	instrument_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(instrument_view)
	flask = Apparatus.new()
	flask.experiment = experiment
	flask.portion_dropped.connect(_add)
	instrument_view.add_child(flask)
	flask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	solid_stand = SolidStand.new()
	solid_stand.experiment = experiment
	solid_stand.portion_dropped.connect(_add)
	instrument_view.add_child(solid_stand)
	solid_stand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	solid_stand.hide()
	balance = MassBalance.new()
	balance.experiment = experiment
	balance.portion_dropped.connect(_add)
	balance.portion_removed.connect(_remove_portion)
	instrument_view.add_child(balance)
	balance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	balance.hide()
	# Reserve space for results so a new outlet cannot resize the apparatus.
	var sample_details := UI.scroll_column(center)
	sample_scroll = sample_details.get_parent() as ScrollContainer
	sample_scroll.size_flags_vertical = Control.SIZE_FILL
	sample_scroll.custom_minimum_size.y = 146
	sample_scroll.follow_focus = true
	sample_label = UI.label(sample_details, "", 15)
	sample_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sample_actions := UI.row(sample_details, 8)
	return_button = UI.button(sample_actions, "Vrátiť obsah")
	return_button.pressed.connect(_return_sample)
	research_button = UI.button(sample_actions, "Karta látky")
	research_button.pressed.connect(_investigate)
	output_row = HFlowContainer.new()
	sample_details.add_child(output_row)
	for substance in experiment.catalog.substances:
		if substance.get("transient", false):
			continue
		var outlet := UI.button(output_row, "")
		outlet.tooltip_text = "Odobrať produkt do zásoby"
		outlet.pressed.connect(_collect_outlet.bind(substance.id))
		outlet.hide()
		outlet_buttons[substance.id] = outlet
	goals_label = UI.label(sample_details, "", 13, UI.MUTED)
	goals_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	weigh_actions = UI.row(center, 10)
	weigh_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	record_button = UI.button(weigh_actions, "Zapísať hmotnosť")
	UI.primary(record_button)
	record_button.pressed.connect(_record)
	unload_button = UI.button(weigh_actions, "Vrátiť obsah")
	unload_button.pressed.connect(_return_sample)
	workspace.add_child(notebook)
	notebook.setup(self, experiment)
	notebook.changed.connect(_notes_changed)
	settings = UI.column(workspace, 10)
	settings.custom_minimum_size.x = 258
	UI.label(settings, "Prístroj", 16, UI.TEXT, true)
	instrument_select = OptionButton.new()
	instrument_select.fit_to_longest_item = false
	instrument_select.item_selected.connect(_choose_instrument)
	settings.add_child(instrument_select)
	var details := UI.scroll_column(settings)
	details.get_parent().custom_minimum_size.y = 78
	equation_label = UI.label(details, "", 17, UI.MINT, true)
	equation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	temperature_label = UI.label(details, "", 15)
	stand_heat_bar = ProgressBar.new()
	stand_heat_bar.max_value = 1.0
	stand_heat_bar.step = 0.0
	stand_heat_bar.show_percentage = false
	stand_heat_bar.custom_minimum_size.y = 8
	stand_heat_bar.add_theme_stylebox_override("background", UI.box(UI.EDGE, UI.EDGE, 4, 0))
	stand_heat_bar.add_theme_stylebox_override("fill", UI.box(UI.ACCENT, UI.ACCENT, 4, 0))
	details.add_child(stand_heat_bar)
	process_notice = UI.label(details, "", 15)
	process_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tool_buttons := UI.column(settings, 4)
	heat_button = Button.new()
	heat_button.text = "Nahriať"
	heat_button.toggle_mode = true
	heat_button.pressed.connect(func(): _set_tool("heat" if heat_button.button_pressed else "off"))
	tool_buttons.add_child(heat_button)
	cool_button = Button.new()
	cool_button.text = "Ochladiť"
	cool_button.toggle_mode = true
	cool_button.pressed.connect(func(): _set_tool("cool" if cool_button.button_pressed else "off"))
	tool_buttons.add_child(cool_button)
	for id in experiment.catalog.actions:
		var button := Button.new()
		button.text = experiment.catalog.actions[id].name
		button.pressed.connect(_run_action.bind(id))
		tool_buttons.add_child(button)
		UI.primary(button)
		action_buttons[id] = button
	garage_button = UI.button(page, "Do garáže  →")
	garage_button.name = "GarageButton"
	garage_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	garage_button.custom_minimum_size = Vector2(170, 44)
	garage_button.pressed.connect(garage_requested.emit)
	UI.primary(garage_button)
	experiment.process_changed.connect(_process_notice)
	experiment.reaction_completed.connect(_reaction_completed)

	for substance in AlphaCatalog.stock_items(experiment.catalog):
		var button := ReagentCard.new()
		button.substance_id = substance.id
		button.formula = substance.display_formula
		button.tooltip_text = "Kliknutie alebo presunutie pridá jednu porciu do prístroja"
		button.custom_minimum_size.y = 70 if substance.name.length() > 15 else 58
		button.add_theme_stylebox_override("normal", UI.box(UI.CARD, Color.TRANSPARENT, 18, 8, 0))
		button.add_theme_stylebox_override("hover", UI.box(Color("#285568"), UI.TEAL, 18, 8))
		button.pressed.connect(_add.bind(substance.id))
		cards.add_child(button)
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 9
		line.offset_right = -9
		line.add_theme_constant_override("separation", 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(line)
		UI.badge(line, substance.display_formula, 40)
		var content := UI.column(line, 0)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_label := UI.label(content, substance.name, 16, UI.TEXT, true)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var status := UI.label(content, "", 11, UI.MUTED)
		var count := UI.label(line, "", 15)
		rows[substance.id] = {"row": button, "label": count, "button": button, "data": substance, "status": status}


func setup(state: RefCounted, research_state: RefCounted) -> void:
	inventory = state
	research = research_state
	discovery.research = research
	flask.inventory = state
	solid_stand.inventory = state
	balance.inventory = state
	notebook.inventory = state
	waste_bin.inventory = state
	for row in rows.values():
		row.button.inventory = state
	station = "combustion"
	experiment.instrument_id = "burner"
	selected_instruments = {"combustion": "burner", "liquid": "beaker", "weighing": "balance"}
	_reset_experiment()
	refresh()

func _add(id: String) -> void:
	if experiment.is_running() or not inventory.outlets.is_empty():
		return
	# CO from the stand is gaseous. Keep O₂ already added for the next reaction.
	if experiment.instrument_id == "solid_stand" and id == "carbon_monoxide" and inventory.stock.get(id, 0) > 0:
		if not inventory.sample.keys().all(func(key): return key == "oxygen"):
			process_notice.text = "CO patrí na plynový horák. Najprv vráť tuhú vzorku do zásoby."
			return
		experiment.instrument_id = "burner"
		selected_instruments[station] = "burner"
	if inventory.add_to_sample(id):
		_reset_experiment()
		progress_changed.emit()
	refresh()

func _remove_portion(id: String) -> void:
	inventory.return_portion(id)
	_notes_changed()

func _record() -> void:
	if inventory.record_mass():
		_notes_changed()

func _notes_changed() -> void:
	refresh()
	progress_changed.emit()

func _discard_stock(id: String) -> void:
	if not experiment.is_running() and inventory.take_from_stock(id):
		refresh()
		progress_changed.emit()

func _return_sample() -> void:
	inventory.return_sample()
	_reset_experiment()
	refresh()
	progress_changed.emit()

func _reset_experiment() -> void:
	experiment.reset()
	result_message = ""
	flask.elapsed = 0.0
	solid_stand.elapsed = 0.0

func _select_station(id: String) -> void:
	if experiment.is_running() or station == id:
		return
	station = id
	_select_instrument(selected_instruments[id])

func _choose_instrument(index: int) -> void:
	_select_instrument(instrument_select.get_item_metadata(index))

func _select_instrument(id: String) -> void:
	if experiment.is_running() or id == experiment.instrument_id or not experiment.is_available(experiment.catalog.instruments[id]):
		return
	experiment.instrument_id = id
	selected_instruments[station] = id
	_return_sample()

func _collect_outlet(id: String) -> void:
	if inventory.collect_outlet(id):
		if inventory.outlets.is_empty():
			# Put unused portions back as well. Never leave an old reaction on the apparatus.
			_return_sample()
			return
		refresh()
		progress_changed.emit()

func _run_action(id: String) -> void:
	if id == "heat_sample" and experiment.is_preheating():
		_reset_experiment()
		refresh()
		return
	if experiment.start(id, inventory.sample, inventory.outlets):
		result_message = ""
		flask.elapsed = 0.0
		solid_stand.elapsed = 0.0
		refresh()

func _reaction_completed(products: Dictionary, excess: Dictionary) -> void:
	var id: String = experiment.result.id
	var recipe: Dictionary = experiment.catalog.experiments[id]
	result_message = "%s\n%s\nProdukty: %s. Zvyšok: %s." % [
		recipe.name, recipe.explanation, experiment.quantities(products),
		"žiadny" if excess.is_empty() else experiment.quantities(excess)]
	inventory.track_reaction(experiment.result.consumed, products)
	experiment_completed.emit(id, products)
	if id in ["peroxide_decomposition", "peroxide_uncatalyzed"]:
		var other := "peroxide_uncatalyzed" if id == "peroxide_decomposition" else "peroxide_decomposition"
		if research.completed_experiments.has(other):
			result_message = "Z 2 H₂O₂ vznikli v oboch pokusoch 2 H₂O a 1 O₂. Katalyzátor skrátil čas rozkladu."
		else:
			var next_run := "bez katalyzátora" if id == "peroxide_decomposition" else "s katalyzátorom"
			result_message = "Vznikli 2 H₂O a 1 O₂. Odober produkty a skús ďalšie 2 H₂O₂ %s." % next_run
		if not excess.is_empty():
			result_message += "\nZvyšok: " + experiment.quantities(excess)
	refresh()
	progress_changed.emit()

func _set_tool(value: String) -> void:
	experiment.set_mode(value, inventory.sample)
	if not experiment.boiling:
		result_message = ""
	_update_experiment()

func _process_notice(id: String) -> void:
	if id == "boiling":
		result_message = "Bubliny obsahujú vodnú paru. Voda zostáva H₂O."
	else:
		result_message = "Var sa zastavil. Voda zostala H₂O."

func _process(delta: float) -> void:
	if inventory == null or not is_visible_in_tree():
		return
	flask.elapsed += delta
	solid_stand.elapsed += delta
	if experiment.is_running() or experiment.can_heat_water(inventory.sample):
		experiment.step(delta, inventory.sample, inventory.outlets)
		_update_experiment()
	elif experiment.instrument_id == "beaker" or flask.last_products.has("water"):
		flask.queue_redraw()
	elif solid_stand.visible:
		solid_stand.queue_redraw()

func _update_experiment() -> void:
	var running: bool = experiment.is_running()
	var preheating: bool = experiment.is_preheating()
	garage_button.disabled = running
	var busy: bool = running or not inventory.outlets.is_empty()
	var can_heat: bool = experiment.can_heat_water(inventory.sample) and not busy
	var beaker: bool = experiment.instrument_id == "beaker"
	var peroxide: bool = beaker and (inventory.sample.has("hydrogen_peroxide") or experiment.result.get("id") in ["peroxide_decomposition", "peroxide_uncatalyzed"])
	var using_stand: bool = experiment.instrument_id == "solid_stand"
	var weighing := station == "weighing"
	flask.visible = not using_stand and not weighing
	balance.visible = weighing
	settings.visible = not weighing
	sample_scroll.visible = not weighing
	weigh_actions.visible = weighing
	notebook.visible = weighing
	balance.get_parent().custom_minimum_size.y = 330 if weighing else 174
	if weighing:
		balance.refresh()
		notebook.refresh()
		unload_button.disabled = inventory.sample.is_empty()
		record_button.disabled = unload_button.disabled or notebook.full()
		record_button.tooltip_text = "Uvoľ miesto v zápisníku." if notebook.full() else ""
	solid_stand.visible = using_stand
	temperature_label.visible = beaker or using_stand
	if using_stand:
		temperature_label.text = "Modelová teplota"
	else:
		temperature_label.text = "Teplota · %.0f °C" % experiment.temperature if can_heat else "Teplota · —"
	if peroxide:
		temperature_label.text = "Čas pozorovania · 2 H₂O₂"
	var reaction: Dictionary = experiment.pending if running else experiment.result
	var timed: bool = beaker and not reaction.is_empty() and experiment.catalog.experiments[reaction.id].has("observation_minutes")
	temperature_label.tooltip_text = ""
	if timed:
		var elapsed: String = experiment.observation_time(reaction.id, experiment.reaction_progress())
		temperature_label.text = "Časozber · ≈ " + elapsed
		temperature_label.tooltip_text = experiment.catalog.experiments[reaction.id].time_note
	stand_heat_bar.visible = using_stand or (timed and running)
	stand_heat_bar.value = experiment.reaction_progress() if timed else experiment.heat_level()
	heat_button.visible = beaker
	cool_button.visible = beaker
	heat_button.disabled = not can_heat
	cool_button.disabled = not can_heat
	heat_button.tooltip_text = "Vlož čistú vodu." if not can_heat else ""
	cool_button.tooltip_text = heat_button.tooltip_text
	heat_button.set_pressed_no_signal(experiment.mode == "heat")
	cool_button.set_pressed_no_signal(experiment.mode == "cool")
	var guidance: String = experiment.instrument.instruction
	if experiment.instrument_id == "burner" and inventory.sample.has("carbon_monoxide"):
		guidance = "2 CO + O₂ → 2 CO₂\nCO: %d / 2     O₂: %d / 1" % [inventory.sample.carbon_monoxide, inventory.sample.get("oxygen", 0)]
	elif using_stand and inventory.stock.carbon_monoxide > 0 and inventory.sample.is_empty():
		guidance = "Vyber CO a prístroj sa prepne na plynový horák.\n2 CO + O₂ → 2 CO₂\n\n" + guidance
	if peroxide:
		guidance = "Vlož 2 H₂O₂. Porovnaj čas rozkladu bez katalyzátora a s ním. Na druhý pokus použi ďalšie 2 H₂O₂."
	elif beaker and inventory.sample.has("magnesium_oxide"):
		guidance = "Vlož MgO a H₂O, potom zrýchli čas. Sleduj bielu suspenziu."
	action_buttons.accelerate_time.text = "Bez katalyzátora" if peroxide else experiment.catalog.actions.accelerate_time.name
	for id in action_buttons:
		var button: Button = action_buttons[id]
		var available: bool = id in experiment.instrument.actions and experiment.is_available(experiment.catalog.actions[id])
		button.visible = available
		if not available:
			continue
		var plan: Dictionary = experiment.prepare(id, inventory.sample)
		var issue: String = plan.get("issue", "")
		if not inventory.outlets.is_empty():
			issue = "Pred ďalším pokusom odober produkty."
		button.disabled = busy or not issue.is_empty()
		button.tooltip_text = issue
		if id == "heat_sample":
			button.text = "Vypnúť horák" if preheating else experiment.catalog.actions[id].name
			button.disabled = button.disabled and not preheating
		if not inventory.sample.is_empty() and experiment.instrument.actions.size() == 1 and not issue.is_empty():
			guidance += "\n" + issue
	var equation: String = experiment.result_equation()
	if experiment.boiling or (can_heat and not result_message.is_empty() and equation.is_empty()):
		equation = "H₂O (kvapalina) ⇄ H₂O (para)"
	equation_label.text = equation
	equation_label.visible = not equation.is_empty()
	process_notice.text = result_message if not result_message.is_empty() else guidance
	if running:
		if preheating:
			process_notice.text = "Vzorka sa zahrieva…"
		elif timed:
			process_notice.text = "Čas pozorovania ≈ %s\n%s" % [experiment.observation_time(reaction.id), temperature_label.tooltip_text]
		elif experiment.pending.id == "magnesium_hydroxide_decomposition":
			process_notice.text = "Vzorka prijíma teplo. Na chladnejšom skle sa tvoria kvapky vody."
		elif experiment.pending.id == "sulfur_combustion":
			process_notice.text = "Síra horí modrým plameňom."
		elif experiment.pending.id == "magnesium_combustion":
			process_notice.text = "Horčík žiari. Prebieha reakcia."
		elif experiment.pending.id == "iron_sulfur_reaction":
			process_notice.text = "Horák zhasol. Žiara sa šíri zmesou."
		else:
			process_notice.text = "Prebieha pokus…"
	flask.completed_experiments = research.completed_experiments
	flask.last_products = inventory.outlets
	flask.queue_redraw()
	if using_stand:
		solid_stand.refresh()

func _refresh_choices() -> void:
	experiment.available_elements = research.available_elements
	experiment.shop_unlocked = inventory.shop_unlocked()
	instrument_select.clear()
	for id in experiment.catalog.instruments:
		var tool: Dictionary = experiment.catalog.instruments[id]
		if tool.station != station or not experiment.is_available(tool):
			continue
		instrument_select.add_item(tool.name)
		var index := instrument_select.item_count - 1
		instrument_select.set_item_metadata(index, id)
		if id == experiment.instrument_id:
			instrument_select.select(index)
	instrument_select.disabled = experiment.is_running()
	for id in station_buttons:
		station_buttons[id].set_pressed_no_signal(id == station)
		station_buttons[id].disabled = experiment.is_running()

func _investigate() -> void:
	var id: String = research.sample_id(inventory.sample)
	if research.researched.has(id):
		discovery.show_substance(id)

func refresh() -> void:
	_refresh_choices()
	var contents := PackedStringArray()
	var has_stock := false
	for id in rows:
		var row: Dictionary = rows[id]
		var stock: int = inventory.stock[id]
		row.row.visible = stock > 0
		has_stock = has_stock or row.row.visible
		row.label.text = "×%d" % stock
		row.status.text = "Atóm" if row.data.get("is_atom", false) or id in research.available_elements else ("Objavené" if research.researched.has(id) else "")
		row.button.disabled = experiment.is_running() or not inventory.outlets.is_empty() or stock == 0
		var count: int = inventory.sample.get(id, 0)
		var output: int = inventory.outlets.get(id, 0)
		if count > 0:
			contents.append("%s × %d" % [row.data.display_formula, count])
		if id in outlet_buttons:
			outlet_buttons[id].visible = output > 0
			outlet_buttons[id].text = "Odobrať %s × %d" % [row.data.display_formula, output]
	empty_label.visible = not has_stock
	sample_label.text = "Vzorka: " + (", ".join(contents) if not contents.is_empty() else "prázdna")
	return_button.disabled = experiment.is_running() or (contents.is_empty() and inventory.outlets.is_empty())
	research_button.disabled = not research.researched.has(research.sample_id(inventory.sample))
	var progress: Vector2i = research.stage_progress()
	progress_bar.max_value = progress.y
	progress_bar.value = progress.x
	var stage: String = research.stage_id()
	progress_label.text = ("Etapa 1 · Odomkni C" if stage == "water" else "Etapa 2 · Uhlík") + " · %d/%d" % [progress.x, progress.y]
	var next_experiments := PackedStringArray()
	for id in research.catalog.progression[stage].required:
		if not research.completed_experiments.has(id):
			next_experiments.append(experiment.catalog.experiments[id].name)
	goals_label.text = "Etapa dokončená." if next_experiments.is_empty() else "Zostáva: " + " · ".join(next_experiments)
	_update_experiment()

func close_dialogs() -> void:
	notebook.dialog.hide()
	help_dialog.hide()
	discovery.hide()
	discovery.pending.clear()
