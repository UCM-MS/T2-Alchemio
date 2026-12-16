extends "res://scripts/portion_apparatus.gd"

const StandView = preload("res://scripts/magnesium_apparatus.gd")
const MixingDish = preload("res://scripts/mixing_dish.gd")
var sample_target := MixingDish.new()
var oxygen_target: DropTarget
var view := StandView.new()
var heat_button: Button
var elapsed: float:
	get: return view.elapsed
	set(value): view.elapsed = value
var can_load: Callable
var oxygen_port: Dictionary

func _ready() -> void:
	sample_target.experiment = experiment
	sample_target.can_load = can_load
	sample_target.portion_dropped.connect(portion_added.emit)
	sample_target.portion_removed.connect(portion_removed.emit)
	add_child(sample_target)
	oxygen_target = _make_port("Kyslík", Color("84cfff"))
	oxygen_port = ports[0]
	oxygen_target.accepted_substances = ["oxygen"]
	oxygen_target.can_load = can_load
	view.experiment = experiment
	view.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(view)
	heat_button = UI.button(self, "Nahriať")
	UI.primary(heat_button)
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var w := minf(PORT_WIDTH, size.x * 0.285)
	var h := minf(254, size.y)
	var top := (size.y - h) / 2
	var dish_w := minf(240, size.x * 0.35)
	sample_target.position = Vector2(0, top)
	sample_target.size = Vector2(dish_w, h)
	_place(oxygen_port, Vector2(size.x - w, top), Vector2(w, h))
	view.position = Vector2(dish_w, top)
	view.size = Vector2(size.x - dish_w - w, h - 43)
	heat_button.size = Vector2(minf(175, view.size.x - 8), 38)
	heat_button.position = Vector2(dish_w + (view.size.x - heat_button.size.x) / 2, top + h - heat_button.size.y)
	queue_redraw()

func has_oxygen_inlet() -> bool:
	return not inventory.sample.has("Fe") and not inventory.sample.has("magnesium_hydroxide")

func _displayed_reaction() -> String:
	return view._displayed_reaction()

func refresh(data: Dictionary) -> void:
	model = data
	view.inventory = inventory
	view.reaction_id = model.id
	sample_target.inventory = inventory
	sample_target.refresh(data)
	_fill_port(oxygen_port, "oxygen")
	# Oxygen placed first must remain removable even when the new sample closes the inlet.
	oxygen_target.visible = inventory.sample.has("oxygen") or (has_oxygen_inlet() and inventory.outlets.is_empty())
	oxygen_port.plus.disabled = oxygen_port.plus.disabled or not has_oxygen_inlet()
	animate()

func animate() -> void:
	view.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if model.is_empty():
		return
	var box := oxygen_target.get_rect()
	var mid := box.get_center()
	if oxygen_target.visible:
		if not oxygen_port.id.is_empty() and has_oxygen_inlet() and inventory.outlets.is_empty():
			var a := box.position + Vector2(0, 57)
			var b := a - Vector2(view.size.x * 0.3, 0)
			draw_line(a, b, METAL, 4, true)
			draw_circle(b, 5, LIGHT, true, -1, true)
			if experiment.is_running():
				for i in 3:
					draw_circle(a.lerp(b, fmod(elapsed + i / 3.0, 1.0)), 3, UI.MINT, true, -1, true)
		return
	draw_style_box(UI.box(UI.PANEL, UI.EDGE, 16, 0), box)
	var finished: bool = not inventory.outlets.is_empty()
	_label(self, "Produkty" if finished else "Pozorovanie", Vector2(mid.x, box.position.y + 21), box.size.x - 10, 16, UI.MINT)
	if finished:
		var i := 0
		for id in inventory.outlets:
			var p := mid + Vector2(0, (i - (inventory.outlets.size() - 1) / 2.0) * 55)
			var text: String = "%s × %d" % [experiment.formulas[id], inventory.outlets[id]]
			draw_style_box(UI.box(UI.BG, UI.EDGE, 9, 0), Rect2(p - Vector2(box.size.x / 2 - 9, 22), Vector2(box.size.x - 18, 44)))
			_label(self, text, p, box.size.x - 24, 17, UI.TEXT)
			i += 1
	else:
		var text := "Bez prívodu O₂"
		if experiment.is_preheating():
			text = "Zahrievanie"
		elif experiment.is_running():
			text = "Vodná para" if model.id == "magnesium_hydroxide_decomposition" else "Žeravá zmes"
		_label(self, text, mid, box.size.x - 16, 16, UI.TEXT)
