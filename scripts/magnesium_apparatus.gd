extends Control

signal portion_dropped(id: String)

const UI = preload("res://scripts/workspace_ui.gd")
const DropTarget = preload("res://scripts/flask_drop_target.gd")
const TutorialContent = preload("res://scripts/tutorial_content.gd")
const CANVAS_SIZE := Vector2(560, 306)
const STAND := Rect2(14, 14, 305, 278)
const ATMOSPHERE := Rect2(331, 14, 215, 278)
const METAL := Color("77939d")
const FRAME := Color("bfced2")
const TUBE_BOTTOM := Vector2(173, 160)
const TUBE_MOUTH := Vector2(230, 94)

var inventory: RefCounted:
	set(value):
		inventory = value
		if sample_target != null:
			sample_target.inventory = value
			oxygen_target.inventory = value
var experiment: RefCounted
var tutorial_mode := false
var sample_target: DropTarget
var oxygen_target: DropTarget
var elapsed := 0.0

func _ready() -> void:
	var solid_ids: Array[String] = []
	if tutorial_mode:
		solid_ids.append(TutorialContent.MAGNESIUM_ID)
	else:
		for id in experiment.phases:
			if experiment.phases[id] == "solid":
				solid_ids.append(id)
	sample_target = _add_target(solid_ids)
	oxygen_target = _add_target([TutorialContent.OXYGEN_ID])
	resized.connect(_layout_targets)
	_layout_targets()

func _add_target(ids: Array[String]) -> DropTarget:
	var target := DropTarget.new()
	target.accepted_substances = ids
	target.inventory = inventory
	target.portion_dropped.connect(portion_dropped.emit)
	add_child(target)
	target.draw.connect(func():
		if target.highlighted:
			target.draw_style_box(UI.box(Color("36b99916"), UI.MINT, 12, 0, 2), Rect2(Vector2.ZERO, target.size))
	)
	return target

func _viewport_scale() -> float:
	return minf(size.x / CANVAS_SIZE.x, size.y / CANVAS_SIZE.y)

func _layout_targets() -> void:
	var zoom := _viewport_scale()
	var origin := (size - CANVAS_SIZE * zoom) / 2.0
	sample_target.position = origin + STAND.position * zoom
	sample_target.size = STAND.size * zoom
	oxygen_target.position = origin + ATMOSPHERE.position * zoom
	oxygen_target.size = ATMOSPHERE.size * zoom
	queue_redraw()

func refresh() -> void:
	oxygen_target.visible = has_oxygen_inlet()
	queue_redraw()

func has_oxygen_inlet() -> bool:
	return _displayed_reaction() not in ["iron_sulfur_reaction", "magnesium_hydroxide_decomposition"]

func _displayed_reaction() -> String:
	var id: String = experiment.pending.get("id", experiment.result.get("id", ""))
	if not id.is_empty():
		return id
	if tutorial_mode or inventory.sample.has(TutorialContent.MAGNESIUM_ID):
		return "magnesium_combustion"
	if inventory.sample.has("Fe"):
		return "iron_sulfur_reaction"
	if inventory.sample.has("S"):
		return "sulfur_combustion"
	if inventory.sample.has("magnesium_hydroxide"):
		return "magnesium_hydroxide_decomposition"
	if inventory.sample.has("solid_carbon"):
		return "carbon_combustion"
	return ""

func _draw() -> void:
	if inventory == null or experiment == null:
		return
	var zoom := _viewport_scale()
	draw_set_transform((size - CANVAS_SIZE * zoom) / 2.0, 0.0, Vector2.ONE * zoom)
	var id := _displayed_reaction()
	var uses_tube := id in ["iron_sulfur_reaction", "carbon_combustion", "carbon_incomplete", "magnesium_hydroxide_decomposition"]
	var running: bool = experiment.is_running()
	var heating: bool = experiment.is_preheating() or experiment.mode == "heat"
	var reacting := running and not heating
	var products: Dictionary = inventory.outlets
	draw_style_box(UI.box(UI.PANEL, UI.EDGE, 14, 0), STAND)
	_caption("Stojan", Vector2(31, 44), 18, UI.TEXT)
	_draw_stand(uses_tube, heating or (reacting and id != "iron_sulfur_reaction"))

	match id:
		"magnesium_combustion":
			_draw_magnesium(reacting, products.has(TutorialContent.MAGNESIUM_OXIDE_ID))
		"iron_sulfur_reaction":
			_draw_iron_sulfur(experiment.reaction_progress(), products.has("iron_sulfide"))
		"sulfur_combustion":
			_draw_sulfur(reacting, products.has("sulfur_dioxide"))
		"magnesium_hydroxide_decomposition":
			_draw_hydroxide(reacting, products)
		"carbon_combustion", "carbon_incomplete":
			_draw_carbon(reacting)
		_:
			if inventory.sample.is_empty() or inventory.sample.keys() == ["oxygen"]:
				_caption("Miesto pre tuhú vzorku", Vector2(31, 69), 15, UI.MUTED)
			else:
				_caption("Tuhá vzorka", Vector2(31, 69), 15, UI.TEXT)
				draw_style_box(UI.box(METAL, FRAME, 4, 0), Rect2(130, 133, 87, 11))
				for i in 7:
					draw_circle(Vector2(143 + 10 * i, 130 - 3 * (i % 3)), 5, UI.MUTED)
	if id == "magnesium_hydroxide_decomposition":
		draw_style_box(UI.box(UI.PANEL, UI.EDGE, 14, 0), ATMOSPHERE)
		_caption("Pozorovanie", Vector2(350, 44), 18, UI.TEXT)
		if not products.is_empty():
			_caption(experiment.quantities(products), Vector2(350, 151), 15, UI.MINT)
		elif reacting:
			_caption("Uniká vodná para.", Vector2(350, 151), 15, UI.MINT)
		else:
			_caption("Biela tuhá látka", Vector2(350, 151), 15, UI.MUTED)
	elif id == "iron_sulfur_reaction":
		draw_style_box(UI.box(UI.PANEL, UI.EDGE, 14, 0), ATMOSPHERE)
		_caption("Pozorovanie", Vector2(350, 44), 18, UI.TEXT)
		if reacting:
			_caption("Zmes žiari vlastným teplom.", Vector2(350, 151), 13, UI.MINT)
		elif products.has("iron_sulfide"):
			_caption("Vznikol čierny FeS.", Vector2(350, 151), 15, UI.MINT)
		else:
			_caption("Tuhá zmes železa a síry", Vector2(350, 151), 14, UI.MUTED)
	else:
		_draw_atmosphere(id, products)

func _draw_stand(uses_tube: bool, flame: bool) -> void:
	draw_line(Vector2(81, 80), Vector2(81, 243), METAL, 6, true)
	draw_style_box(UI.box(METAL, METAL, 3, 0), Rect2(43, 241, 97, 8))
	var clamp_x := 216.0 if uses_tube else 174.0
	draw_line(Vector2(80, 90), Vector2(clamp_x, 90), METAL, 4, true)
	draw_circle(Vector2(81, 90), 7, FRAME, true, -1.0, true)
	draw_line(Vector2(clamp_x, 90), Vector2(clamp_x, 108 if uses_tube else 100), FRAME, 5, true)
	draw_style_box(UI.box(METAL.darkened(0.25), METAL, 4, 0), Rect2(146, 242, 56, 10))
	draw_style_box(UI.box(METAL, FRAME, 3, 0), Rect2(165, 201, 18, 45))
	if flame:
		var tip := Vector2(174, 164 + sin(elapsed * 19.0) * 4.0)
		draw_colored_polygon(PackedVector2Array([Vector2(161, 201), tip, Vector2(187, 201)]), Color("4e9fea"))
		draw_colored_polygon(PackedVector2Array([Vector2(168, 201), tip.lerp(Vector2(174, 201), 0.40), Vector2(180, 201)]), Color("c4f1ff"))
	_caption("Horák", Vector2(195, 234), 14, UI.MUTED)

func _draw_magnesium(glow: bool, has_product: bool) -> void:
	var magnesium: int = inventory.sample.get(TutorialContent.MAGNESIUM_ID, 0)
	_caption("Mg  %d / 2" % magnesium, Vector2(31, 69), 15, UI.MUTED)
	if magnesium > 0:
		var end := Vector2(174, 132 if magnesium == 1 else 161)
		if glow:
			var light_center := Vector2(174, 137)
			for radius in [51.0, 38.0, 25.0]:
				draw_circle(light_center, radius, Color(1.0, 0.97, 0.78, 0.14), true, -1.0, true)
			draw_line(Vector2(174, 99), end, Color.WHITE, 9.0, true)
		else:
			draw_line(Vector2(174, 100), end, FRAME, 7.0, true)
			draw_line(Vector2(172, 101), end + Vector2(-2, -1), Color("e8f0ed"), 2.0, true)
	if has_product:
		draw_style_box(UI.box(METAL.darkened(0.35), FRAME, 4, 0), Rect2(198, 185, 87, 11))
		for i in 6:
			draw_circle(Vector2(212 + 10 * i, 182 - 3 * (i % 3)), 5.0, Color("eaf1ee"), true, -1.0, true)
		_caption("MgO", Vector2(224, 167), 16, UI.TEXT)

func _draw_tube() -> Vector2:
	var side := (TUBE_MOUTH - TUBE_BOTTOM).normalized().orthogonal()
	var outline := PackedVector2Array([
		TUBE_MOUTH + side * 11, TUBE_BOTTOM + side * 11,
		TUBE_BOTTOM - side * 11, TUBE_MOUTH - side * 11,
	])
	draw_colored_polygon(outline, Color("263843"))
	draw_polyline(outline, FRAME, 2.0, true)
	draw_line(TUBE_MOUTH + side * 14, TUBE_MOUTH - side * 14, FRAME, 3.0, true)
	return side

func _draw_iron_sulfur(progress: float, finished: bool) -> void:
	var iron: int = inventory.sample.get("Fe", 0)
	var sulfur: int = inventory.sample.get("S", 0)
	_caption("Fe  %d / 1     S  %d / 1" % [iron, sulfur], Vector2(31, 69), 15, UI.MUTED)
	var side := _draw_tube()
	for i in 10:
		var iron_grain := i % 2 == 0
		if not finished and (iron == 0 if iron_grain else sulfur == 0):
			continue
		var point := TUBE_BOTTOM.lerp(TUBE_MOUTH, 0.1 + float(i) * 0.056) + side * (i % 3 - 1) * 4
		var phase := progress - float(i) * 0.084
		var color := Color("aab6bd") if iron_grain else Color("efd05a")
		if finished or phase > 0.22:
			color = Color("10171b")
		elif phase > 0.0:
			color = Color("ffac4f").lerp(Color("cb512c"), phase / 0.22)
			draw_circle(point, 8.0, Color(1.0, 0.47, 0.18, 0.20), true, -1.0, true)
		draw_circle(point, 4.0, color, true, -1.0, true)

func _draw_sulfur(reacting: bool, finished: bool) -> void:
	_caption("S  %d / 1" % inventory.sample.get("S", 0), Vector2(31, 69), 15, UI.MUTED)
	draw_line(Vector2(174, 99), Vector2(149, 156), METAL, 4, true)
	draw_arc(Vector2(174, 154), 25, 0, PI, 24, FRAME, 3.0, true)
	if finished:
		return
	var remaining: float = 1.0 - experiment.reaction_progress()
	for i in 9:
		var grain := Vector2(158 + 4 * i, 171 - 0.6 * pow(i - 4, 2))
		draw_circle(grain, 5.0 * remaining, Color("f5cd46"), true, -1.0, true)
	if reacting:
		draw_circle(Vector2(174, 143), 32, Color("4a89ff33"), true, -1.0, true)
		for i in 3:
			var x := 163 + 11 * i
			var tip := Vector2(x + 3 * sin(elapsed * 14 + i), 120 + 8 * sin(elapsed * 18 + i))
			draw_colored_polygon(PackedVector2Array([Vector2(x - 8, 160), tip, Vector2(x + 8, 160)]), Color("559eff"))
			draw_circle(Vector2(x, 156), 5, Color("aeedff"), true, -1.0, true)

func _draw_hydroxide(reacting: bool, products: Dictionary) -> void:
	var finished := not products.is_empty()
	if not finished or products.has("magnesium_oxide"):
		_caption("MgO" if finished else "Mg(OH)₂", Vector2(31, 69), 15, UI.MUTED)
	var side := _draw_tube()
	var grains := 10 if not finished else (6 if products.has("magnesium_oxide") else 0)
	for i in grains:
		var point := TUBE_BOTTOM.lerp(TUBE_MOUTH, 0.1 + i * 0.041) + side * (i % 3 - 1) * 4
		draw_circle(point, 4, Color("eef3f6"), true, -1.0, true)
	if reacting or products.has("water"):
		# Condensation on the cooler end of the tube.
		for i in 5:
			var growth := clampf(experiment.reaction_progress() * 2 - i * 0.23, 0.0, 1.0)
			var point := TUBE_BOTTOM.lerp(TUBE_MOUTH, 0.65 + i * 0.07) + side * (i % 2 - 0.5) * 12
			draw_circle(point, 3.2 * growth, Color("86e1ff"), true, -1.0, true)
		_caption("H₂O", Vector2(242, 120), 14, UI.MINT)

func _draw_carbon(reacting: bool) -> void:
	var carbon: int = inventory.sample.get("solid_carbon", 0)
	_caption("C  %d" % carbon, Vector2(31, 69), 15, UI.MUTED)
	var side := _draw_tube()
	if carbon > 0:
		var color := Color("d56942") if reacting else Color("56626d")
		for i in 6:
			var point := TUBE_BOTTOM.lerp(TUBE_MOUTH, 0.1 + float(i) * 0.05) + side * (i % 2 - 0.5) * 8
			draw_circle(point, 4.5, color, true, -1.0, true)

func _draw_atmosphere(id: String, products: Dictionary) -> void:
	var oxygen: int = inventory.sample.get(TutorialContent.OXYGEN_ID, 0)
	if products.has("carbon_monoxide") or products.has("carbon_dioxide") or products.has("sulfur_dioxide"):
		draw_style_box(UI.box(UI.PANEL, UI.EDGE, 14, 0), ATMOSPHERE)
		_caption("Plynné produkty", Vector2(350, 44), 18, UI.TEXT)
		var y := 130.0
		for product in ["carbon_monoxide", "carbon_dioxide", "sulfur_dioxide"]:
			if products.has(product):
				var formula: String = experiment.formulas[product]
				_caption("%s × %d" % [formula, products[product]], Vector2(350, y), 19, UI.MINT)
				y += 35.0
		return
	draw_style_box(UI.box(UI.ACTIVE if oxygen > 0 else UI.PANEL, UI.ACCENT if oxygen > 0 else UI.EDGE, 14, 0), ATMOSPHERE)
	_caption("Atmosféra", Vector2(350, 44), 18, UI.TEXT)
	var oxygen_count := "O₂  %d / 1" % oxygen if id in ["magnesium_combustion", "sulfur_combustion"] else "O₂  %d" % oxygen
	_caption(oxygen_count, Vector2(350, 69), 15, UI.MINT if oxygen > 0 else UI.MUTED)
	if oxygen > 0:
		for i in 3:
			var point := Vector2(370 + 45 * i, 152 + sin(float(i) * 2.2 + elapsed * 1.1) * 22.0)
			draw_line(point, point + Vector2(18, -6), UI.MINT, 2.0, true)
			draw_circle(point, 11, Color("4b5450"), true, -1.0, true)
			draw_arc(point, 11, 0, TAU, 28, UI.MINT, 1.3, true)
			draw_circle(point + Vector2(18, -6), 11, Color("4b5450"), true, -1.0, true)
			draw_arc(point + Vector2(18, -6), 11, 0, TAU, 28, UI.MINT, 1.3, true)
		_caption("Kyslík pri vzorke", Vector2(350, 261), 15, UI.MINT)
	else:
		_caption("Miesto pre O₂", Vector2(350, 151), 16, UI.MUTED)

func _caption(text: String, point: Vector2, font_size: int, color: Color) -> void:
	draw_string(UI.FONT, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
