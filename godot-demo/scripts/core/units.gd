extends RefCounted
# 单位：工厂、单位表查询。
# 单位是普通 Dictionary（字段见 make），AI / 规则 / UI 都只按字段读写。

const Catalog := preload("res://scripts/core/catalog.gd")
const Board := preload("res://scripts/core/board.gd")

static func make(id: String, side: String, type: String, cell_id: String, power_start: int) -> Dictionary:
	var st: Dictionary = Catalog.STATS[type]
	return {
		"id": id, "side": side, "type": type, "name": id + " " + st["name"],
		"cell": Board.cell(cell_id), "facing": initial_facing(side), "hp": st["hp"], "max_hp": st["hp"],
		"dmg": st["dmg"], "shots": st["shots"], "heat_max": st["heat"], "cooling": st["cooling"],
		"ammo": st["ammo"], "heat": 0, "overheat": 0,
		"power": power_start, "moves_used": 0,
		"alive": true, "evading": false, "spec": "",
		"def_buff": 0, "heat_buff": 0, "invincible": 0, "no_fire": false, "weak": false,
		"died_round": -99, "deaths": 0, "fired": 0, "declared": "none",
	}

static func initial_facing(side: String) -> Vector2i:
	return Vector2i.UP if side == "ally" else Vector2i.DOWN

static func facing(unit: Dictionary) -> Vector2i:
	return unit.get("facing", initial_facing(unit["side"]))

static func configure_infantry(unit: Dictionary, chassis: String, launcher: String) -> void:
	var chassis_data: Dictionary = Catalog.INFANTRY_CHASSIS[chassis]
	var launcher_data: Dictionary = Catalog.INFANTRY_LAUNCHER[launcher]
	unit["hp"] = chassis_data["hp"]
	unit["max_hp"] = chassis_data["hp"]
	unit["power_max"] = chassis_data["power_max"]
	unit["power_regen"] = chassis_data["power_regen"]
	unit["power"] = mini(int(unit["power"]), power_cap(unit))
	unit["heat_max"] = launcher_data["heat_max"]
	unit["cooling"] = launcher_data["cooling"]
	unit["shots"] = launcher_data["shots"]

static func power_cap(unit: Dictionary) -> int:
	return int(unit.get("power_max", 100))

static func power_recovery(unit: Dictionary, settings: Dictionary) -> int:
	return int(unit.get("power_regen", settings["powerRegen"]))

static func prepare_standard(unit: Dictionary) -> void:
	if unit["type"] != "sentry":
		unit["ammo"] = 0
	if unit["type"] == "heavy":
		unit["assembly"] = "unassembled"
		unit["hp"] = 100
		unit["max_hp"] = 100
		unit["no_fire"] = true

static func own_workbench(unit: Dictionary) -> Vector2i:
	return Board.cell(Board.WORKBENCH[0 if unit["side"] == "ally" else 1])

static func is_protected(unit: Dictionary) -> bool:
	return unit["invincible"] > 0 or (unit.get("assembly") == "unassembled" and Board.on_supply(unit["side"], unit["cell"]))

static func can_assemble(unit: Dictionary) -> bool:
	return (unit.get("type") == "heavy" and unit.get("assembly") == "unassembled" and unit["alive"]
		and unit["cell"] == own_workbench(unit) and unit["declared"] == "none" and not unit.get("assembly_failed", false))

static func assemble(unit: Dictionary) -> bool:
	if not can_assemble(unit):
		return false
	unit["assembly"] = "pending"
	unit["no_fire"] = false
	unit["declared"] = "assemble"
	return true

static func activate_launcher(unit: Dictionary) -> bool:
	if unit.get("assembly") != "pending":
		return false
	var upgraded_hp: int = Catalog.STATS["heavy"]["hp"]
	# 提升上限时保留已损失的血量。
	unit["hp"] += upgraded_hp - int(unit["max_hp"])
	unit["max_hp"] = upgraded_hp
	unit["assembly"] = "active"
	return true

static func roster(power_start: int, standard: bool = false) -> Array:
	var out := []
	for side in ["ally", "enemy"]:
		for i in Catalog.START_UNITS.size():
			var spec: Dictionary = Catalog.START_UNITS[i]
			var cell_id: String = spec["cell"]
			var prefix := "P" if side == "ally" else "E"
			if side == "enemy":
				cell_id = Board.cid(Board.opposite(Board.cell(cell_id)))
			var unit := make(prefix + str(i + 1), side, spec["type"], cell_id, power_start)
			if standard:
				prepare_standard(unit)
			out.append(unit)
	return out

# 活着的单位在 c 上的下标；没有返回 -1
static func index_at(units: Array, c: Vector2i) -> int:
	for i in units.size():
		var u: Dictionary = units[i]
		if u["alive"] and u["cell"] == c:
			return i
	return -1

static func occupied(units: Array, c: Vector2i, except_unit: Dictionary = {}) -> bool:
	for u in units:
		if u != except_unit and u["cell"] == c:
			return true
	return false

static func alive_of(units: Array, side: String) -> Array:
	var out := []
	for u in units:
		if u["alive"] and u["side"] == side:
			out.append(u)
	return out

static func first_alive(units: Array, side: String) -> int:
	for i in units.size():
		if units[i]["alive"] and units[i]["side"] == side:
			return i
	return -1
