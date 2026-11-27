extends RefCounted
# 占领区：初始归属与每回合结算。
# 更新归属，并报告归属变化与本回合计分。

const Board := preload("res://scripts/core/board.gd")
const MAX_PROGRESS := 2
const CONTROL_COST := 4

static func initial_zones() -> Dictionary:
	var zones := {}
	for name in Board.CAPTURE_ZONES:
		zones[name] = {"owner": "none", "progress": {"ally": 0, "enemy": 0}}
	return zones

static func resolve(zones: Dictionary, units: Array) -> Dictionary:
	var changes := []
	var held := {"ally": 0, "enemy": 0}
	for name in zones:
		var zone: Dictionary = zones[name]
		var present := {"ally": false, "enemy": false}
		for u in units:
			if u["alive"] and not u["weak"] and u["invincible"] <= 0 and Board.cid(u["cell"]) in Board.CAPTURE_ZONES[name]:
				present[u["side"]] = true
		var previous: String = zone["owner"]
		var progress: Dictionary = zone["progress"]
		if present["ally"] != present["enemy"]:
			var side := "ally" if present["ally"] else "enemy"
			var opponent := "enemy" if side == "ally" else "ally"
			if progress[opponent] > 0:
				progress[opponent] -= 1
				if previous == opponent and progress[opponent] == 0:
					progress[side] = MAX_PROGRESS
			else:
				progress[side] = mini(MAX_PROGRESS, int(progress[side]) + 1)
		elif not present["ally"] and previous != "none":
			progress[previous] -= 1

		var owner := previous
		if owner != "none" and progress[owner] == 0:
			owner = "none"
		if progress["ally"] == MAX_PROGRESS:
			owner = "ally"
		elif progress["enemy"] == MAX_PROGRESS:
			owner = "enemy"
		zone["owner"] = owner
		if owner != previous:
			changes.append({"zone": name, "side": owner})
		if owner != "none":
			held[owner] += 1
	return {"changes": changes, "held": held}
