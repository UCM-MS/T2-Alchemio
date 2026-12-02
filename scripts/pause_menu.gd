extends Control

signal opening
signal robot_requested
signal new_game_requested
signal main_menu_requested

const UI = preload("res://scripts/workspace_ui.gd")
const GameSettings = preload("res://scripts/game_settings.gd")

var persistence_enabled := true
var settings_panel: GameSettings
var resume_button: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	var body := UI.column(panel, 16)
	UI.label(body, "Menu", 28, UI.TEXT, true)

	var settings_group := UI.column(body, 6)
	UI.label(settings_group, "Nastavenia", 16, UI.MINT, true)
	settings_panel = GameSettings.new()
	settings_panel.persistence_enabled = persistence_enabled
	settings_group.add_child(settings_panel)

	var actions := GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 10)
	actions.add_theme_constant_override("v_separation", 8)
	body.add_child(actions)
	var robot := UI.button(actions, "Robot")
	robot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	robot.pressed.connect(func():
		close()
		robot_requested.emit()
	)
	var new_game := UI.button(actions, "Nová hra")
	new_game.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_game.pressed.connect(func():
		close()
		new_game_requested.emit()
	)
	var menu_button := UI.button(actions, "Hlavné menu")
	menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var menu_dialog := UI.confirmation(self, "Vrátiť sa do hlavného menu?", "Rozpracovaný zber a skladanie sa zahodia.", "Hlavné menu")
	menu_dialog.confirmed.connect(main_menu_requested.emit)
	menu_button.pressed.connect(func(): UI.popup_confirmation(menu_dialog))
	var exit_button := UI.button(actions, "Ukončiť hru")
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var exit_dialog := UI.exit_confirmation(self, "Rozpracovaný zber a skladanie sa zahodia.")
	exit_button.pressed.connect(func(): UI.popup_confirmation(exit_dialog))
	resume_button = UI.button(body, "Pokračovať")
	resume_button.tooltip_text = "Pokračovať v hre (Esc)"
	UI.primary(resume_button)
	resume_button.pressed.connect(close)

func open() -> void:
	if visible or get_tree().paused:
		return
	opening.emit()
	settings_panel.sync_fullscreen()
	get_tree().paused = true
	show()
	resume_button.grab_focus()

func close() -> void:
	hide()
	get_tree().paused = false

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if visible:
			close()
		else:
			open()
