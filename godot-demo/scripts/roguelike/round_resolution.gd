extends RefCounted

const Data = preload("res://scripts/roguelike/floor_data.gd")
const Unit = preload("res://scripts/roguelike/unit_state.gd")
const Redirect = preload("res://scripts/roguelike/target_redirect.gd")


static func faster(a: Dictionary, b: Dictionary) -> bool:
	for key in ["speed", "base", "side", "order", "part"]:
		if a[key] != b[key]:
			return a[key] > b[key] if key in ["speed", "base"] else a[key] < b[key]
	return false

static func resolve(next: Dictionary, entries: Array, actors: Array[Dictionary], active_unit: int, line_clear: Callable) -> Dictionary:
	var notes: Array[String] = []
	var timeline: Array = []
	var candidates: Array[Dictionary] = []
	var spent := {}
	var legal := func(attacker: String, source: String) -> bool:
		var enemy: Dictionary = next.enemies[int(attacker)]
		var ally: Dictionary = actors[int(source)]
		return enemy.hp > 0 and ally.hp > 0 and _in_fire_arc(enemy.cell, ally.cell, enemy.reach, line_clear)
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var line: String
		var resolved_target: int = entry.target
		if entry.side == 0:
			line = _perform_player(next, entry, actors[entry.actor], line_clear)
			if entry.kind in ["cover", "taunt"] and actors[entry.actor].hp > 0 and actors[entry.actor].power >= Data.CARDS[entry.id].cost:
				actors[entry.actor].power -= Data.CARDS[entry.id].cost
				var pending: Array[Dictionary] = []
				for other in range(index + 1, entries.size()):
					var attack := _redirect_attack(entries[other], other)
					if not attack.is_empty():
						pending.append(attack)
				var produced := Redirect.collect({"id": str(index), "kind": entry.kind, "source": str(entry.actor), "target": str(entry.target)}, pending, legal)
				candidates.append_array(produced)
				line = "%s · %s" % [Data.CARDS[entry.id].label, "已登记目标迁移" if not produced.is_empty() else "无合规攻击"]
		else:
			var attack := _redirect_attack(entry, index)
			var transferred := false
			if not attack.is_empty() and next.enemies[entry.enemy].ammo > 0:
				var redirect := Redirect.resolve(attack, candidates, legal, spent)
				resolved_target = int(redirect.target)
				transferred = not redirect.effect_id.is_empty()
			line = _perform_enemy(next, entry, actors, resolved_target, line_clear)
			if transferred:
				line += " · 目标迁移"
		timeline.append({"entry": entry, "text": line, "target": resolved_target})
		if not line.is_empty():
			notes.append(line)
	next.merge(actors[active_unit], true)
	return {"state": next, "actors": actors, "notes": notes, "timeline": timeline}

static func _redirect_attack(entry: Dictionary, index: int) -> Dictionary:
	if entry.side != 1 or entry.kind not in ["shot", "area"]:
		return {}
	return {"id": str(index), "kind": "single" if entry.kind == "shot" else "area", "attacker": str(entry.enemy), "target": str(entry.target)}

static func _perform_player(next: Dictionary, action: Dictionary, actor: Dictionary, line_clear: Callable) -> String:
	var card: Dictionary = Data.CARDS[action.id]
	var label: String = card.label
	if actor.hp <= 0:
		return "%s：机体已击毁" % label
	if action.kind == "attack":
		if actor.melt or actor.locked:
			return "%s：机体禁火" % label
		if actor.ammo < card.ammo:
			return "%s：弹丸不足" % label
		actor.ammo -= card.ammo
		actor.heat += 1
		var enemy: Dictionary = next.enemies[action.target]
		var result := "%s：落空，消耗 %d 枚" % [label, card.ammo]
		if enemy.hp > 0 and _in_fire_arc(actor.cell, enemy.cell, 4, line_clear):
			var absorbed := mini(enemy.shield, card.damage)
			enemy.shield -= absorbed
			var damage := mini(enemy.hp, card.damage - absorbed)
			enemy.hp -= damage
			actor.damage += damage
			result = "%s → %s · %d 伤害" % [label, enemy.label, damage]
			if absorbed > 0:
				result += "（格挡 %d）" % absorbed
			if enemy.hp <= 0:
				actor.kills += 1
				next.gold += enemy.gold
				result += " · 击毁 +%d 金" % enemy.gold
		if actor.heat >= 5:
			actor.melt = true
			result += " · 熔毁"
		elif actor.heat == 4:
			actor.hot = true
			result += " · 下回合禁火"
		return result
	if actor.power < card.cost:
		return "%s：功率不足" % label
	if action.kind in ["cover", "taunt"]:
		return ""
	actor.power -= card.cost
	match action.kind:
		"guard": actor.shield += card.value
		"evade": actor.evade = maxi(actor.evade, card.value)
		"ready": actor.extra += 1
		"cool": actor.heat = maxi(0, actor.heat - 1)
	return "%s · 功率 −%d" % [label, card.cost]

static func _perform_enemy(next: Dictionary, action: Dictionary, actors: Array[Dictionary], target: int, line_clear: Callable) -> String:
	var enemy: Dictionary = next.enemies[action.enemy]
	if enemy.hp <= 0:
		return "%s：已击毁，行动取消" % enemy.label
	match action.kind:
		"rest": return "%s · 整备" % enemy.label
		"patrol": return "%s · 调整站位" % enemy.label
		"guard":
			if enemy.power < 20:
				return "%s：功率不足" % enemy.label
			enemy.power -= 20
			enemy.shield = 40
			return "%s · 格挡 40" % enemy.label
	if enemy.ammo <= 0 or (action.kind != "area" and actors[target].hp <= 0):
		return "%s：取消攻击" % enemy.label
	enemy.ammo -= 1
	enemy.heat += 1
	var hits: Array[String] = []
	for index in actors.size():
		var ally: Dictionary = actors[index]
		if ally.hp <= 0:
			continue
		var hit: bool = ally.cell in action.area if action.kind == "area" else index == target and _in_fire_arc(enemy.cell, ally.cell, enemy.reach, line_clear)
		if hit:
			hits.append(_damage_ally(ally, index, enemy[action.kind]))
	return "%s：攻击落空" % enemy.label if hits.is_empty() else "%s → %s" % [enemy.label, " / ".join(hits)]

static func _in_fire_arc(from: Vector2i, to: Vector2i, reach: int, line_clear: Callable) -> bool:
	return Data.distance(from, to) <= reach and line_clear.call(from, to)

static func _damage_ally(ally: Dictionary, index: int, damage: int) -> String:
	if ally.evade > 0 and damage <= ally.evade:
		return "%s闪避 %d 伤害" % [Unit.label(index), damage]
	ally.evade = 0
	var absorbed := mini(ally.shield, damage)
	ally.shield -= absorbed
	ally.hp = maxi(0, ally.hp - damage + absorbed)
	return "%s · %d 伤害%s" % [Unit.label(index), damage - absorbed, "（格挡 %d）" % absorbed if absorbed > 0 else ""]

