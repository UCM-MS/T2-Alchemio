extends "res://scripts/portion_apparatus.gd"

var fuel: DropTarget
var oxygen: DropTarget

func _ready() -> void:
	fuel = _make_port("Palivo", UI.TEAL)
	ports[0].fuel = true
	oxygen = _make_port("Kyslík", Color("84cfff"))
	fuel.accepted_substances.assign(experiment.burner_recipes.keys())
	oxygen.accepted_substances = ["oxygen"]
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var w := minf(PORT_WIDTH, size.x * 0.285)
	var h := minf(246, size.y)
	_place(ports[0], Vector2(0, (size.y - h) / 2), Vector2(w, h))
	_place(ports[1], Vector2(size.x - w, (size.y - h) / 2), Vector2(w, h))
	queue_redraw()

func refresh(data: Dictionary) -> void:
	model = data
	_fill_port(ports[0], experiment.connected_fuel(inventory.sample))
	_fill_port(ports[1], "oxygen")
	queue_redraw()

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
		var color: Color = {"hydrogen": Color("a1e6ff"), "carbon_monoxide": Color("579aff"), "methane": Color("3ecbff")}[ports[0].id]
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
