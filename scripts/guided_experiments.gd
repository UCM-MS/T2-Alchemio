extends VBoxContainer
## Practice uses its own portions and the same reaction model as the laboratory.
const UI = preload("res://scripts/workspace_ui.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Experiment = preload("res://scripts/lab_experiment.gd")
const ReagentCard = preload("res://scripts/reagent_card.gd")
const Stand = preload("res://scripts/magnesium_apparatus.gd")
const Beaker = preload("res://scripts/laboratory_apparatus.gd")
const DropTarget = preload("res://scripts/flask_drop_target.gd")

# Only the order and prompts belong here. Quantities and products come from the catalog.
const LESSONS := {
	"magnesium_combustion": {
		"oxygen": "Presuň O₂ do zóny Atmosféra.",
		"Mg": "Kyslík je pri vzorke. Presuň na stojan dve porcie horčíka.",
	},
	"iron_sulfur_reaction": {
		"Fe": "Presuň železo do skúmavky na stojane.",
		"S": "Pridaj do skúmavky síru. Všimni si farby oboch látok.",
	},
	"peroxide_decomposition": {
		"hydrogen_peroxide": "Presuň do kadičky dve porcie peroxidu vodíka.",
	},
	"iron_rusting": {
		"Fe": "Vlož do kadičky železo. Pozri si povrch tyčinky.",
		"water": "Pridaj vodu. Kyslík sa k mokrému železu dostane zo vzduchu.",
	},
}
const OBSERVE := {
	"magnesium_combustion": "Horčík žiari. Sleduj, čo zostane na stojane.",
	"iron_sulfur_reaction": "Sleduj, ako sa žiara šíri zmesou železa a síry.",
	"peroxide_decomposition": "Sleduj bubliny kyslíka v kadičke.",
	"iron_rusting": "Sleduj, ako sa povrch mokrého železa mení v priebehu dní.",
}

var experiment := Experiment.new()
var inventory: Inventory
var lesson := ""
var recipe: Dictionary
var choices := {}
var cards := {}
var menu: VBoxContainer
var work: VBoxContainer
var shelf: VBoxContainer
var shelf_title: Label
var shelf_hint: Label
var prompt: Label
var heading: Label
var sample: Label
var sample_title: Label
var action: Button
var progress: ProgressBar
var timer_label: Label
var back: Button
var retry: Button
var magnesium := Stand.new()
var tube := Stand.new()
var tube_target := DropTarget.new()
var beaker := Beaker.new()

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	experiment.shop_unlocked = true
	menu = UI.column(self, 14)
	menu.size_flags_vertical = SIZE_EXPAND_FILL
	UI.label(menu, "Vyber si pokus", 26, UI.TEXT, true)
	UI.label(menu, "Použiješ cvičné látky. Tvoja zásoba aj postup v hre zostanú bez zmeny.", 16, UI.MUTED)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	menu.add_child(grid)
	for id in LESSONS:
		var data: Dictionary = experiment.catalog.experiments[id]
		var button := UI.button(grid, "")
		button.custom_minimum_size = Vector2(400, 150)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.size_flags_vertical = SIZE_EXPAND_FILL
		var line := UI.row(button, 14)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		line.offset_left = 22
		line.offset_right = -22
		var lines := UI.column(line, 8)
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.size_flags_horizontal = SIZE_EXPAND_FILL
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		var reagents := UI.row(lines, 6)
		reagents.mouse_filter = MOUSE_FILTER_IGNORE
		for reagent in data.reactants:
			UI.badge(reagents, experiment.formulas[reagent], 40)
		UI.label(lines, data.name, 20, UI.TEXT, true)
		var equation := UI.label(lines, _equation(data), 16, UI.MINT)
		equation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.label(line, "→", 28, UI.MINT).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		button.pressed.connect(_start.bind(id))
		choices[id] = button
	work = UI.column(self, 16)
	work.size_flags_vertical = SIZE_EXPAND_FILL
	var top := UI.row(work, 18)
	back = UI.button(top, "← Výber pokusu")
	back.pressed.connect(show_menu)
	heading = UI.label(top, "", 21, UI.TEXT, true)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt = UI.label(UI.panel(work, UI.ACTIVE, 12, 12), "", 17, UI.MINT, true)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size.y = 42
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var row := UI.row(work, 26)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	shelf = UI.column(row, 10)
	shelf.custom_minimum_size.x = 232
	shelf_title = UI.label(shelf, "", 16, UI.TEXT, true)
	shelf_hint = UI.label(shelf, "", 16)
	shelf_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var view := Control.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.custom_minimum_size = Vector2(350, 240)
	row.add_child(view)
	magnesium.tutorial_mode = true
	tube.reaction_id = "iron_sulfur_reaction"
	tube.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for apparatus in [magnesium, tube, beaker]:
		apparatus.experiment = experiment
	for target in [magnesium, tube_target, beaker]:
		view.add_child(target)
		target.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		target.portion_dropped.connect(_load_portion)
	tube_target.add_child(tube)
	tube.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for target in [magnesium.oxygen_target, magnesium.sample_target, tube_target, beaker]:
		target.can_load = _can_load
	var controls := UI.column(row, 10)
	controls.custom_minimum_size.x = 232
	sample_title = UI.label(controls, "Vzorka", 16, UI.TEXT, true)
	sample = UI.label(controls, "", 16, UI.MINT)
	action = UI.button(controls, "")
	UI.primary(action)
	action.pressed.connect(_run)
	progress = ProgressBar.new()
	progress.max_value = 1.0
	progress.step = 0.0
	progress.show_percentage = false
	progress.custom_minimum_size.y = 10
	progress.add_theme_stylebox_override("fill", UI.box(UI.ACCENT, UI.ACCENT, 4, 0))
	controls.add_child(progress)
	timer_label = UI.label(controls, "", 14, UI.MUTED)
	retry = UI.button(controls, "Zopakovať pokus")
	UI.primary(retry)
	retry.pressed.connect(func(): _start(lesson))
	show_menu()

func _equation(data: Dictionary) -> String:
	return data.get("equation", experiment.quantities(data.reactants) + " → " + experiment.quantities(data.products))

func show_menu() -> void:
	set_process(false)
	experiment.reset()
	lesson = ""
	menu.show()
	work.hide()

func _start(id: String) -> void:
	experiment.reset()
	lesson = id
	recipe = experiment.catalog.experiments[id]
	experiment.instrument_id = recipe.apparatus
	inventory = Inventory.new()
	inventory.credit(recipe.reactants)
	for target in [magnesium, tube_target, tube, beaker]:
		target.inventory = inventory
	magnesium.visible = id == "magnesium_combustion"
	tube_target.visible = id == "iron_sulfur_reaction"
	beaker.visible = recipe.apparatus == "beaker"
	beaker.last_products = inventory.outlets
	beaker.completed_experiments.clear()
	for button in cards.values():
		button.hide()
		button.queue_free()
	cards.clear()
	for reagent in LESSONS[id]:
		var card := ReagentCard.new()
		card.inventory = inventory
		card.substance_id = reagent
		card.formula = experiment.formulas[reagent]
		card.custom_minimum_size.y = 52
		card.pressed.connect(_load_portion.bind(reagent))
		UI.primary(card)
		shelf.add_child(card)
		cards[reagent] = card
	menu.hide()
	work.show()
	heading.text = recipe.name + "    ·    " + _equation(recipe)
	action.text = experiment.catalog.actions[recipe.action].name
	_refresh()
	set_process(true)

func _next_reagent() -> String:
	for id in LESSONS[lesson]:
		if inventory.stock[id] > 0:
			return id
	return ""

func _can_load(id: String) -> bool:
	return not lesson.is_empty() and id == _next_reagent()

func _load_portion(id: String) -> void:
	if _can_load(id) and inventory.add_to_sample(id):
		_refresh()

func _run() -> void:
	if not action.disabled and experiment.start(recipe.action, inventory.sample, inventory.outlets):
		_refresh()

func _refresh() -> void:
	var next := _next_reagent()
	var done := not experiment.result.is_empty()
	var running := experiment.is_running()
	shelf_title.text = "Reaktanty" if done else "Cvičná polica"
	shelf_hint.text = "Klikni na kartu alebo ju potiahni na prístroj."
	shelf_hint.visible = done or not next.is_empty()
	shelf_hint.add_theme_color_override("font_color", UI.MINT if done else UI.MUTED)
	if done:
		shelf_hint.text = experiment.quantities(experiment.result.consumed)
		if lesson == "iron_rusting":
			shelf_hint.text += " + O₂ zo vzduchu"
	for id in cards:
		var card: ReagentCard = cards[id]
		card.visible = not done
		card.disabled = id != next
		card.text = "%s   × %d" % [card.formula, inventory.stock[id]]
	sample_title.text = "Produkty" if done else "Vzorka"
	var portions := inventory.outlets if done else inventory.sample
	sample.text = "—" if portions.is_empty() else experiment.quantities(portions)
	action.disabled = not next.is_empty() or running or done
	action.visible = not done
	progress.visible = running
	timer_label.visible = running
	retry.visible = done
	if not next.is_empty():
		prompt.text = LESSONS[lesson][next]
		if recipe.reactants[next] > 1:
			prompt.text += "   %d / %d" % [inventory.sample.get(next, 0), recipe.reactants[next]]
	elif done:
		beaker.completed_experiments[lesson] = true
		prompt.text = recipe.explanation
	elif not running:
		prompt.text = "Vzorka je pripravená. Klikni na „%s“." % action.text

func _process(delta: float) -> void:
	if experiment.is_running():
		experiment.step(delta, inventory.sample, inventory.outlets)
		if not experiment.is_running():
			_refresh()
		elif experiment.is_preheating():
			prompt.text = "Vzorka sa zahrieva. Sleduj plameň horáka."
			timer_label.text = "Modelová teplota"
			progress.value = experiment.heat_level()
		else:
			prompt.text = OBSERVE[lesson]
			progress.value = experiment.reaction_progress()
			timer_label.text = experiment.observation_time(lesson, progress.value) if beaker.visible else "Prebieha reakcia"
	var apparatus = beaker if beaker.visible else (magnesium if magnesium.visible else tube)
	apparatus.elapsed += delta
	apparatus.queue_redraw()
