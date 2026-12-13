extends VBoxContainer
## A collapsible shelf. The number in the header counts distinct stock items.

const UI = preload("res://scripts/workspace_ui.gd")
const TITLES := {"gas": "Plyny", "liquid": "Kvapaliny a roztoky", "solid": "Tuhé látky", "atom": "Samostatné atómy"}
const COLORS := {"gas": UI.MINT, "liquid": Color("8ed4ff"), "solid": Color("f5cd91"), "atom": UI.RARE}

var phase: String
var header: Button
var items: VBoxContainer
var count: Label

func _init(key: String) -> void:
	phase = key
	add_theme_constant_override("separation", 4)
	header = UI.button(self, "")
	header.custom_minimum_size.y = 34
	header.toggle_mode = true
	header.button_pressed = true
	header.tooltip_text = "Zbaliť alebo rozbaliť skupinu"
	for state in ["normal", "pressed"]:
		header.add_theme_stylebox_override(state, UI.box(UI.PANEL, UI.EDGE, 8, 0, 0))
	var line := UI.row(header, 3)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = 29
	line.offset_right = -27
	var title := UI.label(line, TITLES[key], 14, COLORS[key], true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count = UI.label(line, "", 13, UI.MUTED)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	items = UI.column(self, 5)
	header.toggled.connect(items.set_visible)
	header.draw.connect(_draw_symbols)

func set_count(value: int) -> void:
	visible = value > 0
	count.text = str(value)

func _draw_symbols() -> void:
	var color: Color = COLORS[phase]
	var x := header.size.x - 14
	var y := header.size.y * 0.5
	var angle := PI / 2 if header.button_pressed else 0.0
	header.draw_set_transform(Vector2(x, y), angle)
	header.draw_polyline(PackedVector2Array([Vector2(-2, -4), Vector2(2, 0), Vector2(-2, 4)]), UI.MUTED, 1.8, true)
	header.draw_set_transform(Vector2(15, y))
	match phase:
		"gas":
			header.draw_circle(Vector2(-3, 3), 4, color, false, 1.5, true)
			header.draw_circle(Vector2(4, -4), 3, color, false, 1.5, true)
			header.draw_circle(Vector2(-5, -5), 1.5, color, true, -1.0, true)
		"liquid":
			header.draw_colored_polygon(PackedVector2Array([Vector2(0, -8), Vector2(5, 1), Vector2(-5, 1)]), color)
			header.draw_circle(Vector2(0, 2), 5, color, true, -1.0, true)
		"solid":
			header.draw_polyline(PackedVector2Array([Vector2(0,-8), Vector2(7,-4), Vector2(7,4), Vector2(0,8), Vector2(-7,4), Vector2(-7,-4), Vector2(0,-8)]), color, 1.5, true)
			header.draw_polyline(PackedVector2Array([Vector2(-7,-4), Vector2.ZERO, Vector2(7,-4)]), color, 1.5, true)
			header.draw_line(Vector2.ZERO, Vector2(0, 8), color, 1.5, true)
		"atom":
			header.draw_circle(Vector2.ZERO, 7, color, false, 1.5, true)
			header.draw_circle(Vector2.ZERO, 3, color, true, -1.0, true)
	header.draw_set_transform(Vector2.ZERO)
