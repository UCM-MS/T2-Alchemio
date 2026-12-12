extends VBoxContainer

signal changed

const UI = preload("res://scripts/workspace_ui.gd")
const AMBER := Color("ffce88")
var inventory: RefCounted
var experiment: RefCounted
var dialog := AcceptDialog.new()
var cards := []
var compare: Button
var clear: Button
var hint: Label
var page: VBoxContainer
var retry: Button

func setup(lab: Control, model: RefCounted) -> void:
	experiment = model
	custom_minimum_size.x = 308
	add_theme_constant_override("separation", 9)
	UI.label(self, "Laboratórny zápisník", 18, UI.TEXT, true)
	for i in 2:
		var panel := UI.panel(self, UI.CARD, 10, 14)
		panel.size_flags_vertical = SIZE_EXPAND_FILL
		var column := UI.column(panel, 2)
		var heading := UI.row(column, 5)
		var title := UI.label(heading, "Meranie %d" % (i + 1), 15, UI.MUTED, true)
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		var erase := UI.button(heading, "×")
		erase.tooltip_text = "Vymazať meranie %d" % (i + 1)
		erase.pressed.connect(_erase.bind(i))
		var mass := UI.label(column, "", 23, UI.MINT, true)
		var details := UI.scroll_column(column)
		details.add_theme_constant_override("separation", 2)
		cards.append({"erase": erase, "mass": mass, "sample": _line(details), "atoms": _line(details, UI.MUTED, 13)})
	hint = _line(self, UI.MUTED, 14)
	hint.custom_minimum_size.y = 42
	compare = UI.button(self, "Porovnať merania")
	UI.primary(compare)
	compare.pressed.connect(open)
	clear = UI.button(self, "Vymazať záznamy")
	clear.pressed.connect(_clear)

	dialog.title = "Laboratórny zápisník"
	dialog.theme = UI.theme()
	dialog.ok_button_text = "Zavrieť"
	UI.style_menu_dialog(dialog)
	lab.add_child(dialog)
	var body := VBoxContainer.new()
	dialog.add_child(body)
	page = UI.scroll_column(body)
	page.add_theme_constant_override("separation", 12)
	retry = dialog.add_button("Zopakovať druhé meranie", true)
	retry.pressed.connect(_erase.bind(1))

func _line(parent: Control, color := UI.TEXT, points := 16) -> Label:
	var label := UI.label(parent, "", points, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _erase(index: int) -> void:
	dialog.hide()
	inventory.erase_measurement(index)
	changed.emit()

func _clear() -> void:
	inventory.erase_measurement(1)
	_erase(0)

func full() -> bool:
	return not inventory.measurements[0].is_empty() and not inventory.measurements[1].is_empty()

func _hint() -> String:
	if full():
		return "Porovnaj hmotnosti a počty atómov oboch vzoriek."
	if inventory.measurements[0].is_empty():
		return "Na váhach odváž látky pred pokusom a zapíš hmotnosť."
	if inventory.expected_products.is_empty():
		return "Urob pokus na inom prístroji. Potom odváž produkty aj zvyšok."
	return "Odváž všetky produkty vrátane plynov aj zvyšné reaktanty."

func refresh() -> void:
	for i in 2:
		var sample: Dictionary = inventory.measurements[i]
		var card: Dictionary = cards[i]
		var data: Dictionary = experiment.weigh(sample)
		card.erase.disabled = sample.is_empty()
		card.mass.text = "—" if sample.is_empty() else experiment.grams(data.mg)
		card.sample.text = "Bez záznamu" if sample.is_empty() else experiment.quantities(sample)
		card.atoms.text = experiment.atom_summary(data.atoms)
		card.atoms.visible = not sample.is_empty()
	hint.text = _hint()
	compare.disabled = not full()
	clear.disabled = cards[0].erase.disabled and cards[1].erase.disabled

func _difference(a: Dictionary, b: Dictionary) -> Dictionary:
	var result := {}
	for id in a:
		var count := int(a[id]) - int(b.get(id, 0))
		if count > 0:
			result[id] = count
	return result

func comparison() -> Dictionary:
	var first: Dictionary = inventory.measurements[0]
	var second: Dictionary = inventory.measurements[1]
	var before: Dictionary = experiment.weigh(first)
	var after: Dictionary = experiment.weigh(second)
	var delta := int(after.mg) - int(before.mg)
	var expected: Dictionary = inventory.expected_products
	var verified := false
	var feedback := ""
	if first.has("rust") or second.has("rust") or expected.has("rust"):
		feedback = "Hrdzu zastupuje FeOOH. Pri hrdzavení sa zapája aj kyslík zo vzduchu. Tento zjednodušený model nie je vhodný na overenie zákona."
	elif first == second:
		feedback = "Vzorky sú rovnaké. Na overenie zákona odváž látky pred reakciou a jej produkty."
	elif expected.is_empty():
		feedback = "Medzi meraniami neprebehla reakcia zodpovedajúca prvej vzorke. Skús ju na inom prístroji."
	elif second != expected:
		var missing := _difference(expected, second)
		var extra := _difference(second, expected)
		if not missing.is_empty():
			feedback = "Chýba " + experiment.quantities(missing) + ". "
		if not extra.is_empty():
			feedback += "Navyše je " + experiment.quantities(extra) + ". "
		feedback += "Skontroluj aj plyny a nezreagované látky."
	elif delta == 0 and before.atoms == after.atoms:
		verified = true
		feedback = "Zákon zachovania hmotnosti platí. Vznikli iné látky, ale atómy sa len preskupili. Ich počty aj celková hmotnosť zostali rovnaké."
	else:
		feedback = "Skontroluj, či sa do merania dostali všetky látky z pokusu."
	return {"delta": delta, "verified": verified, "feedback": feedback, "before": before, "after": after}

func open() -> void:
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	var row := UI.row(page, 12)
	for i in 2:
		var sample: Dictionary = inventory.measurements[i]
		var data: Dictionary = experiment.weigh(sample)
		var panel := UI.panel(row, UI.CARD, 14, 14)
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		var column := UI.column(panel, 5)
		UI.label(column, "Meranie %d" % (i + 1), 15, UI.MUTED)
		UI.label(column, "—" if sample.is_empty() else experiment.grams(data.mg), 25, UI.MINT, true)
		_line(column).text = "Bez záznamu" if sample.is_empty() else experiment.quantities(sample)
		_line(column, UI.MUTED, 14).text = experiment.atom_summary(data.atoms)
	retry.visible = full()
	if full():
		var result := comparison()
		var sign_text := "+" if result.delta > 0 else ""
		UI.label(page, "Rozdiel hmotností   " + sign_text + experiment.grams(result.delta), 21, UI.MINT if result.delta == 0 else AMBER, true)
		UI.label(page, "Počty atómov v modeli   ·   prvé a druhé meranie", 14, UI.MUTED)
		var counts := HFlowContainer.new()
		page.add_child(counts)
		for symbol in experiment.atomic_masses:
			var a := int(result.before.atoms.get(symbol, 0))
			var b := int(result.after.atoms.get(symbol, 0))
			if a + b > 0:
				UI.label(UI.panel(counts, UI.BG, 8, 8), "%s   %d → %d" % [symbol, a, b], 16, UI.MINT if a == b else AMBER)
		_line(page, UI.MINT if result.verified else AMBER, 17).text = result.feedback
	else:
		_line(page).text = _hint()
	page.get_parent().scroll_vertical = 0
	dialog.popup_centered(Vector2i(700, 480))
