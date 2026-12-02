extends MarginContainer

signal menu_requested
signal sample_changed
signal burner_changed(enabled: bool)
signal reaction_started
signal reaction_finished
signal product_collected

const UI = preload("res://scripts/workspace_ui.gd")
const Inventory = preload("res://scripts/inventory.gd")
const ReagentCard = preload("res://scripts/reagent_card.gd")
const HelpDialog = preload("res://scripts/help_dialog.gd")
const Apparatus = preload("res://scripts/magnesium_apparatus.gd")
const Experiment = preload("res://scripts/magnesium_experiment.gd")
const Content = preload("res://scripts/tutorial_content.gd")

var oxygen_portions := 0
var blocked_by_guide := false
var inventory := Inventory.new()
var experiment := Experiment.new()
var apparatus: Apparatus
var oxygen_card: ReagentCard
var magnesium_card: ReagentCard
var product_label: Label
var burner: Button
var heat_bar: ProgressBar
var status: Label
var output_button: Button

func _ready() -> void:
	inventory.stock = {Content.OXYGEN_ID: oxygen_portions, Content.MAGNESIUM_ID: 2, Content.MAGNESIUM_OXIDE_ID: 0}
	var layout := UI.column(self, 0)
	var nav := UI.nav(layout, "Laboratórium", true)
	nav["Menu"].pressed.connect(menu_requested.emit)
	var help := HelpDialog.new()
	add_child(help)
	nav["Pomoc"].pressed.connect(func():
		help.open("Cvičenie v laboratóriu", "Presuň O₂ zo zásoby do zóny Atmosféra a dve porcie Mg z police na stojan. Každé presunutie pridá jednu porciu.\n\nZapni horák tlačidlom Nahriať a sleduj modelový ohrev. Keď je vzorka pripravená a dostatočne zahriata, Mg zažiari. Hotové MgO odober pomocou tlačidla pri výstupe.")
	)

	var page := UI.page(layout)
	UI.heading(page, "CVIČENIE V LABORATÓRIU", "Spaľovanie horčíka")
	var workspace := UI.row(page, 12)
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var materials := UI.column(workspace, 12)
	materials.custom_minimum_size.x = 225
	var stock := UI.column(UI.panel(materials), 10)
	UI.label(stock, "ZÁSOBA LÁTOK", 13, UI.MUTED, true)
	oxygen_card = _reagent(stock, Content.OXYGEN_ID, "O₂", "Kyslík")
	product_label = UI.label(stock, "", 15, UI.MINT)
	var shelf := UI.column(UI.panel(materials), 10)
	UI.label(shelf, "CVIČNÁ POLICA", 13, UI.MUTED, true)
	magnesium_card = _reagent(shelf, Content.MAGNESIUM_ID, "Mg", "Horčík")

	var canvas := UI.panel(workspace, UI.CANVAS, 12, 16)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := UI.column(canvas, 4)
	UI.label(center, "POKUSNÁ PLOCHA", 13, UI.MUTED, true)
	apparatus = Apparatus.new()
	apparatus.inventory = inventory
	apparatus.experiment = experiment
	apparatus.custom_minimum_size = Vector2(370, 210)
	apparatus.size_flags_vertical = Control.SIZE_EXPAND_FILL
	apparatus.portion_dropped.connect(_add)
	center.add_child(apparatus)

	var controls := UI.column(UI.panel(workspace), 10)
	controls.custom_minimum_size.x = 232
	UI.label(controls, "NASTAVENIE POKUSU", 13, UI.MUTED, true)
	UI.label(controls, Experiment.EQUATION, 20, UI.MINT, true)
	UI.label(controls, "Modelová teplota", 14, UI.MUTED)
	heat_bar = ProgressBar.new()
	heat_bar.max_value = 100.0
	heat_bar.custom_minimum_size.y = 12
	heat_bar.add_theme_stylebox_override("background", UI.box(UI.EDGE, UI.EDGE, 4, 0))
	heat_bar.add_theme_stylebox_override("fill", UI.box(UI.ACCENT, UI.ACCENT, 4, 0))
	controls.add_child(heat_bar)
	burner = UI.button(controls, "Nahriať")
	UI.primary(burner)
	burner.pressed.connect(_toggle_burner)
	status = UI.label(controls, "", 15)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	output_button = UI.button(controls, "Odobrať MgO × 2")
	output_button.pressed.connect(_collect_product)
	UI.primary(output_button)
	output_button.hide()
	experiment.process_changed.connect(func(_id: String):
		_refresh()
		reaction_started.emit()
	)
	experiment.reaction_completed.connect(func(_products: Dictionary, _excess: Dictionary):
		_refresh()
		reaction_finished.emit()
	)
	_refresh()

func _reagent(parent: Control, id: String, formula: String, title: String) -> ReagentCard:
	var card := ReagentCard.new()
	card.substance_id = id
	card.formula = formula
	card.inventory = inventory
	card.set_meta("title", title)
	card.mouse_default_cursor_shape = Control.CURSOR_DRAG
	card.custom_minimum_size.y = 52
	card.pressed.connect(_add.bind(id))
	parent.add_child(card)
	return card

func _add(id: String) -> void:
	if blocked_by_guide or experiment.is_running() or not experiment.result.is_empty():
		return
	if inventory.add_to_sample(id):
		if id == Content.MAGNESIUM_ID:
			experiment.temperature = 0.0
		_refresh()
		sample_changed.emit()

func _toggle_burner() -> void:
	if blocked_by_guide:
		return
	experiment.set_burner(experiment.mode != "heat")
	_refresh()
	burner_changed.emit(experiment.mode == "heat")

func _collect_product() -> void:
	if not blocked_by_guide and inventory.collect_outlet(Content.MAGNESIUM_OXIDE_ID):
		_refresh()
		product_collected.emit()

func _process(delta: float) -> void:
	if blocked_by_guide:
		return
	apparatus.elapsed += delta
	experiment.step(delta, inventory.sample, inventory.outlets)
	_update_apparatus()

func _refresh() -> void:
	var running := experiment.is_running()
	var done := not experiment.result.is_empty()
	for card in [oxygen_card, magnesium_card]:
		var count: int = inventory.stock[card.substance_id]
		card.text = "%s  %s  ×%d" % [card.formula, card.get_meta("title"), count]
		card.disabled = running or done or count == 0
	product_label.visible = inventory.stock[Content.MAGNESIUM_OXIDE_ID] > 0
	product_label.text = "MgO × %d" % inventory.stock[Content.MAGNESIUM_OXIDE_ID]
	burner.disabled = running or done
	burner.text = "Vypnúť horák" if experiment.mode == "heat" else "Nahriať"
	output_button.visible = inventory.outlets.has(Content.MAGNESIUM_OXIDE_ID)
	if running:
		status.text = "Horčík žiari. Prebieha reakcia."
	elif done:
		status.text = "Vznikli dve porcie oxidu horečnatého."
	else:
		var guidance := "Pásik sa zahrieva." if experiment.mode == "heat" else "Vzorka je pripravená na ohrev."
		status.text = experiment.prepare(Experiment.ACTION_ID, inventory.sample).get("issue", guidance)
	_update_apparatus()

func _update_apparatus() -> void:
	heat_bar.value = experiment.heat_level() * 100.0
	apparatus.queue_redraw()
