extends Control
const UI = preload("res://scripts/workspace_ui.gd")
const MapScene = preload("res://scenes/collection_map.tscn")
const CollectionMap = preload("res://scripts/collection_map.gd")
const BossHUD = preload("res://scripts/boss_hud.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Research = preload("res://scripts/research.gd")
const LabScene = preload("res://scenes/laboratory.tscn")
const SaveService = preload("res://scripts/save_service.gd")
const HelpDialog = preload("res://scripts/help_dialog.gd")
const DiscoveryNotice = preload("res://scripts/discovery_notice.gd")
const GarageScene = preload("res://scenes/robot_garage.tscn")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const DebugMenu = preload("res://scripts/debug_menu.gd")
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
const AmmoSelector = preload("res://scripts/ammo_selector.gd")
var ammo_selector: AmmoSelector
var finish_button: Button
var map_page: Control
var field_hud := Control.new()
var preview_page: VBoxContainer
var last_assembly_result: Dictionary = {}
var screen: Control
var preview_background: ColorRect
var garage: Control
var garage_origin: Control
const ShopPage = preload("res://scripts/shop_page.gd")
var shop_page: ShopPage
var workspace_tabs: HBoxContainer
var lab_tab: Button
var garage_tab: Button
var shop_tab: Button
var pause_menu: Control
var debug_menu: DebugMenu
const AbilityIcon = preload("res://scripts/ability_icon.gd")
var ability_label: Label
var ability_icon: AbilityIcon
var water_mission_label: Label
var water_quest_marker: Label
var water_quest_toast: PanelContainer
var water_quest_toast_label: Label
var water_toast_left := 0.0
var tutorial: Tutorial
var tutorial_active := false
var tutorial_laboratory: TutorialLaboratory
var health_status: VBoxContainer
var health_hearts: Array[Label] = []
var collection_over: ColorRect
var boss_victory: ColorRect
var boss_test_button: Button
var boss_hud := BossHUD.new()
var boss_card: CenterContainer
var boss_skip: Button
var shutdown_caption: PanelContainer

func _ready() -> void:
	TranslationServer.set_locale("sk")
	var loaded: Dictionary = save_service.load_progress() if persistence_enabled and not start_tutorial else {"status": "missing"}
	if loaded.has("data"):
		inventory.stock = loaded.data.inventory
		inventory.measurements = loaded.data.measurements
		inventory.expected_products = loaded.data.expected_products
		inventory.robot_module = loaded.data.get("robot_module", "")
		inventory.robot_weapon = loaded.data.robot_weapon
		inventory.water_rifle_unlocked = loaded.data.water_rifle_unlocked
		research.boss_wreck = loaded.data.boss_wreck
		inventory.water_quest_started = loaded.data.water_quest_started
		inventory.cart_quest_started = loaded.data.cart_quest_started
		inventory.cart_delivery = loaded.data.cart_delivery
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
	field_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_page.add_child(field_hud)
	field_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var map_actions := UI.game_actions(field_hud)
	map_actions.row.position = Vector2(16, 16)
	for button in [map_actions.menu, map_actions.help, map_actions.collection]:
		button.focus_mode = Control.FOCUS_NONE
	map_actions.menu.pressed.connect(_open_menu)
	map_actions.collection.pressed.connect(_open_collection)
	water_mission_label = UI.label(field_hud, "", 13, UI.MINT)
	water_mission_label.position = Vector2(16, 67)
	_build_water_quest_hud()
	var map_status := UI.column(field_hud, 4)
	map_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_status.offset_left = -316
	map_status.offset_right = -20
	map_status.offset_top = 16
	health_status = UI.column(map_status, 0)
	health_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_row := UI.row(health_status, 6)
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_row.alignment = BoxContainer.ALIGNMENT_END
	for index in CollectionMap.MAX_LIVES:
		health_hearts.append(UI.label(health_row, "♥", 21, Color("f47c89")))
	cargo_label = add_label(map_status, "", 15, UI.TEXT)
	cargo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_selector = AmmoSelector.new()
	field_hud.add_child(ammo_selector)
	ammo_selector.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	ammo_selector.offset_left = -102
	ammo_selector.offset_right = -12
	ammo_selector.offset_top = -105
	ammo_selector.offset_bottom = 105
	var ability_hud := UI.column(field_hud, 3)
	ability_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	ability_hud.offset_left = -102
	ability_hud.offset_right = 102
	ability_hud.offset_top = -115
	ability_hud.offset_bottom = -18
	ability_icon = AbilityIcon.new()
	ability_icon.custom_minimum_size = Vector2(76, 76)
	ability_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ability_hud.add_child(ability_icon)
	ability_label = UI.label(ability_hud, "", 13, UI.MINT, true)
	ability_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finish_button = Button.new()
	finish_button.text = "K skladaniu  →"
	finish_button.focus_mode = Control.FOCUS_NONE
	field_hud.add_child(finish_button)
	finish_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	finish_button.offset_left = -226
	finish_button.offset_right = -28
	finish_button.offset_top = -78
	finish_button.offset_bottom = -28
	finish_button.pressed.connect(func():
		if not tutorial_active or tutorial.can_finish_collection():
			collection_map.finish_collection()
	)
	UI.primary(finish_button)
	_build_preview(screen)
	laboratory = LabScene.instantiate()
	laboratory.theme = UI.theme()
	screen.add_child(laboratory)
	laboratory.setup(inventory, research)
	laboratory.garage_requested.connect(_open_garage)
	# One collection window shared by assembly, notifications and the laboratory.
	laboratory.discovery.reparent(screen)
	laboratory.progress_changed.connect(_save_progress)
	laboratory.experiment_completed.connect(_complete_experiment)
	laboratory.menu_requested.connect(_open_menu)
	laboratory.hide()
	_build_map_controls(map_actions.help)
	_build_collection_over()
	_build_boss_controls()
	_start_collection_map(loaded.get("data", {}).get("field_position", Vector2.INF))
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
	tutorial.completed.connect(_finish_tutorial.bind(true))
	tutorial.skip_requested.connect(_finish_tutorial)
	tutorial.garage_requested.connect(_open_garage)
	tutorial_layer.add_child(tutorial)
	laboratory.discovery.entry_selected.connect(tutorial.collection_entry_selected)
	laboratory.discovery.visibility_changed.connect(func():
		tutorial.collection_visibility_changed(laboratory.discovery.visible)
	)
	laboratory.discovery.visibility_changed.connect(_sync_collection_controls)
	map_help.visibility_changed.connect(_sync_collection_controls)
	var garage_layer := CanvasLayer.new()
	garage_layer.layer = 27
	add_child(garage_layer)
	garage = GarageScene.instantiate()
	garage.hide()
	garage_layer.add_child(garage)
	garage.module_changed.connect(_robot_module_changed)
	garage.weapon_changed.connect(_robot_module_changed)
	garage.return_requested.connect(_close_garage)
	garage.new_collection_requested.connect(_new_collection)
	_build_workspace_tabs()
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 30
	add_child(menu_layer)
	pause_menu = PauseMenu.new()
	pause_menu.persistence_enabled = persistence_enabled
	pause_menu.opening.connect(_prepare_menu)
	pause_menu.robot_requested.connect(_open_garage)
	pause_menu.new_game_requested.connect(_request_new_game)
	pause_menu.main_menu_requested.connect(_show_main_menu)
	menu_layer.add_child(pause_menu)
	if OS.is_debug_build():
		debug_menu = DebugMenu.new()
		debug_menu.open_requested.connect(_open_debug_menu)
		debug_menu.skip_boss_requested.connect(_debug_skip_boss)
		debug_menu.stock_requested.connect(_debug_add_stock)
		menu_layer.add_child(debug_menu)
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

func _process(delta: float) -> void:
	_refresh_workspace_tabs()
	if not map_page.visible:
		return
	_refresh_boss_test_button()
	boss_hud.track(collection_map)
	if boss_victory.visible:
		_update_boss_victory()
	_update_water_marker()
	_update_water_mission_label()
	if water_toast_left > 0.0:
		water_toast_left = maxf(0.0, water_toast_left - delta)
		water_quest_toast.visible = water_toast_left > 0.0
	var ability: Dictionary = Abilities.MODULES.get(inventory.robot_module, {})
	var remaining: float = collection_map.ability_cooldown
	ability_icon.update_display(inventory.robot_module, 0.0 if ability.is_empty() else remaining, collection_map.ability_cooldown_total)
	ability_label.text = "Prázdny slot" if ability.is_empty() else "%s  ·  Medzerník" % ability.name

func _open_garage() -> void:
	if garage.visible:
		return
	if shop_page.visible:
		_open_laboratory_tab()
	for page in [laboratory, preview_page, tutorial_laboratory, map_page]:
		if is_instance_valid(page) and page.visible:
			garage_origin = page
			break
	if garage_origin == null:
		return
	var from_lab := garage_origin == laboratory
	var back_text := "← Laboratórium" if from_lab or garage_origin == tutorial_laboratory else "← Späť do hry"
	garage_origin.hide()
	pause_menu.set_process_input(false)
	discovery_notice.timer.paused = true
	garage.get_parent().layer = 24 if tutorial.step == Tutorial.Step.GARAGE and not tutorial.is_blocking() else 27
	garage.show_for(inventory, research, back_text, from_lab and not laboratory.experiment.is_running())
	if not tutorial.is_blocking():
		tutorial.module_changed(inventory.robot_module)
	_sync_collection_controls()

func _close_garage() -> void:
	if not garage.visible:
		return
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	garage.hide()
	garage_origin.show()
	garage_origin = null
	pause_menu.set_process_input(true)
	discovery_notice.timer.paused = laboratory.discovery.visible
	_sync_collection_controls()
	tutorial.garage_closed(inventory.robot_module)

func _build_workspace_tabs() -> void:
	shop_page = ShopPage.new()
	shop_page.configure(inventory, research.catalog)
	shop_page.purchase_requested.connect(_buy_shop_element)
	screen.add_child(shop_page)
	shop_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop_page.hide()
	var layer := CanvasLayer.new()
	layer.layer = 28
	add_child(layer)
	var overlay := Control.new()
	overlay.theme = UI.theme()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	workspace_tabs = UI.row(overlay, 8)
	workspace_tabs.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	workspace_tabs.offset_left = -158
	workspace_tabs.offset_right = 158
	workspace_tabs.offset_top = 18
	workspace_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	lab_tab = _add_workspace_tab("Labák", _open_laboratory_tab)
	garage_tab = _add_workspace_tab("Garáž", _open_garage)
	shop_tab = _add_workspace_tab("Obchod", _open_shop_tab)
	workspace_tabs.hide()

func _add_workspace_tab(caption: String, action: Callable) -> Button:
	var button := UI.button(workspace_tabs, caption)
	button.custom_minimum_size = Vector2(96, 38)
	button.toggle_mode = true
	button.pressed.connect(action)
	return button

func _refresh_workspace_tabs() -> void:
	var in_lab := laboratory.visible
	var in_shop := shop_page.visible
	var in_garage := garage.visible and garage_origin == laboratory
	workspace_tabs.visible = not tutorial_active and (in_lab or in_shop or in_garage)
	discovery_notice.offset_top = 64 if workspace_tabs.visible else 16
	shop_tab.visible = inventory.shop_unlocked()
	garage_tab.disabled = laboratory.experiment.is_running()
	shop_tab.disabled = garage_tab.disabled
	lab_tab.set_pressed_no_signal(in_lab)
	garage_tab.set_pressed_no_signal(in_garage)
	shop_tab.set_pressed_no_signal(in_shop)

func _open_laboratory_tab() -> void:
	if garage.visible and garage_origin == laboratory:
		_close_garage()
	elif shop_page.visible:
		shop_page.hide()
		laboratory.show()

func _open_shop_tab() -> void:
	if not inventory.shop_unlocked() or laboratory.experiment.is_running():
		return
	_open_laboratory_tab()
	if laboratory.visible:
		laboratory.hide()
		shop_page.refresh()
		shop_page.show()

func _buy_shop_element(id: String) -> void:
	if shop_page.visible and inventory.buy(id):
		shop_page.refresh()
		laboratory.refresh()
		_save_progress()

func _robot_module_changed() -> void:
	collection_map.robot_module = inventory.robot_module
	collection_map.water_rifle_unlocked = inventory.water_rifle_unlocked
	collection_map.robot_weapon = inventory.robot_weapon
	laboratory.refresh()
	if not tutorial.is_blocking():
		tutorial.module_changed(inventory.robot_module)
	if not tutorial_active:
		_save_progress()

func _sync_collection_controls() -> void:
	collection_map.controls_blocked = garage.visible or tutorial.is_blocking() or laboratory.discovery.visible or map_help.visible or boss_victory.visible

func _tutorial_blocking_changed(_blocked: bool) -> void:
	_sync_collection_controls()
	if is_instance_valid(tutorial_laboratory):
		tutorial_laboratory.blocked_by_guide = tutorial.blocks_laboratory()
	if tutorial_active and map_page.visible:
		finish_button.disabled = not tutorial.can_finish_collection()

func _open_menu() -> void:
	pause_menu.open()

func _open_debug_menu() -> void:
	if tutorial_active or get_tree().paused:
		return
	_prepare_menu()
	debug_menu.open(inventory, research)

func _debug_skip_boss() -> void:
	if research.boss_wreck.is_finite():
		return
	collection_map.start_boss()
	if is_instance_valid(collection_map.boss):
		collection_map.boss.receive_hit(collection_map.boss.hp)
		debug_menu.refresh("Boss preskočený. Uhlík je odomknutý.")

func _debug_add_stock(item: Dictionary, amount: int) -> void:
	var id: String = item.id
	var total: int = inventory.stock[id] + inventory.sample.get(id, 0) + inventory.outlets.get(id, 0)
	var added := clampi(amount, 0, SaveService.MAX_PORTIONS - total)
	if added == 0:
		debug_menu.refresh("Zásoba dosiahla limit.")
		return
	if "C" in item.atoms and "C" not in research.available_elements:
		# Preserve the independent carbon unlock in the existing save format.
		research.legacy_carbon_unlocked = true
		research.unlock_carbon()
		_refresh_carbon_progress()
	if not inventory.shop_unlocked() and item.atoms.any(func(symbol): return inventory.shop_offers.has(symbol)):
		_debug_unlock_shop()
	inventory.credit({id: added})
	_discover_products({id: added}, false)
	laboratory.refresh()
	shop_page.refresh()
	if garage.visible:
		garage._sync_cards()
		garage._refresh()
	_refresh_workspace_tabs()
	_refresh_boss_test_button()
	_save_progress()
	debug_menu.refresh("Pridané: %s × %d" % [item.display_formula, added])

func _debug_unlock_shop() -> void:
	inventory.water_rifle_unlocked = true
	inventory.water_quest_started = true
	inventory.cart_quest_started = true
	inventory.cart_delivery.merge(Inventory.CART_QUOTA, true)
	collection_map.water_rifle_unlocked = true
	collection_map.water_quest_started = true
	collection_map.cart_quest_started = true
	var mission = collection_map.water_mission
	if is_instance_valid(mission) and not mission.delivered:
		mission.complete()
	var cart = collection_map.cart_mission
	if is_instance_valid(cart):
		cart.started = true
		cart.queue_redraw()
	_update_water_mission_label()
	_update_water_marker()

func _show_main_menu() -> void:
	_save_progress()
	var tree := get_tree()
	if tree.change_scene_to_file(TITLE_SCENE) == OK:
		tree.paused = false
	else:
		push_error("Hlavné menu sa nepodarilo otvoriť.")

func _prepare_menu() -> void:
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
	var movement := "Vysávač ovládaš pomocou WASD alebo šípok. Podrž pravé tlačidlo myši, aby sa pohyboval ku kurzoru. Predný otvor nasáva atómy do vrecka."
	var hazard := "Gama častica môže vrecko roztrhnúť. Atómy, ktoré uniknú cez trhlinu, môžeš znova nazbierať."
	var shooting := "Kolieskom vyber typ atómu z vrecka a ľavým klikom vystreľ. Vystrelený atóm môže zneškodniť gama časticu. Ak ju minie, zastaví sa na mape a môžeš ho znova nazbierať."
	if tutorial_active:
		map_help.open("Zber atómov", "\n\n".join([movement, shooting, hazard, "Riaď sa cieľom cvičenia. Keď máš tri O, klikni na K skladaniu."]))
		return
	hazard += " Zásah robota stojí jedno srdce. Zelený kríž obnoví srdce a modré vrecko opraví trhliny. Gama častice postupne pribúdajú. Zrýchľujú iba počas súboja s bossom."
	var gear := "V Menu → Robot potiahni odomknutú schopnosť do slotu. Použi ju medzerníkom. Kruh okolo ikony ukazuje čas do ďalšieho použitia."
	var water := "Po objavení H₂O sa pri značke ? priblíž k robotovi. Vystreľ dva H a jeden O do vnútorného kruhu vodnej stanice. Keď sa poskladajú, vojdi do stanice a ľavým klikom pošli hotovú vodu k robotovi. Ak ju rozbije gama častica, môžeš poslať ďalšiu. Po doručení v garáži potiahni kartu Vodná puška do slotu zbrane. V teréne ju klávesom R vysunieš alebo schováš. Každý výstrel vody spotrebuje 2 H a 1 O z vrecka."
	var goal := "Naraz unesieš %d atómov. Keď máš potrebné atómy, klikni na K skladaniu." % collection_map.capacity
	var boss_tip := "Keď máš v zásobe Mg, S a Fe, môžeš spustiť súboj so Železným strážcom. Desať zásahov z vodnej pušky ho úplne zastaví. Keď sa objavia fialové pruhy, uhni nabok. Po šiestom zásahu už strážca mieri priamo."
	map_help.open("Zber atómov", "\n\n".join([movement, shooting, hazard, gear, water, boss_tip, goal]))

func _request_new_game() -> void:
	reset_confirmation.popup_centered(Vector2i(540, 180))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_save_progress()

func _save_progress() -> void:
	if not persistence_enabled:
		return
	save_service.field_position = collection_map.collector.position if not tutorial_active and collection_map.lives > 0 else Vector2.INF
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
	var previous_position: Vector2 = save_service.field_position
	save_service.entry_stage = "tutorial"
	save_service.field_position = Vector2.INF
	if persistence_enabled and not save_service.reset_progress(fresh_inventory, fresh_research):
		save_service.entry_stage = previous_entry
		save_service.field_position = previous_position
		save_label.text = "Reset sa nepodarilo uložiť. Aktuálna hra ostáva zachovaná."
		return
	inventory = fresh_inventory
	research = fresh_research
	shop_page.inventory = inventory
	water_toast_left = 0.0
	water_quest_toast.hide()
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
	_start_new_collection()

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
	preview_page.completed.connect(_assembly_completed)
	preview_page.collection_requested.connect(_open_collection)
	preview_page.menu_requested.connect(_open_menu)
	preview_page.discovery_requested.connect(_open_discovery)
	preview_page.unstable_completed.connect(_record_unstable_discovery)
	preview_page.board.changed.connect(_discover_assembly)

func _record_unstable_discovery(id: String) -> void:
	if research.discover(id):
		_save_progress()

func _open_collection() -> void:
	laboratory.discovery.show_collection()

func _open_discovery(id: String) -> void:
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
			if substance.id == "water" and is_instance_valid(collection_map.water_mission):
				collection_map.water_mission.reveal()
				_update_water_mission_label()
	if changed and checkpoint:
		laboratory.refresh()
		_save_progress()

func _assembly_completed(result: Dictionary) -> void:
	if reward_claimed or not preview_page.visible or not preview_page.board.graph.finalized:
		return
	reward_claimed = true
	if tutorial_active:
		tutorial.finish_assembly(result.products.get(TutorialContent.OXYGEN_ID, 0))
		return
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
	research.discover(TutorialContent.OXYGEN_ID)
	tutorial_laboratory = TutorialLaboratory.new()
	tutorial_laboratory.oxygen_portions = oxygen_portions
	tutorial_laboratory.theme = UI.theme()
	tutorial_laboratory.menu_requested.connect(_open_menu)
	tutorial_laboratory.collection_requested.connect(_open_collection)
	screen.add_child(tutorial_laboratory)
	tutorial_laboratory.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tutorial.start_laboratory(tutorial_laboratory)

func _finish_tutorial(practice_blink := false) -> void:
	tutorial.stop()
	if not tutorial_active:
		return
	if garage.visible:
		_close_garage()
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	tutorial_active = false
	save_service.entry_stage = "collection"
	_start_new_collection()
	if practice_blink:
		tutorial.start_field(collection_map)

func _new_collection() -> void:
	if garage.visible and garage_origin == laboratory and not laboratory.experiment.is_running():
		_close_garage()
		_start_new_collection(collection_map.collector.position)
	elif map_page.visible and collection_over.visible:
		_start_new_collection()

func _start_new_collection(starting_position := Vector2.INF) -> void:
	if is_instance_valid(tutorial_laboratory):
		screen.remove_child(tutorial_laboratory)
		tutorial_laboratory.queue_free()
		tutorial_laboratory = null
	laboratory._reset_experiment()
	laboratory.close_dialogs()
	inventory.return_sample()
	laboratory.hide()
	shop_page.hide()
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
	boss_victory.hide()
	_start_collection_map(starting_position, remaining, cooldown_total)
	if tutorial_active:
		tutorial.start_collection(collection_map)
	_save_progress()

func _start_collection_map(starting_position := Vector2.INF, remaining := 0.0, cooldown_total := Abilities.COOLDOWN) -> void:
	health_status.visible = not tutorial_active
	ammo_selector.visible = not tutorial_active
	ability_icon.get_parent().visible = not tutorial_active
	collection_map = MapScene.instantiate()
	collection_map.ammo_selected.connect(_update_ammo)
	collection_map.robot_module = inventory.robot_module
	collection_map.water_rifle_unlocked = inventory.water_rifle_unlocked
	collection_map.robot_weapon = inventory.robot_weapon
	collection_map.water_recipe_known = research.researched.has("water")
	collection_map.water_quest_started = inventory.water_quest_started
	collection_map.cart_quest_started = inventory.cart_quest_started
	collection_map.cart_delivery = inventory.cart_delivery
	collection_map.ability_cooldown = remaining
	collection_map.ability_cooldown_total = cooldown_total
	collection_map.available_elements = research.available_elements.duplicate()
	collection_map.tutorial_mode = tutorial_active
	collection_map.starting_position = starting_position
	collection_map.cargo_changed.connect(_update_cargo)
	collection_map.collection_finished.connect(_show_handoff)
	collection_map.health_changed.connect(_update_health)
	collection_map.robot_destroyed.connect(_show_collection_over)
	collection_map.water_rifle_earned.connect(_unlock_water_rifle)
	collection_map.water_quest_accepted.connect(_accept_water_quest)
	collection_map.cart_quest_accepted.connect(_accept_cart_quest)
	collection_map.cart_delivery_changed.connect(_update_cart_delivery)
	collection_map.boss_defeated.connect(_finish_boss)
	add_child(collection_map)
	if research.boss_wreck.is_finite():
		collection_map.start_boss(research.boss_wreck)
	_refresh_boss_test_button()
	_update_water_mission_label()

func _unlock_water_rifle() -> void:
	inventory.water_rifle_unlocked = true
	_update_water_mission_label()
	_show_water_toast("Vodná puška odomknutá\nNasaď ju v Menu → Robot a vysuň klávesom R.")
	_save_progress()

func _accept_water_quest() -> void:
	inventory.water_quest_started = true
	_update_water_mission_label()
	_show_water_toast("Nová úloha\nPomôž robotovi")
	_save_progress()

func _accept_cart_quest() -> void:
	inventory.cart_quest_started = true
	_update_water_mission_label()
	_show_water_toast("Nová úloha\nNaplň vozík")
	_save_progress()

func _update_cart_delivery() -> void:
	_update_water_mission_label()
	if inventory.shop_unlocked():
		_show_water_toast("Úloha splnená\nObchod odomknutý")
	_save_progress()

func _update_water_mission_label() -> void:
	var mission = collection_map.water_mission
	if inventory.water_rifle_unlocked and not inventory.shop_unlocked() and not tutorial_active:
		water_mission_label.show()
		var counts: Dictionary = inventory.cart_delivery
		water_mission_label.text = "Naplň vozík\n%d/2 H  ·  %d/2 O  ·  %d/2 H₂O" % [counts.H, counts.O, counts.water] if inventory.cart_quest_started else "Pri značke ? nájdeš robota s vozíkom."
		return
	water_mission_label.visible = is_instance_valid(mission) and mission.available and not mission.delivered
	if not water_mission_label.visible:
		return
	if not mission.quest_started:
		water_mission_label.text = "Pri značke ? sa priblíž k robotovi."
		return
	if mission.has_prepared_water():
		water_mission_label.text = "Pomôž robotovi\nVojdi do stanice a ľavým klikom pošli vodu."
		return
	var hydrogen := int(mission.ingredients[1] != null) + int(mission.ingredients[2] != null)
	var oxygen := int(mission.ingredients[0] != null)
	water_mission_label.text = "Pomôž robotovi\nVystreľ atómy do stanice: %d/2 H, %d/1 O." % [hydrogen, oxygen]


func _build_water_quest_hud() -> void:
	water_quest_marker = UI.label(field_hud, "", 30, Color("f6c563"), true)
	water_quest_marker.custom_minimum_size = Vector2(34, 41)
	water_quest_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	water_quest_marker.add_theme_constant_override("outline_size", 7)
	water_quest_marker.add_theme_color_override("font_outline_color", Color("151322"))
	water_quest_marker.hide()
	water_quest_toast = UI.panel(field_hud, UI.PANEL, 12, 12)
	water_quest_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	water_quest_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	water_quest_toast.offset_left = -205
	water_quest_toast.offset_right = 205
	water_quest_toast.offset_top = 126
	water_quest_toast_label = UI.label(water_quest_toast, "", 17, Color("f6c563"), true)
	water_quest_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	water_quest_toast.hide()

func _show_water_toast(message: String) -> void:
	water_quest_toast_label.text = message
	water_toast_left = 6.0
	water_quest_toast.show()

func _update_water_marker() -> void:
	var mission = collection_map.water_mission
	var cart = collection_map.cart_mission
	var target: Vector2
	var marker: String
	var marker_offset := Vector2.UP * 74.0
	if is_instance_valid(mission) and mission.available and not mission.delivered:
		target = mission.station if mission.quest_started else mission.receiver
		marker = "!" if mission.quest_started else "?"
		if mission.quest_started:
			marker_offset = Vector2(70, -53)
	elif is_instance_valid(cart) and not inventory.shop_unlocked():
		target = cart.position + (cart.cart_offset if cart.started else Vector2.ZERO)
		marker = "!" if cart.started else "?"
	else:
		water_quest_marker.hide()
		return
	water_quest_marker.show()
	var destination: Vector2 = collection_map.get_global_transform_with_canvas() * (target + marker_offset)
	var center := map_page.size * 0.5
	var travel := destination - center
	var half_bounds := (center - Vector2(92, 111)).max(Vector2.ONE)
	var ratio := maxf(absf(travel.x) / half_bounds.x, absf(travel.y) / half_bounds.y)
	water_quest_marker.text = marker
	water_quest_marker.position = center + travel / maxf(1.0, ratio) - water_quest_marker.custom_minimum_size * 0.5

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

func _build_boss_controls() -> void:
	field_hud.add_child(boss_hud)
	boss_test_button = UI.button(field_hud, "SPUSTIŤ BOSSA")
	boss_test_button.name = "TestBoss"
	boss_test_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	boss_test_button.offset_left = -158
	boss_test_button.offset_right = -20
	boss_test_button.offset_top = 82
	boss_test_button.offset_bottom = 116
	boss_test_button.pressed.connect(func():
		if _can_start_boss() and map_page.visible and not collection_map.controls_blocked:
			collection_map.start_boss()
			_refresh_boss_test_button()
	)
	boss_victory = ColorRect.new()
	boss_victory.color = Color(0.035, 0.07, 0.10, 0.64)
	boss_victory.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_page.add_child(boss_victory)
	boss_victory.visibility_changed.connect(func():
		field_hud.visible = not boss_victory.visible
		save_label.visible = not boss_victory.visible
	)
	shutdown_caption = UI.panel(boss_victory, UI.PANEL, 13, 14)
	shutdown_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	shutdown_caption.offset_left = -256
	shutdown_caption.offset_right = 256
	shutdown_caption.offset_top = 24
	var lines := UI.column(shutdown_caption, 2)
	var caption := UI.label(lines, "Korózia železa", 19, UI.MINT, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fact := UI.label(lines, "Vo vlhkom vzduchu železo reaguje s kyslíkom a hrdzavie.", 16)
	fact.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_skip = UI.button(boss_victory, "Preskočiť animáciu")
	boss_skip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	boss_skip.offset_left = -102
	boss_skip.offset_right = 102
	boss_skip.offset_top = -76
	boss_skip.offset_bottom = -31
	boss_skip.pressed.connect(func():
		collection_map.boss.advance_rust(CollectionMap.GammaBoss.RUST_TIME)
		_update_boss_victory()
	)
	boss_card = CenterContainer.new()
	boss_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boss_victory.add_child(boss_card)
	var contents := UI.column(UI.panel(boss_card, UI.PANEL, 26, 22), 14)
	var title := UI.label(contents, "Gratulujeme!", 28, UI.MINT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var result := UI.label(contents, "Zastavil si Železného strážcu a dokončil demo.", 17, UI.TEXT)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var reward := UI.row(UI.panel(contents, UI.CANVAS, 14, 14), 14)
	var carbon := UI.label(UI.panel(reward, UI.CARD, 10, 10), "C", 30, Color("c5dcf4"), true)
	carbon.custom_minimum_size.x = 40
	carbon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var description := UI.column(reward, 3)
	description.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(description, "Odomknutý prvok · Uhlík", 18, UI.MINT, true)
	UI.label(description, "Pozbieraj ho na mape a skús poskladať CO₂.", 15)
	var actions := UI.row(contents, 10)
	var exit_button := UI.button(actions, "Ukončiť hru")
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_button.pressed.connect(func(): get_tree().quit())
	var continue_button := UI.button(actions, "Pokračovať")
	continue_button.name = "ContinueAfterBoss"
	continue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.primary(continue_button)
	continue_button.pressed.connect(func():
		boss_victory.hide()
		_sync_collection_controls()
	)
	boss_victory.hide()

func _update_boss_victory() -> void:
	var boss: CollectionMap.GammaBoss = collection_map.boss
	var elapsed := boss.rust_elapsed
	# Keep the shutdown visible even when the last water hit landed off screen.
	var focus := smoothstep(0.0, 0.8, elapsed) * (1.0 - smoothstep(boss.RUST_TIME - 0.85, boss.RUST_TIME, elapsed))
	collection_map.camera.position = (boss.position - collection_map.collector.position) * focus
	boss_victory.color.a = 0.68 * smoothstep(boss.RUST_TIME - 0.65, boss.RUST_TIME, elapsed)
	boss_card.visible = elapsed >= boss.RUST_TIME
	boss_skip.visible = not boss_card.visible
	shutdown_caption.visible = not boss_card.visible
	shutdown_caption.modulate.a = smoothstep(0.0, 0.5, elapsed) * (1.0 - smoothstep(boss.RUST_TIME - 0.7, boss.RUST_TIME, elapsed))

func _can_start_boss() -> bool:
	return not tutorial_active and collection_map.active and inventory.has_boss_elements() and not is_instance_valid(collection_map.boss)

func _refresh_boss_test_button() -> void:
	boss_test_button.visible = _can_start_boss()

func _finish_boss(at: Vector2) -> void:
	research.record_boss_defeat(at)
	_refresh_carbon_progress()
	boss_victory.visible = map_page.visible and collection_map.active
	if boss_victory.visible:
		boss_hud.hide()
		_update_boss_victory()
	_sync_collection_controls()
	_save_progress()

func _refresh_carbon_progress() -> void:
	collection_map.unlock_field_carbon()
	preview_page.board.graph.configure_elements(research.available_elements)
	preview_page.configure_goals(research)
	laboratory.refresh()

func _show_collection_over() -> void:
	tutorial.stop()
	finish_button.disabled = true
	map_help.hide()
	collection_over.show()
	_save_progress()

func _update_ammo(index: int) -> void:
	ammo_selector.update_ammo(collection_map.ammo_types, index, not collection_map.robot_weapon.is_empty(), collection_map.weapon_active)

func _update_cargo(atoms: Array[Dictionary], capacity: int) -> void:
	_update_ammo(collection_map.ammo_index)
	var counts := {}
	for atom in atoms:
		counts[atom.element] = counts.get(atom.element, 0) + 1
	var parts := PackedStringArray()
	for symbol in collection_map.available_elements:
		parts.append("%s %d" % [symbol, counts.get(symbol, 0)])
	cargo_label.text = "Vrecko   %s  ·  %d / %d" % ["  ".join(parts), atoms.size(), capacity]
	if tutorial_active:
		if not atoms.is_empty():
			ammo_selector.show()
		if tutorial:
			tutorial.collection_changed(atoms.size())
		finish_button.disabled = not is_instance_valid(tutorial) or not tutorial.can_finish_collection()
		return
	_update_water_mission_label()
	finish_button.disabled = atoms.is_empty()

func _show_handoff(atoms: Array[Dictionary]) -> void:
	assembly_atoms = atoms.duplicate(true)
	map_page.hide()
	preview_background.show()
	preview_page.show()
	preview_page.begin(assembly_atoms)
	if tutorial_active:
		tutorial.start_assembly(preview_page)
	else:
		tutorial.stop()
		save_service.entry_stage = ""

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
