extends "res://scripts/flask_drop_target.gd"

const UI = preload("res://scripts/workspace_ui.gd")
const CANVAS := Vector2(580, 310)
const GLASS := Color("87becb")
const HYDROGEN := Color("c8e9f2")
const OXYGEN := Color("ff8a80")
const SHAPES := {
	"hydrogen": [Vector2(-11, 0), Vector2(11, 0)],
	"oxygen": [Vector2(-15, 0), Vector2(15, 0)],
	"water": [Vector2(0, -8), Vector2(-21, 10), Vector2(21, 10)],
	"hydrogen_peroxide": [Vector2(-37, 13), Vector2(-15, -3), Vector2(15, 3), Vector2(37, -13)]
}

var experiment: RefCounted

func accepts(id: String) -> bool:
	if experiment.is_running() or not inventory.outlets.is_empty():
		return false
	var sample: Dictionary = inventory.sample.duplicate()
	sample[id] = sample.get(id, 0) + 1
	return experiment.fits_balance(sample)

func live_portions() -> Dictionary:
	return inventory.outlets if experiment.result.has("after") else inventory.sample

func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if not super._can_drop_data(at, data):
		return false
	if accepts(data.id):
		return true
	highlighted = false
	return false

func _draw() -> void:
	if inventory == null or experiment == null:
		return
	var zoom := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	draw_set_transform((size - CANVAS * zoom) / 2.0, 0.0, Vector2.ONE * zoom)
	var running: bool = experiment.is_running()
	var plan: Dictionary = experiment.pending if running else experiment.result
	var finished := plan.has("after")
	var before: Dictionary = plan.before if plan.has("before") else experiment.weigh(inventory.sample)
	var current: Dictionary = plan.after if finished else before
	var opened: bool = finished and inventory.outlets != plan.products
	var reading: Dictionary = experiment.weigh(live_portions()) if opened else current
	var has_sample: bool = not before.atoms.is_empty()
	draw_style_box(UI.box(UI.PANEL, UI.ACCENT if highlighted else UI.EDGE, 16, 0), Rect2(4, 4, 342, 302))
	var heading := "Nádoba na váhach" if plan.is_empty() else "Uzavretá nádoba"
	_text("Po odbere" if opened else heading, 24, 33, 17)
	_text(_grams(experiment.VESSEL_GRAMS), 238, 33, 14, UI.MUTED)
	draw_style_box(UI.box(Color("183c4c"), GLASS, 18, 0, 3), Rect2(44, 64, 262, 140))
	draw_line(Vector2(54, 86), Vector2(54, 174), Color("b0ecf42a"), 5, true)
	draw_style_box(UI.box(Color("476577"), GLASS, 5, 0), Rect2(38, 53, 274, 17))
	draw_circle(Vector2(289, 61), 4, UI.MINT if not plan.is_empty() and not opened else UI.MUTED)
	if running:
		_draw_molecules(inventory.sample, plan.products, experiment.reaction_progress())
	elif not live_portions().is_empty():
		_draw_molecules(live_portions(), live_portions(), 0.0)
	else:
		_text("Vlož vzorku", 44, 139, 17, UI.MUTED, 262)
	draw_style_box(UI.box(Color("69909d"), GLASS, 4, 0), Rect2(28, 202, 294, 10))
	draw_style_box(UI.box(Color("304c5d"), Color("597888"), 10, 0), Rect2(44, 212, 262, 75))
	draw_style_box(UI.box(Color("0b2028"), UI.EDGE, 6, 0), Rect2(60, 222, 230, 54))
	_text(_grams(reading.grams), 60, 259, 29, UI.MINT, 230)

	draw_style_box(UI.box(UI.PANEL, UI.EDGE, 16, 0), Rect2(358, 4, 218, 302))
	_text("Záznam merania", 376, 33, 17)
	_text("Pred reakciou", 376, 64, 14, UI.MUTED)
	_text(_grams(before.grams) if has_sample else "—", 376, 91, 23)
	_text("Po reakcii", 376, 121, 14, UI.MUTED)
	_text(_grams(current.grams) if finished else "—", 376, 148, 23, UI.MINT)
	draw_line(Vector2(376, 165), Vector2(558, 165), UI.EDGE, 2)
	_text("Rozdiel", 376, 192, 15, UI.MUTED)
	_text(_grams(current.grams - before.grams) if finished else "—", 467, 192, 17, UI.MINT)
	_text("Atómy pri meraní", 376, 228, 14, UI.MUTED)
	for i in 2:
		var symbol := "H" if i == 0 else "O"
		var x := 391 + i * 87
		_atom(symbol, Vector2(x, 263))
		_text("× %d" % current.atoms.get(symbol, 0), x + 22, 269, 17)

func _grams(value: float) -> String:
	return ("%.2f g" % value).replace(".", ",")

func _text(value: String, x: int, y: int, points: int, color := UI.TEXT, width := -1) -> void:
	var alignment := HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(UI.FONT, Vector2(x, y), value, alignment, width, points, color)

func _atom(symbol: String, point: Vector2) -> void:
	var radius := 11.0 if symbol == "H" else 14.0
	draw_circle(point, radius, HYDROGEN if symbol == "H" else OXYGEN, true, -1.0, true)
	draw_string(UI.FONT, point + Vector2(-10, 5), symbol, HORIZONTAL_ALIGNMENT_CENTER, 20, 14, UI.BG)

# Number each element separately so the same atoms move into the product molecules.
func _layout(portions: Dictionary) -> Dictionary:
	var molecules := []
	for id in portions:
		for i in int(portions[id]):
			molecules.append(id)
	var points := {}
	var counts := {}
	var edges := []
	for i in molecules.size():
		var id: String = molecules[i]
		var center := Vector2(175, 135)
		if molecules.size() == 2:
			center.x += -58 if i == 0 else 58
		elif molecules.size() == 3:
			center = [Vector2(113, 109), Vector2(237, 109), Vector2(175, 169)][i]
		var keys := []
		for j in SHAPES[id].size():
			var symbol: String = experiment.balance_atoms[id][j]
			counts[symbol] = counts.get(symbol, 0) + 1
			var key := symbol + str(counts[symbol])
			points[key] = center + SHAPES[id][j]
			keys.append(key)
			if j > 0:
				edges.append([keys[0 if id == "water" else j - 1], key])
	return {"points": points, "edges": edges}

func _draw_molecules(initial: Dictionary, products: Dictionary, progress: float) -> void:
	var start := _layout(initial)
	var finish := _layout(products) if progress > 0 else start
	var t := smoothstep(0.15, 0.85, progress)
	var points := {}
	for key in start.points:
		var origin: Vector2 = start.points[key]
		var arc := Vector2(0, -18 if key.begins_with("H") else 18) * sin(t * PI)
		points[key] = origin.lerp(finish.points[key], t) + arc
	var opacity := clampf(absf(t - 0.5) * 3.0 - 0.5, 0.0, 1.0)
	for edge in (start.edges if t < 0.5 else finish.edges):
		draw_line(points[edge[0]], points[edge[1]], Color(GLASS, opacity), 5, true)
	for key in points:
		_atom(key[0], points[key])
