extends Control

signal opening
signal robot_requested
signal new_game_requested

const UI = preload("res://scripts/workspace_ui.gd")
const SETTINGS_PATH := "user://settings.cfg"

var persistence_enabled := true
var settings := ConfigFile.new()
var fullscreen: CheckButton
var volume_label: Label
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

	var settings_panel := UI.panel(body, UI.CANVAS, 12, 12)
	var controls := UI.column(settings_panel, 9)
	UI.label(controls, "Nastavenia", 16, UI.MINT, true)
	fullscreen = CheckButton.new()
	fullscreen.text = "Celá obrazovka"
	fullscreen.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	controls.add_child(fullscreen)
	var volume_row := UI.row(controls, 12)
	UI.label(volume_row, "Hlasitosť", 15)
	var volume := HSlider.new()
	volume.max_value = 100
	volume.step = 5
	volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	volume_row.add_child(volume)
	volume_label = UI.label(volume_row, "", 15, UI.MUTED)
	volume_label.custom_minimum_size.x = 50
	volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var actions := UI.row(body, 10)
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
	var exit_button := UI.button(actions, "Ukončiť hru")
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var exit_dialog := ConfirmationDialog.new()
	exit_dialog.exclusive = true
	exit_dialog.title = "Ukončiť hru?"
	exit_dialog.dialog_text = "Rozpracovaný zber a skladanie sa zahodia."
	if OS.has_feature("web"):
		exit_dialog.dialog_text += "\nHru znova spustíš obnovením stránky."
	exit_dialog.ok_button_text = "Ukončiť hru"
	exit_dialog.cancel_button_text = "Zrušiť"
	exit_dialog.confirmed.connect(func(): get_tree().quit())
	add_child(exit_dialog)
	exit_button.pressed.connect(func():
		exit_dialog.popup_centered()
		exit_dialog.get_cancel_button().grab_focus()
	)
	resume_button = UI.button(body, "Pokračovať")
	resume_button.tooltip_text = "Pokračovať v hre (Esc)"
	UI.primary(resume_button)
	resume_button.add_theme_color_override("font_focus_color", UI.BG)
	resume_button.pressed.connect(close)

	if persistence_enabled:
		settings.load(SETTINGS_PATH)
	var saved_volume: Variant = settings.get_value("audio", "volume", 100)
	volume.set_value_no_signal(clampi(saved_volume, 0, 100) if saved_volume is int else 100)
	_apply_volume(volume.value)
	volume.value_changed.connect(_change_volume)
	var window := get_window()
	# Browsers require a user gesture to enter fullscreen.
	if not OS.has_feature("web") and settings.get_value("display", "fullscreen", false) == true:
		window.mode = Window.MODE_FULLSCREEN
	_sync_fullscreen()
	window.size_changed.connect(_sync_fullscreen)
	fullscreen.toggled.connect(_change_fullscreen)

func open() -> void:
	if visible or get_tree().paused:
		return
	opening.emit()
	_sync_fullscreen()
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

func _sync_fullscreen() -> void:
	var mode := get_window().mode
	fullscreen.set_pressed_no_signal(mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN)

func _change_fullscreen(enabled: bool) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
	if not OS.has_feature("web"):
		settings.set_value("display", "fullscreen", enabled)
		_save_settings()

func _apply_volume(value: float) -> void:
	AudioServer.set_bus_volume_linear(0, maxf(value / 100.0, 0.0001))
	AudioServer.set_bus_mute(0, value == 0.0)
	volume_label.text = "%d %%" % int(value)

func _change_volume(value: float) -> void:
	_apply_volume(value)
	settings.set_value("audio", "volume", int(value))
	_save_settings()

func _save_settings() -> void:
	if persistence_enabled and settings.save(SETTINGS_PATH) != OK:
		push_warning("Nastavenia sa nepodarilo uložiť.")
