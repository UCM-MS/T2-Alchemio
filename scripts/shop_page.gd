extends ColorRect

signal purchase_requested(id: String)

const UI = preload("res://scripts/workspace_ui.gd")

var inventory: RefCounted
var offers: Dictionary
var cards := {}

func configure(stock: RefCounted, catalog: Dictionary) -> void:
	inventory = stock
	offers = catalog.shop_offers
	color = UI.BG
	theme = UI.theme()
	var page := UI.page(self)
	var margins := page.get_parent() as MarginContainer
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 32)
	margins.add_theme_constant_override("margin_top", 66)
	UI.label(page, "Obchod", 26, UI.TEXT, true)
	var shelf := UI.row(page, 16)
	for id in offers:
		var offer: Dictionary = offers[id]
		var payment_formula := ""
		for substance in catalog.substances:
			if substance.id == offer.payment:
				payment_formula = substance.display_formula
				break
		var panel := UI.panel(shelf, UI.PANEL, 18)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var content := UI.column(panel, 12)
		var heading := UI.row(content, 12)
		UI.badge(heading, id, 52)
		UI.label(heading, offer.name, 20, UI.TEXT, true)
		UI.label(content, "Cena  ·  %d × %s" % [offer.price, payment_formula], 16, UI.TEXT)
		var stock_label := UI.label(content, "", 14, UI.MUTED)
		var buy_button := UI.button(content, "Kúpiť")
		buy_button.custom_minimum_size.y = 42
		UI.primary(buy_button)
		buy_button.pressed.connect(purchase_requested.emit.bind(id))
		cards[id] = {"button": buy_button, "stock_label": stock_label, "formula": payment_formula}

func refresh() -> void:
	for id in cards:
		var card: Dictionary = cards[id]
		card.stock_label.text = "V zásobe máš %d × %s" % [inventory.stock[offers[id].payment], card.formula]
		card.button.disabled = not inventory.can_buy(id)
