extends RefCounted

static func apply_cooling(unit: Dictionary) -> void:
	unit.heat = maxi(0, unit.heat - 1)
	unit.locked = unit.hot and not unit.melt
	unit.hot = unit.locked and unit.heat > 3
	unit["shield"] = 0
	unit["evade"] = 0

static func apply_supply(unit: Dictionary) -> void:
	unit["heat"] = 0
	unit["hot"] = false
	unit["locked"] = false
	unit["melt"] = false
	unit["shield"] = 0
	unit["evade"] = 0
	unit["extra"] = 0

static func rebuild_deck(draw: Array, hand: Array, discard: Array) -> Array:
	var deck: Array = []
	deck.append_array(draw)
	deck.append_array(hand)
	deck.append_array(discard)
	return deck

static func guard_state(cell: Vector2i) -> Dictionary:
	return {
		"hp": 340,
		"max_hp": 340,
		"power": 60,
		"max_power": 85,
		"regen": 9,
		"cell": cell,
		"ammo": 12,
		"heat": 0,
		"hot": false,
		"locked": false,
		"melt": false,
		"damage": 0,
		"kills": 0,
		"extra": 0,
		"shield": 0,
		"evade": 0,
		"level": 1
	}

const UNIT_KEYS := [
	"hp", "max_hp", "power", "max_power", "regen", "cell", "ammo",
	"heat", "hot", "locked", "melt", "damage", "kills", "level",
	"extra", "shield", "evade",
]

static func copy_unit(state: Dictionary) -> Dictionary:
	var unit := {}
	for key in UNIT_KEYS:
		unit[key] = state[key]
	return unit


static func label(index: int) -> String:
	return "步兵" if index == 0 else "护卫哨兵"
