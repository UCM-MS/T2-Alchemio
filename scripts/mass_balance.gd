extends "res://scripts/flask_drop_target.gd"
## Tared scale. Every tile represents all portions of one stock item.

signal portion_removed(id: String)

const UI = preload("res://scripts/workspace_ui.gd")
const GLASS := Color("709eae")
var experiment: RefCounted
var regions := {}
var hovered := ""
var shown_mg := 0.0
var target_mg := 0
var motion: Tween
var reading := {}

func _ready() -> void:
	resized.connect(queue_redraw)
	mouse_exited.connect(_hover.bind(""))

func refresh() -> void:
	reading = experiment.weigh(inventory.sample)
	if target_mg != reading.mg:
		target_mg = reading.mg
		if motion:
			motion.kill()
		if target_mg == 0 or not is_visible_in_tree():
			shown_mg = target_mg
		else:
			motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			motion.tween_method(_display_mass, shown_mg, float(target_mg), 0.2)
	_hover("")
	queue_redraw()

func _display_mass(value: float) -> void:
	shown_mg = value
	queue_redraw()

func _hover(id: String) -> void:
	hovered = id
	mouse_default_cursor_shape = CURSOR_ARROW if id.is_empty() else CURSOR_POINTING_HAND
	tooltip_text = "" if id.is_empty() else "Vrátiť jednu porciu %s do zásoby" % experiment.formulas[id]
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	var id := ""
	for key in regions:
		if regions[key].has_point(event.position):
			id = key
			break
	if hovered != id:
		_hover(id)
	if not id.is_empty() and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		portion_removed.emit(id)

func _text(value: String, rect: Rect2, points: int, color: Color) -> void:
	while points > 10 and UI.FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > rect.size.x:
		points -= 1
	var baseline := rect.get_center().y + (UI.FONT.get_ascent(points) - UI.FONT.get_descent(points)) * 0.5
	draw_string(UI.FONT, Vector2(rect.position.x, baseline), value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, points, color)

func _draw() -> void:
	if inventory == null or reading.is_empty():
		return
	var w := size.x
	var h := size.y
	var base := h - 144.0
	var rust: bool = inventory.sample.has("rust")
	var chamber := Rect2(31, 48, w - 62, base - 52)
	var outline := UI.MINT if highlighted else GLASS
	_text("Laboratórne váhy" if inventory.sample.is_empty() else "Kliknutím na látku vrátiš jednu porciu", Rect2(0, 0, w, 31), 19 if inventory.sample.is_empty() else 15, UI.TEXT)
	draw_style_box(UI.box(Color("143442"), outline, 16, 0, 2), chamber)
	draw_style_box(UI.box(Color("234756"), outline, 5, 0), Rect2(24, 40, w - 48, 10))
	draw_line(Vector2(41, 65), Vector2(41, base - 24), Color("a8e7ff28"), 4)
	regions.clear()
	if inventory.sample.is_empty():
		_text("Polož látky na váhy", Rect2(40, chamber.get_center().y - 31, w - 80, 31), 19, UI.TEXT)
		_text("Klikni na kartu alebo ju sem potiahni.", Rect2(40, chamber.get_center().y + 3, w - 80, 24), 14, UI.MUTED)
	else:
		_draw_sample(chamber.grow(-13))
	draw_style_box(UI.box(Color("527585"), GLASS, 6, 0), Rect2(16, base - 6, w - 32, 12))
	draw_style_box(UI.box(Color("243f50"), Color("4d6e7d"), 13, 0), Rect2(40, base + 6, w - 80, 80))
	draw_style_box(UI.box(Color("071d25"), UI.EDGE, 8, 0), Rect2(55, base + 16, w - 110, 58))
	_text(experiment.grams(roundi(shown_mg)), Rect2(66, base + 16, w - 132, 58), 34, UI.MINT)
	var summary: String = experiment.atom_summary(reading.atoms)
	_text(summary if not summary.is_empty() else "0 atómov", Rect2(0, h - 52, w, 28), 16, UI.TEXT)
	var note := "Model hrdze: FeOOH · Skutočné zloženie sa líši." if rust else "1 porcia = 1 mol   ·   Hmotnosť nádoby je odpočítaná"
	_text(note, Rect2(0, h - 24, w, 22), 13, UI.MUTED)

func _draw_sample(area: Rect2) -> void:
	var count: int = inventory.sample.size()
	var columns := mini(count, maxi(1, floori(area.size.x / 134)))
	while columns < count and ceilf(float(count) / columns) * 32 > area.size.y:
		columns += 1
	var rows := ceili(float(count) / columns)
	var cell := Vector2(minf(160, area.size.x / columns), minf(82, area.size.y / rows))
	var i := 0
	for id in inventory.sample:
		var col := i % columns
		var row := floori(float(i) / columns)
		var occupied := mini(columns, count - row * columns)
		var origin := area.get_center() + Vector2((col - occupied * 0.5) * cell.x, (row - rows * 0.5) * cell.y)
		var rect := Rect2(origin, cell).grow(-3)
		regions[id] = rect
		var active: bool = id == hovered
		draw_style_box(UI.box(UI.ACTIVE if active else UI.BG, UI.MINT if active else UI.EDGE, 8, 0), rect)
		var label: String = "%s × %d" % [experiment.formulas[id], inventory.sample[id]]
		var show_model := rect.size.y >= 57 and rect.size.x >= 90
		if show_model:
			var atoms: Array = experiment.balance_atoms[id]
			var gap := minf(15, (rect.size.x - 26) / atoms.size())
			for j in atoms.size():
				var p := Vector2(rect.get_center().x + (j - (atoms.size() - 1) * 0.5) * gap, rect.position.y + 17 + 3 * (j % 2))
				draw_circle(p, minf(gap * 0.55, 6 if atoms[j] == "H" else 8), UI.tint(atoms[j]), true, -1.0, true)
		var text_box := rect.grow(-3)
		if show_model:
			text_box.position.y += 27
			text_box.size.y -= 27
		_text(label, text_box, 16, UI.TEXT)
		if active and show_model:
			draw_line(rect.position + Vector2(8, 10), rect.position + Vector2(17, 10), UI.MINT, 2)
		i += 1
