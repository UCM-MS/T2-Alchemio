extends "res://scripts/flask_drop_target.gd"

const UI = preload("res://scripts/workspace_ui.gd")
const FRAME := Color("#b9ced2")
const METAL := Color("#77939d")
const AQUA := Color("4895aa")
const AMBER := Color("ffad60")

var experiment: RefCounted
var last_products := {}
var completed_experiments := {}
var elapsed := 0.0

func _draw() -> void:
	if highlighted:
		draw_style_box(UI.box(UI.ACTIVE, UI.ACCENT, 12, 0), Rect2(Vector2.ZERO, size))
	if experiment == null or inventory == null:
		return
	var zoom := minf(size.x / 310.0, size.y / 174.0)
	draw_set_transform((size - Vector2(310, 174) * zoom) / 2, 0, Vector2.ONE * zoom)
	draw_line(Vector2(67, 26), Vector2(67, 154), METAL, 5, true)
	draw_style_box(UI.box(METAL, METAL, 3, 0), Rect2(31, 151, 90, 7))
	var arm_y := 53 if experiment.instrument_id == "burner" else 76
	draw_line(Vector2(65, arm_y), Vector2(119, arm_y), METAL, 3, true)
	match experiment.instrument_id:
		"beaker":
			_draw_beaker()
		"electrodes":
			_draw_electrolysis()
		"burner":
			_draw_burner()

func _draw_beaker() -> void:
	var id: String = experiment.pending.get("id", experiment.result.get("id", ""))
	var has_iron: bool = inventory.sample.has("Fe")
	var rusting := id == "iron_rusting"
	if id.is_empty():
		if inventory.sample.has("hydrogen_peroxide"):
			id = "peroxide_decomposition"
		elif inventory.sample.has("magnesium_oxide"):
			id = "magnesium_hydration"
		elif inventory.sample.has("carbon_dioxide"):
			id = "carbonation"
	var running: bool = experiment.is_running()
	var has_liquid: bool = inventory.sample.has("water") or inventory.sample.has("hydrogen_peroxide") or not last_products.is_empty()
	var fluid := AQUA
	if id == "carbonation":
		fluid = Color("d7b956") if last_products.has("carbonated_water") else Color("64a780")
		draw_polyline(PackedVector2Array([Vector2(246, 45), Vector2(153, 45), Vector2(153, 113)]), FRAME, 3, true)
		_caption("CO₂", Vector2(218, 37))
	elif id in ["peroxide_decomposition", "peroxide_uncatalyzed"]:
		_draw_peroxide_times()
		if running and id == "peroxide_decomposition":
			draw_line(Vector2(192, 49), Vector2(154, 68), FRAME, 6, true)
			draw_circle(Vector2(192, 49), 6, METAL)
			draw_circle(Vector2(151, 76 + fmod(elapsed * 38, 20)), 3, FRAME)
			_caption("Katalyzátor", Vector2(198, 64), 12)
	elif id == "magnesium_hydration":
		fluid = AQUA.lerp(Color("e5eef1"), experiment.reaction_progress())
	else:
		draw_rect(Rect2(105, 141, 100, 9), METAL)
		if experiment.mode == "heat":
			draw_line(Vector2(112, 140), Vector2(198, 140), AMBER, 3, true)
	if has_liquid:
		draw_rect(Rect2(113, 91, 84, 45), fluid)
	draw_polyline(PackedVector2Array([Vector2(102, 72), Vector2(110, 79), Vector2(110, 137), Vector2(200, 137), Vector2(200, 72)]), FRAME, 3, true)
	for y in [84, 100, 116]:
		draw_line(Vector2(187, y), Vector2(199, y), FRAME, 1, true)
	if rusting or (id.is_empty() and has_iron):
		var progress: float = experiment.reaction_progress() if rusting else 0.0
		_draw_iron_rod(progress, has_liquid)
	elif id == "magnesium_hydration":
		var progress: float = experiment.reaction_progress()
		for i in 28:
			var point := Vector2(118 + (i * 13) % 66, 131 - i % 4 - progress * (i * 11 % 31))
			draw_circle(point, 2.4 - progress, Color.WHITE, true, -1.0, true)
		_caption("Mg(OH)₂" if last_products.has("magnesium_hydroxide") else "MgO", Vector2(215, 120), 13)
	elif running and id == "peroxide_uncatalyzed":
		_bubbles(Vector2(147, 129), 2, 12, 38, Color("dbf6f7"))
	elif running or experiment.boiling:
		_bubbles(Vector2(127, 129), 6, 30, 38, Color("dbf6f7"))
	elif id == "peroxide_decomposition" and inventory.sample.has("hydrogen_peroxide") and last_products.is_empty():
		_bubbles(Vector2(153, 128), 1, 8, 34, FRAME)

func _draw_peroxide_times() -> void:
	# Both runs use the same two portions. Show the previous time across equipment changes.
	var recipes: Dictionary = experiment.catalog.experiments
	var scale: float = 86.0 / recipes.peroxide_uncatalyzed.duration
	draw_style_box(UI.box(UI.PANEL, UI.EDGE, 6, 0), Rect2(6, 1, 298, 40))
	for id in ["peroxide_uncatalyzed", "peroxide_decomposition"]:
		var slow: bool = id == "peroxide_uncatalyzed"
		var y := 15.0 if slow else 33.0
		var active: bool = experiment.pending.get("id") == id
		var measured: bool = completed_experiments.has(id) or active
		var duration := float(recipes[id].get("duration", experiment.REACTION_DURATION))
		var seconds: float = duration * experiment.reaction_progress() if active else duration
		_caption("Bez katalyzátora" if slow else "S katalyzátorom", Vector2(16, y), 11)
		draw_rect(Rect2(134, y - 8, 86, 7), UI.EDGE)
		if measured:
			draw_rect(Rect2(134, y - 8, seconds * scale, 7), AMBER if slow else UI.MINT)
		_caption(("%.1f s" % seconds).replace(".", ",") if measured else "—", Vector2(235, y), 12)

func _draw_iron_rod(progress: float, wet: bool) -> void:
	var tip := Vector2(132, 62)
	var end := Vector2(177, 129)
	var wet_edge := tip.lerp(end, 0.44)
	draw_line(tip, end, Color("83929a"), 10, true)
	draw_line(tip + Vector2(1, -2), end + Vector2(1, -2), FRAME, 2, true)
	if wet:
		draw_line(wet_edge, end, Color("397b8a75"), 10, true)
		_caption("O₂ zo vzduchu", Vector2(182, 56), 11)
	for i in 12:
		var growth := clampf(progress * 2.2 - i * 0.105, 0.0, 1.0)
		if growth <= 0.0:
			continue
		var spot := wet_edge.lerp(end, float(i) / 12.0) + Vector2(i % 3 - 1, 1 - i % 2)
		var rust := Color("bd5b2b") if i % 2 == 0 else Color("8d3e28")
		draw_circle(spot, (2.5 + float(i % 3)) * growth, rust, true, -1.0, true)

func _draw_electrolysis() -> void:
	var running: bool = experiment.is_running()
	var has_water: bool = inventory.sample.has("water") or running or not last_products.is_empty()
	if has_water:
		draw_rect(Rect2(101, 112, 104, 32), AQUA.darkened(0.22))
	draw_polyline(PackedVector2Array([Vector2(98, 103), Vector2(98, 146), Vector2(208, 146), Vector2(208, 103)]), FRAME, 3, true)
	var progress := 0.0
	if running:
		progress = clampf(elapsed / experiment.REACTION_DURATION, 0, 1)
	elif not last_products.is_empty():
		progress = 1.0
	for i in 2:
		var x := 129.0 + i * 48
		var volume := (42.0 if i == 0 else 21.0) * progress
		if has_water:
			draw_rect(Rect2(x - 12, 51 + volume, 24, 80 - volume), AQUA)
		draw_polyline(PackedVector2Array([Vector2(x - 13, 132), Vector2(x - 13, 49), Vector2(x + 13, 49), Vector2(x + 13, 132)]), FRAME, 2, true)
		draw_line(Vector2(x, 134), Vector2(x, 119), AMBER, 2, true)
		_caption("H₂ (−)" if i == 0 else "O₂ (+)", Vector2(x - 18, 38), 12)
		if running:
			_bubbles(Vector2(x - 5, 123), 4 if i == 0 else 2, 32, 39, FRAME)

func _draw_burner() -> void:
	var running: bool = experiment.is_running()
	var id: String = experiment.pending.get("id", experiment.result.get("id", ""))
	var hydrogen: bool = inventory.sample.has("hydrogen") or id == "hydrogen_combustion"
	var fuel := "Plyn"
	if hydrogen:
		fuel = "H₂"
	elif inventory.sample.has("methane") or id == "combustion":
		fuel = "CH₄"
	elif inventory.sample.has("carbon_monoxide") or id == "carbon_monoxide_combustion":
		fuel = "CO"
	draw_line(Vector2(106, 137), Vector2(149, 137), METAL, 5, true)
	draw_line(Vector2(196, 137), Vector2(156, 137), METAL, 5, true)
	_caption(fuel, Vector2(75, 143))
	_caption("O₂", Vector2(200, 143))
	draw_colored_polygon(PackedVector2Array([Vector2(144, 140), Vector2(164, 140), Vector2(171, 155), Vector2(137, 155)]), METAL.darkened(0.26))
	draw_style_box(UI.box(METAL, METAL, 3, 0), Rect2(146, 104, 16, 38))
	draw_style_box(UI.box(FRAME, FRAME, 2, 0), Rect2(142, 100, 24, 5))
	draw_line(Vector2(118, 52), Vector2(118, 57), METAL, 3, true)
	draw_line(Vector2(117, 57), Vector2(186, 57), FRAME, 3, true)
	if running:
		var flicker := sin(elapsed * 27) * 5
		var flame := Color("91d8ed55") if hydrogen else Color("56b9ff")
		draw_colored_polygon(PackedVector2Array([Vector2(145, 100), Vector2(154, 70 + flicker), Vector2(163, 100)]), flame)
	if (running and experiment.pending.products.has("water")) or last_products.has("water"):
		for i in 3:
			var y := 63.0 + fmod(elapsed * 16 + i * 8, 15)
			draw_circle(Vector2(135 + i * 17, y), 2, FRAME, true, -1, true)
	if last_products.has("carbon_dioxide"):
		_caption("CO₂", Vector2(223, 81))
func _bubbles(origin: Vector2, count: int, speed: float, height: float, tint: Color) -> void:
	for i in count:
		var rise := fmod(elapsed * speed + i * 9, height)
		draw_arc(origin + Vector2(i * 9, -rise), 2 + i % 3, 0, TAU, 12, tint, 1.2, true)

func _caption(value: String, position: Vector2, font_size := 14) -> void:
	draw_string(get_theme_default_font(), position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, FRAME)
