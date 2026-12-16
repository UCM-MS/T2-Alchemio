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
var ports := []
var model := {}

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
	target.gui_input.connect(_pick_oxygen.bind(port))
	ports.append(port)
	return target

func _pick_oxygen(event: InputEvent, port: Dictionary) -> void:
	if not port.get("quick_oxygen", false) or not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and port.target.can_load.call("oxygen"):
		port.target.accept_event()
		portion_added.emit("oxygen")

func _place(port: Dictionary, pos: Vector2, dimensions: Vector2) -> void:
	var target: Control = port.target
	target.size = dimensions
	target.position = pos
	var w := dimensions.x
	var h := dimensions.y
	port.remove.position = Vector2(w - 34, 6)
	port.remove.size = Vector2(28, 28)
	port.minus.position = Vector2(8, h - 40)
	port.plus.position = Vector2(w - 42, h - 40)
	port.minus.size = Vector2(34, 32)
	port.plus.size = Vector2(34, 32)
	target.queue_redraw()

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

func _fill_port(port: Dictionary, id: String) -> void:
	var target: DropTarget = port.target
	target.inventory = inventory
	var busy: bool = experiment.is_running() or not inventory.outlets.is_empty()
	if not inventory.sample.has(id):
		id = ""
	if port.id != id and not id.is_empty():
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_method(func(v: float): _slide(port, v), 12.0, 0.0, 0.2)
	port.id = id
	port.quick_oxygen = not busy and id.is_empty() and "oxygen" in target.accepted_substances \
		and inventory.stock.get("oxygen", 0) > 0 and target.can_load.call("oxygen")
	target.mouse_default_cursor_shape = CURSOR_POINTING_HAND if port.quick_oxygen else CURSOR_ARROW
	target.tooltip_text = "Kliknutím pripojíš jednu porciu O₂ zo zásoby." if port.quick_oxygen else ""
	port.remove.visible = not id.is_empty() and not busy
	port.minus.visible = not id.is_empty()
	port.plus.visible = not id.is_empty()
	port.minus.disabled = busy
	port.plus.disabled = busy or inventory.stock.get(id, 0) <= 0
	target.queue_redraw()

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
		if port.get("fuel", false):
			var names := PackedStringArray()
			for id in experiment.burner_recipes:
				if experiment.is_available(experiment.burner_recipes[id]):
					names.append(experiment.formulas[id])
			hint = " / ".join(names)
		if not inventory.outlets.is_empty():
			hint = "Prázdna"
		elif port.quick_oxygen:
			_label(t, "+", tank.get_center(), 56, 32, accent)
			hint = "O₂ v zásobe   × %d" % inventory.stock.oxygen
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
	var gauge := Vector2(x + (29 if port.get("fuel", false) else -29), y - 16)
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
