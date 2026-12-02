extends PanelContainer

const UI = preload("res://scripts/workspace_ui.gd")
const SETTINGS_PATH := "user://settings.cfg"

var persistence_enabled := true
var settings := ConfigFile.new()
var fullscreen: CheckButton
var volume_label: Label

func _ready() -> void:
	add_theme_stylebox_override("panel", UI.box(UI.CANVAS, UI.EDGE, 12, 12, 2))
	var controls := UI.column(self, 9)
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

	if persistence_enabled:
		settings.load(SETTINGS_PATH)
	var saved_volume: Variant = settings.get_value("audio", "volume", 100)
	volume.set_value_no_signal(clampi(saved_volume, 0, 100) if saved_volume is int else 100)
	_apply_volume(volume.value)
	volume.value_changed.connect(_change_volume)
	var window := get_tree().root
	# Browsers require a user gesture to enter fullscreen.
	if not OS.has_feature("web") and settings.get_value("display", "fullscreen", false) == true:
		window.mode = Window.MODE_FULLSCREEN
	sync_fullscreen()
	window.size_changed.connect(sync_fullscreen)
	fullscreen.toggled.connect(_change_fullscreen)

func sync_fullscreen() -> void:
	var mode := get_tree().root.mode
	fullscreen.set_pressed_no_signal(mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN)

func _change_fullscreen(enabled: bool) -> void:
	get_tree().root.mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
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
