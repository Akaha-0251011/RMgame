extends RefCounted

const Data = preload("res://scripts/roguelike/floor_data.gd")
const FloorTwo = preload("res://scripts/roguelike/second_floor_data.gd")
const Room = preload("res://scripts/roguelike/boss_room.gd")
const LIMITS := [Vector2i(13, 11), Vector2i(15, 12), Vector2i(17, 13), Vector2i(19, 15), Vector2i(21, 16)]
const CENTRAL_ROOM_LIMIT := Vector2i(24, 20)
const TILE_COUNTS := [100, 128, 156, 216, 248]
enum { DECK, GRATE, HIGH, TUNNEL, WALL, SUPPLY, BOUNDARY, TUNNEL_LR, TUNNEL_CROSS, RAMP, HIGH_TALL }
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SCATTER := [WALL, WALL, WALL, WALL, WALL, WALL, WALL, WALL, HIGH, HIGH, HIGH,
	TUNNEL, TUNNEL_LR, TUNNEL_CROSS]

static func fixed(start: Vector2i, event: Vector2i, enemies: Array) -> Dictionary:
	var tiles := {Data.HIGH: HIGH, Data.TUNNEL: TUNNEL, event: SUPPLY}
	return {"size": Data.SIZE, "start": start, "event": event, "enemies": enemies, "tiles": tiles, "ring": false}

static func generate(seed_value: int, floor_number := 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var profile := clampi(floor_number - 1, 0, TILE_COUNTS.size() - 1)
	var limit: Vector2i = LIMITS[profile]
	var count: int = TILE_COUNTS[profile]
	var central_room := floor_number == 5 and rng.randi_range(0, 1) == 0
	var shape := _grow_around_room(rng, count) if central_room else _grow(rng, limit, count)
	while shape.size.x * shape.size.y == count:
		shape = _grow(rng, limit, count)
	var tiles: Dictionary = shape.tiles
	var size: Vector2i = shape.size
	var occupied := {}
	if central_room:
		occupied[shape.room_exit] = true
	var start := _take_cell(tiles, occupied, rng, func(cell: Vector2i):
		return cell.x == 1 and cell.y >= 2 and cell.y < size.y - 1 and DIRECTIONS.filter(func(direction: Vector2i): return tiles.has(cell + direction)).size() >= 2
	)
	var guard_start := Vector2i(-1, -1)
	if floor_number > 1:
		guard_start = _take_cell(tiles, occupied, rng, func(cell: Vector2i): return Data.distance(cell, start) == 1)
	var boss: Vector2i
	if central_room:
		boss = shape.room_exit
	else:
		boss = _take_cell(tiles, occupied, rng, func(cell: Vector2i): return cell.x == size.x - 1)
	var event := _take_cell(tiles, occupied, rng, func(cell: Vector2i): return Data.distance(cell, start) in [3, 4, 5])
	var enemies: Array = (Data.HOSTILES if floor_number == 1 else FloorTwo.HOSTILES).duplicate(true)
	for index in 3:
		var low := 2 + (2 + profile / 2) * index
		enemies[index].cell = _take_cell(tiles, occupied, rng, func(cell: Vector2i): return Data.distance(cell, start) >= low and Data.distance(cell, start) <= low + 2)
	enemies[3].cell = boss
	var candidates: Array[Vector2i] = []
	for cell: Vector2i in tiles:
		tiles[cell] = GRATE if rng.randi_range(0, 5) == 0 else DECK
		if not occupied.has(cell) and Data.distance(cell, start) > 1 and cell.x >= 2 and cell.x <= size.x - 2:
			candidates.append(cell)
	for kind: int in SCATTER:
		while not candidates.is_empty():
			var cell: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
			if is_tunnel(kind) and not _has_tunnel_exits(tiles, cell, kind):
				continue
			var previous: int = tiles[cell]
			tiles[cell] = kind
			if _ordinary_ground_connected(tiles, start):
				if is_tunnel(kind):
					# Keep the clear approaches available for units once other tunnels are placed.
					for direction: Vector2i in DIRECTIONS:
						if tunnel_allows_step(kind, direction):
							candidates.erase(cell + direction)
				break
			tiles[cell] = previous
	tiles[event] = SUPPLY
	var layout := {"size": size, "start": start, "guard_start": guard_start, "event": event, "enemies": enemies, "tiles": tiles, "ring": true}
	if floor_number == 4:
		enemies.back().merge({"label": "第四层首领", "hp": 350, "gold": 18}, true)
	elif floor_number in [3, 5]:
		_attach_room(layout, floor_number, central_room)
	layout.boundary = _boundary(layout.tiles)
	var offset: Vector2i = layout.start - start
	for i in candidates.size():
		candidates[i] += offset
	_add_elevation(layout, candidates, rng, profile)
	_add_appearance(layout, rng)
	return layout

static func _shuffle_cells(cells: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var cell := cells[i]
		cells[i] = cells[j]
		cells[j] = cell

static func _add_elevation(layout: Dictionary, candidates: Array[Vector2i], rng: RandomNumberGenerator, profile: int) -> void:
	var tiles: Dictionary = layout.tiles
	var room: Rect2i = layout.get("boss_room", Rect2i())
	var gate: Vector2i = layout.get("gate", Vector2i(-10, -10))
	var pool := {}
	for cell: Vector2i in candidates:
		if not room.has_point(cell) and cell not in [gate, gate + Vector2i.LEFT, gate + Vector2i.LEFT * 2]:
			pool[cell] = true
	var highlands: Array[Vector2i] = []
	for cell: Vector2i in tiles:
		if tiles[cell] == HIGH:
			highlands.append(cell)
	_shuffle_cells(highlands, rng)
	var orientations := {}
	var ramp_target := 2 if profile < 2 else 3
	for high: Vector2i in highlands:
		for turn in DIRECTIONS.size():
			# Start each platform on a seeded side and keep one approach per platform.
			var direction: Vector2i = DIRECTIONS[(turn + posmod(high.x + high.y, 4)) % 4]
			var ramp := high - direction
			var approach := ramp - direction
			if not pool.has(ramp) or tiles.get(ramp) not in [DECK, GRATE]:
				continue
			if tiles.get(approach, BOUNDARY) not in [DECK, GRATE, SUPPLY]:
				continue
			var previous: int = tiles[ramp]
			tiles[ramp] = RAMP
			if not _ordinary_ground_connected(tiles, layout.start):
				tiles[ramp] = previous
				continue
			orientations[ramp] = direction
			pool.erase(ramp)
			pool.erase(approach)
			break
		if orientations.size() == ramp_target:
			break
	layout.orientations = orientations

	var terraces: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for cell: Vector2i in pool:
		if tiles.get(cell) not in [DECK, GRATE]:
			continue
		if DIRECTIONS.any(func(direction: Vector2i) -> bool: return tiles.get(cell + direction) == HIGH):
			terraces.append(cell)
		else:
			fallback.append(cell)
	_shuffle_cells(terraces, rng)
	_shuffle_cells(fallback, rng)
	var tall_remaining := 1 if profile < 2 else 2
	for cell: Vector2i in terraces + fallback:
		var previous: int = tiles[cell]
		tiles[cell] = HIGH_TALL
		if not _ordinary_ground_connected(tiles, layout.start):
			tiles[cell] = previous
			continue
		tall_remaining -= 1
		if tall_remaining == 0:
			break

static func boundary_edge_key(cell: Vector2i, inward: Vector2i) -> Vector4i:
	return Vector4i(cell.x, cell.y, inward.x, inward.y)

static func _add_appearance(layout: Dictionary, rng: RandomNumberGenerator) -> void:
	var tiles: Dictionary = layout.tiles
	var boundary: Dictionary = layout.boundary
	var variants := {}
	var styles := {}
	var runs: Array[Dictionary] = []
	var mounts: Array[Dictionary] = []
	var apron_sources := {}
	for cell: Vector2i in tiles:
		var kind: int = tiles[cell]
		if kind in [DECK, HIGH, HIGH_TALL, RAMP, TUNNEL, TUNNEL_LR]:
			variants[cell] = rng.randi_range(0, 2)
		if kind in [WALL, HIGH_TALL]:
			for facing: Vector2i in DIRECTIONS:
				if tiles.get(cell + facing) in [DECK, GRATE]:
					mounts.append(_prop("", cell, facing, "interior_wall", cell + facing))
	for cell: Vector2i in boundary:
		var sides: Array[Vector2i] = []
		for inward: Vector2i in DIRECTIONS:
			if not tiles.has(cell + inward):
				continue
			sides.append(inward)
			var tangent := Vector2i(inward.y, -inward.x)
			if boundary.has(cell - tangent) and tiles.has(cell - tangent + inward):
				continue
			var cells: Array[Vector2i] = []
			var style := rng.randi_range(0, 2)
			var edge := cell
			while boundary.has(edge) and tiles.has(edge + inward):
				styles[boundary_edge_key(edge, inward)] = style
				cells.append(edge)
				edge += tangent
			runs.append({"cells": cells, "inward": inward})
		if sides.size() == 1:
			apron_sources[cell] = sides[0]
			mounts.append(_prop("", cell, sides[0], "apron", cell + sides[0]))
	layout.variants = variants
	layout.boundary_styles = styles
	layout.props = _dress_mounts(rng, runs, mounts, apron_sources, tiles)

static func _dress_mounts(rng: RandomNumberGenerator, runs: Array[Dictionary],
		mounts: Array[Dictionary], apron_sources: Dictionary, tiles: Dictionary) -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	for run in runs:
		var inward: Vector2i = run.inward
		var wall_cells: Array[Vector2i] = []
		var cable_cells: Array[Vector2i] = []
		for cell: Vector2i in run.cells:
			# Wall fittings protrude into the playfield, so their front needs flat clearance.
			if tiles.get(cell + inward) not in [DECK, GRATE, SUPPLY]:
				continue
			wall_cells.append(cell)
			if apron_sources.has(cell):
				cable_cells.append(cell)
		# Only single-sided apron cells can carry full-width equipment.
		if cable_cells.size() >= 2 and rng.randf() < 0.55:
			var length := rng.randi_range(2, mini(3, cable_cells.size()))
			var start := rng.randi_range(0, cable_cells.size() - length)
			if (cable_cells[start + length - 1] - cable_cells[start]).length_squared() == (length - 1) * (length - 1):
				for i in range(start, start + length):
					var cell := cable_cells[i]
					props.append(_prop("P03_cable_tray", cell, inward, "boundary_wall", cell + inward))
		for cell: Vector2i in wall_cells:
			if not props.any(func(entry: Dictionary) -> bool: return entry.cell == cell and entry.facing == inward):
				mounts.append(_prop("", cell, inward, "boundary_wall", cell + inward))
	var target := roundi((mounts.size() + props.size()) * rng.randf_range(0.28, 0.36))
	while props.size() < target and not mounts.is_empty():
		var entry: Dictionary = mounts.pop_at(rng.randi_range(0, mounts.size() - 1))
		var choices := ["L01_strip_light", "P04_wall_switch", "P05_status_light", "P07_junction_box", "P08_data_terminal"]
		if entry.mount == "apron":
			choices = ["P06_coolant_tank", "P02_coolant_pipe"]
		elif entry.mount == "boundary_wall" and apron_sources.has(entry.cell):
			choices.append_array(["P01_dual_fan", "D02_wall_fan"])
		entry.id = choices[rng.randi_range(0, choices.size() - 1)]
		props.append(entry)
	return props

static func _prop(id: String, cell: Vector2i, facing: Vector2i, mount: String, source: Vector2i) -> Dictionary:
	return {"id": id, "cell": cell, "facing": facing, "mount": mount, "source_cell": source}

static func _attach_room(layout: Dictionary, floor_number: int, central_room: bool) -> void:
	if not central_room:
		var offset := Vector2i(0, 3)
		var shifted := {}
		for cell: Vector2i in layout.tiles:
			shifted[cell + offset] = layout.tiles[cell]
		layout.tiles = shifted
		layout.start += offset
		layout.guard_start += offset
		layout.event += offset
		layout.size += offset
		for enemy: Dictionary in layout.enemies:
			enemy.cell += offset
	var boss: Dictionary = layout.enemies.back()
	var annex := Room.attach(layout.tiles, boss.cell, DECK, WALL, GRATE)
	layout.boss_room = annex.room
	layout.gate = annex.gate
	layout.room_location = "center" if central_room else "edge"
	layout.size = layout.size.max(annex.room.end)
	boss.merge({"cell": annex.boss, "label": "幽灵守卫" if floor_number == 3 else "核心守卫", "hp": 150 if floor_number == 3 else 420,
		"gold": 18, "shot": 40 if floor_number == 3 else 45, "area": 25 if floor_number == 3 else 35}, true)

static func _grow(rng: RandomNumberGenerator, limit: Vector2i, count: int) -> Dictionary:
	var origin := limit / 2 + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
	var cells := {origin: DECK}
	var queued := {origin: true}
	var frontier: Array[Vector2i] = []
	_add_frontier(origin, frontier, queued, limit)
	while cells.size() < count:
		var cell: Vector2i = frontier.pop_at(rng.randi_range(0, frontier.size() - 1))
		cells[cell] = DECK
		_add_frontier(cell, frontier, queued, limit)
	return _normalize(cells)

static func _grow_around_room(rng: RandomNumberGenerator, count: int) -> Dictionary:
	var origin := Vector2i(rng.randi_range(9, 11), rng.randi_range(6, 8))
	var excluded := Room.central_exclusion(origin)
	var escort := excluded.grow(1)
	var exit := Vector2i(escort.position.x, origin.y + Room.ROOM_SIZE.y / 2)
	var cells := {}
	var queued := {}
	# A connected ring of ordinary terrain places the room inside the exploration area.
	for y in range(escort.position.y, escort.end.y):
		for x in range(escort.position.x, escort.end.x):
			var cell := Vector2i(x, y)
			queued[cell] = true
			if not excluded.has_point(cell):
				cells[cell] = DECK
	var frontier: Array[Vector2i] = []
	for cell: Vector2i in cells:
		_add_frontier(cell, frontier, queued, CENTRAL_ROOM_LIMIT)
	while cells.size() < count:
		var cell: Vector2i = frontier.pop_at(rng.randi_range(0, frontier.size() - 1))
		cells[cell] = DECK
		_add_frontier(cell, frontier, queued, CENTRAL_ROOM_LIMIT)
	return _normalize(cells, exit)

static func _normalize(cells: Dictionary, room_exit := Vector2i(-1, -1)) -> Dictionary:
	var low: Vector2i = cells.keys().front()
	var high := low
	for cell: Vector2i in cells:
		low = low.min(cell)
		high = high.max(cell)
	var tiles := {}
	for cell: Vector2i in cells:
		tiles[cell - low] = DECK
	return {"tiles": tiles, "size": high - low + Vector2i.ONE, "room_exit": room_exit - low}

static func _add_frontier(cell: Vector2i, frontier: Array[Vector2i], queued: Dictionary, limit: Vector2i) -> void:
	for direction: Vector2i in DIRECTIONS:
		var next := cell + direction
		if contains(limit, next) and not queued.has(next):
			queued[next] = true
			frontier.append(next)

static func _take_cell(tiles: Dictionary, occupied: Dictionary, rng: RandomNumberGenerator, preferred: Callable) -> Vector2i:
	var pool: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for cell: Vector2i in tiles:
		if occupied.has(cell):
			continue
		fallback.append(cell)
		if preferred.call(cell):
			pool.append(cell)
	if pool.is_empty():
		pool = fallback
	var cell: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
	occupied[cell] = true
	return cell

static func _boundary(tiles: Dictionary) -> Dictionary:
	var ring := {}
	for cell: Vector2i in tiles:
		for y in range(-1, 2):
			for x in range(-1, 2):
				var neighbor := cell + Vector2i(x, y)
				if not tiles.has(neighbor):
					ring[neighbor] = true
	return ring

static func contains(size: Vector2i, cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(cell)

static func ordinary(kind: int) -> bool:
	return kind in [DECK, GRATE, SUPPLY, RAMP]

static func is_tunnel(kind: int) -> bool:
	return kind in [TUNNEL, TUNNEL_LR, TUNNEL_CROSS]


static func tunnel_allows_step(kind: int, step: Vector2i) -> bool:
	match kind:
		TUNNEL: return step.x == 0 and absi(step.y) == 1
		TUNNEL_LR: return step.y == 0 and absi(step.x) == 1
		TUNNEL_CROSS: return absi(step.x) + absi(step.y) == 1
	return false


static func passable(kind: int, special: bool, terrain_spec: int) -> bool:
	# HIGH_TALL is scenery until elevation traversal and line-of-sight rules are defined.
	return ordinary(kind) or (special and (kind == HIGH and terrain_spec != 0 or is_tunnel(kind) and terrain_spec == 0))


static func can_step(from_kind: int, to_kind: int, direction: Vector2i, special: bool, terrain_spec: int) -> bool:
	# Ramps currently behave as ordinary ground. Future climbs can use layout.orientations.
	return (passable(to_kind, special, terrain_spec)
		and (not is_tunnel(from_kind) or tunnel_allows_step(from_kind, direction))
		and (not is_tunnel(to_kind) or tunnel_allows_step(to_kind, direction)))


static func _has_tunnel_exits(tiles: Dictionary, cell: Vector2i, kind: int) -> bool:
	var exits := 0
	for direction: Vector2i in DIRECTIONS:
		if tunnel_allows_step(kind, direction) and ordinary(tiles.get(cell + direction, BOUNDARY)):
			exits += 1
	return exits >= (3 if kind == TUNNEL_CROSS else 2)

static func _ordinary_ground_connected(tiles: Dictionary, start: Vector2i) -> bool:
	var seen := {start: true}
	var frontier: Array[Vector2i] = [start]
	var head := 0
	while head < frontier.size():
		var cell := frontier[head]
		head += 1
		for direction: Vector2i in DIRECTIONS:
			var next := cell + direction
			if not seen.has(next) and ordinary(tiles.get(next, BOUNDARY)):
				seen[next] = true
				frontier.append(next)
	for cell: Vector2i in tiles:
		if ordinary(tiles[cell]) and not seen.has(cell):
			return false
	return true

