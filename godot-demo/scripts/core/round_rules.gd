extends RefCounted
# 回合结束结算：复活、保护与虚弱解除、补给区回血、冷却、增益衰减、功率成长。
# 只改单位字段，返回日志行；不碰控制度、回合数、金币。

const Board := preload("res://scripts/core/board.gd")
const Combat := preload("res://scripts/core/combat.gd")
const Movement := preload("res://scripts/core/movement.gd")
const Units := preload("res://scripts/core/units.gd")

# ctx: {round:int, settings:Dictionary}
static func apply(units: Array, ctx: Dictionary) -> Array:
	var round_no: int = ctx["round"]
	var st: Dictionary = ctx["settings"]
	var lines := []
	for u in units:
		if not u["alive"]:
			if revive_remaining(u, round_no, st) == 0:
				var line := revive(u, units)
				lines.append(line)
				if u["side"] == "enemy" and ctx.has("private_lines"):
					ctx["private_lines"].append(line)
			continue
		if Board.on_supply(u["side"], u["cell"]):
			activate_supply(u)
			u["hp"] = mini(int(u["max_hp"]), int(u["hp"]) + int(round(int(u["max_hp"]) * float(st["supplyHeal"]))))
		elif u["invincible"] > 0:
			u["invincible"] -= 1
		if u["def_buff"] > 0:
			u["def_buff"] = int(u["def_buff"]) - 1
		u["heat"] = maxi(0, int(u["heat"]) - Combat.cooling_of(u, st))
		if u["heat_buff"] > 0:
			u["heat_buff"] -= 1
		if u["overheat"] > 0:
			u["overheat"] = int(u["overheat"]) - 1
			if u["overheat"] == 0:
				u["heat"] = 0
		u["power"] = mini(Units.power_cap(u), int(u["power"]) + Units.power_recovery(u, st))
		u["moves_used"] = 0
		u["evading"] = false
	return lines

static func revive_remaining(u: Dictionary, round_no: int, st: Dictionary) -> int:
	var wait := int(st["reviveWait"]) + maxi(0, int(u["deaths"]) - 1) * int(st["reviveWaitStep"])
	return maxi(0, int(u["died_round"]) + wait - round_no)

static func activate_supply(u: Dictionary) -> void:
	if Board.on_supply(u["side"], u["cell"]):
		u["invincible"] = 0
		u["weak"] = false

# 复活：20% 血、无敌 2 回合、虚弱持续到返回己方补给区。
static func revive(u: Dictionary, units: Array) -> String:
	var origin: Vector2i = u["cell"]
	if not Movement.can_stand(units, u, origin):
		var closest := Board.SIZE * 2
		for y in Board.SIZE:
			for x in Board.SIZE:
				var cell := Vector2i(x, y)
				if u["side"] == "enemy":
					cell = Board.opposite(cell)
				var distance := absi(cell.x - origin.x) + absi(cell.y - origin.y)
				if distance < closest and Movement.can_stand(units, u, cell):
					closest = distance
					u["cell"] = cell
	u["alive"] = true
	u["hp"] = maxi(1, int(ceil(int(u["max_hp"]) * 0.2)))
	u["invincible"] = 2
	u["weak"] = true
	u["heat"] = 0
	u["overheat"] = 0
	u["def_buff"] = 0
	u["heat_buff"] = 0
	activate_supply(u)
	return "%s 在 %s 复活（20%% 血）%s" % [u["name"], Board.cid(u["cell"]), "，虚弱：禁火、禁占点" if u["weak"] else "，已激活己方补给区"]
