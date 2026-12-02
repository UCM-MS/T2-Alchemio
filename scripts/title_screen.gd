extends Control

const UI = preload("res://scripts/workspace_ui.gd")
const GameSettings = preload("res://scripts/game_settings.gd")
const SaveService = preload("res://scripts/save_service.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Research = preload("res://scripts/research.gd")
const GAME_SCENE := "res://scenes/main.tscn"
const NEW_GAME_SCENE := "res://scenes/new_game.tscn"

var save_service := SaveService.new()
var continue_button: Button
var status_label: Label
var reset_dialog: ConfirmationDialog

func _ready() -> void:
	TranslationServer.set_locale("sk")
	theme = UI.theme()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("09131e"), Color("17332f")])
	var backdrop := GradientTexture2D.new()
	backdrop.gradient = gradient
	backdrop.fill_from = Vector2(0.06, 0.1)
	backdrop.fill_to = Vector2(1.0, 0.94)
	var background := TextureRect.new()
	background.texture = backdrop
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var columns := UI.row(center, 64)
	var content := UI.column(columns, 22)
	content.custom_minimum_size.x = 354
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var heading := UI.column(content, 6)
	UI.label(heading, "Alchemio", 66, UI.TEXT, true)
	var summary := UI.label(heading, "Zbieraj atómy, skladaj molekuly a skúmaj ich v laboratóriu.", 17, UI.MUTED)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var actions := UI.column(content, 9)
	continue_button = UI.button(actions, "Pokračovať")
	continue_button.pressed.connect(_continue_game)
	var new_game_button := UI.button(actions, "Nová hra")
	new_game_button.pressed.connect(_request_new_game)
	var settings_button := UI.button(actions, "Nastavenia")
	var exit_button := UI.button(actions, "Ukončiť hru")
	for button in [continue_button, new_game_button, settings_button, exit_button]:
		button.custom_minimum_size.y = 46
		button.add_theme_font_size_override("font_size", 17)
	status_label = UI.label(content, "", 14, UI.MUTED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	reset_dialog = UI.confirmation(self, "Nová hra?", "Vymaže sa existujúci uložený postup.", "Začať odznova")
	reset_dialog.confirmed.connect(_reset_and_start)
	var exit_dialog := UI.exit_confirmation(self)
	exit_button.pressed.connect(func(): UI.popup_confirmation(exit_dialog))
	var settings_dialog := AcceptDialog.new()
	settings_dialog.title = "Nastavenia"
	settings_dialog.ok_button_text = "Hotovo"
	UI.style_menu_dialog(settings_dialog)
	add_child(settings_dialog)
	var settings_panel := GameSettings.new()
	settings_panel.custom_minimum_size.x = 350
	settings_dialog.add_child(settings_panel)
	settings_button.pressed.connect(func():
		settings_panel.sync_fullscreen()
		settings_dialog.popup_centered()
	)

	var emblem_texture := load("res://assets/title_emblem.png") as Texture2D
	if emblem_texture:
		var art := MarginContainer.new()
		art.custom_minimum_size = Vector2(516, 434)
		for side in ["left", "top", "right", "bottom"]:
			art.add_theme_constant_override("margin_" + side, 22)
		columns.add_child(art)
		var emblem := TextureRect.new()
		emblem.texture = emblem_texture
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.add_child(emblem)
		art.visible = size.x >= 980.0
		resized.connect(func(): art.visible = size.x >= 980.0)

	_update_save_state()
	var primary := new_game_button if continue_button.disabled else continue_button
	UI.primary(primary)
	primary.grab_focus()

func _update_save_state() -> String:
	var loaded := save_service.load_progress()
	continue_button.disabled = not loaded.has("data")
	continue_button.tooltip_text = "Uložená hra nie je dostupná." if continue_button.disabled else ""
	if loaded.has("data") and loaded.data.entry_stage == "tutorial":
		continue_button.tooltip_text = "Cvičenie sa spustí od začiatku."
	_show_status("Uloženú hru sa nepodarilo načítať." if loaded.status == "invalid" else "")
	return loaded.status

func _show_status(message: String) -> void:
	status_label.text = message
	status_label.visible = not message.is_empty()

func _continue_game() -> void:
	_update_save_state()
	if not continue_button.disabled:
		_start_game(GAME_SCENE)

func _request_new_game() -> void:
	if _update_save_state() == "missing":
		_start_game(NEW_GAME_SCENE)
	else:
		UI.popup_confirmation(reset_dialog)

func _reset_and_start() -> void:
	save_service.entry_stage = "tutorial"
	if save_service.reset_progress(Inventory.new(), Research.new()):
		_start_game(NEW_GAME_SCENE)
	else:
		_show_status("Novú hru sa nepodarilo uložiť.")

func _start_game(scene_path: String) -> void:
	if get_tree().change_scene_to_file(scene_path) != OK:
		_show_status("Hru sa nepodarilo spustiť.")
