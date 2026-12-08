extends RefCounted

const Data = preload("res://scripts/roguelike/floor_data.gd")
const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const Fog = preload("res://scripts/roguelike/war_fog.gd")
const Route = preload("res://scripts/roguelike/floor_route.gd")
const AmmoDefeat = preload("res://scripts/roguelike/ammo_defeat.gd")
const Revival = preload("res://scripts/roguelike/supply_revival.gd")
const Unit = preload("res://scripts/roguelike/unit_state.gd")
const Resolution = preload("res://scripts/roguelike/round_resolution.gd")
const MapValidator = preload("res://scripts/roguelike/floor_map_validator.gd")

var config: Dictionary
var state: Dictionary
var phase := "setup"
var round_number := 0
var dice: Array = []
var move_cards_used := 0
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
var floor_number := 1
var layout: Dictionary = {}
var explored: Dictionary = {}
var floors: Array[Dictionary] = []
var boss_room := Rect2i()
var room_sealed := false

func next_floor_number() -> int:
	return floor_number + 1 if not Route.next_battle(floors, floor_number).is_empty() else 0


func map_size() -> Vector2i:
	return layout.get("size", Data.SIZE)

func has_boundary() -> bool:
	return layout.get("ring", false)

func has_map_cell(cell: Vector2i) -> bool:
	if has_boundary():
		return layout.tiles.has(cell)
	return Layout.contains(map_size(), cell)

func has_boundary_cell(cell: Vector2i) -> bool:
	return has_boundary() and layout.boundary.has(cell)

func tile_at(cell: Vector2i) -> int:
	if not has_map_cell(cell):
		return Layout.BOUNDARY
	if room_sealed and cell == layout.get("gate", Vector2i(-1, -1)):
		return Layout.WALL
	return layout.tiles.get(cell, Layout.DECK)

func line_clear(from: Vector2i, to: Vector2i) -> bool:
	return Fog.line_clear(from, to, _blocks_sight)

func _fire_clear(from: Vector2i, to: Vector2i) -> bool:
	return boss_room.has_point(from) == boss_room.has_point(to) and line_clear(from, to)

func _blocks_sight(cell: Vector2i) -> bool:
	return tile_at(cell) in [Layout.WALL, Layout.BOUNDARY]

func is_visible(cell: Vector2i) -> bool:
	if not has_map_cell(cell):
		return false
	for index in team.size():
		var ally := ally_state(index)
		if ally.hp > 0 and Fog.can_see(ally.cell, cell, line_clear):
			return true
	return false

func is_explored(cell: Vector2i) -> bool:
	return explored.has(cell) or is_visible(cell)

func enemy_visible(index: int) -> bool:
	return index >= 0 and index < state.enemies.size() and state.enemies[index].hp > 0 and is_visible(state.enemies[index].cell)

func visible_intents() -> Array:
	return intents.filter(func(intent: Dictionary): return enemy_visible(intent.enemy))

func visible_timeline(rows: Array) -> Array:
	return rows.filter(func(row: Dictionary): return row.entry.side == 0 or enemy_visible(row.entry.enemy))

func _record_exploration() -> void:
	for index in team.size():
		var ally := ally_state(index)
		if ally.hp > 0:
			Fog.reveal(explored, map_size(), ally.cell, has_map_cell, line_clear)

var active_unit := 0
var team: Array[Dictionary] = []
var move_done := false
var upgrade_queue: Array[int] = []

func _fixed_first_floor() -> bool:
	return fixture and floor_number == 1

func event_cell() -> Vector2i:
	return layout.get("event", Data.EVENT)

func event_ammo() -> int:
	return Route.battle_at(floors, floor_number).get("event_ammo", 0)

func unit_name(index: int) -> String:
	return Unit.label(index)

func ally_state(index: int) -> Dictionary:
	return state if active_unit == index else team[index].unit

func ally_at(cell: Vector2i) -> int:
	for index in team.size():
		var ally := ally_state(index)
		if ally.hp > 0 and ally.cell == cell:
			return index
	return -1

func select_unit(index: int) -> bool:
	if phase not in ["move", "plan"] or index < 0 or index >= team.size() or ally_state(index).hp <= 0:
		return false
	if index != active_unit:
		_store_active()
		_load_unit(index)
	return true

func _snapshot(unit: Dictionary, moves: Array, actions: Array) -> Dictionary:
	return {
		"unit": unit, "dice": [], "plan": [], "move_done": false, "used": 0,
		"move_deck": moves, "move_hand": [], "move_discard": [],
		"action_deck": actions, "action_hand": [], "action_discard": [],
	}

func _store_active() -> void:
	team[active_unit] = {
		"unit": Unit.copy_unit(state), "dice": dice, "plan": plan,
		"move_done": move_done, "used": move_cards_used,
		"move_deck": move_deck, "move_hand": move_hand, "move_discard": move_discard,
		"action_deck": action_deck, "action_hand": action_hand, "action_discard": action_discard,
	}

func _load_unit(index: int) -> void:
	active_unit = index
	var saved: Dictionary = team[index]
	state.merge(saved.unit, true)
	dice = saved.dice
	plan = saved.plan
	move_done = saved.move_done
	move_cards_used = saved.used
	move_deck = saved.move_deck
	move_hand = saved.move_hand
	move_discard = saved.move_discard
	action_deck = saved.action_deck
	action_hand = saved.action_hand
	action_discard = saved.action_discard

func _make_enemies(entries: Array) -> Array:
	var enemies := entries.duplicate(true)
	for enemy: Dictionary in enemies:
		enemy.merge({"max_hp": enemy.hp, "home": enemy.cell, "cursor": 0, "shield": 0, "ammo": 20, "heat": 0, "power": 60})
	return enemies

func start(options: Dictionary) -> void:
	config = options.duplicate()
	fixture = options.get("fixture", true)
	if fixture or options.has("seed"):
		rng.seed = int(options.get("seed", 20261130))
	else:
		rng.randomize()
	var tough: bool = config.get("chassis", 1) == 0
	var hp := 350 if tough else 300
	floor_number = 1
	var generated: bool = not fixture and options.get("generated", true)
	layout = Layout.generate(rng.seed) if generated else Layout.fixed(Data.START, Data.EVENT, Data.HOSTILES)
	floors = Route.prototype(layout)
	if generated:
		for number in range(2, 6):
			var grid := Layout.generate(rng.seed + number * 104729, number)
			var node := Route.battle(grid, [grid.start, grid.guard_start], 8, grid.get("boss_room", Rect2i()))
			if number == 2:
				floors[1] = node
			else:
				floors.append(node)
	boss_room = Rect2i()
	room_sealed = false
	explored.clear()
	active_unit = 0
	upgrade_queue.clear()
	state = {
		"hp": hp, "max_hp": hp, "power": 60, "max_power": 85 if tough else 100,
		"regen": 9 if tough else 16, "cell": layout.start, "ammo": 30, "heat": 0,
		"hot": false, "locked": false, "melt": false, "gold": 0, "damage": 0, "kills": 0,
		"level": 1, "extra": 0, "shield": 0, "evade": 0, "event_used": false,
		"enemies": _make_enemies(layout.enemies), "recruit": false,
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
	team = [_snapshot(Unit.copy_unit(state), move_deck, action_deck)]
	_load_unit(0)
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
			if _fixed_first_floor():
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
	selection_order = 0
	_store_active()
	for index in team.size():
		_load_unit(index)
		move_cards_used = 0
		move_done = state.hp <= 0
		dice = []
		plan = []
		if not move_done:
			Unit.apply_cooling(state)
			_draw(move_deck, move_hand, move_discard, 3, 2 if round_number == 1 else 1, true)
			_draw(action_deck, action_hand, action_discard, 6, 4 if round_number == 1 else 1 + int(state.extra), false)
			state.extra = 0
			for i in (1 if state.level == 1 else 2):
				plan.append(null)
				dice.append((4 if state.level == 1 else [5, 3][i]) if _fixed_first_floor() else rng.randi_range(1, 6))
			_log("第 %02d 回合 · %s速度骰 %s" % [round_number, unit_name(index), "/".join(dice.map(func(d): return str(d)))])
		_store_active()
	_load_unit(_first_living())
	for enemy: Dictionary in state.enemies:
		enemy.heat = maxi(0, enemy.heat - 1)
		enemy.shield = 0
	_record_exploration()
	_build_intents()

func _first_living() -> int:
	for index in team.size():
		if ally_state(index).hp > 0:
			return index
	return 0

func _lock_target(cell: Vector2i, radius: int) -> int:
	var nearest := -1
	var distance := radius + 1
	for index in team.size():
		var ally := ally_state(index)
		var candidate: int = Data.distance(cell, ally.cell)
		if ally.hp > 0 and candidate < distance and _fire_clear(cell, ally.cell):
			nearest = index
			distance = candidate
	return nearest

func _build_intents() -> void:
	intents.clear()
	for i in state.enemies.size():
		var enemy: Dictionary = state.enemies[i]
		if enemy.hp <= 0:
			continue
		var target := _lock_target(enemy.cell, enemy.lock)
		var was_locked := target >= 0
		if not _fixed_first_floor() and i != state.enemies.size() - 1:
			var chase_cell: Vector2i = ally_state(target).cell if was_locked else enemy.cell
			_move_enemy(enemy, was_locked, chase_cell)
			target = _lock_target(enemy.cell, enemy.lock)
		if target < 0:
			continue
		var target_cell: Vector2i = ally_state(target).cell
		if not _fixed_first_floor() and not was_locked and is_visible(enemy.cell):
			_log("%s · 发现%s %s" % [enemy.label, unit_name(target), Data.coord(target_cell)])
		var kind: String = enemy.cycle[enemy.cursor % enemy.cycle.size()]
		enemy.cursor += 1
		if kind == "patrol":
			if _fixed_first_floor():
				var next := Vector2i(4, 2) if enemy.cell == Vector2i(4, 1) else Vector2i(4, 1)
				if _enemy_can_enter(next):
					enemy.cell = next
			else:
				# Free play has already moved this unit this round.
				kind = "rest"
		var speed: int = 5 if kind == "guard" else enemy.die
		var area: Array = []
		if kind == "area" and Data.distance(enemy.cell, target_cell) <= enemy.reach:
			area.append(target_cell)
			if has_map_cell(target_cell + Vector2i.RIGHT) and boss_room.has_point(target_cell + Vector2i.RIGHT) == boss_room.has_point(target_cell):
				area.append(target_cell + Vector2i.RIGHT)
		intents.append({"enemy": i, "kind": kind, "base": speed, "speed": speed, "area": area, "target": target})

func _enemy_can_enter(cell: Vector2i) -> bool:
	return not boss_room.has_point(cell) and Layout.ordinary(tile_at(cell)) and enemy_at(cell) < 0 and ally_at(cell) < 0

func _move_enemy(enemy: Dictionary, chasing: bool, target: Vector2i) -> void:
	var origin: Vector2i = enemy.cell
	var moved_to := origin
	if chasing:
		moved_to = _chase_step(origin, target)
	else:
		var candidates: Array[Vector2i] = []
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var cell: Vector2i = origin + offset
			if _enemy_can_enter(cell) and Data.distance(cell, enemy.home) <= 2:
				candidates.append(cell)
		if not candidates.is_empty():
			moved_to = candidates[rng.randi_range(0, candidates.size() - 1)]
	if moved_to != origin:
		enemy.cell = moved_to
		if is_visible(moved_to):
			_log("%s · %s至 %s" % [enemy.label, "追击" if chasing else "巡逻", Data.coord(moved_to)])

func _chase_step(origin: Vector2i, target: Vector2i) -> Vector2i:
	if Data.distance(origin, target) <= 1:
		return origin
	var frontier: Array[Vector2i] = [origin]
	var first_step := {origin: origin}
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_front()
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + offset
			if first_step.has(next) or not _enemy_can_enter(next):
				continue
			first_step[next] = next if cell == origin else first_step[cell]
			if Data.distance(next, target) == 1:
				return first_step[next]
			frontier.append(next)
	return origin


func enemy_at(cell: Vector2i) -> int:
	for i in state.enemies.size():
		var enemy: Dictionary = state.enemies[i]
		if enemy.hp > 0 and enemy.cell == cell:
			return i
	return -1

func reachable(index: int) -> Dictionary:
	var results := {}
	if phase != "move" or remaining_moves() == 0 or index < 0 or index >= move_hand.size():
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
			if seen.has(next) or enemy_at(next) >= 0 or ally_at(next) >= 0:
				continue
			var spec: int = config.get("terrain", 0) if active_unit == 0 else 1
			if not Layout.can_step(tile_at(cell), tile_at(next), direction, id == "cross", spec):
				continue
			seen[next] = steps + 1
			results[next] = steps + 1
			queue.append(next)
	return results

func remaining_moves() -> int:
	return 0 if move_done else maxi(0, dice.size() - move_cards_used)

func confirm_move(index := -1, destination := Vector2i(-1, -1)) -> bool:
	if phase != "move" or move_done:
		return false
	if index < 0:
		_finish_unit_movement()
		return true
	if not reachable(index).has(destination):
		return false
	var id: String = move_hand.pop_at(index)
	state.power -= Data.CARDS[id].cost
	move_discard.append(id)
	state.cell = destination
	_seal_room()
	_record_exploration()
	move_cards_used += 1
	_log("%s → %s" % [Data.CARDS[id].label, Data.coord(destination)])
	if remaining_moves() == 0 or move_hand.is_empty():
		_finish_unit_movement()
	return true

func _seal_room() -> void:
	if room_sealed or not has_map_cell(layout.get("gate", Vector2i(-1, -1))):
		return
	for index in team.size():
		var ally := ally_state(index)
		if ally.hp > 0 and not boss_room.has_point(ally.cell):
			return
	room_sealed = true
	_log("全队进入首领房，窄道关闭")

func _finish_unit_movement() -> void:
	move_done = true
	_store_active()
	for index in team.size():
		if not team[index].move_done:
			_load_unit(index)
			return
	phase = "plan"
	_load_unit(_first_living())

func target_at(card_id: String, cell: Vector2i) -> int:
	if Data.CARDS[card_id].kind == "cover":
		return ally_at(cell)
	return enemy_at(cell) if is_visible(cell) else -1

func target_name(card_id: String, index: int) -> String:
	return unit_name(index) if Data.CARDS[card_id].kind == "cover" else state.enemies[index].label

func target_cell(card_id: String, index: int) -> Vector2i:
	return ally_state(index).cell if Data.CARDS[card_id].kind == "cover" else state.enemies[index].cell


func valid_target(index: int) -> bool:
	if index < 0 or index >= state.enemies.size():
		return false
	var enemy: Dictionary = state.enemies[index]
	return enemy_visible(index) and Data.distance(enemy.cell, state.cell) <= 4 and _fire_clear(state.cell, enemy.cell)

func can_target(card: Dictionary, target: int) -> bool:
	match card.kind:
		"attack":
			return not state.locked and not state.melt and valid_target(target)
		"taunt":
			return enemy_visible(target)
		"cover":
			return target >= 0 and target < team.size() and target != active_unit and ally_state(target).hp > 0
	return true

func assign(slot: int, index: int, target := -1) -> bool:
	if phase != "plan" or slot < 0 or slot >= plan.size() or index < 0 or index >= action_hand.size():
		return false
	var id: String = action_hand[index]
	if not can_target(Data.CARDS[id], target):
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
	_store_active()
	var actions: Array = []
	for intent: Dictionary in intents:
		var entry := intent.duplicate()
		entry.side = 1
		entry.order = entry.enemy
		entry.part = 0
		actions.append(entry)
	for index in team.size():
		var saved: Dictionary = team[index]
		for slot in saved.plan.size():
			var draft = saved.plan[slot]
			if draft == null:
				continue
			var card: Dictionary = Data.CARDS[draft.id]
			for part in card.offsets.size():
				actions.append({
					"side": 0, "actor": index, "kind": card.kind, "id": draft.id, "target": draft.target,
					"base": saved.dice[slot], "speed": saved.dice[slot] + card.offsets[part],
					"order": draft.order, "part": part,
				})
	actions.sort_custom(Resolution.faster)
	return actions

func preview() -> Dictionary:
	var entries := queue()
	var actors: Array[Dictionary] = []
	for saved: Dictionary in team:
		actors.append(saved.unit.duplicate())
	return Resolution.resolve(state.duplicate(true), entries, actors, active_unit, _fire_clear)

func execute() -> bool:
	if phase != "plan":
		return false
	var result := preview()
	for row: Dictionary in visible_timeline(result.timeline):
		if not row.text.is_empty():
			_log(row.text)
	state = result.state
	var living := 0
	var working := 0
	var has_ammo := false
	for index in team.size():
		team[index].unit = result.actors[index]
		_load_unit(index)
		var used: Array[int] = []
		for draft in plan:
			if draft != null:
				used.append(draft.index)
		used.sort()
		used.reverse()
		for card_index in used:
			action_discard.append(action_hand.pop_at(card_index))
		plan.clear()
		if state.hp > 0:
			living += 1
			state.power = mini(state.max_power, state.power + state.regen)
			if state.cell == event_cell() and not state.event_used and not state.melt and event_ammo() > 0:
				state.event_used = true
				state.ammo += event_ammo()
				_log("触发补给事件 · %s小弹丸 +%d" % [unit_name(index), event_ammo()])
			if not state.melt:
				working += 1
				has_ammo = has_ammo or state.ammo > 0
			if state.level == 1 and state.kills >= 1 and state.damage >= 60:
				upgrade_queue.append(index)
		_store_active()
	_load_unit(_first_living())
	for enemy: Dictionary in state.enemies:
		enemy.power = mini(100, enemy.power + 16)
	if living == 0:
		_finish(false, "全队已击毁")
	elif state.enemies.back().hp <= 0:
		_finish(true, "已击败第 %d 层首领" % floor_number)
	elif working == 0:
		_finish(false, "存活机体均已熔毁，首领仍在")
	elif not has_ammo and not _reachable_ammo():
		_finish(false, "弹丸耗尽，无可达补给")
	elif not upgrade_queue.is_empty():
		_offer_upgrade()
	else:
		_begin_round()
	return true

func _reachable_ammo() -> bool:
	if state.event_used or event_ammo() <= 0 or not has_map_cell(event_cell()):
		return false
	var boss: Dictionary = state.enemies.back()
	var fixed_boss := func(cell: Vector2i) -> bool: return boss.hp > 0 and cell == boss.cell
	return AmmoDefeat.can_reach_supply(team, event_cell(), tile_at, [config.get("terrain", 0), 1], fixed_boss)

func _offer_upgrade() -> void:
	_load_unit(upgrade_queue.pop_front())
	state.level = 2
	phase = "upgrade"
	_log("%s达到 2 级 · 请选择升级卡" % unit_name(active_unit))

func reward_cards() -> Array:
	return Data.REWARDS if active_unit == 0 else ["burst", "guard", "taunt"]

func take_reward(id: String) -> bool:
	if phase != "upgrade" or id not in reward_cards():
		return false
	var is_move: bool = Data.CARDS[id].kind == "move"
	var hand := move_hand if is_move else action_hand
	var deck := move_deck if is_move else action_deck
	if hand.size() < (3 if is_move else 6):
		hand.append(id)
	else:
		deck.push_front(id)
	_log("获得 %s · 启用第 2 个速度骰" % Data.CARDS[id].label)
	_store_active()
	if upgrade_queue.is_empty():
		_begin_round()
	else:
		_offer_upgrade()
	return true

func _finish(won: bool, reason: String) -> void:
	phase = Route.victory_phase(floors, floor_number) if won else "lost"
	state.reason = reason
	_log(reason)

func buy_ammo(index := -1) -> bool:
	var target := active_unit if index < 0 else index
	if phase != "supply" or state.gold < 6 or target >= team.size() or ally_state(target).hp <= 0:
		return false
	state.gold -= 6
	ally_state(target).ammo += 10
	_log("%s购买小弹丸 · −6 金 / +10 枚" % unit_name(target))
	return true

func recruit() -> bool:
	if phase != "supply" or state.gold < 16 or state.recruit:
		return false
	state.gold -= 16
	state.recruit = true
	_log("招募护卫哨兵 · −16 金")
	return true

func revival_cost() -> int:
	return Revival.COST

func can_revive(index: int) -> bool:
	return phase == "supply" and index >= 0 and index < team.size() and Revival.can_revive(ally_state(index), state.gold)

func revive(index: int) -> bool:
	if not can_revive(index):
		return false
	var purchase := Revival.revive(Unit.copy_unit(ally_state(index)), state.gold)
	state.gold = purchase.gold
	if index == active_unit:
		state.merge(purchase.unit, true)
	else:
		team[index].unit = purchase.unit
	_log("复活%s · −%d 金" % [unit_name(index), purchase.cost])
	return true

func finish_supply() -> bool:
	var next := Route.next_battle(floors, floor_number)
	if phase != "supply" or next.is_empty():
		return false
	var grid: Dictionary = next.layout
	var starts: Array = next.ally_starts
	var adding_guard: bool = state.recruit and team.size() == 1
	var deployment_size := team.size() + int(adding_guard)
	if deployment_size > starts.size():
		state.reason = "下一层部署点不足"
		return false
	if not _validate_transition(grid, starts.slice(0, deployment_size), next.boss_room):
		return false
	_store_active()
	for index in team.size():
		var saved: Dictionary = team[index]
		saved.unit.cell = starts[index]
		Unit.apply_supply(saved.unit)
		var moves := Unit.rebuild_deck(saved.move_deck, saved.move_hand, saved.move_discard)
		var actions := Unit.rebuild_deck(saved.action_deck, saved.action_hand, saved.action_discard)
		team[index] = _snapshot(saved.unit, moves, actions)
	if adding_guard:
		team.append(_snapshot(Unit.guard_state(starts[1]), Data.INITIAL_MOVES.duplicate(), Data.GUARD_ACTIONS.duplicate()))
	floor_number += 1
	layout = grid
	boss_room = next.boss_room
	room_sealed = false
	explored.clear()
	round_number = 0
	upgrade_queue.clear()
	state.erase("reason")
	state.event_used = false
	state.enemies = _make_enemies(layout.enemies)
	for snapshot: Dictionary in team:
		_shuffle(snapshot.move_deck)
		_shuffle(snapshot.action_deck)
		if snapshot.action_deck.has("cover"):
			snapshot.action_deck.push_front(snapshot.action_deck.pop_at(snapshot.action_deck.find("cover")))
		_ensure_opening(snapshot.move_deck, ["advance", "sprint"], 2)
		_ensure_opening(snapshot.action_deck, ["shot", "aim", "burst", "watch"], 4)
	_load_unit(0)
	_log("进入第 %d 层" % floor_number)
	_begin_round()
	return true

func _validate_transition(grid: Dictionary, starts: Array, room: Rect2i) -> bool:
	var blocked: Array = []
	var placements: Array = starts.slice(1)
	if Layout.contains(grid.size, grid.event):
		placements.append(grid.event)
	for index in grid.enemies.size() - 1:
		placements.append(grid.enemies[index].cell)
	for y in grid.size.y:
		for x in grid.size.x:
			var cell := Vector2i(x, y)
			var fallback := Layout.BOUNDARY if grid.ring else Layout.DECK
			if not Layout.ordinary(grid.tiles.get(cell, fallback)):
				blocked.append(cell)
	var errors := MapValidator.validate(grid.size, starts[0], grid.enemies.back().cell, blocked, placements, room)
	if errors.is_empty():
		return true
	state.reason = "下一层配置错误 · %s" % errors[0]
	return false

func _log(line: String) -> void:
	log_lines.append(line)


