extends PanelContainer
## Non-modal, queued notices never stop bond editing or consume the sample.
signal open_requested(id: String)
const UI = preload("res://scripts/workspace_ui.gd")
var pending: Array[Dictionary] = []
var current_id := ""
var read_button: Button
var text_label: Label
var title_label: Label
var timer: Timer

func _ready() -> void:
	# Assembly pages are recreated after every collection and may be later siblings.
	z_index = 100
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -196
	offset_right = 196
	offset_top = 16
	add_theme_stylebox_override("panel", UI.box(Color("#163b3e"), UI.TEAL, 17, 12, 2))
	var row := UI.row(self, 12)
	var content := UI.column(row, 5)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label = UI.label(content, "", 15, UI.TEXT, true)
	text_label = UI.label(content, "", 13, UI.MUTED)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := UI.column(row, 6)
	read_button = UI.button(actions, "Čítať")
	read_button.custom_minimum_size.x = 82
	read_button.pressed.connect(func(): open_requested.emit(current_id))
	var close := UI.button(actions, "OK")
	close.custom_minimum_size.x = 82
	close.pressed.connect(_next)
	timer = Timer.new()
	timer.one_shot = true
	timer.wait_time = 5
	timer.timeout.connect(_next)
	add_child(timer)
	mouse_filter = Control.MOUSE_FILTER_PASS
	hide()

func enqueue(message: String, id := "") -> void:
	pending.append({"message": message, "id": id})
	if not visible:
		_next()

func clear() -> void:
	pending.clear()
	timer.stop()
	hide()

func _next() -> void:
	if pending.is_empty():
		timer.stop()
		hide()
		return
	var item: Dictionary = pending.pop_front()
	current_id = item.id
	var lines: PackedStringArray = item.message.split("\n", true, 1)
	title_label.text = "✓  " + lines[0]
	text_label.text = lines[1] if lines.size() > 1 else ""
	text_label.visible = lines.size() > 1
	read_button.visible = not current_id.is_empty()
	show()
	timer.start()
