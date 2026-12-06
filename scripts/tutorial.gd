extends Control

signal blocking_changed(blocked: bool)
signal laboratory_requested(oxygen_portions: int)
signal garage_requested
signal completed
signal skip_requested

const UI = preload("res://scripts/workspace_ui.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")

enum Step {
	INACTIVE, INTRO, COLLECT_FIRST, FIRE_ATOM, COLLECT_AFTER_SHOT, COLLECT_REST, HANDOFF, BOARD_INTRO,
	INSPECT_OXYGEN, INSPECT_LAYERS, BUILD_OXYGEN, EXTRA_BOND, REPAIR, PACK, ASSEMBLY_DONE,
	COLLECTION_CARD, CLOSE_COLLECTION, LAB_LOAD, LAB_HEAT, LAB_REACTION, LAB_PRODUCT,
	GARAGE, FINISHED, FIELD_ABILITY, FIELD_DONE
}

var step := Step.INACTIVE
var arena: Node2D
var assembly: Control
var laboratory: Control
var prompt: ColorRect
var prompt_title: Label
var prompt_text: Label
var prompt_atom: Control
var next_button: Button
var skip_button: Button
var next_action: Callable
var objective: PanelContainer
var objective_text: Label
var objective_skip_button: Button
var surplus_explained := false
var single_bond_explained := false
var overfill_explained := false
var atmosphere_explained := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	objective = UI.panel(self, UI.PANEL, 11, 12)
	_place_objective()
	objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var objective_row := UI.row(objective, 12)
	objective_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_text = UI.label(objective_row, "", 16, UI.MINT, true)
	objective_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objective_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	objective_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_skip_button = _add_skip_button(objective_row)
	objective.hide()

	prompt = ColorRect.new()
	prompt.color = Color("#060e1868")
	add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	prompt.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := UI.panel(center, UI.PANEL, 17, 15)
	panel.custom_minimum_size.x = 554
	var body := UI.column(panel, 9)
	prompt_title = UI.label(body, "", 23, UI.MINT, true)
	prompt_text = UI.label(body, "", 17)
	prompt_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_atom = Control.new()
	prompt_atom.custom_minimum_size.y = 154
	prompt_atom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(prompt_atom)
	prompt_atom.draw.connect(func(): assembly.board.draw_inspected_preview(prompt_atom))
	var actions := UI.row(body, 10)
	skip_button = _add_skip_button(actions)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	next_button = UI.button(actions, "Ďalej")
	UI.primary(next_button)
	next_button.pressed.connect(_acknowledge)
	prompt.hide()

func _add_skip_button(parent: Control) -> Button:
	var button := UI.button(parent, "Preskočiť cvičenie")
	button.flat = true
	button.tooltip_text = "Pokračovať bez sprievodcu"
	button.pressed.connect(skip_requested.emit)
	return button

func start_collection(map: Node2D) -> void:
	arena = map
	arena.atom_fired.connect(_practice_shot_fired)
	arena.atom_shot_landed.connect(func(): collection_changed(arena.cargo.size()))
	assembly = null
	_place_objective()
	step = Step.INTRO
	_show_prompt("Pohyb a vrecko", "Pohybuj sa šípkami alebo WASD. Podrž pravé tlačidlo myši, aby vysávač išiel ku kurzoru. Vpravo hore vidíš obsah vrecka.", _show_collection_goal)

func stop() -> void:
	step = Step.INACTIVE
	arena = null
	assembly = null
	if is_instance_valid(laboratory):
		laboratory.collection_hint.hide()
	laboratory = null
	next_action = Callable()
	prompt.hide()
	objective.hide()
	blocking_changed.emit(false)

func is_blocking() -> bool:
	return prompt.visible

func blocks_laboratory() -> bool:
	return is_blocking() or step in [Step.COLLECTION_CARD, Step.CLOSE_COLLECTION]

func can_finish_collection() -> bool:
	return step == Step.HANDOFF and not is_blocking() and arena.cargo.size() == TutorialContent.OXYGEN_ATOMS

func collection_changed(count: int) -> void:
	if is_blocking():
		return
	if step == Step.COLLECT_FIRST and count == 1:
		step = Step.FIRE_ATOM
		_show_prompt("Prvý výstrel", "Puška používa atómy z vrecka. Vpravo vidíš vybrané strelivo. Pri bežnom zbere prepínaš druhy kolieskom myši. Namier na voľné miesto a klikni ľavým tlačidlom.", func():
			arena.tutorial_shooting_enabled = true
			_show_objective("Namier na voľné miesto a vystreľ O ľavým tlačidlom.")
		)
	elif step == Step.COLLECT_AFTER_SHOT and count >= 2 and arena.shots.is_empty():
		step = Step.COLLECT_REST
		arena.spawn_tutorial_gamma_particle()
		_show_prompt("Pozor na gama časticu", "Vyhni sa fialovej vlne. Ak gama častica trafí vrecko, roztrhne ho. Atómy, ktoré uniknú, znova nazbieraj. Pri bežnom zbere môžeš gama časticu zneškodniť výstrelom atómu.", func():
			_show_objective("Vyhni sa gama častici a nazbieraj zvyšný kyslík.")
			collection_changed(arena.cargo.size())
		)
	elif step == Step.COLLECT_REST and count == TutorialContent.OXYGEN_ATOMS:
		step = Step.HANDOFF
		_show_prompt("Všetky atómy sú vo vrecku", "Máš tri atómy kyslíka. Klikni na K skladaniu vpravo dole a prenes ich na pracovnú plochu.", func():
			_show_objective("Klikni na K skladaniu vpravo dole.")
		)
	elif step == Step.HANDOFF:
		_show_objective("Klikni na K skladaniu vpravo dole." if count == TutorialContent.OXYGEN_ATOMS else "Nazbieraj uniknuté atómy, aby si mohol pokračovať.")

func _practice_shot_fired() -> void:
	arena.tutorial_shooting_enabled = false
	step = Step.COLLECT_AFTER_SHOT
	_show_objective("Vystrelený O sa zastaví na mape. Znova naplň vrecko tromi O.")

func _show_collection_goal() -> void:
	_show_prompt("Nazbieraj tri atómy kyslíka", "Nasmeruj oranžový otvor vysávača na blízky atóm O. Zozbieraj všetky tri atómy.", func():
		step = Step.COLLECT_FIRST
		_show_objective("Nazbieraj prvý O oranžovým otvorom vysávača.")
	)

func start_assembly(panel: Control) -> void:
	assembly = panel
	surplus_explained = false
	single_bond_explained = false
	overfill_explained = false
	step = Step.BOARD_INTRO
	assembly.board.atom_inspected.connect(_atom_inspected)
	assembly.board.changed.connect(_assembly_changed)
	_show_prompt("Pracovná plocha", "Atómy presúvaš ľavým tlačidlom. Z dvoch atómov kyslíka zostavíš O₂ a prenesieš ho do laboratória.", func():
		step = Step.INSPECT_OXYGEN
		_show_objective("Klikni ľavým tlačidlom na atóm kyslíka (O).")
	)

func _atom_inspected(_id: int, all_shells: bool) -> void:
	if step == Step.INSPECT_OXYGEN:
		_show_prompt("Vonkajšia vrstva kyslíka", "Bodky sú elektróny. Kyslík má vo vonkajšej vrstve šesť elektrónov a do plnej vrstvy mu chýbajú dva.", func():
			step = Step.INSPECT_LAYERS
			_show_objective("Klikni ešte raz na rozkliknutý atóm O, aby si videl obe vrstvy.")
		, true)
	elif step == Step.INSPECT_LAYERS and all_shells:
		_show_prompt("Dve vrstvy kyslíka", "Vnútorná vrstva O je plná už s dvoma elektrónmi. Vo vonkajšej vrstve je miesto pre osem. Dva atómy O ju doplnia zdieľaním dvoch párov elektrónov.", func():
			step = Step.BUILD_OXYGEN
			assembly.board.bond_editing_enabled = true
			_show_objective("Podrž pravé tlačidlo na jednom O, potiahni na druhé O a pusť.")
		, true)

func _assembly_changed() -> void:
	if not is_instance_valid(assembly) or is_blocking():
		return
	var board: Control = assembly.board
	var graph: RefCounted = board.graph
	match step:
		Step.BUILD_OXYGEN:
			_check_oxygen_molecule()
		Step.EXTRA_BOND:
			for id in graph.atoms:
				if graph.bond_order_total(id) > 2:
					board.inspect_atom(id, false)
					_show_prompt("Plná vrstva sa neprepĺňa", "Červená väzba by dala kyslíku viac než osem elektrónov vo vonkajšej vrstve. Taká zostava nevytvorí látku.", func():
						step = Step.REPAIR
						_show_objective("Klikni na pridanú červenú väzbu a stlač Delete.")
					, true)
					return
			if graph.preview().products.is_empty():
				_show_objective("Obnov dvojitú väzbu O₂ a skús pripojiť tretí kyslík.")
		Step.REPAIR:
			if graph.invalid_bonds().is_empty():
				overfill_explained = true
				step = Step.BUILD_OXYGEN
				_check_oxygen_molecule()
		Step.PACK:
			if not graph.finalized:
				_check_inventory()

func _check_oxygen_molecule() -> void:
	var graph: RefCounted = assembly.board.graph
	if graph.bonds.size() > 1 or not graph.invalid_bonds().is_empty():
		_show_objective("Odstráň nadbytočné väzby. Nechaj spojené iba dva atómy O.")
		return
	if graph.bonds.is_empty():
		_show_objective("Potiahni pravým tlačidlom medzi dvoma atómami O.")
		return
	var bond: Dictionary = graph.bonds.values()[0]
	assembly.board.inspect_atom(bond.a, false)
	if bond.order == 1:
		if not single_bond_explained:
			single_bond_explained = true
			_show_prompt("Jedna väzba nestačí", "Pri jednej väzbe má každý kyslík vo vonkajšej vrstve sedem elektrónov. Zopakuj ťah medzi rovnakými atómami.", func():
				_show_objective("Zopakuj ťah medzi tými istými O a vytvor dvojitú väzbu.")
			, true)
		else:
			_show_objective("Zopakuj ťah medzi tými istými O a vytvor dvojitú väzbu.")
		return
	if not overfill_explained:
		_show_prompt("Vznikla molekula O₂", "Dvojitá väzba doplnila vonkajšie vrstvy oboch atómov na osem elektrónov. Vyskúšaj, čo spraví ďalšia väzba.", func():
			step = Step.EXTRA_BOND
			_show_objective("Skús pripojiť tretie O k jednému z atómov v O₂.")
		, true)
		return
	_show_prompt("O₂ je pripravené", "Potiahni molekulu O₂ ľavým tlačidlom do inventára vľavo.", func():
		step = Step.PACK
		assembly.board.packing_enabled = true
		_show_objective("Potiahni O₂ ľavým tlačidlom do inventára.")
	, true)

func _check_inventory() -> void:
	if not assembly.tutorial_ready_to_finish():
		_show_objective("Do inventára vlož O₂ a nechaj tretí atóm voľný.")
		return
	if surplus_explained:
		_show_objective("Nechaj tretie O na ploche a klikni na Do laboratória.")
		return
	surplus_explained = true
	_show_prompt("Čo s tretím kyslíkom?", "Tretie O na pokus nepotrebuješ. Keď prejdeš do laboratória, atóm zostávajúci na ploche sa odstráni.", func():
		_show_objective("Nechaj tretie O na ploche a klikni na Do laboratória.")
	)

func finish_assembly(oxygen_portions: int) -> void:
	step = Step.ASSEMBLY_DONE
	_show_prompt("Kyslík pripravený", "Voľný kyslík sa odstránil z plochy. Molekula O₂ putuje do laboratória, kde ju použiješ pri reakcii.", func(): laboratory_requested.emit(oxygen_portions), false, "Do laboratória")

func start_laboratory(lab: Control) -> void:
	laboratory = lab
	step = Step.COLLECTION_CARD
	atmosphere_explained = false
	laboratory.sample_changed.connect(_lab_sample_changed)
	laboratory.burner_changed.connect(_lab_burner_changed)
	laboratory.reaction_started.connect(_lab_reaction_started)
	laboratory.reaction_finished.connect(_lab_reaction_finished)
	laboratory.product_collected.connect(_lab_product_collected)
	_show_prompt("O₂ v kolekcii", "Zostavením dvojitej väzby si objavil molekulu O₂. V kolekcii ju nájdeš medzi látkami. Prvok O má vlastnú kartu v skupine Prvky.", func():
		laboratory.collection_hint.show()
		_show_objective("Otvor Kolekciu cez ikonu knihy a vyber O₂ v skupine Látky.")
	)

func collection_entry_selected(id: String) -> void:
	if step == Step.COLLECTION_CARD and id == TutorialContent.OXYGEN_ID:
		step = Step.CLOSE_COLLECTION
		_show_objective("Zatvor Kolekciu tlačidlom Späť do hry.")

func collection_visibility_changed(open: bool) -> void:
	if step == Step.COLLECTION_CARD:
		laboratory.collection_hint.visible = not open and not is_blocking()
	if open or step != Step.CLOSE_COLLECTION:
		return
	_show_prompt("Prvý pokus v laboratóriu", "Vľavo je zásoba O₂ a cvičná polica s Mg. Uprostred pripravíš vzorku, vpravo ovládaš horák a odoberáš produkt.", func():
		step = Step.LAB_LOAD
		_lab_sample_changed()
	)

func _lab_sample_changed() -> void:
	if step != Step.LAB_LOAD:
		return
	var sample: Dictionary = laboratory.inventory.sample
	if sample.get(TutorialContent.OXYGEN_ID, 0) == 0:
		_show_objective("Potiahni O₂ zo zásoby do zóny Atmosféra.")
		return
	if not atmosphere_explained:
		atmosphere_explained = true
		_show_prompt("Kyslík pri vzorke", "Zelená zóna znamená, že je pri vzorke O₂. Z cvičnej police pridaj na stojan dve porcie horčíka. Každý ťah prenesie jednu.", _lab_sample_changed)
		return
	if sample.get(TutorialContent.MAGNESIUM_ID, 0) < 2:
		_show_objective("Presuň Mg z cvičnej police na stojan. Na stojane je %d / 2." % sample.get(TutorialContent.MAGNESIUM_ID, 0))
		return
	step = Step.LAB_HEAT
	_show_prompt("Vzorka pripravená", "Na stojane sú dve porcie Mg a pri vzorke je jeden O₂. Horák musí pásik zahriať na prah reakcie.", func():
		_lab_burner_changed(laboratory.experiment.mode == "heat")
	)

func _lab_burner_changed(enabled: bool) -> void:
	if step == Step.LAB_HEAT:
		_show_objective("Sleduj, ako sa pásik Mg zahrieva." if enabled else "Klikni na Nahriať a sleduj modelový ohrev pásika Mg.")

func _lab_reaction_started() -> void:
	step = Step.LAB_REACTION
	_show_objective("Horčík sa rozžiaril. Sleduj, ako vzniká MgO.")

func _lab_reaction_finished() -> void:
	step = Step.LAB_PRODUCT
	_show_prompt("Vznikol oxid horečnatý", "Dve porcie Mg reagovali s jednou porciou O₂. Vznikli dve porcie MgO. Odober ich pri výstupe vpravo.", func():
		_show_objective("Klikni na Odobrať MgO × 2.")
	)

func _lab_product_collected() -> void:
	step = Step.GARAGE
	_show_garage_prompt()

func _show_garage_prompt() -> void:
	_show_prompt("Schopnosť Blink", "Objav O₂ odomkol Blink. V garáži potiahni kartu O₂ do slotu schopnosti. Robot má jeden slot, takže nová karta nahradí predošlú.", func():
		_place_objective(true)
		_show_objective("Potiahni kartu O₂ do Slotu schopnosti.")
		garage_requested.emit()
	, false, "Otvoriť garáž")

func module_changed(id: String) -> void:
	if step == Step.GARAGE:
		_show_objective("Blink je nasadený. Vráť sa tlačidlom ← Laboratórium." if id == TutorialContent.OXYGEN_ID else "Potiahni kartu O₂ do Slotu schopnosti.")
	elif step == Step.FIELD_ABILITY:
		_show_field_objective(id)

func garage_closed(id: String) -> void:
	if step != Step.GARAGE:
		return
	if id != TutorialContent.OXYGEN_ID:
		_show_garage_prompt()
		return
	step = Step.FINISHED
	_show_prompt("Prvý zber s Blinkom", "Teraz môžeš zbierať vodík aj kyslík. Namier kurzorom a stlač medzerník. Blink presunie robota tým smerom. Kruh pri ikone ukazuje, kedy sa dá schopnosť použiť znova.", func(): completed.emit(), false, "Začať zber")

func start_field(map: Node2D) -> void:
	arena = map
	arena.ability_activated.connect(_field_ability_used)
	step = Step.FIELD_ABILITY
	_place_objective(true)
	_show_field_objective(arena.robot_module)

func _show_field_objective(id: String) -> void:
	var ability: Dictionary = Abilities.MODULES.get(id, {})
	_show_objective("Namier na mape a použi %s medzerníkom." % ability.name if not ability.is_empty() else "V Menu → Robot nasaď schopnosť a použi ju medzerníkom.")

func _field_ability_used(_id: String) -> void:
	if step != Step.FIELD_ABILITY:
		return
	step = Step.FIELD_DONE
	_show_prompt("Srdcia a oprava vrecka", "Gama častice postupne pribúdajú a zrýchľujú. Zásah robota stojí jedno srdce. Zelený kríž ho obnoví a modré vrecko opraví trhliny. Po strate všetkých sŕdc môžeš začať nový zber.", stop, false, "Pokračovať v zbere")

func _place_objective(at_top := false) -> void:
	if step == Step.GARAGE:
		objective.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		objective.offset_left = -690
		objective.offset_right = -56
		objective.offset_top = 16
		objective.offset_bottom = 65
		return
	objective.set_anchors_preset(Control.PRESET_CENTER_TOP if at_top else Control.PRESET_CENTER_BOTTOM)
	objective.offset_left = -331
	objective.offset_right = 331
	objective.offset_top = 16 if at_top else -76
	objective.offset_bottom = 65 if at_top else -27

func _show_prompt(title: String, message: String, action: Callable, show_atom := false, button_label := "Ďalej") -> void:
	prompt_title.text = title
	prompt_text.text = message
	next_button.text = button_label
	skip_button.visible = step not in [Step.FINISHED, Step.FIELD_DONE]
	next_action = action
	prompt_atom.visible = show_atom
	if show_atom:
		prompt_atom.queue_redraw()
	objective.hide()
	prompt.show()
	next_button.grab_focus()
	blocking_changed.emit(true)

func _show_objective(message: String) -> void:
	objective_text.text = message
	objective.show()

func _acknowledge() -> void:
	if not next_action.is_valid():
		return
	var action := next_action
	next_action = Callable()
	prompt.hide()
	action.call()
	if not prompt.visible:
		blocking_changed.emit(false)
