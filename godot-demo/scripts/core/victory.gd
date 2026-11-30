extends RefCounted
# 胜负判定：控制度归零的即时判定，以及最后一回合的计分判定。

const Board := preload("res://scripts/core/board.gd")

static func check(ctl_ally: int, ctl_enemy: int, dmg_ally: int, dmg_enemy: int) -> Dictionary:
	if ctl_ally <= 0 and ctl_enemy <= 0:
		if dmg_ally > dmg_enemy:
			return {"over": true, "winner": "ally", "msg": "双方控制度同时归零，我方累计伤害领先，胜利"}
		if dmg_ally < dmg_enemy:
			return {"over": true, "winner": "enemy", "msg": "双方控制度同时归零，敌方累计伤害领先，胜利"}
		return {"over": true, "winner": "draw", "msg": "双方控制度同时归零，累计伤害相同，平局"}
	if ctl_ally <= 0:
		return {"over": true, "winner": "enemy", "msg": "我方控制度归零，失败"}
	if ctl_enemy <= 0:
		return {"over": true, "winner": "ally", "msg": "敌方控制度归零，胜利"}
	return {"over": false, "msg": ""}

static func by_score(ctl_ally: int, ctl_enemy: int, dmg_ally: int, dmg_enemy: int, hp_ally: int, hp_enemy: int) -> Dictionary:
	if ctl_ally > ctl_enemy:
		return _result("ally", "控制度领先，胜利")
	if ctl_ally < ctl_enemy:
		return _result("enemy", "控制度落后，失败")
	if dmg_ally > dmg_enemy:
		return _result("ally", "伤害领先，胜利")
	if dmg_ally < dmg_enemy:
		return _result("enemy", "伤害落后，失败")
	if hp_ally > hp_enemy:
		return _result("ally", "总剩余血量领先，胜利")
	if hp_ally < hp_enemy:
		return _result("enemy", "总剩余血量落后，失败")
	return _result("draw", "平局")

static func _result(winner: String, msg: String) -> Dictionary:
	return {"over": true, "winner": winner, "msg": "%d 回合结束：%s" % [Board.MAX_ROUND, msg]}
