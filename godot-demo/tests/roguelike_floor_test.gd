extends SceneTree

const Model = preload("res://scripts/roguelike/floor_run.gd")
const Data = preload("res://scripts/roguelike/floor_data.gd")
const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const Validator = preload("res://scripts/roguelike/floor_map_validator.gd")
const Room = preload("res://scripts/roguelike/boss_room.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_test")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func _cell(key: String) -> Vector2i:
	return Vector2i(key.unicode_at(0) - 65, int(key.substr(1)) - 1)

func _round(model, cell: String, move: String, cards: Array, target: int) -> void:
	var index: int = model.move_hand.find(move)
	_check(move.is_empty() or index >= 0, "missing move %s on round %d" % [move,model.round_number])
	_check(model.confirm_move(index, _cell(cell)), "move rejected on %d" % model.round_number)
	if model.phase == "move":
		_check(model.confirm_move(), "finish remaining movement")
	var taken: Array = []
	for i in cards.size():
		var first := -1
		for j in model.action_hand.size():
			if model.action_hand[j] == cards[i] and j not in taken:
				first = j
				break
		taken.append(first)
		_check(model.assign(i, first, target), "action rejected: %s on %d" % [cards[i], model.round_number])
	_check(model.execute(), "execute rejected")

func _play(burst: bool) -> void:
	var model := Model.new()
	model.start({"fixture": true, "chassis": 1, "terrain": 0, "weapon": 0})
	_check(model.dice == [4], "start has one die")
	for i in 3:
		_round(model, "C2", "", ["shot"], 0)
	_check(model.phase == "upgrade", "first kill should award upgrade")
	_check(model.take_reward("burst") and model.dice == [5,3], "second speed die")
	_round(model, "E2", "sprint", [], -1)
	_round(model, "F2", "advance", ["aim"], 1)
	_round(model, "F3", "advance", ["shot"], 1)
	_round(model, "H3", "sprint", ["ready"], -1)
	_round(model, "J3", "sprint", [], -1)
	_round(model, "J3", "", ["aim","guard"], 3)
	_round(model, "J2", "advance", ["shot"], 3)
	if burst:
		_round(model, "J2", "", ["burst","shot"], 3)
		_round(model, "J2", "", ["shot","burst"], 3)
	else:
		_round(model, "J2", "", ["burst"], 3)
		_round(model, "J2", "", ["shot"], 3)
		_round(model, "J3", "advance", ["aim"], 3)
		_round(model, "J3", "", ["shot"], 3)
	_check(model.phase == "supply", "first floor clear")
	_check(model.round_number == (12 if burst else 14), "expected round")
	_check(model.state.hp == 225 and model.state.ammo == 15 and model.state.gold == 26, "settlement ledger")
	_check(model.state.melt == burst, "melt status")
	_check(model.buy_ammo() and model.recruit(), "supply actions")
	_check(model.state.gold == 4 and model.state.ammo == 25 and model.state.recruit, "supply ledger")
	_check(not model.recruit() and not model.buy_ammo(), "recruit once and check funds")
	var retained_power: int = model.state.power
	_check(model.finish_supply() and model.floor_number == 2 and model.phase == "move", "supply deploys second floor")
	_check(model.team.size() == 2 and model.round_number == 1, "both units start second floor")
	_check(model.state.hp == 225 and model.state.ammo == 25 and model.state.gold == 4, "infantry carries HP, ammo and gold")
	_check(model.state.power == retained_power and model.state.level == 2 and not model.state.melt and model.state.heat == 0, "carry power and level, reset heat")
	_check(model.ally_state(1).hp == 340 and model.ally_state(1).ammo == 12, "recruit uses design stats")
	_check(not model.finish_supply() and model.team.size() == 2, "transition cannot repeat")
	_play_second_floor(model)

func _play_second_floor(model) -> void:
	for _turn in 45:
		if model.phase == "complete" or model.phase == "lost":
			break
		while model.phase == "move":
			var boss: Vector2i = model.state.enemies.back().cell
			var best_cell: Vector2i = model.state.cell
			var best_score := Data.distance(best_cell, boss)
			var best_card := -1
			if best_score > 3:
				for card_index in model.move_hand.size():
					for cell: Vector2i in model.reachable(card_index):
						var score := Data.distance(cell, boss)
						if score < best_score:
							best_score = score
							best_cell = cell
							best_card = card_index
			_check(model.confirm_move(best_card, best_cell), "second-floor movement")
		if model.phase == "plan":
			for unit_index in model.team.size():
				if not model.select_unit(unit_index):
					continue
				var target := -1
				for enemy_index in range(model.state.enemies.size() - 1, -1, -1):
					if model.valid_target(enemy_index):
						target = enemy_index
						break
				var played := false
				if target >= 0 and not model.state.locked and not model.state.melt and model.state.heat < 3:
					for card_id in ["aim", "shot", "watch", "burst"]:
						var card_index: int = model.action_hand.find(card_id)
						if card_index < 0 or Data.CARDS[card_id].ammo * Data.CARDS[card_id].offsets.size() > model.state.ammo:
							continue
						if model.state.heat + Data.CARDS[card_id].offsets.size() <= 3:
							played = model.assign(0, card_index, target)
							if played:
								break
				if not played or model.plan.size() > 1:
					var guard: int = model.action_hand.find("guard")
					if guard >= 0 and model.state.power >= 20:
						model.assign(1 if played else 0, guard)
			_check(model.execute(), "second-floor execute")
		while model.phase == "upgrade":
			_check(model.take_reward("guard"), "second-floor upgrade")
	_check(model.phase == "complete", "second floor completed: %s / boss HP %d / round %d" % [model.phase, model.state.enemies.back().hp, model.round_number])

func _team_actions() -> void:
	var model := Model.new()
	model.start({"seed": 21})
	model.phase = "supply"
	model.state.gold = 16
	_check(model.recruit() and model.finish_supply(), "team fixture entered")
	model.state.cell = Vector2i(3, 1)
	_check(model.select_unit(1) and model.dice.size() == 1 and "cover" in model.action_hand, "guard has own die and opening cover")
	model.state.cell = Vector2i(3, 2)
	_check(model.select_unit(0) and model.state.cell == Vector2i(3, 1), "unit cells independent")
	_check(model.confirm_move() and model.phase == "move" and model.active_unit == 1, "movement auto-selects remaining ally")
	_check(model.confirm_move() and model.phase == "plan", "allies enter shared planning together")
	var enemy: Dictionary = model.state.enemies[0]
	enemy.cell = Vector2i(4, 1)
	model.intents = [{"enemy": 0, "kind": "shot", "base": 1, "speed": 1, "area": [], "target": 0}]
	model.action_hand = ["shot"]
	model.dice = [3]
	_check(model.assign(0, 0, 0), "infantry queues shot")
	_check(model.select_unit(1), "select guard in planning")
	model.action_hand = ["cover"]
	model.dice = [4]
	_check(not model.assign(0, 0, 1) and model.assign(0, 0, 0), "cover targets ally only")
	var predicted: Dictionary = model.preview()
	_check(model.state.hp == 340 and model.ally_state(0).ammo == 30, "preview cannot modify either ally")
	_check(predicted.actors[0].hp == 300 and predicted.actors[1].hp == 330 and predicted.actors[0].ammo == 29, "combined queue resolves the shot and redirects the enemy")
	_check(predicted.actors[1].power == 45 and predicted.timeline.back().target == 1, "cover costs power and updates target")
	model.state.cell = Vector2i(4, 3)
	model.layout.tiles[Vector2i(4, 2)] = Layout.WALL
	var occluded: Dictionary = model.preview()
	_check(occluded.timeline.back().target == 0 and occluded.actors[0].hp == 290 and occluded.actors[1].hp == 340, "wall stops cover even while original target is exposed")
	model.layout.tiles.erase(Vector2i(4, 2))
	model.state.cell = Vector2i(3, 2)
	_check(model.execute() and model.ally_state(0).ammo == 29 and model.ally_state(1).ammo == 12, "committed resources stay per unit")
	_check(model.ally_state(1).hp == 330 and model.ally_state(1).power == 54, "preview and actual agree before regen")
	_check(model.confirm_move() and model.confirm_move() and model.phase == "plan", "begin next shared action window")
	enemy = model.state.enemies[0]
	enemy.cell = Vector2i(4, 1)
	model.intents = [
		{"enemy": 0, "kind": "shot", "base": 1, "speed": 1, "area": [], "target": 0},
		{"enemy": 0, "kind": "shot", "base": 2, "speed": 2, "area": [], "target": 0},
	]
	_check(model.select_unit(1), "select guard for taunt")
	model.action_hand = ["taunt"]
	model.dice = [4]
	_check(model.assign(0, 0, 0), "taunt targets the designated enemy")
	predicted = model.preview()
	_check(predicted.actors[0].hp == 300 and predicted.actors[1].hp == 310, "taunt redirects both eligible attacks")
	model.state.cell = Vector2i(4, 3)
	model.layout.tiles[Vector2i(4, 2)] = Layout.WALL
	predicted = model.preview()
	_check(predicted.timeline.back().target == 0 and predicted.actors[0].hp == 280, "a wall stops taunt while ally vision still permits selection")
	model.layout.tiles.erase(Vector2i(4, 2))
	model.state.cell = Vector2i(11, 7)
	predicted = model.preview()
	_check(predicted.actors[0].hp == 280 and predicted.actors[1].hp == 330, "taunt outside the enemy's reach does not redirect")
	var solo := Model.new()
	solo.start({"seed": 21})
	solo.phase = "supply"
	_check(solo.finish_supply() and solo.team.size() == 1, "recruitment remains optional")

func _movement_quota() -> void:
	var model := Model.new()
	model.start({})
	_check(model.remaining_moves() == 1, "single die gives one movement card")
	_check(model.confirm_move(0, _cell("D2")), "first move succeeds")
	_check(model.phase == "plan" and not model.confirm_move(0, _cell("D3")), "single die caps moves")
	model.state.level = 2
	_check(model.execute() and model.remaining_moves() == 2, "new round replenishes movement from dice")
	model.move_hand = ["advance", "cross", "sprint"]
	model.state.cell = _cell("G4")
	var power: int = model.state.power
	_check(not model.confirm_move(0, Data.TUNNEL) and model.remaining_moves() == 2, "invalid draft does not spend quota")
	_check(model.confirm_move(1, Data.TUNNEL) and model.state.power == power - 20, "first card uses power once")
	_check(model.phase == "move" and model.remaining_moves() == 1, "second draft starts from the first destination")
	_check(model.confirm_move(0, _cell("G6")), "second move can leave the tunnel")
	_check(model.phase == "plan" and model.remaining_moves() == 0, "two dice cap moves at two")
	_check(not model.confirm_move(0, _cell("G7")), "third card cannot be used")
	_check(model.execute() and model.remaining_moves() == 2, "movement refreshes next round")
	_check(model.confirm_move() and model.phase == "plan", "may finish movement early")

func _enemy_mobility() -> void:
	var patrol_starts := {}
	var acquisition := 0
	for seed in 64:
		var model := Model.new()
		model.start({"fixture": false, "generated": false, "seed": seed})
		var runner: Dictionary = model.state.enemies[0]
		_check(runner.cell == _cell("D2"), "enemy already in lock radius chases before choosing an intent")
		_check(model.intents.size() == 1 and model.intents[0].enemy == 0, "in-range enemy builds one intent")
		var boss: Dictionary = model.state.enemies[3]
		_check(boss.cell == _cell("L2"), "boss keeps map-edge position")
		runner.cell = _cell("E2")
		runner.cursor = 0
		model.state.cell = _cell("C1")
		model._build_intents()
		var found: bool = model.intents.any(func(intent: Dictionary): return intent.enemy == 0)
		patrol_starts[runner.cell] = true
		_check(Data.distance(runner.cell, _cell("E2")) == 1, "patrol takes one step")
		_check(found == (Data.distance(runner.cell, model.state.cell) <= runner.lock), "patrol checks lock after moving")
		if found:
			acquisition += 1
		for _tick in 8:
			model._build_intents()
			var occupied := {model.state.cell: true}
			for enemy: Dictionary in model.state.enemies:
				var cell: Vector2i = enemy.cell
				_check(not occupied.has(cell), "patrol and pursuit never overlap another unit")
				_check(Rect2i(Vector2i.ZERO, Data.SIZE).has_point(cell) and cell not in [Data.HIGH, Data.TUNNEL], "only legal terrain")
				occupied[cell] = true
		model.state.cell = _cell("A8")
		model._build_intents()
		_check(model.intents.is_empty(), "out-of-range players are released")
	_check(patrol_starts.size() == 4, "seed sample visited all four legal patrol directions")
	_check(acquisition > 0 and acquisition < 64, "sample includes both acquisition and non-acquisition")


	var fight := Model.new()
	fight.start({"fixture": false, "generated": false, "seed": 17})
	var life: int = fight.state.hp
	_check(fight.confirm_move() and fight.execute(), "first locked round resolves")
	_check(fight.intents.any(func(intent: Dictionary): return intent.enemy == 0 and intent.kind == "shot"), "locked enemy advances to attack")
	_check(fight.confirm_move() and fight.execute() and fight.state.hp == life - 25, "locked attack resolves actual damage")
	var defeated: Dictionary = fight.state.enemies[0]
	defeated.hp = 0
	var wreck: Vector2i = defeated.cell
	fight._build_intents()
	_check(defeated.cell == wreck and not fight.intents.any(func(intent: Dictionary): return intent.enemy == 0), "defeated enemy neither moves nor targets")

func _generated_layout_and_fog() -> void:
	var contours := {}
	var tunnel_counts := {}
	var elevation_counts := {Layout.RAMP: 0, Layout.HIGH_TALL: 0}
	var prop_ids := {}
	for seed_value in 100:
		var generated := Layout.generate(seed_value)
		var tiles: Dictionary = generated.tiles
		var bounds: Vector2i = generated.size
		_check(tiles.size() == 100 and bounds.x * bounds.y > tiles.size(), "100 tiles form a nonrectangular outline")
		var coordinates := tiles.keys()
		coordinates.sort()
		contours[str(coordinates)] = true
		var regenerated := Layout.generate(seed_value)
		_check(generated == regenerated, "same seed reproduces layout")
		_check(not generated.props.is_empty() and generated.props == regenerated.props,
			"generated props are nonempty and deterministic")
		for prop: Dictionary in generated.props:
			prop_ids[prop.id] = true
			var cell: Vector2i = prop.cell
			var facing: Vector2i = prop.facing
			_check(facing in Layout.DIRECTIONS and prop.source_cell == cell + facing and tiles.has(prop.source_cell),
				"prop faces an existing visibility source")
			_check(not prop.id.begins_with("D01") and not prop.id.begins_with("S01"),
				"set dressing cannot imitate gameplay supplies")
			match prop.mount:
				"boundary_wall", "apron":
					_check(generated.boundary.has(cell) and not tiles.has(cell),
						"perimeter props mount outside the playable tiles")
					_check(generated.boundary_styles.has(Layout.boundary_edge_key(cell, facing)),
						"perimeter props mount at a directional wall")
					if prop.mount == "boundary_wall":
						_check(tiles.get(prop.source_cell) in [Layout.DECK, Layout.GRATE, Layout.SUPPLY],
							"perimeter wall props face flat ground")
				"interior_wall":
					_check(tiles.get(cell) in [Layout.WALL, Layout.HIGH_TALL]
						and tiles.get(prop.source_cell) in [Layout.DECK, Layout.GRATE],
						"interior props attach to blocked terrain and face open ground")
				_:
					_check(false, "unknown prop mount")
		var blocked: Array = []
		for y in bounds.y:
			for x in bounds.x:
				var cell := Vector2i(x, y)
				if not Layout.ordinary(tiles.get(cell, Layout.BOUNDARY)):
					blocked.append(cell)
		var placements: Array = [generated.event]
		for index in generated.enemies.size() - 1:
			placements.append(generated.enemies[index].cell)
		var boss: Vector2i = generated.enemies.back().cell
		_check(Validator.validate(bounds, generated.start, boss, blocked, placements).is_empty(), "spawn placement and ordinary boss path")
		for cell: Vector2i in generated.boundary:
			_check(not tiles.has(cell), "restriction tiles never replace interior tiles")
		for cell: Vector2i in tiles:
			var kind: int = tiles[cell]
			if elevation_counts.has(kind):
				elevation_counts[kind] += 1
				_check(generated.variants.get(cell, -1) in [0, 1, 2], "elevation has a valid appearance")
			if kind == Layout.RAMP:
				var uphill: Vector2i = generated.orientations.get(cell, Vector2i.ZERO)
				_check(uphill in Layout.DIRECTIONS and tiles.get(cell + uphill) == Layout.HIGH,
					"ramp high end joins a low highland")
				var approach: int = tiles.get(cell - uphill, Layout.BOUNDARY)
				_check(Layout.ordinary(approach) and approach != Layout.RAMP, "ramp has a flat ordinary approach")
			elif kind == Layout.HIGH_TALL:
				_check(not Layout.passable(kind, false, 0) and not Layout.passable(kind, true, 1),
					"tall highland remains impassable with any movement card")
			if not Layout.is_tunnel(kind):
				continue
			tunnel_counts[kind] = tunnel_counts.get(kind, 0) + 1
			var exits := 0
			for direction: Vector2i in Layout.DIRECTIONS:
				var neighbor: int = tiles.get(cell + direction, Layout.BOUNDARY)
				if Layout.ordinary(neighbor) and Layout.can_step(kind, neighbor, direction, false, 0):
					exits += 1
			_check(exits >= (3 if kind == Layout.TUNNEL_CROSS else 2), "generated tunnel has clear approaches")
		_check(Layout._ordinary_ground_connected(tiles, generated.start), "all ordinary tiles, including supply, are reachable")
		var opening := Model.new()
		opening.start({"fixture": false, "seed": seed_value})
		_check(not opening.reachable(0).is_empty(), "generated spawn has an opening move after patrol")
	_check(contours.size() > 80, "contours vary between seeds")
	_check(tunnel_counts.has_all([Layout.TUNNEL, Layout.TUNNEL_LR, Layout.TUNNEL_CROSS]),
		"all three tunnel types appear across 100 seeds")
	_check(elevation_counts[Layout.RAMP] > 0 and elevation_counts[Layout.HIGH_TALL] > 0,
		"ramps and tall highlands appear across 100 seeds")
	_check(prop_ids.size() == 10, "all ten scene props appear across 100 seeds")
	print("ELEVATION_GENERATION ramps=%d tall=%d props=%d" % [
		elevation_counts[Layout.RAMP], elevation_counts[Layout.HIGH_TALL], prop_ids.size()])
	print("TUNNEL_GENERATION ud=%d lr=%d cross=%d" % [
		tunnel_counts.get(Layout.TUNNEL, 0), tunnel_counts.get(Layout.TUNNEL_LR, 0),
		tunnel_counts.get(Layout.TUNNEL_CROSS, 0)])

	var model := Model.new()
	model.start({"fixture": false, "seed": 45})
	var actual_boss: Vector2i = model.state.enemies.back().cell
	_check(not model.enemy_visible(3) and model.target_at("shot", actual_boss) == -1, "unexplored boss is hidden and untargetable")
	var boundary: Vector2i = model.layout.boundary.keys().front()
	_check(model.tile_at(boundary) == Layout.BOUNDARY and not model._enemy_can_enter(boundary), "boundary blocks enemies")
	_check(not model.reachable(0).has(boundary), "boundary blocks player movement")
	model.start({"fixture": true})
	var first: Vector2i = model.state.enemies[0].cell
	_check(model.enemy_visible(0), "nearby enemy visible")
	model.state.cell = Vector2i(0, 7)
	_check(model.is_explored(first) and not model.is_visible(first), "explored terrain retained outside sight")
	_check(not model.enemy_visible(0) and model.target_at("taunt", first) == -1, "explored terrain does not reveal enemy")
	_check(model.visible_intents().is_empty(), "hidden enemy intent is suppressed")
	_check(model.visible_timeline([{"entry": {"side": 1, "enemy": 0}}]).is_empty(), "hidden enemy queue row is suppressed")
	model.state.cell = Vector2i(3, 1)
	_check(model.enemy_visible(0) and model.target_at("shot", first) == 0, "returning to sight reveals enemy again")


func _wall_visibility() -> void:
	var model := Model.new()
	model.start({})
	var unit := Vector2i(2, 1)
	var wall := Vector2i(3, 1)
	var hidden := Vector2i(4, 1)
	_check(model.enemy_visible(0) and model.is_explored(hidden), "enemy visible before wall test")
	model.layout.tiles[wall] = Layout.WALL
	model.explored.clear()
	model._build_intents()
	_check(model.is_visible(wall) and not model.is_visible(hidden) and not model.is_explored(hidden), "wall itself is visible and tiles beyond it are unexplored")
	_check(model.visible_intents().is_empty() and not model.intents.any(func(intent: Dictionary): return intent.enemy == 0), "enemy cannot acquire through wall")
	_check(not model.valid_target(0) and model.target_at("shot", hidden) == -1, "wall blocks target selection")
	_check(not model.line_clear(unit, hidden) and not model.line_clear(hidden, unit), "wall rule is symmetric")
	_check(model.line_clear(unit, Vector2i(3, 2)), "one open side permits a corner ray")
	model.layout.tiles[Vector2i(2, 2)] = Layout.WALL
	_check(not model.line_clear(unit, Vector2i(3, 2)), "two walls close a diagonal corner")
	model.layout.tiles.erase(Vector2i(2, 2))
	model.layout.tiles.erase(wall)
	_check(model.confirm_move() and model.assign(0, model.action_hand.find("shot"), 0), "unobstructed draft can be assigned")
	var life: int = model.state.enemies[0].hp
	model.layout.tiles[wall] = Layout.WALL
	var result: Dictionary = model.preview()
	_check(result.state.enemies[0].hp == life and result.state.ammo == 29, "a fired but obstructed shot misses and spends ammo")

func _five_floor_layouts() -> Dictionary:
	var counts := [100, 128, 208, 216, 300]
	var locations := {"edge": 0, "center": 0}
	var contours := {}
	var template: Array[int] = []
	for seed_value in 100:
		for floor_index in range(1, 5):
			var grid := Layout.generate(seed_value + (floor_index + 1) * 104729, floor_index + 1)
			var tiles: Dictionary = grid.tiles
			_check(tiles.size() == counts[floor_index], "generated floor has the requested area")
			_check(Layout._ordinary_ground_connected(tiles, grid.start), "ordinary terrain and boss are reachable")
			_check(grid.guard_start != grid.start and Layout.ordinary(tiles[grid.guard_start]), "guard deployment is valid")
			if floor_index == 1:
				var cells := tiles.keys()
				cells.sort()
				contours[str(cells)] = true
			if floor_index not in [2, 4]:
				continue
			var room: Rect2i = grid.boss_room
			var gate: Vector2i = grid.gate
			_check(room.size == Room.ROOM_SIZE and room.has_point(grid.enemies.back().cell), "boss is in the fixed-size room")
			if floor_index == 2:
				_check(grid.room_location == "edge", "third floor always places its room at the edge")
			else:
				locations[grid.room_location] += 1
			if grid.room_location == "edge":
				_check(room.end.x == grid.size.x, "edge room borders the outside of the map")
			else:
				_check(room.position.x > 0 and room.position.y > 0 and room.end.x < grid.size.x and room.end.y < grid.size.y,
					"central room is surrounded by the bounds of the exploration zone")
			var approaches: Array[Vector2i] = []
			var blueprint: Array[int] = []
			for y in range(room.position.y, room.end.y):
				for x in range(room.position.x, room.end.x):
					var cell := Vector2i(x, y)
					blueprint.append(tiles[cell])
					for direction: Vector2i in Layout.DIRECTIONS:
						if not room.has_point(cell + direction) and tiles.has(cell + direction):
							approaches.append(cell + direction)
			if template.is_empty():
				template = blueprint
			_check(blueprint == template, "room tile template is shared by all placements")
			_check(approaches == [gate], "room has exactly one cardinal connection")
			for distance in Room.PASSAGE_LENGTH:
				var lane := gate + Vector2i.LEFT * distance
				_check(tiles.get(lane) == Layout.DECK and not tiles.has(lane + Vector2i.UP) and not tiles.has(lane + Vector2i.DOWN),
					"corridor is three tiles long and one tile wide")
	_check(contours.size() > 80, "second floor has varied contours")
	_check(locations.edge > 0 and locations.center > 0, "fifth floor generates both room locations")
	return locations

func _five_floor_route() -> void:
	var model := Model.new()
	model.start({"fixture": false, "seed": 45})
	for expected_floor in range(1, 6):
		_check(model.floor_number == expected_floor and model.phase == "move", "generated floor opens through the regular route")
		if expected_floor == 3:
			var gate: Vector2i = model.layout.gate
			model.state.cell = gate
			model.ally_state(1).cell = gate + Vector2i(2, 0)
			model.move_hand = ["advance"]
			_check(not model._fire_clear(gate, gate + Vector2i.RIGHT), "shots cannot cross the boss-room boundary before sealing")
			_check(not model._enemy_can_enter(gate + Vector2i.RIGHT), "ordinary patrol cannot enter the boss room")
			_check(model.confirm_move(0, gate + Vector2i.RIGHT), "real move crosses the room threshold")
			_check(model.room_sealed and model.tile_at(gate) == Layout.WALL, "last living ally seals the passage")
		if expected_floor == 2:
			model.ally_state(1).hp = 0
		model.phase = "plan"
		model.state.enemies.back().hp = 0
		_check(model.execute(), "resolve controlled floor victory through normal round settlement")
		if expected_floor == 5:
			_check(model.phase == "complete" and not model.finish_supply(), "fifth victory enters settlement")
			break
		_check(model.phase == "supply" and model.next_floor_number() == expected_floor + 1, "victory opens the correct supply stop")
		if expected_floor == 1:
			model.state.gold = 16
			_check(model.recruit(), "first supply can recruit")
		if expected_floor == 2:
			model.state.gold = model.revival_cost() + 1
			_check(model.revive(1) and not model.revive(1), "revival is a one-time transaction per defeat")
			_check(model.state.gold == 1 and model.ally_state(1).hp > 0 and model.ally_state(1).ammo == 6, "revival restores the configured resources")
		_check(model.finish_supply(), "deployment into the next generated floor succeeds")

func _ammo_defeat() -> void:
	var model := Model.new()
	model.start({"fixture": false, "seed": 45})
	model.state.ammo = 0
	model.phase = "plan"
	_check(model.execute() and model.phase == "move", "reachable supply prevents ammo defeat")
	model.state.event_used = true
	model.phase = "plan"
	_check(model.execute() and model.phase == "lost" and model.state.reason.contains("弹丸耗尽"), "used supply cannot prevent ammo defeat")

func _tunnel_directions() -> void:
	var model := Model.new()
	model.start({"terrain": 0})
	model.state.enemies.clear()
	model.move_hand = ["cross", "sprint"]
	var center := Vector2i(3, 3)
	var tiles := {}
	for direction: Vector2i in Layout.DIRECTIONS:
		tiles[center + direction] = Layout.DECK
	model.layout = {"size": Vector2i(7, 7), "tiles": tiles, "ring": true}

	var open_sides := {
		Layout.TUNNEL: [Vector2i.UP, Vector2i.DOWN],
		Layout.TUNNEL_LR: [Vector2i.LEFT, Vector2i.RIGHT],
		Layout.TUNNEL_CROSS: Layout.DIRECTIONS,
	}
	for kind: int in open_sides:
		tiles[center] = kind
		for direction: Vector2i in Layout.DIRECTIONS:
			var approach := center + direction
			var allowed: bool = direction in open_sides[kind]
			model.state.cell = approach
			model.config.terrain = 0
			_check(model.reachable(0).has(center) == allowed, "cross card enters only via tunnel opening")
			_check(not model.reachable(1).has(center), "ordinary card cannot enter tunnel")
			model.config.terrain = 1
			_check(not model.reachable(0).has(center), "highland configuration cannot enter tunnel")
			model.state.cell = center
			model.config.terrain = 0
			_check(model.reachable(1).has(approach) == allowed, "ordinary card exits only via tunnel opening")

	model.state.cell = center + Vector2i.LEFT
	_check(model.reachable(0).get(center + Vector2i.UP, -1) == 2, "cross tunnel permits a perpendicular turn")
	var reserve := [{"unit": model.state, "move_deck": ["cross"], "move_hand": [], "move_discard": []}]
	var tile_at := func(cell: Vector2i) -> int: return tiles.get(cell, Layout.BOUNDARY)
	var unoccupied := func(_cell_position: Vector2i) -> bool: return false
	var supply := center + Vector2i.UP
	tiles[supply] = Layout.SUPPLY
	_check(Model.AmmoDefeat.can_reach_supply(reserve, supply, tile_at, [0], unoccupied),
		"ammo reachability can turn in four-way tunnel")
	tiles[center] = Layout.TUNNEL_LR
	_check(not Model.AmmoDefeat.can_reach_supply(reserve, supply, tile_at, [0], unoccupied),
		"ammo reachability cannot exit through a solid side wall")
	supply = center + Vector2i.RIGHT
	tiles[supply] = Layout.SUPPLY
	_check(Model.AmmoDefeat.can_reach_supply(reserve, supply, tile_at, [0], unoccupied),
		"ammo reachability accepts aligned horizontal tunnel")
	tiles[center] = Layout.TUNNEL
	_check(not Model.AmmoDefeat.can_reach_supply(reserve, supply, tile_at, [0], unoccupied),
		"ammo reachability cannot enter through a solid side wall")


func _test() -> void:
	_wall_visibility()
	_generated_layout_and_fog()
	_team_actions()
	_movement_quota()
	_enemy_mobility()
	var locations := _five_floor_layouts()
	_five_floor_route()
	_ammo_defeat()
	_tunnel_directions()
	_play(false)
	_play(true)
	var model := Model.new()
	model.start({"terrain": 0, "weapon": 1})
	model.state.cell = Vector2i(6,5)
	model.move_hand = ["sprint","cross"]
	_check(not model.reachable(0).has(Data.TUNNEL), "normal move cannot cross tunnel")
	_check(not model.reachable(1).has(Data.HIGH) and model.reachable(1).has(Data.TUNNEL), "cross matches terrain")
	var power: int = model.state.power
	_check(model.confirm_move(1, Data.TUNNEL) and model.state.power == power - 20, "cross expenses")
	print("AGENT_RESULT: ", JSON.stringify({"ok": failures == 0, "failures": failures, "two_floor_routes": 2,
		"five_floor_routes": 1, "enemy_seeds": 64, "seeds_per_floor": 100, "fifth_room_locations": locations}))
	quit(0 if failures == 0 else 1)


