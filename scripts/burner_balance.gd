extends VBoxContainer
## Schematic atom accounting, not an animation of a molecular reaction mechanism.

const UI = preload("res://scripts/workspace_ui.gd")
const AMBER := Color("ffce88")
# Points follow each molecule's atom order in the catalog.
const SHAPES := {
	"water": [Vector2(0,-8), Vector2(-21,9), Vector2(21,9)],
	"carbon_dioxide": [Vector2.ZERO, Vector2(-28,0), Vector2(28,0)],
	"methane": [Vector2.ZERO, Vector2(-18,-18), Vector2(18,-18), Vector2(-18,18), Vector2(18,18)]
}
const PAIR := [Vector2(-14,0), Vector2(14,0)]
var experiment: RefCounted
var model := {}
var toggle: Button
var preview: Button
var totals: Label
var canvas := Control.new()
var status := ""

func _ready() -> void:
	add_theme_constant_override("separation", 3)
	var header := UI.row(self, 8)
	toggle = UI.button(header, "Bilancia atómov  −")
	toggle.toggle_mode = true
	toggle.button_pressed = true
	toggle.toggled.connect(func(open: bool):
		canvas.visible = open
		preview.visible = open
		toggle.text = "Bilancia atómov  −" if open else "Bilancia atómov  +"
	)
	totals = UI.label(header, "", 14, UI.TEXT, true)
	totals.size_flags_horizontal = SIZE_EXPAND_FILL
	totals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	totals.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	totals.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	preview = UI.button(header, "Náhľad")
	preview.toggle_mode = true
	preview.button_pressed = true
	preview.tooltip_text = "Zobraziť model produktov a chýbajúce atómy"
	preview.toggled.connect(func(_on: bool): canvas.queue_redraw())
	canvas.custom_minimum_size.y = 121
	canvas.draw.connect(_draw_model)
	canvas.resized.connect(canvas.queue_redraw)
	add_child(canvas)

func refresh(data: Dictionary) -> void:
	model = data
	totals.text = experiment.atom_summary(model.before.atoms)
	totals.tooltip_text = totals.text
	preview.disabled = experiment.is_running() or not experiment.result.is_empty() or model.fuel.is_empty()
	var note := ""
	if not model.excess.is_empty():
		note = "Zvyšok  " + experiment.quantities(model.excess)
	if model.sample.is_empty():
		status = "Pripoj palivo a kyslík."
	elif model.fuel.is_empty():
		status = "Pripoj palivo."
	elif experiment.is_running():
		status = "Atómy sa preskupujú."
	elif not model.missing.is_empty():
		status = "Chýba " + experiment.quantities(model.missing)
	elif not experiment.result.is_empty():
		status = "Počty atómov sa zachovali."
	else:
		status = "Pripravené na jeden pokus."
	if not note.is_empty():
		status += "     ·     " + note
	canvas.tooltip_text = status
	canvas.queue_redraw()

func _text(value: String, center: Vector2, width: float, font_size: int, color: Color) -> void:
	while font_size > 10 and UI.FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	var baseline := (UI.FONT.get_ascent(font_size) - UI.FONT.get_descent(font_size)) * 0.5
	canvas.draw_string(UI.FONT, center + Vector2(-width * 0.5, baseline), value, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)

# Build one equation only. Unused portions are counted in the header and footer.
func _layout_molecules(portions: Dictionary, start: float, width: float, products := false) -> Dictionary:
	var molecules := []
	for id in portions:
		for i in int(portions[id]):
			molecules.append({"id": id, "missing": i >= model.sample.get(id, 0)})
	var atoms := []
	var bonds := []
	var step := width / maxi(1, molecules.size())
	var scale := minf(1, step / 85.0)
	var serial := {}
	for i in molecules.size():
		var id: String = molecules[i].id
		var center := Vector2(start + (i + 0.5) * step, 40)
		var shape: Array = SHAPES.get(id, PAIR)
		var offset := atoms.size()
		for j in shape.size():
			var symbol: String = experiment.balance_atoms[id][j]
			var index: int = serial.get(symbol, 0)
			serial[symbol] = index + 1
			var ghost: bool = index >= int(model.participating.get(symbol, 0)) if products else molecules[i].missing
			atoms.append({"symbol": symbol, "point": center + shape[j] * scale,
				"key": symbol + str(index), "ghost": ghost})
		for bond in experiment.molecule_bonds[id]:
			bonds.append([offset + int(bond[0]), offset + int(bond[1]), int(bond[2])])
	return {"atoms": atoms, "bonds": bonds, "scale": scale}

func _draw_bonds(layout: Dictionary, opacity: float) -> void:
	for bond in layout.bonds:
		var a: Dictionary = layout.atoms[bond[0]]
		var b: Dictionary = layout.atoms[bond[1]]
		var normal: Vector2 = a.point.direction_to(b.point).orthogonal()
		for i in bond[2]:
			var shift: Vector2 = normal * (i - (bond[2] - 1) * 0.5) * 3
			if a.ghost or b.ghost:
				canvas.draw_dashed_line(a.point + shift, b.point + shift, Color(AMBER, 0.48), 1.5, 3.0)
			else:
				canvas.draw_line(a.point + shift, b.point + shift, Color(UI.MUTED, opacity), 1.8, true)

func _atom(atom: Dictionary, point: Vector2, scale: float) -> void:
	var radius := (9.5 if atom.symbol == "H" else 11.5) * scale
	var color := UI.tint(atom.symbol)
	if atom.ghost:
		canvas.draw_circle(point, radius, UI.PANEL, true, -1, true)
		for j in 10:
			canvas.draw_arc(point, radius, j * TAU / 10, (j + 0.58) * TAU / 10, 5, AMBER, 1.6, true)
		_text(atom.symbol, point, 18, 12, AMBER)
	else:
		canvas.draw_circle(point, radius, UI.pigment(atom.symbol), true, -1, true)
		canvas.draw_circle(point, radius, color, false, 1.6, true)
		_text(atom.symbol, point, 18, 12, color)

func _draw_model() -> void:
	if model.is_empty():
		return
	var w := canvas.size.x
	var middle := w / 2
	var running: bool = experiment.is_running()
	var done: bool = not experiment.result.is_empty()
	var show_products: bool = not model.fuel.is_empty() and (preview.button_pressed or running or done)
	var width := middle - 34 if show_products else w - 24
	canvas.draw_style_box(UI.box(UI.PANEL, UI.EDGE, 13, 0), Rect2(Vector2.ZERO, canvas.size))
	if model.sample.is_empty():
		_text("Model molekúl", Vector2(middle, 35), w - 24, 17, UI.TEXT)
		_text("Po pridaní látok tu uvidíš ich atómy.", Vector2(middle, 64), w - 24, 15, UI.MUTED)
	else:
		var parts: Dictionary = model.required if show_products else model.sample
		if not show_products:
			var count := 0
			for n in model.sample.values():
				count += int(n)
			# Large samples use one glyph per species with explicit coefficients.
			if count > floori(width / 85):
				parts = {}
				for id in model.sample:
					parts[id] = 1
		var left := _layout_molecules(parts, 12, width)
		var right := _layout_molecules(model.products, middle + 22, width, true)
		var progress: float = experiment.reaction_progress()
		var t := smoothstep(0.13, 0.86, progress)
		if not running or t < 0.15:
			_draw_bonds(left, 1.0 if not running else 1.0 - t / 0.15)
		if show_products:
			if not running or t > 0.85:
				_draw_bonds(right, 1.0 if not running else (t - 0.85) / 0.15)
			if not running:
				_text("→", Vector2(middle, 37), 44, 26, UI.MINT if done else UI.MUTED)
				for atom in right.atoms:
					_atom(atom, atom.point, right.scale)
			_text(experiment.quantities(model.products), Vector2(middle + 22 + width / 2, 80), width, 15, UI.MINT if done else UI.MUTED)
		_text(experiment.quantities(parts if show_products else model.sample), Vector2(12 + width / 2, 80), width, 15, UI.TEXT)
		for i in left.atoms.size():
			var atom: Dictionary = left.atoms[i]
			var point: Vector2 = atom.point
			if running:
				for dest in right.atoms:
					if atom.key == dest.key:
						var lane := Vector2(middle + (i - (left.atoms.size() - 1) / 2.0) * 30, 40 + (15 if i % 2 else -15))
						point = point.lerp(lane, 2 * t) if t <= 0.5 else lane.lerp(dest.point, 2 * t - 1)
						break
			_atom(atom, point, left.scale)
	var warn: bool = not model.missing.is_empty() or not model.excess.is_empty()
	_text(status, Vector2(middle, 105), w - 20, 14, AMBER if warn else UI.MINT)
