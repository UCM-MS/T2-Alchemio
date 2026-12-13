extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
const Inventory = preload("res://scripts/inventory.gd")
const CARGO := ["H", "O", "water"]
const LABEL := ["H", "O", "H₂O"]
const TINT := [Color("c8e9f2"), Color("ff8a80"), Color("68eddc")]
const INK := Color("091522")
const MINT := Color("85ffae")
const ARRIVAL := 0.53
const CELEBRATION := 1.15

var counts: Dictionary = {}
var arrivals := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var celebration_left := 0.0
var lamp_phase := 0.0

func delivered(id: String) -> void:
	var column := CARGO.find(id)
	if column < 0:
		return
	var row := int(counts[id]) - 1
	arrivals[column * 2 + row] = ARRIVAL
	if Inventory.cart_quota_met(counts):
		celebration_left = CELEBRATION
	queue_redraw()

func advance(delta: float) -> void:
	lamp_phase = fposmod(lamp_phase + delta * 3.0, TAU)
	celebration_left = maxf(0.0, celebration_left - delta)
	for slot in arrivals.size():
		arrivals[slot] = maxf(0.0, arrivals[slot] - delta)
	queue_redraw()

func _draw() -> void:
	_draw_chassis()
	var full := Inventory.cart_quota_met(counts)
	var glow := MINT if full else Color("58f8f6")
	var pulse := 0.5 + 0.5 * sin(lamp_phase)
	draw_line(Vector2(-12, -40), Vector2(12, -40), Color(glow, 0.13 + pulse * 0.12), 7.0, true)
	draw_line(Vector2(-12, -40), Vector2(12, -40), glow.lerp(Color.WHITE, 0.42 * pulse), 2.4, true)
	for column in CARGO.size():
		for row in 2:
			var at := Vector2((column - 1) * 32, -18 + row * 26)
			var filled: bool = row < counts.get(CARGO[column], 0)
			_draw_slot(at, column, filled, arrivals[column * 2 + row])
	var badge := Vector2(0, 34)
	if full:
		draw_circle(badge, 10.0, INK, true, -1.0, true)
		draw_arc(badge, 8.5, 0.0, TAU, 28, MINT, 1.7, true)
		draw_polyline(PackedVector2Array([badge + Vector2(-4, 0), badge + Vector2(-1, 3), badge + Vector2(4, -3)]), MINT, 2.4, true)
	else:
		draw_colored_polygon(PackedVector2Array([badge + Vector2.UP * 5, badge + Vector2.RIGHT * 4, badge + Vector2.DOWN * 5, badge + Vector2.LEFT * 4]), glow)
	if celebration_left > 0.0:
		var t := 1.0 - celebration_left / CELEBRATION
		for i in 9:
			var spark := Vector2((i - 4) * 15, -33.0 - t * (26 + i * 19 % 22))
			var strength := sin(PI * pow(t, 0.75 + i % 4 * 0.22))
			draw_line(spark - Vector2.UP * 6 * strength, spark + Vector2.UP * 6 * strength, Color(MINT, strength), 1.8, true)
			draw_line(spark - Vector2.RIGHT * 3 * strength, spark + Vector2.RIGHT * 3 * strength, Color(Color.WHITE, strength), 1.6, true)

func _draw_slot(at: Vector2, column: int, filled: bool, remaining: float) -> void:
	var tint: Color = TINT[column]
	draw_circle(at, 12.5, INK, true, -1.0, true)
	if not filled:
		draw_arc(at, 10.9, 0.0, TAU, 32, Color(tint, 0.35), 1.4, true)
		_draw_symbol(at, column, Color(tint, 0.78))
		return
	var t := 1.0 - remaining / ARRIVAL
	var bounce := 1.0 - exp(-t * 6.0) * cos(t * 11.0)
	if remaining > 0.0:
		draw_arc(at, 11.0 + 15.0 * t, 0.0, TAU, 36, Color(tint, (1.0 - t) * 0.85), 2.0, true)
	var radius := 11.0 * bounce
	if radius <= 0.0:
		return
	draw_circle(at, radius, tint, true, -1.0, true)
	draw_arc(at, 0.88 * radius, 0.43, PI - 0.43, 16, tint.darkened(0.23), 2.0, true)
	draw_arc(at, 0.79 * radius, PI + 0.40, PI + 1.55, 12, Color(1, 1, 1, 0.8), 1.6, true)
	if bounce > 0.7:
		_draw_symbol(at, column, INK)

func _draw_symbol(at: Vector2, column: int, tint: Color) -> void:
	var size := 10 if column == 2 else 14
	var zoom := maxf(1.0, get_global_transform_with_canvas().get_scale().x)
	draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	var baseline := Vector2(-14, 3.5 if column == 2 else 5.0)
	draw_string(UI.FONT, baseline * zoom, LABEL[column], HORIZONTAL_ALIGNMENT_CENTER, 28 * zoom, roundi(size * zoom), tint)
	draw_set_transform(Vector2.ZERO)


func _draw_chassis() -> void:
	var brass := Color("e3b57d")
	var tyre := Color("192936")
	draw_style_box(UI.box(Color("090f1a9c"), Color.TRANSPARENT, 18, 0, 0), Rect2(-54, -44, 113, 96))
	for axle: float in [-32, 32]:
		for side: float in [-1, 1]:
			var hub := Vector2(axle, side * 39)
			draw_style_box(UI.box(tyre, INK, 5, 0, 2), Rect2(hub - Vector2(9, 8), Vector2(18, 16)))
			for tread: float in [-4, 0, 4]:
				draw_line(hub + Vector2(tread, side * 3), hub + Vector2(tread, side * 6), Color("516474"), 1.6, true)
	draw_style_box(UI.box(Color("6d513b"), INK, 14, 0, 3), Rect2(-56, -44, 112, 88))
	draw_style_box(UI.box(Color("25414d"), brass, 10, 0, 2), Rect2(-51, -38, 102, 76))
	for y in [-30, -4, 22]:
		draw_line(Vector2(-46, y), Vector2(46, y), Color("335360"), 1.3, true)
	for side: float in [-1, 1]:
		draw_line(Vector2(side * 52, -26), Vector2(side * 52, 25), brass, 3, true)
		for y in [-32, 32]:
			draw_circle(Vector2(side * 45, y), 2.0, Color("fae2b1"), true, -1.0, true)
