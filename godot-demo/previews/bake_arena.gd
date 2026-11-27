extends SceneTree
## Run with Godot's desktop renderer: --script res://previews/bake_arena.gd

const Board := preload("res://scripts/core/board.gd")
const TunnelArt := preload("res://scripts/ui/tunnel_art.gd")
const Map := preload("res://scripts/ui/arena_texture.gd")
const SOURCE := "res://assets/arena/arena_circuit.png"

class DeckPainter extends Node2D:
	const CELL := 64.0
	const NEUTRAL := Color("#80ffd0")
	const ALLY := Color("#5dbdff")
	const ENEMY := Color("#ff6979")
	const AMBER := Color("#ffca80")
	const SWORD := [Vector2(0, -1), Vector2(0.19, -0.65), Vector2(0.19, 0.29),
		Vector2(0.39, 0.29), Vector2(0.39, 0.43), Vector2(0.11, 0.43), Vector2(0.11, 0.78),
		Vector2(0.16, 0.78), Vector2(0.16, 0.92), Vector2(-0.16, 0.92), Vector2(-0.16, 0.78),
		Vector2(-0.11, 0.78), Vector2(-0.11, 0.43), Vector2(-0.39, 0.43), Vector2(-0.39, 0.29),
		Vector2(-0.19, 0.29), Vector2(-0.19, -0.65)]
	const WRENCH := [Vector2(-0.36, -0.68), Vector2(-0.36, -0.99), Vector2(-0.17, -0.82),
		Vector2(-0.17, -0.62), Vector2(0.17, -0.62), Vector2(0.17, -0.82), Vector2(0.36, -0.99),
		Vector2(0.36, -0.68), Vector2(0.29, -0.44), Vector2(0.15, -0.32), Vector2(0.15, 0.87),
		Vector2(0.06, 0.97), Vector2(-0.06, 0.97), Vector2(-0.15, 0.87), Vector2(-0.15, -0.32),
		Vector2(-0.29, -0.44)]
	const DRIVER := [Vector2(-0.07, -0.95), Vector2(0.07, -0.95), Vector2(0.07, 0.12),
		Vector2(0.20, 0.19), Vector2(0.20, 0.83), Vector2(0.12, 0.91), Vector2(-0.12, 0.91),
		Vector2(-0.20, 0.83), Vector2(-0.20, 0.19), Vector2(-0.07, 0.12)]
	var source: Texture2D
	var capture_state := "none"
	var model_deck := false

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Map.SIZE / (Board.SIZE * CELL))
		draw_texture_rect(source, Rect2(Vector2.ZERO, Vector2.ONE * CELL * Board.SIZE), false)
		if model_deck:
			_supply_mark(Board.SUPPLY_ALLY, ALLY)
			_supply_mark(Board.SUPPLY_ENEMY, ENEMY)
		else:
			_supply(Board.cell("A1"), ALLY)
			_supply(Board.cell("G7"), ENEMY)
			_draw_legacy_terrain()
		for id: String in Board.WORKBENCH:
			if model_deck:
				_dock_symbol(_cell_rect(id).get_center(), AMBER)
			else:
				_workbench(_cell_rect(id).grow(-8))
		for name: String in Board.CAPTURE_ZONES:
			var pixel_rect := Map.zone_rect(name)
			var ratio := CELL / Map.CELL
			_capture(Rect2(Vector2(pixel_rect.position) * ratio, Vector2(pixel_rect.size) * ratio), capture_state)

	func _draw_legacy_terrain() -> void:
		for id: String in Board.HIGHLAND:
			var cell := Board.cell(id)
			if Board.terrain(cell + Vector2i.UP) == "highland":
				continue
			var length := 1
			while Board.terrain(cell + Vector2i(0, length)) == "highland":
				length += 1
			_platform(Rect2(Vector2(cell) * CELL + Vector2(7, 6), Vector2(CELL - 14, CELL * length - 12)))
		for id: String in Board.TUNNEL:
			var cell := Board.cell(id)
			var tile := _cell_rect(id)
			for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN]:
				if Board.terrain(cell + direction) == "highland":
					TunnelArt.draw_platform_joint(self, tile, direction)
			TunnelArt.draw_floor(self, tile)

	func _cell_rect(id: String) -> Rect2:
		return Rect2(Vector2(Board.cell(id)) * CELL, Vector2.ONE * CELL)

	func _corners(rect: Rect2, cut: float) -> PackedVector2Array:
		var p := rect.position
		var w := rect.size.x
		var h := rect.size.y
		return PackedVector2Array([p + Vector2(cut, 0), p + Vector2(w - cut, 0), p + Vector2(w, cut), p + Vector2(w, h - cut),
			p + Vector2(w - cut, h), p + Vector2(cut, h), p + Vector2(0, h - cut), p + Vector2(0, cut)])

	func _frame(rect: Rect2, cut: float, color: Color, thickness: float) -> void:
		var points := _corners(rect, cut)
		points.append(points[0])
		draw_polyline(points, color, thickness, true)

	func _supply(cell: Vector2i, color: Color) -> void:
		var rect := Rect2(Vector2(cell) * CELL + Vector2.ONE * 5, Vector2.ONE * (CELL * 2 - 10))
		draw_colored_polygon(_corners(rect, 12), Color(color, 0.12))
		_frame(rect, 12, Color("#142634", 0.68), 2.2)
		_frame(rect.grow(-3), 10, Color(color, 0.49), 1)
		var p := rect.position
		for y in [7.0, rect.size.y - 7.0]:
			draw_line(p + Vector2(17, y), p + Vector2(35, y), Color(color, 0.7), 2.5, true)

	func _platform(rect: Rect2) -> void:
		var p := rect.position
		var w := rect.size.x
		var h := rect.size.y
		draw_colored_polygon(_corners(Rect2(p + Vector2(3, 4), rect.size), 8), Color("#101b28", 0.78))
		draw_colored_polygon(_corners(rect, 8), Color("#394e61"))
		var deck := rect.grow(-4)
		draw_colored_polygon(_corners(deck, 6), Color("#8599ad", 0.94))
		_frame(deck, 6, Color("#afc6d7", 0.92), 1.1)
		draw_rect(Rect2(p + Vector2(12, 16), Vector2(w - 24, h - 32)), Color("#768c9f", 0.65))
		for x in [9.0, w - 9.0]:
			draw_line(p + Vector2(x, 14), p + Vector2(x, h - 14), Color("#d3e9f3", 0.44), 1.0, true)
		for y in [11.0, h - 11.0]:
			draw_line(p + Vector2(16, y), p + Vector2(w - 16, y), Color("#345169"), 2.5, true)
			draw_line(p + Vector2(21, y), p + Vector2(w - 21, y), Color("#b5f2ff", 0.85), 1, true)
			for x in [10.0, w - 10.0]:
				draw_circle(p + Vector2(x, y), 1.5, Color("#d4e2ec"), true, -1, true)

	func _workbench(rect: Rect2) -> void:
		draw_colored_polygon(_corners(rect, 8), Color("#303e4a"))
		_frame(rect, 8, Color("#182535"), 4)
		_frame(rect.grow(-2), 6, Color(AMBER, 0.92), 1.5)
		var c := rect.get_center()
		for side: float in [-1.0, 1.0]:
			draw_line(c + Vector2(side * 16, -9), c + Vector2(side * 16, 9), Color(AMBER, 0.36), 4, true)
			draw_line(c + Vector2(side * 16, -6), c + Vector2(side * 16, 6), AMBER, 1.4, true)
		_dock_symbol(c, AMBER)

	func _dock_symbol(center: Vector2, ink: Color) -> void:
		draw_arc(center, 9.0, 0.0, TAU, 28, ink, 1.5, true)
		draw_line(center + Vector2(-5, 0), center + Vector2(5, 0), ink, 1.7, true)
		draw_line(center + Vector2(0, -5), center + Vector2(0, 5), ink, 1.7, true)

	func _stamp(shape: Array, center: Vector2, size: float, angle: float, ink: Color) -> void:
		var points := PackedVector2Array()
		for point: Vector2 in shape:
			points.append(center + point.rotated(angle) * size)
		draw_colored_polygon(points, ink)

	func _supply_mark(cells: Array, ink: Color) -> void:
		var center := (_cell_rect(cells.front()).get_center() + _cell_rect(cells.back()).get_center()) * 0.5
		center += center.direction_to(Vector2.ONE * (CELL * Board.SIZE * 0.5)) * 9.0
		_stamp(DRIVER, center, 22.0, PI * 0.26, ink.darkened(0.26))
		_stamp(WRENCH, center, 22.0, -PI * 0.25, ink)

	func _capture(bounds: Rect2, state: String) -> void:
		var ink := NEUTRAL
		if state == "ally":
			ink = ALLY
		elif state == "enemy":
			ink = ENEMY
		var central := bounds.size.x > CELL
		var rect := bounds.grow(-6)
		var cut := 8.0 if central else 6.0
		draw_colored_polygon(_corners(rect, cut), Color(ink, 0.065))
		_frame(rect, cut, Color("#142433", 0.81), 5)
		_frame(rect, cut, Color(ink, 0.24), 5.5)
		_frame(rect, cut, Color(ink, 0.86), 1.45)
		_frame(rect.grow(-4), cut - 1, Color(ink, 0.26), 0.8)
		if model_deck:
			var mark := bounds.get_center()
			if not central:
				draw_rect(Rect2(mark - Vector2.ONE * 18, Vector2.ONE * 36), Color("#20272c", 0.9))
			var size := 28.0 if central else 15.0
			var paint := Color("#83df75") if state == "none" else ink
			_stamp(SWORD, mark, size, PI * 0.24, paint.darkened(0.20))
			_stamp(SWORD, mark, size, -PI * 0.24, paint)
			return
		var center := bounds.get_center() if central else rect.position + Vector2(rect.size.x - 10, 10)
		var badge := Rect2(center - Vector2.ONE * (10 if central else 8), Vector2.ONE * (20 if central else 16))
		draw_colored_polygon(_corners(badge, 4), Color("#193042"))
		_frame(badge, 4, ink, 1.2)
		if central:
			draw_arc(center, 5, 0, TAU, 24, ink, 1.3, true)
			draw_circle(center, 1.8, ink, true, -1, true)
		else:
			for y in [-2.5, 2.5]:
				draw_polyline(PackedVector2Array([center + Vector2(-3.5, y + 2), center + Vector2(0, y - 1), center + Vector2(3.5, y + 2)]), ink, 1.2, true)

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var source := Image.load_from_file(ProjectSettings.globalize_path(SOURCE))
	if source == null or source.is_empty():
		push_error("Cannot load " + SOURCE)
		quit(1)
		return
	var view := SubViewport.new()
	view.size = Vector2i.ONE * Map.SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var painter := DeckPainter.new()
	painter.source = ImageTexture.create_from_image(source)
	view.add_child(painter)
	var atlas_height := 0
	for zone: String in Board.CAPTURE_ZONES:
		atlas_height += Map.zone_rect(zone).size.y
	var atlas := Image.create_empty(Map.PATCH_WIDTH * 2, atlas_height, false, Image.FORMAT_RGBA8)
	var result := OK
	for owner in ["none", "ally", "enemy"]:
		painter.capture_state = owner
		painter.queue_redraw()
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		if owner == "none":
			result = frame.save_png(ProjectSettings.globalize_path(Map.BASE_PATH))
			if result != OK:
				break
		else:
			for name: String in Board.CAPTURE_ZONES:
				atlas.blit_rect(frame, Map.zone_rect(name), Map.patch_rect(name, owner).position)
	if result == OK:
		result = atlas.save_png(ProjectSettings.globalize_path(Map.PATCH_PATH))
	print("ARENA_BAKE ", "OK" if result == OK else error_string(result))
	quit(0 if result == OK else 1)
