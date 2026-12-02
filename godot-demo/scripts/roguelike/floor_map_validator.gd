extends RefCounted

static func validate(size: Vector2i, start: Vector2i, boss: Vector2i, blocked: Array, placements: Array, boss_room: Rect2i = Rect2i()) -> PackedStringArray:
	var errors := PackedStringArray()
	if size.x <= 0 or size.y <= 0:
		errors.append("Invalid map size")
		return errors

	var is_in_bounds := func(p: Vector2i) -> bool:
		return p.x >= 0 and p.y >= 0 and p.x < size.x and p.y < size.y
	if not is_in_bounds.call(start):
		errors.append("Start out of bounds")
	if not is_in_bounds.call(boss):
		errors.append("Boss out of bounds")
	if start == boss:
		errors.append("Start and Boss overlap")
	var seen_blocked := {}
	for b in blocked:
		if not b is Vector2i:
			errors.append("Blocked tile must be Vector2i")
			continue
		if not is_in_bounds.call(b):
			errors.append("Blocked tile out of bounds")
		elif seen_blocked.has(b):
			errors.append("Duplicate blocked tile")
		else:
			seen_blocked[b] = true
	var seen_placements := {}
	for p in placements:
		if not p is Vector2i:
			errors.append("Placement must be Vector2i")
			continue
		if not is_in_bounds.call(p):
			errors.append("Placement out of bounds")
		elif seen_placements.has(p):
			errors.append("Duplicate placement")
		else:
			seen_placements[p] = true
			if seen_blocked.has(p):
				errors.append("Placement on blocked tile")
			if p == start or p == boss:
				errors.append("Placement overlaps start/boss")
	if seen_blocked.has(start):
		errors.append("Start on blocked tile")
	if seen_blocked.has(boss):
		errors.append("Boss on blocked tile")
	if boss_room != Rect2i() and (boss_room.size.x <= 0 or boss_room.size.y <= 0):
		errors.append("Boss room must have positive dimensions")
	elif boss_room != Rect2i():
		var r_pos := boss_room.position
		var r_end := boss_room.end # exclusive end
		if not is_in_bounds.call(r_pos):
			errors.append("Boss room position out of bounds")
		if r_end.x > size.x or r_end.y > size.y:
			errors.append("Boss room out of bounds")
		if not boss_room.has_point(boss):
			errors.append("Boss outside boss room")
		if boss_room.has_point(start):
			errors.append("Start inside boss room")
	else:
		var is_edge := boss.x == 0 or boss.y == 0 or boss.x == size.x - 1 or boss.y == size.y - 1
		if not is_edge:
			errors.append("Boss must be on edge (no room)")
	if not errors.is_empty():
		return errors

	var directions: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var current := queue[head]
		head += 1
		if current == boss:
			return errors
		for direction in directions:
			var next := current + direction
			if is_in_bounds.call(next) and not seen_blocked.has(next) and not visited.has(next):
				visited[next] = true
				queue.append(next)
	errors.append("Boss unreachable from start")
	return errors

