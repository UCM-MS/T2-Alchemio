extends RefCounted
## Session stock and temporarily transferred laboratory portions.
const Catalog = preload("res://scripts/catalog.gd")
const RobotAbilities = preload("res://scripts/robot_abilities.gd")
const WATER_RIFLE := "water_rifle"
const WEAPON_NAMES := {WATER_RIFLE: "Vodná puška"}
const CART_QUOTA := {"H": 2, "O": 2, "water": 2}
var shop_offers: Dictionary
var stock: Dictionary = {}
var sample: Dictionary = {}
var outlets: Dictionary = {}
var robot_module := ""
var robot_weapon := ""
var water_rifle_unlocked := false
var water_quest_started := false
var cart_quest_started := false
var cart_delivery := {"H": 0, "O": 0, "water": 0}

static func cart_quota_met(delivery: Dictionary) -> bool:
	for id in CART_QUOTA:
		if delivery.get(id, 0) < CART_QUOTA[id]:
			return false
	return true

func shop_unlocked() -> bool:
	return cart_quota_met(cart_delivery)

func has_boss_elements() -> bool:
	return stock.Mg > 0 and stock.S > 0 and stock.Fe > 0

func can_buy(id: String) -> bool:
	var offer: Dictionary = shop_offers.get(id, {})
	return shop_unlocked() and not offer.is_empty() and stock[offer.payment] >= offer.price

func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	var offer: Dictionary = shop_offers[id]
	stock[offer.payment] -= int(offer.price)
	stock[id] += 1
	return true

func is_weapon_unlocked(id: String) -> bool:
	return WEAPON_NAMES.has(id) and (id != WATER_RIFLE or water_rifle_unlocked)

func equip_weapon(id: String) -> bool:
	if id == robot_weapon or not is_weapon_unlocked(id):
		return false
	robot_weapon = id
	return true

func unequip_weapon() -> bool:
	if robot_weapon.is_empty():
		return false
	robot_weapon = ""
	return true

func equip_robot_module(id: String, discoveries: Dictionary) -> bool:
	if id == robot_module or not RobotAbilities.MODULES.has(id) or not discoveries.has(id):
		return false
	robot_module = id
	return true

func unequip_robot_module() -> bool:
	if robot_module.is_empty():
		return false
	robot_module = ""
	return true

func _init() -> void:
	var catalog := Catalog.load_data()
	shop_offers = catalog.shop_offers
	for substance in Catalog.stock_items(catalog):
		stock[substance.id] = 0

func credit(products: Dictionary) -> void:
	for id in stock:
		var count: int = products.get(id, 0)
		if count > 0:
			stock[id] += count

func take_from_stock(id: String) -> bool:
	if stock.get(id, 0) <= 0:
		return false
	stock[id] -= 1
	return true

func add_to_sample(id: String) -> bool:
	if not take_from_stock(id):
		return false
	sample[id] = sample.get(id, 0) + 1
	return true

func return_sample() -> void:
	credit(sample)
	sample.clear()
	credit(outlets)
	outlets.clear()

func collect_outlet(id: String) -> bool:
	if not outlets.has(id):
		return false
	stock[id] += outlets[id]
	outlets.erase(id)
	return true
