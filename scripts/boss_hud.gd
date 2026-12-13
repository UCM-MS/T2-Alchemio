extends Control
## Field overlay: the water route to victory remains legible even when the boss is off screen.
const Boss = preload("res://scripts/gamma_boss.gd")
const UI = preload("res://scripts/workspace_ui.gd")
const Inventory = preload("res://scripts/inventory.gd")
const HP := Color("ff787c")
const WATER := Color("77e1f6")
const STEEL := Color("c5dbe6")
const WIDTH := 456.0

var boss: Boss
var water_equipped := false
var water_active := false
var water_available := false
var ready_to_fire := false
var panel := UI.box(Color("0b1926f5"), Color("37586a"), 15, 0, 2)
var badge := UI.box(Color("213b4d"), Color("7495a8"), 9, 0)
var hint_box := UI.box(Color("0c1925f2"), Color("294254"), 11, 0)
var alert_box := UI.box(Color("281d39f5"), Color("a472ce"), 11, 0)
var bold := FontVariation.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bold.base_font = UI.FONT
	bold.variation_embolden = 0.65
	hide()

func track(arena: Node2D) -> void:
	boss = arena.boss
	visible = arena.active and is_instance_valid(boss) and not boss.wreck
	if visible:
		water_equipped = arena.robot_weapon == Inventory.WATER_RIFLE
		water_active = arena.weapon_active
		water_available = arena.water_rifle_unlocked
		ready_to_fire = not arena.ammo_types.is_empty()
		queue_redraw()

func _draw() -> void:
	if not is_instance_valid(boss) or boss.wreck:
		return
	var origin := Vector2(roundf((size.x - WIDTH) / 2.0), 13)
	draw_set_transform(origin)
	draw_style_box(panel, Rect2(0, 0, WIDTH, 80))
	draw_style_box(badge, Rect2(12, 12, 56, 56))
	draw_string(UI.FONT, Vector2(18, 27), "26", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, STEEL)
	draw_string(bold, Vector2(12, 55), "Fe", HORIZONTAL_ALIGNMENT_CENTER, 56, 26, Color.WHITE)
	draw_string(bold, Vector2(82, 27), "Železný strážca", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.TEXT)
	var health := "%d / %d HP" % [boss.hp, Boss.MAX_HP]
	draw_string(UI.FONT, Vector2(282, 27), health, HORIZONTAL_ALIGNMENT_RIGHT, 158, 14, STEEL)
	draw_rect(Rect2(82, 36, 358, 7), Color("432e3a"))
	draw_rect(Rect2(82, 36, 358.0 * boss.hp / Boss.MAX_HP, 7), HP.lerp(Color.WHITE, boss.hit_left / Boss.HIT_TIME * 0.54))
	var count := "H₂O  %d/%d" % [boss.water_hits, Boss.SLOW_HITS]
	draw_string(bold, Vector2(82, 65), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, WATER)
	for i in Boss.SLOW_HITS:
		var color := WATER if i < boss.water_hits else Color("294655")
		draw_rect(Rect2(168 + i * 14, 55, 11, 10), color)
	var speed := "Rýchlosť %d %%" % roundi(boss.speed_fraction() * 100.0)
	draw_string(UI.FONT, Vector2(312, 65), speed, HORIZONTAL_ALIGNMENT_RIGHT, 128, 14, STEEL)
	var hint := _hint()
	if not hint.is_empty():
		var alert := boss.locked_side >= 0
		var text_width := ceilf(bold.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
		var left := roundf((WIDTH - text_width) / 2.0)
		draw_style_box(alert_box if alert else hint_box, Rect2(left - 14, 86, text_width + 28, 31))
		draw_string(bold, Vector2(left, 107), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("f4d8ff") if alert else UI.MINT)
		if alert:
			var width := text_width * boss.charge_left / Boss.CHARGE_TIME
			draw_rect(Rect2((WIDTH - width) / 2.0, 114, width, 2), Boss.GAMMA)
	draw_set_transform(Vector2.ZERO)
	_draw_locator()

func _hint() -> String:
	if boss.locked_side >= 0:
		return "Uhni z fialových dráh!"
	if boss.hit_left > 0.0 and boss.hit_is_water:
		return "Zásah vodou!"
	if not water_equipped:
		return "Nasaď vodnú pušku cez Menu → Robot." if water_available else "Vodnú pušku získaš od smädného robota."
	if not water_active:
		return "Stlačením R vysuň vodnú pušku."
	if not ready_to_fire:
		return "Na výstrel potrebuješ 2 H a 1 O."
	if boss.water_hits == 0:
		return "Zastav strážcu desiatimi zásahmi vodou."
	if boss.water_hits == Boss.SLOW_HITS - 1:
		return "Už len jeden zásah vodou!"
	if boss.speed_fraction() < Boss.FULL_TURN_THRESHOLD and boss.attack_phase == Boss.AttackPhase.AIM:
		return "Strážca mieri bez celej otáčky."
	return ""

func _draw_locator() -> void:
	var target := boss.get_global_transform_with_canvas().origin
	if Rect2(Vector2.ZERO, size).has_point(target):
		return
	var travel := target - size * 0.5
	var bounds := size * 0.5 - Vector2(144, 156)
	var ratio := maxf(absf(travel.x) / bounds.x, absf(travel.y) / bounds.y)
	var at := size * 0.5 + travel / ratio
	var axis := travel.normalized()
	draw_circle(at, 19.0, UI.BG, true, -1.0, true)
	draw_arc(at, 18.0, 0, TAU, 40, HP, 2.0, true)
	draw_string(bold, at + Vector2(-16, 5), "Fe", HORIZONTAL_ALIGNMENT_CENTER, 32, 15, STEEL)
	var tail := at + axis * 23.0
	var wing := axis.orthogonal() * 7.0
	draw_colored_polygon(PackedVector2Array([tail + wing, tail + axis * 10, tail - wing]), HP)
