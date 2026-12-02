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

var inventory: RefCounted
var experiment: RefCounted
var magnesium_target: DropTarget
var oxygen_target: DropTarget
var elapsed := 0.0

func _ready() -> void:
	magnesium_target = _add_target(TutorialContent.MAGNESIUM_ID)
	oxygen_target = _add_target(TutorialContent.OXYGEN_ID)
	resized.connect(_layout_targets)
	_layout_targets()

func _add_target(id: String) -> DropTarget:
	var target := DropTarget.new()
	target.accepted_substance = id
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
	magnesium_target.position = origin + STAND.position * zoom
	magnesium_target.size = STAND.size * zoom
	oxygen_target.position = origin + ATMOSPHERE.position * zoom
	oxygen_target.size = ATMOSPHERE.size * zoom
	queue_redraw()

func _draw() -> void:
	if inventory == null or experiment == null:
		return
	var zoom := _viewport_scale()
	draw_set_transform((size - CANVAS_SIZE * zoom) / 2.0, 0.0, Vector2.ONE * zoom)
	var magnesium: int = inventory.sample.get(TutorialContent.MAGNESIUM_ID, 0)
	var oxygen: int = inventory.sample.get(TutorialContent.OXYGEN_ID, 0)
	var glow: bool = experiment.is_glowing(inventory.sample)
	var has_product: bool = inventory.outlets.has(TutorialContent.MAGNESIUM_OXIDE_ID)
	draw_style_box(UI.box(UI.PANEL, UI.EDGE, 14, 0), STAND)
	draw_style_box(UI.box(UI.ACTIVE if oxygen > 0 else UI.PANEL, UI.ACCENT if oxygen > 0 else UI.EDGE, 14, 0), ATMOSPHERE)
	_caption("Stojan", Vector2(31, 44), 18, UI.TEXT)
	_caption("Mg  %d / 2" % magnesium, Vector2(31, 69), 15, UI.MUTED)

	draw_line(Vector2(81, 80), Vector2(81, 243), METAL, 6, true)
	draw_style_box(UI.box(METAL, METAL, 3, 0), Rect2(43, 241, 97, 8))
	draw_line(Vector2(80, 90), Vector2(174, 90), METAL, 4, true)
	draw_circle(Vector2(81, 90), 7, FRAME, true, -1.0, true)
	draw_line(Vector2(174, 90), Vector2(174, 100), FRAME, 5, true)
	var flame: bool = experiment.mode == "heat" or glow
	draw_style_box(UI.box(METAL.darkened(0.25), METAL, 4, 0), Rect2(146, 242, 56, 10))
	draw_style_box(UI.box(METAL, FRAME, 3, 0), Rect2(165, 201, 18, 45))
	if flame:
		var tip := Vector2(174, 164 + sin(elapsed * 19.0) * 4.0)
		draw_colored_polygon(PackedVector2Array([Vector2(161, 201), tip, Vector2(187, 201)]), Color("4e9fea"))
		draw_colored_polygon(PackedVector2Array([Vector2(168, 201), tip.lerp(Vector2(174, 201), 0.40), Vector2(180, 201)]), Color("c4f1ff"))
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
	_caption("Horák", Vector2(195, 234), 14, UI.MUTED)

	_caption("Atmosféra", Vector2(350, 44), 18, UI.TEXT)
	_caption("O₂  %d / 1" % oxygen, Vector2(350, 69), 15, UI.MINT if oxygen > 0 else UI.MUTED)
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
