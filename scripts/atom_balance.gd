extends VBoxContainer
## Shared schematic view of the atoms in the laboratory sample.

const UI = preload("res://scripts/workspace_ui.gd")
const AMBER := Color("ffce88")
# Points follow each molecule's atom order in the catalog.
const SHAPES := {
	"magnesium_hydroxide": [Vector2.ZERO, Vector2(-34,0), Vector2(-55,12), Vector2(34,0), Vector2(55,12)],
	"magnesium_oxide": [Vector2(-18,0), Vector2(18,0)],
	"iron_sulfide": [Vector2(-18,0), Vector2(18,0)],
	"sulfur_dioxide": [Vector2(0,-7), Vector2(-25,7), Vector2(25,7)],
	"hydrogen_peroxide": [Vector2(-30,14), Vector2(-13,-3), Vector2(13,3), Vector2(30,-14)],
	"carbonated_water": [Vector2(-70,9), Vector2(-28,9), Vector2(-49,-8), Vector2(39,0), Vector2(12,0), Vector2(66,0)],
	"water": [Vector2(0,-8), Vector2(-21,9), Vector2(21,9)],
	"carbon_dioxide": [Vector2.ZERO, Vector2(-28,0), Vector2(28,0)],
	"methane": [Vector2.ZERO, Vector2(-18,-18), Vector2(18,-18), Vector2(-18,18), Vector2(18,18)]
}
const DISPLAY_BONDS := {
	"carbonated_water": [[2,0,1],[2,1,1],[3,4,2],[3,5,2]],
	"magnesium_hydroxide": [[1,2,1],[3,4,1]],
	"sulfur_dioxide": [[0,1,2],[0,2,2]]
}
const PAIR := [Vector2(-14,0), Vector2(14,0)]
const CHARGES := {
	"magnesium_oxide": {0: "2+", 1: "2−"},
	"magnesium_hydroxide": {0: "2+", 1: "−", 3: "−"},
	"iron_sulfide": {0: "2+", 1: "2−"}
}
var experiment: RefCounted
var model := {}
var toggle: Button
var preview: Button
var totals: Label
var canvas := Control.new()
var status := ""
var was_heating := false
var was_boiling := false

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
	preview.toggled.connect(func(_on: bool):
		if not model.is_empty():
			refresh(model)
	)
	canvas.custom_minimum_size.y = 121
	canvas.draw.connect(_draw_model)
	canvas.resized.connect(canvas.queue_redraw)
	add_child(canvas)

func refresh(data: Dictionary) -> void:
	model = data
	totals.text = experiment.atom_summary(model.before.atoms)
	totals.tooltip_text = totals.text
	was_heating = experiment.is_preheating()
	was_boiling = experiment.boiling
	preview.disabled = experiment.is_running() or not experiment.result.is_empty() or not _has_equation()
	var note := ""
	if not model.excess.is_empty():
		note = "Zvyšok  " + experiment.quantities(model.excess)
	if model.sample.is_empty():
		status = "Vyber látky zo zásoby."
	elif model.id == "iron_rusting":
		status = "Otvorená sústava · Kyslík zo vzduchu nie je vo vzorke."
	elif model.id == "boiling":
		status = "Voda vrie. Molekuly H₂O sa nemenia." if experiment.boiling else "Pri zmene skupenstva zostáva H₂O rovnaká."
	elif model.id.is_empty():
		status = _sample_status()
	elif not model.missing.is_empty():
		status = "Chýba " + experiment.quantities(model.missing)
	elif model.id == "carbonation":
		status = "Pri rozpúšťaní zostávajú v modeli molekuly CO₂ a H₂O."
	elif was_heating:
		status = "Vzorka sa zahrieva."
	elif experiment.is_running():
		status = "Atómy sa preskupujú."
	elif not experiment.result.is_empty():
		status = "Počty atómov sa zachovali." if model.before.atoms == model.after.atoms else "Počty atómov sa líšia."
	elif model.id == "carbon_incomplete":
		status = "Nedostatok O₂ · Vzniká aj jedovatý CO."
	elif model.id == "carbon_combustion":
		status = "Dostatok O₂ · Úplné spaľovanie."
	else:
		status = "Pripravené na jeden pokus."
	if not note.is_empty():
		status += "     ·     " + note
	canvas.tooltip_text = status
	canvas.queue_redraw()

func _has_equation() -> bool:
	return model.id not in ["", "iron_rusting", "boiling"]

func _sample_status() -> String:
	match experiment.instrument_id:
		"burner": return "Pripoj palivo."
		"solid_stand":
			if model.sample.size() == 1:
				if model.sample.has("oxygen"):
					return "Pridaj tuhú látku."
				if model.sample.has("solid_carbon"):
					return "Pridaj kyslík. Jeho množstvo ovplyvní produkty."
				if model.sample.has("S"):
					return "K síre môžeš pridať Fe alebo O₂."
	return "Pre túto vzorku nie je dostupná reakcia."

func _shape(id: String) -> Array:
	if SHAPES.has(id):
		return SHAPES[id]
	var count: int = experiment.balance_atoms[id].size()
	if count == 1:
		return [Vector2.ZERO]
	if count == 2:
		return PAIR
	# Nonreacting stock can still be inspected without assuming a specific geometry.
	var points := []
	for i in count:
		points.append(Vector2.from_angle(i * TAU / count) * 27)
	return points

func _text(value: String, center: Vector2, width: float, font_size: int, color: Color) -> void:
	while font_size > 10 and UI.FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	var baseline := (UI.FONT.get_ascent(font_size) - UI.FONT.get_descent(font_size)) * 0.5
	canvas.draw_string(UI.FONT, center + Vector2(-width * 0.5, baseline), value, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)

# Reserve space by atom positions so even 3 C + 2 O₂ fits at normal size.
func _span(id: String) -> float:
	var radius := 0.0
	for point in _shape(id):
		radius = maxf(radius, absf(point.x))
	return 2 * radius + 34

func _width(portions: Dictionary) -> float:
	var total := 0.0
	for id in portions:
		total += _span(id) * int(portions[id])
	return total

func _layout_molecules(portions: Dictionary, start: float, width: float, products := false) -> Dictionary:
	var molecules := []
	for id in portions:
		for i in int(portions[id]):
			molecules.append({"id": id, "missing": i >= model.sample.get(id, 0)})
	var atoms := []
	var bonds := []
	var length := _width(portions)
	var scale := minf(1, width / maxf(1, length))
	var gap := (width - length * scale) / maxi(1, molecules.size())
	var cursor := start
	var serial := {}
	for i in molecules.size():
		var id: String = molecules[i].id
		var step := _span(id) * scale + gap
		var center := Vector2(cursor + step / 2, 40)
		if id == "water" and experiment.boiling:
			var phase := Time.get_ticks_msec() * 0.004 + i * 2.4
			center += Vector2(sin(phase) * minf(step * 0.08, 12), cos(phase * 1.5) * 8)
		cursor += step
		var shape := _shape(id)
		var offset := atoms.size()
		for j in shape.size():
			var symbol: String = experiment.balance_atoms[id][j]
			var index: int = serial.get(symbol, 0)
			serial[symbol] = index + 1
			var ghost: bool = index >= int(model.participating.get(symbol, 0)) if products else molecules[i].missing
			var point: Vector2 = center + shape[j] * scale
			if id == "carbonated_water" and experiment.is_running():
				# Translate whole molecules without breaking the bonds in dissolved CO₂.
				var phase: float = experiment.reaction_progress() * TAU
				point.y += sin(phase) * (7.0 if j < 3 else -7.0)
			atoms.append({"symbol": symbol, "point": point,
				"key": symbol + str(index), "ghost": ghost, "charge": CHARGES.get(id, {}).get(j, "")})
		for bond in DISPLAY_BONDS.get(id, experiment.molecule_bonds[id]):
			bonds.append([offset + int(bond[0]), offset + int(bond[1]), int(bond[2])])
	var by_key := {}
	for atom in atoms:
		by_key[atom.key] = atom
	return {"atoms": atoms, "bonds": bonds, "scale": scale, "by_key": by_key}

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

func _atom(atom: Dictionary, point: Vector2, scale: float, show_charge := true) -> void:
	var radius := (9.5 if atom.symbol == "H" else 12.0) * scale
	var points := maxi(8, roundi(12 * scale))
	var color := UI.tint(atom.symbol)
	if atom.ghost:
		canvas.draw_circle(point, radius, UI.PANEL, true, -1, true)
		for j in 10:
			canvas.draw_arc(point, radius, j * TAU / 10, (j + 0.58) * TAU / 10, 5, AMBER, 1.6, true)
		_text(atom.symbol, point, 20, points, AMBER)
	else:
		canvas.draw_circle(point, radius, UI.pigment(atom.symbol), true, -1, true)
		canvas.draw_circle(point, radius, color, false, 1.6, true)
		_text(atom.symbol, point, 20, points, color)
	if show_charge and not atom.charge.is_empty():
		_text(atom.charge, point + Vector2(11,-16) * scale, 21, 12, color)

func _compact(portions: Dictionary, width: float) -> bool:
	return _width(portions) * 0.74 > width

func _one_each(portions: Dictionary) -> Dictionary:
	var parts := {}
	for id in portions:
		parts[id] = 1
	return parts

func _draw_model() -> void:
	if model.is_empty():
		return
	var w := canvas.size.x
	var middle := w / 2
	var running: bool = experiment.is_running() and not experiment.is_preheating()
	var done: bool = not experiment.result.is_empty()
	var show_products: bool = _has_equation() and (preview.button_pressed or experiment.is_running() or done)
	var width := middle - 34 if show_products else w - 24
	canvas.draw_style_box(UI.box(UI.PANEL, UI.EDGE, 13, 0), Rect2(Vector2.ZERO, canvas.size))
	if model.sample.is_empty():
		_text("Zloženie vzorky", Vector2(middle, 35), w - 24, 17, UI.TEXT)
		_text("Po pridaní látok tu uvidíš ich atómy.", Vector2(middle, 64), w - 24, 15, UI.MUTED)
	else:
		var parts: Dictionary = model.required if show_products else model.sample
		var compact := _compact(parts, width) or (show_products and _compact(model.products, width))
		var left := _layout_molecules(_one_each(parts) if compact else parts, 12, width)
		var right := {}
		if show_products:
			right = _layout_molecules(_one_each(model.products) if compact else model.products, middle + 22, width, true)
		# Additional portions use explicit coefficients. Never animate a partial batch as a balanced equation.
		running = running and show_products and not compact and model.id != "carbonation"
		var progress: float = experiment.reaction_progress()
		var t := smoothstep(0.13, 0.86, progress)
		var caption: String = experiment.quantities(parts)
		if model.id == "boiling" and experiment.boiling:
			caption += "  ·  para"
		if compact and _compact(_one_each(parts), width):
			_text(caption, Vector2(middle, 50), w - 24, 16, UI.TEXT)
			_text(status, Vector2(middle, 105), w - 20, 14, UI.MUTED)
			return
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
		_text(caption, Vector2(12 + width / 2, 80), width, 15, UI.TEXT)
		for i in left.atoms.size():
			var atom: Dictionary = left.atoms[i]
			var point: Vector2 = atom.point
			var radius_scale: float = left.scale
			if running:
				var dest: Dictionary = right.by_key[atom.key]
				var lane := Vector2(middle + (i - (left.atoms.size() - 1) / 2.0) * 30, 40 + (15 if i % 2 else -15))
				point = point.lerp(lane, 2 * t) if t <= 0.5 else lane.lerp(dest.point, 2 * t - 1)
				radius_scale = lerpf(left.scale, right.scale, t)
				if t > 0.85:
					atom = dest
			_atom(atom, point, radius_scale, not running or t < 0.15 or t > 0.85)
	var warn: bool = not model.missing.is_empty() or not model.excess.is_empty() or (not model.sample.is_empty() and model.id in ["", "iron_rusting", "carbon_incomplete"])
	_text(status, Vector2(middle, 105), w - 20, 14, AMBER if warn else UI.MINT)
