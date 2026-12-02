extends Control
const UI = preload("res://scripts/workspace_ui.gd")
const MapScene = preload("res://scenes/collection_map.tscn")
const CollectionMap = preload("res://scripts/collection_map.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Research = preload("res://scripts/research.gd")
const LabScene = preload("res://scenes/laboratory.tscn")
const SaveService = preload("res://scripts/save_service.gd")
const HelpDialog = preload("res://scripts/help_dialog.gd")
const DiscoveryNotice = preload("res://scripts/discovery_notice.gd")
const RobotDialog = preload("res://scripts/robot_dialog.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const Abilities = preload("res://scripts/robot_abilities.gd")
const Tutorial = preload("res://scripts/tutorial.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const TutorialLaboratory = preload("res://scripts/tutorial_laboratory.gd")
const TITLE_SCENE := "res://scenes/title_screen.tscn"
@export var start_tutorial := false
var discovery_notice: PanelContainer
var map_help: AcceptDialog
var save_service = SaveService.new()
var persistence_enabled := true
var save_label: Label
var reset_confirmation: ConfirmationDialog
var inventory = Inventory.new()
var research = Research.new()
var laboratory: Control
var reward_claimed := false
const AssemblyPanel = preload("res://scripts/assembly_panel.gd")
var collection_map: Node2D
var assembly_atoms: Array[Dictionary] = []
var cargo_label: Label
var hint_label: Label
var hint_panel: PanelContainer
var finish_button: Button
var map_page: Control
var preview_page: VBoxContainer
var last_assembly_result: Dictionary = {}
var screen: Control
var preview_background: ColorRect
var robot_dialog: AcceptDialog
var pause_menu: Control
var ability_label: Label
var ability_bar: ProgressBar
var tutorial: Tutorial
var tutorial_active := false
var tutorial_laboratory: TutorialLaboratory
var health_status: VBoxContainer
var health_hearts: Array[Label] = []
var collection_over: ColorRect

func _ready() -> void:
	TranslationServer.set_locale("sk")
	var loaded: Dictionary = save_service.load_progress() if persistence_enabled and not start_tutorial else {"status": "missing"}
	if loaded.has("data"):
		inventory.stock = loaded.data.inventory
		inventory.robot_module = loaded.data.get("robot_module", "")
		research.researched = loaded.data.researched
		research.completed_experiments = loaded.data.completed_experiments
		research.legacy_carbon_unlocked = loaded.data.legacy_carbon_unlocked
		research.available_elements = loaded.data.available_elements
		save_service.entry_stage = loaded.data.entry_stage
	if start_tutorial:
		save_service.entry_stage = "tutorial"
	tutorial_active = save_service.entry_stage == "tutorial"
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.theme = UI.theme()
	hud.add_child(screen)
	map_page = Control.new()
	map_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_page.mouse_filter = Control.MOUSE_FILTER_STOP
	map_page.gui_input.connect(func(event: InputEvent): collection_map.handle_map_input(event))
	screen.add_child(map_page)
	var map_nav := VBoxContainer.new()
	map_nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_nav.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	map_page.add_child(map_nav)
	var map_tabs := UI.nav(map_nav, "Hracia plocha", true)
	map_tabs["Menu"].focus_mode = Control.FOCUS_NONE
	map_tabs["Menu"].pressed.connect(_open_menu)
	var ability_panel := UI.panel(map_page, UI.PANEL, 14, 17)
	ability_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	ability_panel.offset_left = -320
	ability_panel.offset_right = -16
	ability_panel.offset_top = 94
	var ability_column := UI.column(ability_panel, 6)
	ability_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_status = UI.column(ability_column, 6)
	health_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_row := UI.row(health_status, 6)
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_title := UI.label(health_row, "ŽIVOTY", 13, UI.MUTED, true)
	health_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index in CollectionMap.MAX_LIVES:
		health_hearts.append(UI.label(health_row, "♥", 21, Color("f47c89")))
	UI.divider(health_status)
	var cargo_row := UI.row(ability_column, 8)
	cargo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bag_title := UI.label(cargo_row, "VRECKO", 13, UI.MUTED, true)
	bag_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cargo_label = UI.label(cargo_row, "", 15, UI.TEXT, true)
	UI.divider(ability_column)
	ability_label = UI.label(ability_column, "", 15, UI.MINT, true)
	ability_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ability_bar = ProgressBar.new()
	ability_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_bar.show_percentage = false
	ability_bar.max_value = Abilities.COOLDOWN
	ability_bar.custom_minimum_size.y = 5
	ability_bar.add_theme_stylebox_override("background", UI.box(UI.EDGE, UI.EDGE, 3, 0))
	ability_bar.add_theme_stylebox_override("fill", UI.box(UI.ACCENT, UI.ACCENT, 3, 0))
	ability_column.add_child(ability_bar)
	hint_panel = UI.panel(map_page, UI.PANEL, 11, 14)
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint_panel.offset_left = 16
	hint_panel.offset_right = 563
	hint_panel.offset_top = -102
	hint_panel.offset_bottom = -28
	hint_label = UI.label(hint_panel, "", 13, UI.MUTED)
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	finish_button = Button.new()
	finish_button.text = "K skladaniu"
	finish_button.focus_mode = Control.FOCUS_NONE
	map_page.add_child(finish_button)
	finish_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	finish_button.offset_left = -226
	finish_button.offset_right = -28
	finish_button.offset_top = -78
	finish_button.offset_bottom = -28
	finish_button.pressed.connect(func(): collection_map.finish_collection())
	UI.primary(finish_button)
	_build_preview(screen)
	laboratory = LabScene.instantiate()
	laboratory.theme = UI.theme()
	screen.add_child(laboratory)
	laboratory.setup(inventory, research)
	# One collection window shared by assembly, notifications and the laboratory.
	laboratory.discovery.reparent(screen)
	laboratory.new_collection_requested.connect(_new_collection)
	laboratory.progress_changed.connect(_save_progress)
	laboratory.experiment_completed.connect(_complete_experiment)
	laboratory.menu_requested.connect(_open_menu)
	laboratory.hide()
	_build_map_controls(map_tabs["Pomoc"])
	_build_collection_over()
	_start_collection_map()
	robot_dialog = RobotDialog.new()
	robot_dialog.theme = UI.theme()
	screen.add_child(robot_dialog)
	robot_dialog.module_changed.connect(_robot_module_changed)
	robot_dialog.visibility_changed.connect(_sync_collection_controls)
	var notice_layer := CanvasLayer.new()
	notice_layer.layer = 20
	add_child(notice_layer)
	var notice_screen := Control.new()
	notice_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	notice_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_screen.theme = UI.theme()
	notice_layer.add_child(notice_screen)
	discovery_notice = DiscoveryNotice.new()
	notice_screen.add_child(discovery_notice)
	discovery_notice.open_requested.connect(_open_discovery)
	laboratory.discovery.visibility_changed.connect(func(): discovery_notice.timer.paused = laboratory.discovery.visible)
	var tutorial_layer := CanvasLayer.new()
	tutorial_layer.layer = 25
	add_child(tutorial_layer)
	tutorial = Tutorial.new()
	tutorial.blocking_changed.connect(_tutorial_blocking_changed)
	tutorial.laboratory_requested.connect(_open_tutorial_laboratory)
	tutorial.completed.connect(_finish_tutorial)
	tutorial_layer.add_child(tutorial)
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 30
	add_child(menu_layer)
	pause_menu = PauseMenu.new()
	pause_menu.persistence_enabled = persistence_enabled
	pause_menu.opening.connect(_prepare_menu)
	pause_menu.robot_requested.connect(_show_robot)
	pause_menu.new_game_requested.connect(_request_new_game)
	pause_menu.main_menu_requested.connect(_show_main_menu)
	menu_layer.add_child(pause_menu)
	# Existing saves can contain portions that were never manually researched.
	var owned: Dictionary = inventory.stock.duplicate(true)
	for id in owned:
		if owned[id] <= 0:
			owned.erase(id)
	_discover_products(owned)
	if tutorial_active:
		tutorial.start_collection(collection_map)
		if start_tutorial:
			_save_progress()
		else:
			save_label.text = "Po návrate sa cvičenie spustí od začiatku."
	elif loaded.has("data") and save_service.entry_stage.is_empty():
		# A loaded checkpoint resumes in a clean laboratory, not a spent graph.
		preview_page.board.graph.finalized = true
		collection_map.active = false
		map_page.hide()
		preview_background.show()
		laboratory.show()
		laboratory.refresh()
		save_label.text = "Obnovené zo zálohy" if loaded.status == "recovered" else "Pokrok načítaný"
	elif loaded.status == "invalid":
		save_label.text = "Uloženie nemožno načítať. Súbor ostáva zachovaný; reset cez Nová hra."
	else:
		save_label.text = "Ukladá sa zásoba, objavy a pokusy; rozpracovaný zber a skladanie nie."

func _process(_delta: float) -> void:
	if not map_page.visible:
		return
	var ability: Dictionary = Abilities.MODULES.get(inventory.robot_module, {})
	ability_bar.visible = not ability.is_empty()
	if ability.is_empty():
		ability_label.text = "Robot  ·  prázdny slot"
		return
	var remaining: float = collection_map.ability_cooldown
	ability_label.text = "Medzerník  ·  %s  ·  %s" % [
		ability.name, "pripravené" if remaining <= 0.0 else "%.1f s" % remaining]
	ability_bar.max_value = collection_map.ability_cooldown_total if remaining > 0.0 else Abilities.cooldown_for(ability)
	ability_bar.value = ability_bar.max_value - remaining

func _show_robot() -> void:
	robot_dialog.show_for(inventory, research.catalog)

func _robot_module_changed() -> void:
	collection_map.robot_module = inventory.robot_module
	laboratory.refresh()
	_save_progress()

func _sync_collection_controls() -> void:
	collection_map.controls_blocked = robot_dialog.visible or tutorial.is_blocking()
	collection_map.following_mouse = false

func _tutorial_blocking_changed(blocked: bool) -> void:
	_sync_collection_controls()
	if is_instance_valid(tutorial_laboratory):
		tutorial_laboratory.blocked_by_guide = blocked

func _open_menu() -> void:
	pause_menu.open()

func _show_main_menu() -> void:
	var tree := get_tree()
	if tree.change_scene_to_file(TITLE_SCENE) == OK:
		tree.paused = false
	else:
		push_error("Hlavné menu sa nepodarilo otvoriť.")

func _prepare_menu() -> void:
	collection_map.following_mouse = false
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	if preview_page.visible and preview_page.board.dragging >= 0:
		preview_page.board.cancel_interaction()

func _build_map_controls(help_button: Button) -> void:
	save_label = add_label(screen, "", 10, Color("a5b4cb"))
	save_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	save_label.offset_left = -700
	save_label.offset_right = -25
	save_label.offset_top = -18
	save_label.offset_bottom = -4
	save_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	map_help = HelpDialog.new()
	screen.add_child(map_help)
	help_button.pressed.connect(_show_map_help)
	reset_confirmation = ConfirmationDialog.new()
	reset_confirmation.exclusive = true
	reset_confirmation.title = "Nová hra?"
	reset_confirmation.dialog_text = "Vymaže sa zásoba, objavy, dokončené pokusy aj otvorené prvky.\nRozpracovaný zber a skladanie sa zahodia."
	reset_confirmation.ok_button_text = "Začať odznova"
	reset_confirmation.cancel_button_text = "Zrušiť"
	reset_confirmation.confirmed.connect(_reset_game)
	screen.add_child(reset_confirmation)

func _show_map_help() -> void:
	var movement := "Vysávač ovládaš pomocou WASD, šípok alebo podržaním ľavého tlačidla myši na mape. Oranžový otvor mieri za kurzorom a nasáva atómy do vrecka."
	var hazard := "Kométa môže vrecko roztrhnúť. Atómy, ktoré uniknú cez trhlinu, môžeš znova nazbierať."
	if not tutorial_active:
		hazard += " Pri zásahu robota odoberie srdce. Zelený kríž obnoví srdce a modré vrecko opraví poškodené vrecko. Čierne gule postupne pribúdajú a zrýchľujú."
	var goal := "Nazbieraj tri atómy O. Potom klikni na K skladaniu." if tutorial_active else "Naraz unesieš %d atómov. Tlačidlo K skladaniu otvorí pracovnú plochu. Pred dokončením sa môžeš vrátiť k zberu." % collection_map.capacity
	map_help.open("Zber atómov", "\n\n".join([movement, hazard, goal]))

func _request_new_game() -> void:
	reset_confirmation.popup_centered(Vector2i(540, 180))

func _save_progress() -> void:
	if not persistence_enabled:
		return
	var success: bool = save_service.save_progress(inventory, research)
	save_label.text = "Uložené · rozpracovaný zber a skladanie sa neukladajú" if success else "Uloženie zlyhalo · pokrok zatiaľ iba v tejto hre"
	if success and tutorial_active:
		save_label.text = "Po návrate sa cvičenie spustí od začiatku."
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		save_label.text = "Prehliadač nepovolil trvalé uloženie · pokrok iba v tejto hre"

func _reset_game() -> void:
	var fresh_inventory = Inventory.new()
	var fresh_research = Research.new()
	var previous_entry: String = save_service.entry_stage
	save_service.entry_stage = "tutorial"
	if persistence_enabled and not save_service.reset_progress(fresh_inventory, fresh_research):
		save_service.entry_stage = previous_entry
		save_label.text = "Reset sa nepodarilo uložiť. Aktuálna hra ostáva zachovaná."
		return
	inventory = fresh_inventory
	research = fresh_research
	discovery_notice.clear()
	laboratory.discovery.hide()
	laboratory.discovery.pending.clear()
	map_help.hide()
	laboratory.setup(inventory, research)
	preview_page.confirmation.hide()
	preview_page.board.graph.finalized = true
	last_assembly_result.clear()
	assembly_atoms.clear()
	tutorial_active = true
	tutorial.stop()
	_new_collection()

func _build_preview(target: Control) -> void:
	if preview_background == null:
		preview_background = ColorRect.new()
		preview_background.color = UI.BG
		preview_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		preview_background.hide()
		target.add_child(preview_background)
	preview_page = AssemblyPanel.new()
	preview_page.theme = UI.theme()
	preview_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_page.hide()
	target.add_child(preview_page)
	if tutorial_active:
		preview_page.configure_tutorial()
	else:
		preview_page.board.graph.configure_elements(research.available_elements)
		preview_page.configure_goals(research)
	preview_page.return_requested.connect(_return_to_map)
	preview_page.completed.connect(_assembly_completed)
	preview_page.new_collection_requested.connect(_new_collection)
	preview_page.collection_requested.connect(_open_collection)
	preview_page.menu_requested.connect(_open_menu)
	preview_page.discovery_requested.connect(_open_discovery)
	preview_page.unstable_completed.connect(_record_unstable_discovery)
	preview_page.board.changed.connect(_discover_assembly)

func _record_unstable_discovery(id: String) -> void:
	if research.discover(id):
		_save_progress()

func _open_collection() -> void:
	laboratory.discovery.origin_tab = "Skladanie"
	laboratory.discovery.show_collection()

func _open_discovery(id: String) -> void:
	laboratory.discovery.origin_tab = "Hracia plocha" if map_page.visible else ("Skladanie" if preview_page.visible else "Laboratórium")
	if research.researched.has(id):
		laboratory.discovery.show_substance(id)
	elif id in research.available_elements:
		laboratory.discovery.show_element(id)

func _discover_assembly() -> void:
	if tutorial_active or preview_page.board.graph.finalized:
		return
	_discover_products(preview_page.board.graph.preview().products)

func _complete_experiment(id: String, products: Dictionary) -> void:
	var had_carbon: bool = "C" in research.available_elements
	research.complete_experiment(id)
	_discover_products(products, false)
	if not had_carbon and "C" in research.available_elements:
		discovery_notice.enqueue("Nový prvok · Uhlík (C)\nDostupný pri ďalšom zbere.", "C")

func _discover_products(products: Dictionary, checkpoint := true) -> void:
	var changed := false
	for substance in research.catalog.substances:
		if products.get(substance.id, 0) > 0 and research.discover(substance.id):
			changed = true
			discovery_notice.enqueue("Nová látka objavená!\n%s · %s\nPridaná do kolekcie." % [substance.display_formula,substance.name], substance.id)
	if changed and checkpoint:
		laboratory.refresh()
		_save_progress()

func _assembly_completed(result: Dictionary) -> void:
	if reward_claimed or not preview_page.board.graph.finalized:
		return
	reward_claimed = true
	if tutorial_active:
		tutorial.finish_assembly(result.products.get(TutorialContent.OXYGEN_ID, 0))
		return
	laboratory.discovery.origin_tab = "Laboratórium"
	inventory.credit(result.products)
	_discover_products(result.products)
	last_assembly_result = result.duplicate(true)
	assembly_atoms.clear()
	collection_map.clear_cargo()
	preview_page.hide()
	laboratory.show()
	laboratory.refresh()
	_save_progress()

func _open_tutorial_laboratory(oxygen_portions: int) -> void:
	preview_page.hide()
	tutorial_laboratory = TutorialLaboratory.new()
	tutorial_laboratory.oxygen_portions = oxygen_portions
	tutorial_laboratory.theme = UI.theme()
	tutorial_laboratory.menu_requested.connect(_open_menu)
	screen.add_child(tutorial_laboratory)
	tutorial_laboratory.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tutorial.start_laboratory(tutorial_laboratory)

func _finish_tutorial() -> void:
	tutorial_active = false
	save_service.entry_stage = "collection"
	assembly_atoms.clear()
	tutorial.stop()
	_new_collection()

func _new_collection() -> void:
	if not preview_page.board.graph.finalized and collection_map.lives > 0:
		return
	if is_instance_valid(tutorial_laboratory):
		screen.remove_child(tutorial_laboratory)
		tutorial_laboratory.queue_free()
		tutorial_laboratory = null
	laboratory._reset_experiment()
	laboratory.close_dialogs()
	inventory.return_sample()
	laboratory.hide()
	reward_claimed = false
	assembly_atoms.clear()
	var remaining: float = collection_map.ability_cooldown
	var cooldown_total: float = collection_map.ability_cooldown_total
	remove_child(collection_map)
	collection_map.queue_free()
	screen.remove_child(preview_page)
	preview_page.queue_free()
	preview_background.hide()
	_build_preview(screen)
	map_page.show()
	collection_over.hide()
	_start_collection_map(remaining, cooldown_total)
	if tutorial_active:
		tutorial.start_collection(collection_map)
	_save_progress()

func _start_collection_map(remaining := 0.0, cooldown_total := Abilities.COOLDOWN) -> void:
	health_status.visible = not tutorial_active
	collection_map = MapScene.instantiate()
	collection_map.robot_module = inventory.robot_module
	collection_map.ability_cooldown = remaining
	collection_map.ability_cooldown_total = cooldown_total
	collection_map.available_elements = research.available_elements.duplicate()
	collection_map.tutorial_mode = tutorial_active
	collection_map.cargo_changed.connect(_update_cargo)
	collection_map.collection_finished.connect(_show_handoff)
	collection_map.health_changed.connect(_update_health)
	collection_map.robot_destroyed.connect(_show_collection_over)
	add_child(collection_map)

func _update_health(lives: int) -> void:
	for index in health_hearts.size():
		health_hearts[index].text = "♥" if index < lives else "♡"
		health_hearts[index].add_theme_color_override("font_color", Color("f47c89") if index < lives else Color("8c7183"))

func _build_collection_over() -> void:
	collection_over = ColorRect.new()
	collection_over.color = Color(0.035, 0.07, 0.10, 0.80)
	collection_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_page.add_child(collection_over)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	collection_over.add_child(center)
	var card := UI.panel(center, UI.PANEL, 22, 18)
	var contents := UI.column(card, 14)
	UI.label(contents, "Koniec zberu", 29, UI.TEXT, true)
	UI.label(contents, "Robot prišiel o všetkých päť sŕdc.", 15, UI.MUTED)
	var retry := UI.button(contents, "Začať nový zber")
	retry.name = "RetryCollection"
	UI.primary(retry)
	retry.pressed.connect(_new_collection)
	collection_over.hide()

func _show_collection_over() -> void:
	finish_button.disabled = true
	map_help.hide()
	collection_over.show()

func _update_cargo(atoms: Array[Dictionary], capacity: int) -> void:
	var counts := {}
	for atom in atoms:
		counts[atom.element] = counts.get(atom.element, 0) + 1
	var parts := PackedStringArray()
	for symbol in collection_map.available_elements:
		parts.append("%s %d" % [symbol, counts.get(symbol, 0)])
	cargo_label.text = "%s  |  %d / %d" % ["  ".join(parts), atoms.size(), capacity]
	hint_panel.visible = not tutorial_active
	if tutorial_active:
		finish_button.disabled = atoms.size() < capacity
		if tutorial:
			tutorial.collection_changed(atoms.size())
		return
	finish_button.disabled = atoms.is_empty()
	hint_label.text = "Pohyb: WASD / šípky alebo podrž ľavé tlačidlo myši.\nOranžový otvor mieri za kurzorom. Chráň vrecko pred čiernymi guľami."
	if atoms.size() >= capacity:
		hint_label.text += "\nVrecko je plné. Pokračuj k skladaniu."

func _show_handoff(atoms: Array[Dictionary]) -> void:
	assembly_atoms = atoms.duplicate(true)
	map_page.hide()
	preview_background.show()
	preview_page.show()
	preview_page.begin(assembly_atoms)
	if tutorial_active:
		tutorial.start_assembly(preview_page)
	else:
		save_service.entry_stage = ""

func _return_to_map() -> void:
	preview_page.hide()
	preview_background.hide()
	map_page.show()
	assembly_atoms.clear()
	collection_map.resume_collection()

func add_label(parent: Node, text: String, size: int, color := Color("edf3fc")) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color("09101a"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label
