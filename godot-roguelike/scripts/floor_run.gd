extends RefCounted

const Data = preload("res://scripts/floor_data.gd")

var config: Dictionary
var state: Dictionary
var phase := "setup"
var round_number := 0
var dice: Array = []
var move_deck: Array = []
var move_hand: Array = []
var move_discard: Array = []
var action_deck: Array = []
var action_hand: Array = []
var action_discard: Array = []
var plan: Array = []
var selection_order := 0
var intents: Array = []
var log_lines: Array[String] = []
var fixture := true
var rng := RandomNumberGenerator.new()

func start(options: Dictionary) -> void:
	config = options.duplicate()
	fixture = options.get("fixture", true)
	if fixture:
		rng.seed = 20261130
	else:
		rng.randomize()
	var tough: bool = config.get("chassis", 1) == 0
	var hp := 350 if tough else 300
	var enemies: Array = Data.HOSTILES.duplicate(true)
	for enemy: Dictionary in enemies:
		enemy.merge({"max_hp": enemy.hp, "cursor": 0, "shield": 0, "ammo": 20, "heat": 0, "power": 60})
	state = {
		"hp": hp, "max_hp": hp, "power": 60, "max_power": 85 if tough else 100,
		"regen": 9 if tough else 16, "cell": Data.START, "ammo": 30, "heat": 0,
		"hot": false, "locked": false, "melt": false, "gold": 0, "damage": 0, "kills": 0,
		"level": 1, "extra": 0, "shield": 0, "evade": 0, "event_used": false,
		"enemies": enemies, "recruit": false,
	}
	move_deck = Data.INITIAL_MOVES.duplicate()
	action_deck = Data.INITIAL_ACTIONS.duplicate()
	if config.get("weapon", 0) == 1:
		action_deck[action_deck.find("burst")] = "cool"
	if not fixture:
		_shuffle(move_deck)
		_shuffle(action_deck)
		_ensure_opening(move_deck, ["advance", "sprint"], 2)
		_ensure_opening(action_deck, ["shot", "aim", "burst"], 4)
	move_hand.clear()
	move_discard.clear()
	action_hand.clear()
	action_discard.clear()
	log_lines.clear()
	round_number = 0
	_begin_round()

func _shuffle(deck: Array) -> void:
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var old = deck[j]
		deck[j] = deck[i]
		deck[i] = old

func _ensure_opening(deck: Array, allowed: Array, count: int) -> void:
	for i in range(count):
		if deck[i] in allowed:
			return
	for i in range(count, deck.size()):
		if deck[i] in allowed:
			var card = deck.pop_at(i)
			deck.push_front(card)
			return

func _draw(deck: Array, hand: Array, discard: Array, maximum: int, amount: int, is_move: bool) -> void:
	for i in amount:
		if hand.size() >= maximum:
			return
		if deck.is_empty():
			deck.assign(discard)
			discard.clear()
			var order: Array = []
			if fixture:
				if is_move and round_number == 8:
					order = ["sprint", "advance", "advance", "sprint"]
				elif not is_move and round_number == 6:
					order = ["shot", "shot", "aim", "shot"]
				elif not is_move and round_number == 11:
					order = ["shot", "aim", "guard", "shot", "ready"]
			var check := deck.duplicate()
			var sorted_order := order.duplicate()
			check.sort()
			sorted_order.sort()
			if not order.is_empty() and check == sorted_order:
				deck.assign(order)
			else:
				_shuffle(deck)
		if deck.is_empty():
			return
		hand.append(deck.pop_front())

func _begin_round() -> void:
	round_number += 1
	phase = "move"
	plan = [null] if state.level == 1 else [null, null]
	selection_order = 0
	state.heat = maxi(0, state.heat - 1)
	state.locked = state.hot and not state.melt
	state.hot = state.locked and state.heat > 3
	state.shield = 0
	state.evade = 0
	for enemy: Dictionary in state.enemies:
		enemy.heat = maxi(0, enemy.heat - 1)
		enemy.shield = 0
	_draw(move_deck, move_hand, move_discard, 3, 2 if round_number == 1 else 1, true)
	_draw(action_deck, action_hand, action_discard, 6, 4 if round_number == 1 else 1 + int(state.extra), false)
	state.extra = 0
	dice.clear()
	for i in plan.size():
		dice.append((4 if state.level == 1 else [5, 3][i]) if fixture else rng.randi_range(1, 6))
	_build_intents()
	_log("第 %02d 回合 · 速度骰 %s" % [round_number, "/".join(dice.map(func(d): return str(d)))])

func _build_intents() -> void:
	intents.clear()
	for i in state.enemies.size():
		var enemy: Dictionary = state.enemies[i]
		if enemy.hp <= 0 or Data.distance(enemy.cell, state.cell) > enemy.lock:
			continue
		var kind: String = enemy.cycle[enemy.cursor % enemy.cycle.size()]
		enemy.cursor += 1
		if kind == "patrol":
			var next: Vector2i = Vector2i(4, 2) if enemy.cell == Vector2i(4, 1) else Vector2i(4, 1)
			if next != state.cell:
				enemy.cell = next
		var speed: int = 5 if kind == "guard" else enemy.die
		var area: Array = []
		if kind == "area" and Data.distance(enemy.cell, state.cell) <= enemy.reach:
			area.append(state.cell)
			if state.cell.x + 1 < Data.SIZE.x:
				area.append(state.cell + Vector2i.RIGHT)
		intents.append({"enemy": i, "kind": kind, "base": speed, "speed": speed, "area": area})

func enemy_at(cell: Vector2i) -> int:
	for i in state.enemies.size():
		var enemy: Dictionary = state.enemies[i]
		if enemy.hp > 0 and enemy.cell == cell:
			return i
	return -1

func reachable(index: int) -> Dictionary:
	var results := {}
	if phase != "move" or index < 0 or index >= move_hand.size():
		return results
	var id: String = move_hand[index]
	var card: Dictionary = Data.CARDS[id]
	if state.power < card.cost:
		return results
	var queue: Array[Vector2i] = [state.cell]
	var seen := {state.cell: 0}
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var steps: int = seen[cell]
		if steps == card.steps:
			continue
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + direction
			if next.x < 0 or next.y < 0 or next.x >= Data.SIZE.x or next.y >= Data.SIZE.y or seen.has(next) or enemy_at(next) >= 0:
				continue
			var spec: int = config.get("terrain", 0)
			if next == Data.HIGH and (id != "cross" or spec == 0):
				continue
			if next == Data.TUNNEL and (id != "cross" or spec != 0):
				continue
			seen[next] = steps + 1
			results[next] = steps + 1
			queue.append(next)
	return results

func confirm_move(index := -1, destination := Vector2i(-1, -1)) -> bool:
	if phase != "move":
		return false
	if index >= 0:
		if not reachable(index).has(destination):
			return false
		var id: String = move_hand.pop_at(index)
		state.power -= Data.CARDS[id].cost
		move_discard.append(id)
		state.cell = destination
		_log("%s → %s" % [Data.CARDS[id].label, Data.coord(destination)])
	phase = "plan"
	return true

func valid_target(index: int) -> bool:
	if index < 0 or index >= state.enemies.size():
		return false
	var enemy: Dictionary = state.enemies[index]
	return enemy.hp > 0 and Data.distance(enemy.cell, state.cell) <= 4

func assign(slot: int, index: int, target := -1) -> bool:
	if phase != "plan" or slot < 0 or slot >= plan.size() or index < 0 or index >= action_hand.size():
		return false
	var id: String = action_hand[index]
	if Data.CARDS[id].kind == "attack" and (state.locked or state.melt or not valid_target(target)):
		return false
	for i in plan.size():
		if plan[i] != null and plan[i].index == index:
			plan[i] = null
	selection_order += 1
	plan[slot] = {"index": index, "id": id, "target": target, "order": selection_order}
	return true

func clear_slot(slot: int) -> void:
	if phase == "plan" and slot >= 0 and slot < plan.size():
		plan[slot] = null

func swap_slots() -> void:
	if phase == "plan" and plan.size() == 2:
		var previous = plan[0]
		plan[0] = plan[1]
		plan[1] = previous


func queue() -> Array:
	var actions: Array = []
	for intent: Dictionary in intents:
		var entry := intent.duplicate()
		entry.side = 1
		entry.order = entry.enemy
		entry.part = 0
		actions.append(entry)
	for slot in plan.size():
		var draft = plan[slot]
		if draft == null:
			continue
		var card: Dictionary = Data.CARDS[draft.id]
		for part in card.offsets.size():
			actions.append({
				"side": 0, "kind": card.kind, "id": draft.id, "target": draft.target,
				"base": dice[slot], "speed": dice[slot] + card.offsets[part],
				"order": draft.order, "part": part,
			})
	actions.sort_custom(_faster)
	return actions

func _faster(a: Dictionary, b: Dictionary) -> bool:
	for key in ["speed", "base", "side", "order", "part"]:
		if a[key] != b[key]:
			return a[key] > b[key] if key in ["speed", "base"] else a[key] < b[key]
	return false

func preview() -> Dictionary:
	return _resolve(state.duplicate(true))

func _resolve(next: Dictionary) -> Dictionary:
	var notes: Array[String] = []
	var timeline: Array = []
	for entry: Dictionary in queue():
		var line := _perform_player(next, entry) if entry.side == 0 else _perform_enemy(next, entry)
		timeline.append({"entry": entry, "text": line})
		if not line.is_empty():
			notes.append(line)
	return {"state": next, "notes": notes, "timeline": timeline}

func _perform_player(next: Dictionary, action: Dictionary) -> String:
	var card: Dictionary = Data.CARDS[action.id]
	var label: String = card.label
	if next.hp <= 0:
		return "%s：机体已击毁" % label
	if action.kind == "attack":
		if next.melt or next.locked:
			return "%s：机体禁火" % label
		if next.ammo < card.ammo:
			return "%s：弹丸不足" % label
		next.ammo -= card.ammo
		next.heat += 1
		var enemy: Dictionary = next.enemies[action.target]
		var result := "%s：落空，消耗 %d 枚" % [label, card.ammo]
		if enemy.hp > 0 and Data.distance(next.cell, enemy.cell) <= 4:
			var absorbed := mini(enemy.shield, card.damage)
			enemy.shield -= absorbed
			var damage := mini(enemy.hp, card.damage - absorbed)
			enemy.hp -= damage
			next.damage += damage
			result = "%s → %s · %d 伤害" % [label, enemy.label, damage]
			if absorbed > 0:
				result += "（格挡 %d）" % absorbed
			if enemy.hp <= 0:
				next.kills += 1
				next.gold += enemy.gold
				result += " · 击毁 +%d 金" % enemy.gold
		if next.heat >= 5:
			next.melt = true
			result += " · 熔毁"
		elif next.heat == 4:
			next.hot = true
			result += " · 下回合禁火"
		return result
	if next.power < card.cost:
		return "%s：功率不足" % label
	next.power -= card.cost
	match action.kind:
		"guard": next.shield += card.value
		"evade": next.evade = maxi(next.evade, card.value)
		"ready": next.extra += 1
		"cool": next.heat = maxi(0, next.heat - 1)
	return "%s · 功率 −%d" % [label, card.cost]

func _perform_enemy(next: Dictionary, action: Dictionary) -> String:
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
	if enemy.ammo <= 0 or next.hp <= 0:
		return "%s：取消攻击" % enemy.label
	enemy.ammo -= 1
	enemy.heat += 1
	var hit: bool = next.cell in action.area if action.kind == "area" else Data.distance(enemy.cell, next.cell) <= enemy.reach
	if not hit:
		return "%s：攻击落空" % enemy.label
	var damage: int = enemy[action.kind]
	if next.evade > 0 and damage <= next.evade:
		return "%s：我方闪避 %d 伤害" % [enemy.label, damage]
	next.evade = 0
	var absorbed := mini(next.shield, damage)
	next.shield -= absorbed
	next.hp = maxi(0, next.hp - damage + absorbed)
	return "%s → 步兵 · %d 伤害%s" % [enemy.label, damage - absorbed, "（格挡 %d）" % absorbed if absorbed > 0 else ""]

func execute() -> bool:
	if phase != "plan":
		return false
	var result := preview()
	state = result.state
	for line: String in result.notes:
		_log(line)
	var used: Array[int] = []
	for draft in plan:
		if draft != null:
			used.append(draft.index)
	used.sort()
	used.reverse()
	for index in used:
		action_discard.append(action_hand.pop_at(index))
	plan.clear()
	state.power = mini(state.max_power, state.power + state.regen)
	for enemy: Dictionary in state.enemies:
		enemy.power = mini(100, enemy.power + 16)
	if state.hp <= 0:
		_finish(false, "步兵已击毁")
		return true
	if state.cell == Data.EVENT and not state.event_used:
		state.event_used = true
		state.ammo += 6
		_log("触发补给事件 · 小弹丸 +6")
	if state.enemies[3].hp <= 0:
		_finish(true, "已击败楼层首领")
	elif state.melt:
		_finish(false, "唯一存活机体已熔毁，首领仍在")
	elif state.ammo == 0 and state.event_used:
		_finish(false, "弹丸耗尽，本层补给已用完")
	elif state.level == 1 and state.kills >= 1 and state.damage >= 60:
		state.level = 2
		phase = "upgrade"
		_log("达到 2 级 · 请选择升级卡")
	else:
		_begin_round()
	return true

func take_reward(id: String) -> bool:
	if phase != "upgrade" or id not in Data.REWARDS:
		return false
	var is_move: bool = Data.CARDS[id].kind == "move"
	var hand := move_hand if is_move else action_hand
	var deck := move_deck if is_move else action_deck
	if hand.size() < (3 if is_move else 6):
		hand.append(id)
	else:
		deck.push_front(id)
	_log("获得 %s · 启用第 2 个速度骰" % Data.CARDS[id].label)
	_begin_round()
	return true

func _finish(won: bool, reason: String) -> void:
	phase = "supply" if won else "lost"
	state.reason = reason
	_log(reason)

func buy_ammo() -> bool:
	if phase != "supply" or state.gold < 6:
		return false
	state.gold -= 6
	state.ammo += 10
	_log("购买小弹丸 · −6 金 / +10 枚")
	return true

func recruit() -> bool:
	if phase != "supply" or state.gold < 16 or state.recruit:
		return false
	state.gold -= 16
	state.recruit = true
	_log("招募护卫哨兵 · −16 金")
	return true

func finish_supply() -> void:
	if phase == "supply":
		phase = "complete"

func _log(line: String) -> void:
	log_lines.append(line)


