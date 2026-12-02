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
const Abilities = preload("res://scripts/robot_abilities.gd")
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
var finish_button: Button
var map_page: Control
var preview_page: VBoxContainer
var last_assembly_result: Dictionary = {}
var screen: Control
var preview_background: ColorRect
var robot_dialog: AcceptDialog
var ability_label: Label
var ability_bar: ProgressBar
var health_hearts: Array[Label] = []
var collection_over: ColorRect

func _ready() -> void:
	TranslationServer.set_locale("sk")
	var loaded: Dictionary = save_service.load_progress() if persistence_enabled else {"status": "missing"}
	if loaded.has("data"):
		inventory.stock = loaded.data.inventory
		inventory.robot_module = loaded.data.get("robot_module", "")
		research.researched = loaded.data.researched
		research.completed_experiments = loaded.data.completed_experiments
		research.legacy_carbon_unlocked = loaded.data.legacy_carbon_unlocked
		research.available_elements = loaded.data.available_elements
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
	UI.nav(map_nav, "Hracia plocha")
	var ability_panel := UI.panel(map_page, UI.PANEL, 14, 17)
	ability_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	ability_panel.offset_left = -320
	ability_panel.offset_right = -16
	ability_panel.offset_top = 94
	var ability_column := UI.column(ability_panel, 6)
	ability_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_row := UI.row(ability_column, 6)
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_title := UI.label(health_row, "ŽIVOTY", 13, UI.MUTED, true)
	health_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index in CollectionMap.MAX_LIVES:
		health_hearts.append(UI.label(health_row, "♥", 21, Color("f47c89")))
	UI.divider(ability_column)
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
	var hint_panel := UI.panel(map_page, UI.PANEL, 11, 14)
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
	laboratory.new_game_requested.connect(_request_new_game)
	laboratory.robot_requested.connect(_show_robot)
	laboratory.hide()
	_start_collection_map()
	_build_save_controls()
	_build_collection_over()
	robot_dialog = RobotDialog.new()
	robot_dialog.theme = UI.theme()
	screen.add_child(robot_dialog)
	robot_dialog.module_changed.connect(_robot_module_changed)
	robot_dialog.visibility_changed.connect(_robot_dialog_visibility_changed)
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
	# Existing saves can contain portions that were never manually researched.
	var owned: Dictionary = inventory.stock.duplicate(true)
	for id in owned:
		if owned[id] <= 0:
			owned.erase(id)
	_discover_products(owned)
	if loaded.has("data"):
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

func _robot_dialog_visibility_changed() -> void:
	collection_map.controls_blocked = robot_dialog.visible
	collection_map.following_mouse = false

func _build_save_controls() -> void:
	save_label = add_label(screen, "", 10, Color("a5b4cb"))
	save_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	save_label.offset_left = -700
	save_label.offset_right = -25
	save_label.offset_top = -18
	save_label.offset_bottom = -4
	save_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var map_header := VBoxContainer.new()
	map_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_header.position = Vector2(16, 86)
	map_header.add_theme_constant_override("separation", 10)
	map_page.add_child(map_header)
	UI.label(map_header, "Zber atómov", 34, UI.TEXT, true)
	var actions := UI.row(map_header, 8)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var reset_button := UI.button(actions, "Nová hra")
	reset_button.name = "ResetGameButton"
	reset_button.pressed.connect(_request_new_game)
	map_help = HelpDialog.new()
	screen.add_child(map_help)
	var help_button := UI.button(actions, "Pomoc")
	var robot_button := UI.button(actions, "Robot")
	robot_button.focus_mode = Control.FOCUS_NONE
	robot_button.pressed.connect(_show_robot)
	help_button.pressed.connect(func(): map_help.open("Zber atómov", "Pohybuj sa pomocou WASD, šípok alebo podržaním ľavého tlačidla myši. Oranžový otvor mieri za kurzorom a nasáva atómy do vrecka. Naraz ich unesie %d.\n\nČierna guľa roztrhne vrecko alebo pri zásahu do robota odoberie srdce. Zelený kríž obnoví jedno srdce. Modré vrecko nahradí poškodené vrecko a všetky atómy z neho si ponecháš. Čierne gule sa každých 10 sekúnd zrýchlia a postupne pribúdajú častejšie.\n\nTlačidlo K skladaniu otvorí pracovnú plochu, kde spojíš atómy chemickými väzbami. Pred dokončením sa môžeš vrátiť k zberu. Rozpracovaný zber a skladanie sa po zatvorení hry neobnovia." % collection_map.capacity))
	reset_confirmation = ConfirmationDialog.new()
	reset_confirmation.exclusive = true
	reset_confirmation.title = "Nová hra?"
	reset_confirmation.dialog_text = "Vymaže sa zásoba, objavy, dokončené pokusy aj otvorené prvky.\nRozpracovaný zber a skladanie sa zahodia."
	reset_confirmation.ok_button_text = "Začať odznova"
	reset_confirmation.cancel_button_text = "Zrušiť"
	reset_confirmation.confirmed.connect(_reset_game)
	screen.add_child(reset_confirmation)

func _request_new_game() -> void:
	reset_confirmation.popup_centered(Vector2i(540, 180))

func _save_progress() -> void:
	if not persistence_enabled:
		return
	var success: bool = save_service.save_progress(inventory, research)
	save_label.text = "Uložené · rozpracovaný zber a skladanie sa neukladajú" if success else "Uloženie zlyhalo · pokrok zatiaľ iba v tejto hre"
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		save_label.text = "Prehliadač nepovolil trvalé uloženie · pokrok iba v tejto hre"

func _reset_game() -> void:
	var fresh_inventory = Inventory.new()
	var fresh_research = Research.new()
	if persistence_enabled and not save_service.reset_progress(fresh_inventory, fresh_research):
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
	preview_page.board.graph.configure_elements(research.available_elements)
	preview_page.configure_goals(research)
	preview_page.return_requested.connect(_return_to_map)
	preview_page.completed.connect(_assembly_completed)
	preview_page.new_collection_requested.connect(_new_collection)
	preview_page.collection_requested.connect(_open_collection)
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
	if preview_page.board.graph.finalized:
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

func _new_collection() -> void:
	if not preview_page.board.graph.finalized and collection_map.lives > 0:
		return
	laboratory._reset_experiment()
	laboratory.close_dialogs()
	inventory.return_sample()
	laboratory.hide()
	reward_claimed = false
	assembly_atoms.clear()
	var remaining: float = collection_map.ability_cooldown
	var cooldown_total: float = collection_map.ability_cooldown_total
	finish_button.pressed.disconnect(collection_map.finish_collection)
	remove_child(collection_map)
	collection_map.queue_free()
	screen.remove_child(preview_page)
	preview_page.queue_free()
	preview_background.hide()
	_build_preview(screen)
	map_page.show()
	collection_over.hide()
	_start_collection_map(remaining, cooldown_total)
	_save_progress()

func _start_collection_map(remaining := 0.0, cooldown_total := Abilities.COOLDOWN) -> void:
	collection_map = MapScene.instantiate()
	collection_map.robot_module = inventory.robot_module
	collection_map.ability_cooldown = remaining
	collection_map.ability_cooldown_total = cooldown_total
	collection_map.available_elements = research.available_elements.duplicate()
	collection_map.cargo_changed.connect(_update_cargo)
	collection_map.collection_finished.connect(_show_handoff)
	collection_map.health_changed.connect(_update_health)
	collection_map.robot_destroyed.connect(_show_collection_over)
	finish_button.pressed.connect(collection_map.finish_collection)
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
