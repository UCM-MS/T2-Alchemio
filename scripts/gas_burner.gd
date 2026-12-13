extends Control

signal portion_added(id: String)
signal portion_removed(id: String, all: bool)

const UI = preload("res://scripts/workspace_ui.gd")
const DropTarget = preload("res://scripts/flask_drop_target.gd")
const METAL := Color("87a9b8")
const LIGHT := Color("d7e6ea")
const AMBER := Color("ffce88")
const PORT_WIDTH := 164.0
var experiment: RefCounted
var inventory: RefCounted
var fuel: DropTarget
var oxygen: DropTarget
var ports := []
var model := {}

func _ready() -> void:
	fuel = _make_port("Palivo", UI.TEAL)
	oxygen = _make_port("Kyslík", Color("84cfff"))
	fuel.accepted_substances.assign(experiment.burner_recipes.keys())
	oxygen.accepted_substances = ["oxygen"]
	resized.connect(_layout)
	_layout()

func _make_port(title: String, color: Color) -> DropTarget:
	var target := DropTarget.new()
	add_child(target)
	target.portion_dropped.connect(portion_added.emit)
	var remove := UI.button(target, "×")
	remove.tooltip_text = "Odpojiť fľašu a vrátiť všetky jej porcie"
	var minus := UI.button(target, "−")
	minus.tooltip_text = "Vrátiť jednu porciu"
	var plus := UI.button(target, "+")
	plus.tooltip_text = "Pridať jednu porciu"
	var port := {"target": target, "title": title, "color": color, "id": "", "minus": minus,
		"plus": plus, "remove": remove, "offset": 0.0, "drag": false}
	minus.pressed.connect(func(): portion_removed.emit(port.id, false))
	remove.pressed.connect(func(): portion_removed.emit(port.id, true))
	plus.pressed.connect(func(): portion_added.emit(port.id))
	for button in [minus, plus, remove]:
		button.add_theme_font_size_override("font_size", 18)
		for state in ["normal", "hover", "pressed", "disabled"]:
			button.add_theme_stylebox_override(state, UI.box(UI.BG if state == "normal" else UI.CARD, UI.EDGE, 8, 0))
	target.draw.connect(_draw_port.bind(port))
	ports.append(port)
	return target

func _layout() -> void:
	var w := minf(PORT_WIDTH, size.x * 0.285)
	var h := minf(246, size.y)
	for port in ports:
		var target: Control = port.target
		target.size = Vector2(w, h)
		target.position = Vector2(0 if target == fuel else size.x - w, (size.y - h) / 2)
		port.remove.position = Vector2(w - 34, 6)
		port.remove.size = Vector2(28, 28)
		port.minus.position = Vector2(8, h - 40)
		port.plus.position = Vector2(w - 42, h - 40)
		port.minus.size = Vector2(34, 32)
		port.plus.size = Vector2(34, 32)
		target.queue_redraw()
	queue_redraw()

func _notification(what: int) -> void:
	if what != NOTIFICATION_DRAG_BEGIN and what != NOTIFICATION_DRAG_END:
		return
	if not is_visible_in_tree() or inventory == null:
		return
	var drag: Variant = get_viewport().gui_get_drag_data()
	for port in ports:
		var target: DropTarget = port.target
		port.drag = what == NOTIFICATION_DRAG_BEGIN and drag is Dictionary and drag.get("inventory") == inventory \
			and drag.get("id") in target.accepted_substances and target.can_load.call(drag.id)
		for button in [port.remove, port.minus, port.plus]:
			button.mouse_filter = MOUSE_FILTER_IGNORE if what == NOTIFICATION_DRAG_BEGIN else MOUSE_FILTER_STOP
		target.queue_redraw()

func refresh(data: Dictionary) -> void:
	model = data
	var busy: bool = experiment.is_running() or not inventory.outlets.is_empty()
	for port in ports:
		var target: DropTarget = port.target
		target.inventory = inventory
		var id: String = model.fuel if target == fuel else "oxygen"
		if not inventory.sample.has(id):
			id = ""
		if port.id != id and not id.is_empty():
			var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_method(func(v: float): _slide(port, v), 12.0, 0.0, 0.2)
		port.id = id
		port.remove.visible = not id.is_empty() and not busy
		port.minus.visible = not id.is_empty()
		port.plus.visible = not id.is_empty()
		port.minus.disabled = busy
		port.plus.disabled = busy or inventory.stock.get(id, 0) <= 0
		target.queue_redraw()
	queue_redraw()

func _slide(port: Dictionary, offset: float) -> void:
	port.offset = offset
	port.target.queue_redraw()

func _label(canvas: Control, text: String, center: Vector2, width: float, points: int, color: Color) -> void:
	while points > 10 and UI.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > width:
		points -= 1
	var baseline := (UI.FONT.get_ascent(points) - UI.FONT.get_descent(points)) * 0.5
	canvas.draw_string(UI.FONT, center + Vector2(-width / 2, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, width, points, color)

func _draw_port(port: Dictionary) -> void:
	if model.is_empty():
		return
	var t: DropTarget = port.target
	var accent: Color = port.color
	var edge: Color = UI.MINT if t.highlighted else (accent if port.drag or not port.id.is_empty() else UI.EDGE)
	var w := t.size.x
	var h := t.size.y
	var x := w / 2
	t.draw_style_box(UI.box(UI.ACTIVE if t.highlighted else UI.PANEL, edge, 16, 0, 2 if port.drag else 1), Rect2(Vector2.ZERO, t.size))
	_label(t, port.title, Vector2(x, 20), w - 64, 16, accent)
	var tank := Rect2(x - 34, 73 + port.offset, 68, h - 126)
	if port.id.is_empty():
		var outline := UI.box(Color.TRANSPARENT, edge, 15, 0, 2)
		t.draw_style_box(outline, tank)
		t.draw_style_box(UI.box(UI.CARD, edge, 3, 0), Rect2(x - 12, 62, 24, 11))
		t.draw_line(Vector2(x, 53), Vector2(x, 62), edge, 4)
		t.draw_line(Vector2(x - 14, 53), Vector2(x + 14, 53), edge, 4)
		var hint := "O₂"
		if t == fuel:
			var names := PackedStringArray()
			for id in experiment.burner_recipes:
				if experiment.is_available(experiment.burner_recipes[id]):
					names.append(experiment.formulas[id])
			hint = " / ".join(names)
		if not inventory.outlets.is_empty():
			hint = "Prázdna"
		else:
			_label(t, "↓", tank.get_center(), 56, 32, accent)
		_label(t, hint, Vector2(x, h - 25), w - 16, 15, UI.MUTED)
		return
	var y: float = tank.position.y
	var count: int = inventory.sample[port.id]
	var need: int = model.required.get(port.id, 0)
	t.draw_style_box(UI.box(accent.darkened(0.55), accent, 15, 0, 2), tank)
	t.draw_line(Vector2(x - 23, y + 15), Vector2(x - 23, tank.end.y - 15), Color("ffffff35"), 4, true)
	t.draw_line(Vector2(x + 23, y + 15), Vector2(x + 23, tank.end.y - 15), Color("00000021"), 6, true)
	t.draw_style_box(UI.box(METAL, LIGHT, 3, 0), Rect2(x - 14, y - 10, 28, 11))
	t.draw_line(Vector2(x, y - 27), Vector2(x, y - 10), METAL, 6)
	t.draw_line(Vector2(x - 13, y - 27), Vector2(x + 13, y - 27), accent, 5)
	var gauge := Vector2(x + (29 if t == fuel else -29), y - 16)
	t.draw_line(Vector2(x, y - 16), gauge, METAL, 5)
	t.draw_circle(gauge, 14, METAL, true, -1, true)
	t.draw_circle(gauge, 12, UI.BG, true, -1, true)
	t.draw_arc(gauge, 9, PI, TAU, 22, accent, 2, true)
	var ratio := clampf(float(count) / maxi(1, need), 0.0, 1.0)
	t.draw_line(gauge, gauge + Vector2.from_angle(PI + PI * ratio) * 9, LIGHT, 2, true)
	t.draw_circle(gauge, 2.5, LIGHT, true, -1, true)
	t.draw_rect(Rect2(tank.position.x + 1, tank.get_center().y - 18, 66, 36), UI.BG)
	_label(t, experiment.formulas[port.id], tank.get_center(), 62, 22, LIGHT)
	_label(t, "× %d" % count, Vector2(x, h - 24), w - 90, 17, AMBER if need and count > need else UI.TEXT)

func _draw() -> void:
	if model.is_empty():
		return
	var mid := size / 2
	var p: float = experiment.reaction_progress()
	var running: bool = experiment.is_running()
	var base := mid + Vector2(0, 78)
	for port in ports:
		var target: Control = port.target
		var side := -1 if target == fuel else 1
		var start := Vector2(mid.x + side * (mid.x - target.size.x), target.position.y + 57)
		var end := base + Vector2(side * 13, -24)
		var elbow := Vector2((start.x + end.x) / 2, start.y)
		var bend := Vector2(elbow.x, end.y)
		var path := PackedVector2Array([start, elbow, bend, end])
		draw_polyline(path, UI.EDGE, 8, true)
		if not port.id.is_empty():
			draw_polyline(path, port.color.darkened(0.4), 4, true)
			if running:
				for i in 4:
					var f := fmod(p * 8 + i * 0.75, 3.0)
					var j := floori(f)
					draw_circle(path[j].lerp(path[j + 1], f - j), 3, port.color, true, -1, true)
	draw_style_box(UI.box(UI.CARD, METAL, 8, 0, 2), Rect2(base + Vector2(-54, -10), Vector2(108, 19)))
	draw_style_box(UI.box(METAL, LIGHT, 4, 0), Rect2(base + Vector2(-13, -81), Vector2(26, 72)))
	draw_rect(Rect2(base + Vector2(-8, -79), Vector2(5, 68)), LIGHT)
	draw_style_box(UI.box(UI.CARD, METAL, 4, 0), Rect2(base + Vector2(-19, -86), Vector2(38, 12)))
	for i in 3:
		draw_circle(base + Vector2(i * 7 - 7, -25), 2.3, UI.BG, true, -1, true)
	if running:
		var tip := base + Vector2(0, -86)
		var flicker := sin(p * 75) * 5
		var color: Color = {"hydrogen": Color("a1e6ff"), "carbon_monoxide": Color("579aff"), "methane": Color("3ecbff")}[model.fuel]
		for i in 6:
			draw_circle(tip + Vector2(0, -28), 25 + i * 6, Color(color, 0.035), true, -1, true)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-17, 0), tip + Vector2(-20, -23), tip + Vector2(0, -82 + flicker), tip + Vector2(20, -23), tip + Vector2(17, 0)]), color)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-11, 0), tip + Vector2(0, -39 - flicker), tip + Vector2(11, 0)]), LIGHT)
	elif not inventory.outlets.is_empty():
		_label(self, experiment.quantities(inventory.outlets), mid + Vector2(0, -56), size.x * 0.32, 18, UI.MINT)
		if inventory.outlets.has("water"):
			draw_line(mid + Vector2(-33, -36), mid + Vector2(33, -36), LIGHT, 3, true)
			for i in 3:
				var drop := mid + Vector2(i * 16 - 16, -26 - 3 * (i % 2))
				draw_circle(drop, 3 + i, Color("8ed4ff"), true, -1, true)
		else:
			for i in 3:
				draw_circle(mid + Vector2(i * 16 - 16, -26 - 5 * (i % 2)), 3 + i, METAL, false, 1.5, true)
	else:
		_label(self, "Horák", mid + Vector2(0, -47), 100, 17, UI.MUTED)
