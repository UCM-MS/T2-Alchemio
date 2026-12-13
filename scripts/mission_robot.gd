extends Node2D

const UI = preload("res://scripts/workspace_ui.gd")
const Collector = preload("res://scripts/collector.gd")
const INK := Color("172835")
const GOLD := Color("efbd77")
const AQUA := Color("83edf0")
const RADIUS := Collector.RADIUS

var heading := 0.0
var merchant := false
var awake := false
var hydration := 0.0

func aim_at(point: Vector2) -> void:
	heading = position.angle_to_point(point)
	queue_redraw()

func advance(delta: float) -> void:
	if not merchant and awake and hydration < 1.0:
		hydration = minf(1.0, hydration + delta / 0.65)
		queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, heading)
	var shell := Color("e6c696") if merchant else Color("c4e7e9")
	var trim := GOLD if merchant else Color("4aabb7")
	draw_circle(Vector2(1, 3).rotated(-heading), RADIUS + 3, Color("080f1ab0"), true, -1.0, true)
	for side: float in [-1, 1]:
		var hub := Vector2(-4, side * 20)
		draw_line(hub + Vector2(-3, side * 4), hub + Vector2(4, side * 4), INK, 7, true)
		draw_circle(hub, 4.5, trim, true, -1.0, true)
		draw_line(hub, hub + Vector2(2, side * 3), shell, 2, true)
	draw_circle(Vector2.ZERO, RADIUS, INK, true, -1.0, true)
	draw_circle(Vector2(-1, -1), RADIUS - 3, shell, true, -1.0, true)
	draw_arc(Vector2(-1, -1), RADIUS - 4.2, PI * 0.64, PI * 1.43, 40, Color("fff7dd") if merchant else Color("eaffff"), 1.5, true)
	var eye := Vector2(-6, -2)
	draw_circle(eye, 8, Color("8c653d") if merchant else Color("548491"), true, -1.0, true)
	draw_circle(eye, 6, Color("223a46"), true, -1.0, true)
	draw_circle(eye + Vector2(-2, -2), 2, GOLD if merchant else AQUA, true, -1.0, true)
	if merchant:
		_draw_merchant()
	else:
		_draw_water_carrier()
	draw_set_transform(Vector2.ZERO)

func _draw_merchant() -> void:
	# Two swept halves of the moustache sit just ahead of the navigation lens.
	for side: float in [-1, 1]:
		var whisker := PackedVector2Array([
			Vector2(8, 0), Vector2(5, side * 5), Vector2(7, side * 11),
			Vector2(5, side * 15), Vector2(12, side * 11), Vector2(13, side * 5),
		])
		draw_colored_polygon(whisker, Color("ffedc5"))
		whisker.append(whisker[0])
		draw_polyline(whisker, Color("65452f"), 1.7, true)
	draw_circle(Vector2(8, 0), 2.4, Color("92603c"), true, -1.0, true)
	var hitch := Vector2(-26, 0)
	draw_line(Vector2(-17, 0), hitch, INK, 8, true)
	draw_circle(hitch, 5, INK, true, -1.0, true)
	draw_circle(hitch, 3, GOLD, true, -1.0, true)

func _draw_water_carrier() -> void:
	# A transparent tank and the dry sprout make the water request readable from above.
	var tank := Rect2(6, -8, 11, 16)
	draw_style_box(UI.box(Color("1d4655"), INK, 4, 0, 2), tank)
	var fill := 2.0 + hydration * 10.0
	draw_rect(Rect2(8, 6 - fill, 7, fill), Color("37d9ec") if awake else Color("408896"))
	draw_line(Vector2(8, 6 - fill), Vector2(15, 6 - fill), AQUA, 1.1, true)
	var stem := Vector2(-11, 8)
	var tip := Vector2(-18 + hydration * 3.0, 14 + hydration * 6.0)
	var leaf_color := Color("cb9756").lerp(Color("65cf87"), hydration)
	draw_line(stem, tip, INK, 4, true)
	draw_line(stem, tip, leaf_color, 2, true)
	for side: float in [-1, 1]:
		var leaf_tip := tip + Vector2(side * 7, 4 + side * (3 - hydration * 4))
		var width := (leaf_tip - tip).orthogonal().normalized() * 2.0
		draw_colored_polygon(PackedVector2Array([tip, tip.lerp(leaf_tip, 0.5) + width, leaf_tip, tip.lerp(leaf_tip, 0.5) - width]), leaf_color)
	if not awake:
		var drop := Vector2(26, 0)
		draw_colored_polygon(PackedVector2Array([drop + Vector2.UP * 8, drop + Vector2(4, 0), drop - Vector2(4, 0)]), AQUA)
		draw_circle(drop, 4, AQUA, true, -1.0, true)
		draw_circle(drop + Vector2(-1, -1), 1.1, Color.WHITE, true, -1.0, true)
