extends RefCounted
## Source geometry for the offline tactical art bake. Board units are logical tiles.

const Board := preload("res://scripts/core/board.gd")
const DECK := Color("#53585d")
const STEEL := Color("#4d565d")
const EDGE := Color("#8a9297")
const DARK := Color("#2b3036")
const INLAY := Color("#767b7e")
const PAINT := Color("#c5c9c6")
const SAFETY := Color("#9e9467")
const BLUE_MARK := Color("#3f83ba")
const RED_MARK := Color("#ae5058")
const HULL := Color("#32384d")
const ARMOR := Color("#51546a")
const PURPLE := Color("#9555db")
const LIME := Color("#d0ed58")

static func arena(parent: Node3D) -> void:
	var grain := _deck_grain()
	_apply_grain(_box(parent, Vector3(0, -0.15, 0), Vector3(8.2, 0.29, 8.2), DECK), grain)
	# Long deck sections deliberately avoid the 8×8 tactical grid.
	for x: float in [-2.58, 2.58]:
		_apply_grain(_box(parent, Vector3(x, 0.001, 0), Vector3(2.78, 0.012, 8), Color("#4c5156")), grain)
		_box(parent, Vector3(x * 0.49, 0.009, 0), Vector3(0.018, 0.006, 8), Color("#404549"))
	for side: float in [-1.0, 1.0]:
		var color := BLUE_MARK if side < 0.0 else RED_MARK
		_box(parent, Vector3(side * 3.94, 0.045, 0), Vector3(0.09, 0.11, 8), DARK)
		_box(parent, Vector3(0, 0.045, side * 3.94), Vector3(8, 0.11, 0.09), DARK)
		_box(parent, Vector3(side * 3.84, 0.021, side * 1.77), Vector3(0.049, 0.011, 4.00), color)
		_box(parent, Vector3(side * 1.77, 0.021, side * 3.84), Vector3(4.00, 0.011, 0.049), color)
		for i in 6:
			_box(parent, Vector3(side * 3.94, 0.105, (i - 2.5) * 1.23), Vector3(0.052, 0.014, 0.27), EDGE)
		_paint_line(parent, Vector3(side * 1.84, 0.021, side * 1.12), Vector3(side * 2.23, 0.021, side * 1.54), 0.035, color)
		_paint_line(parent, Vector3(side * 2.23, 0.021, side * 1.54), Vector3(side * 3.78, 0.021, side * 1.54), 0.035, color)
		for i in 5:
			_box(parent, Vector3(side * (2.43 + i * 0.18), 0.018, side * 1.80), Vector3(0.095, 0.008, 0.027), INLAY)
		var supply := Vector3.ONE * side * 2.98
		supply.y = 0.025
		_box(parent, supply, Vector3(1.78, 0.035, 1.78), color.darkened(0.53), 0.0, 0.18)
		_paint_line(parent, supply + Vector3(-side * 0.87, 0.021, side * 0.64), supply + Vector3(-side * 0.87, 0.021, -side * 0.62), 0.043, color)
		_paint_line(parent, supply + Vector3(-side * 0.87, 0.021, -side * 0.62), supply + Vector3(-side * 0.62, 0.021, -side * 0.87), 0.043, color)
		_paint_line(parent, supply + Vector3(-side * 0.62, 0.021, -side * 0.87), supply + Vector3(side * 0.64, 0.021, -side * 0.87), 0.043, color)
	_central_markings(parent)
	for id: String in Board.WORKBENCH:
		_workbench(parent, _at(Board.cell(id)))
	for id: String in Board.HIGHLAND:
		var tile := Board.cell(id)
		if Board.terrain(tile + Vector2i.UP) == "highland":
			continue
		var length := 1
		while Board.terrain(tile + Vector2i(0, length)) == "highland":
			length += 1
		var boundary := BLUE_MARK if tile.x < Board.SIZE / 2.0 else RED_MARK
		_platform(parent, _at(tile) + Vector3(0, 0, (length - 1) * 0.5), float(length), boundary)
	for id: String in Board.TUNNEL:
		var tile := Board.cell(id)
		var at := _at(tile)
		_tunnel_floor(parent, tile)
		var toward := -1.0 if Board.terrain(tile + Vector2i.UP) == "highland" else 1.0
		_box(parent, at + Vector3(0, 0.078, toward * 0.43), Vector3(0.53, 0.16, 0.51), STEEL, 0.0, 0.043)

static func _platform(parent: Node3D, at: Vector3, length: float, boundary: Color) -> void:
	var deck_length := length - 0.84
	_box(parent, at + Vector3(0, 0.068, 0), Vector3(0.94, 0.14, length - 0.03), DARK, 0.0, 0.12)
	_box(parent, at + Vector3(0, 0.14, 0), Vector3(0.87, 0.28, deck_length), STEEL, 0.0, 0.11)
	_box(parent, at + Vector3(0, 0.285, 0), Vector3(0.78, 0.034, deck_length), Color("#5d666b"), 0.0, 0.10)
	for side: float in [-1.0, 1.0]:
		var ramp := _box(parent, at + Vector3(0, 0.195, side * (deck_length * 0.5 + 0.18)), Vector3(0.76, 0.062, 0.47), STEEL)
		ramp.rotation.x = side * 0.39
		_box(ramp, Vector3(0, 0.034, side * 0.125), Vector3(0.66, 0.008, 0.037), PAINT)
		_box(parent, at + Vector3(side * 0.31, 0.306, 0), Vector3(0.038, 0.012, deck_length - 0.26), boundary)
		for i in 6:
			var z := (i - 2.5) * (deck_length - 0.15) / 6.0
			_box(parent, at + Vector3(side * 0.409, 0.294, z), Vector3(0.069, 0.074, 0.30), SAFETY, 0.0, 0.03)
	for z: float in [-0.81, 0.73]:
		_box(parent, at + Vector3(0, 0.304, z), Vector3(0.55, 0.009, 0.020), INLAY)

static func _central_markings(parent: Node3D) -> void:
	_box(parent, Vector3(0, 0.002, 0), Vector3(1.75, 0.022, 1.75), Color("#484f53"), 0.0, 0.26)
	_ring(parent, Vector3(0, 0.02, 0), 0.68, 0.018, 8, INLAY)

static func _workbench(parent: Node3D, at: Vector3) -> void:
	_box(parent, at + Vector3(0, 0.045, 0.016), Vector3(0.83, 0.09, 0.83), DARK, 0.0, 0.16)
	_box(parent, at + Vector3(0, 0.099, 0.016), Vector3(0.70, 0.048, 0.70), STEEL, 0.0, 0.12)
	_box(parent, at + Vector3(0, 0.125, 0.020), Vector3(0.50, 0.014, 0.48), Color("#3c454a"), 0.0, 0.07)
	for side: float in [-1.0, 1.0]:
		_box(parent, at + Vector3(side * 0.28, 0.123, 0), Vector3(0.052, 0.020, 0.42), SAFETY)
		for i in 3:
			_box(parent, at + Vector3((i - 1) * 0.13, 0.13, side * 0.29), Vector3(0.058, 0.025, 0.038), EDGE)

static func _tunnel_floor(parent: Node3D, tile: Vector2i) -> void:
	var at := _at(tile)
	var left := _tunnel_apron(tile + Vector2i.LEFT)
	var right := _tunnel_apron(tile + Vector2i.RIGHT)
	# Leave a narrow seam before the raised, painted supply deck.
	var mid := at + Vector3((right - left) * 0.5, 0, 0)
	var width := left + right
	_box(parent, mid + Vector3(0, 0.019, 0), Vector3(width, 0.035, 0.60), DARK, 0.0, 0.06)
	_box(parent, mid + Vector3(0, 0.041, 0), Vector3(width - 0.07, 0.022, 0.45), Color("#414549"))
	for side: float in [-1.0, 1.0]:
		_box(parent, at + Vector3(0, 0.056, side * 0.225), Vector3(0.92, 0.018, 0.023), Color("#bec3bb"))
		var edge := left if side < 0.0 else right
		var mouth := at + Vector3(side * (edge - 0.14), 0.055, 0)
		_chevron(parent, mouth, -side, PAINT)
		for x: float in [-0.43, 0.43]:
			_box(parent, at + Vector3(x, 0.06, side * 0.275), Vector3(0.07, 0.021, 0.035), SAFETY, 0.12)

static func _tunnel_apron(neighbor: Vector2i) -> float:
	return 0.53 if Board.on_supply("ally", neighbor) or Board.on_supply("enemy", neighbor) else 0.75

static func roof(parent: Node3D) -> void:
	for z: float in [-0.216, 0.273]:
		_box(parent, Vector3(0, 0.145, z), Vector3(0.55, 0.29, 0.087), DARK, 0.0, 0.021)
		_box(parent, Vector3(0, 0.10, z), Vector3(0.57, 0.10, 0.092), EDGE, 0.0, 0.021)
	_box(parent, Vector3(0, 0.299, 0.056), Vector3(0.61, 0.11, 0.62), STEEL, 0.0, 0.07)
	_box(parent, Vector3(0, 0.363, 0.056), Vector3(0.51, 0.034, 0.50), Color("#646b6c"), 0.0, 0.055)
	for side: float in [-1.0, 1.0]:
		_box(parent, Vector3(side * 0.25, 0.383, 0.056), Vector3(0.021, 0.013, 0.39), EDGE)
		_chevron(parent, Vector3(0, 0.383, 0.085 + side * 0.09), side, PAINT)
		for z: float in [-0.099, 0.21]:
			_box(parent, Vector3(side * 0.27, 0.365, z), Vector3(0.053, 0.025, 0.046), SAFETY)

static func _chevron(parent: Node3D, center: Vector3, direction: float, ink: Color) -> void:
	for side: float in [-1.0, 1.0]:
		_paint_line(parent, center + Vector3(-0.044 * direction, 0, side * 0.051), center + Vector3(0.037 * direction, 0, 0), 0.021, ink)

static func _paint_line(parent: Node3D, from: Vector3, to: Vector3, width: float, ink: Color) -> void:
	var strip := _box(parent, from.lerp(to, 0.5), Vector3(from.distance_to(to) + width * 0.25, 0.008, width), ink)
	strip.rotation.y = -atan2(to.z - from.z, to.x - from.x)

static func _deck_grain() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 2741
	noise.frequency = 0.34
	var texture := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y in texture.get_height():
		for x in texture.get_width():
			var brightness := 0.95 + 0.08 * noise.get_noise_2d(x, y)
			texture.set_pixel(x, y, Color(brightness, brightness, brightness))
	texture.generate_mipmaps()
	return ImageTexture.create_from_image(texture)

static func _apply_grain(part: MeshInstance3D, grain: ImageTexture) -> void:
	var material := part.material_override as StandardMaterial3D
	material.albedo_texture = grain
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.68

static func robot(parent: Node3D, role: String) -> void:
	var heavy := role == "heavy"
	var infantry := role == "infantry"
	var width := 1.10 if heavy else (0.66 if infantry else 0.91)
	var length := 1.30 if heavy else (0.90 if infantry else 1.08)
	var ride := 0.30 if heavy else 0.28
	_box(parent, Vector3(0, ride, 0), Vector3(width, 0.30, length), HULL, 0.0, 0.105)
	_box(parent, Vector3(0, ride + 0.15, 0), Vector3(width * 0.87, 0.14, length * 0.83), ARMOR, 0.0, 0.09)
	_box(parent, Vector3(0, ride, length * 0.47), Vector3(width * 0.83, 0.20, 0.14), ARMOR, 0.0, 0.045)
	_box(parent, Vector3(0, ride - 0.08, length * 0.54), Vector3(width * 0.60, 0.043, 0.025), PURPLE)
	for side: float in [-1.0, 1.0]:
		var x := side * (width * 0.5 + 0.083)
		var radius := 0.25 if heavy else (0.29 if infantry else 0.195)
		var axles := PackedFloat32Array([0.01] if infantry else [-length * 0.34, length * 0.34])
		for z: float in axles:
			_wheel(parent, Vector3(x, radius, z), radius, side, role)
		var panel_y := 0.51 if infantry else 0.34
		var panel_width := 0.205 if infantry else 0.14
		var panel_length := length * (0.81 if infantry else 0.52)
		var armor_x := x if infantry else x - side * 0.045
		_box(parent, Vector3(armor_x, panel_y, 0), Vector3(panel_width, 0.20, panel_length), ARMOR, 0.0, 0.047)
		_box(parent, Vector3(armor_x + side * panel_width * 0.5, panel_y - 0.052, 0), Vector3(0.021, 0.044, panel_length * 0.81), PURPLE)
		_box(parent, Vector3(width * 0.33 * side, ride + 0.025, -length * 0.535), Vector3(0.105, 0.049, 0.027), Color("#ff6e70"), 0.3)
	_turret(parent, role)

static func _turret(parent: Node3D, role: String) -> void:
	var heavy := role == "heavy"
	var infantry := role == "infantry"
	var y := 0.76 if heavy else (0.87 if infantry else 0.69)
	var w := 0.66 if heavy else (0.39 if infantry else 0.43)
	var h := 0.40 if heavy else (0.51 if infantry else 0.36)
	var d := 0.61 if heavy else (0.40 if infantry else 0.44)
	_cylinder(parent, Vector3(0, 0.49, 0), w * 0.54, 0.09, HULL)
	_box(parent, Vector3(0, y, -0.04), Vector3(w, h, d), ARMOR, 0.0, 0.070)
	for side: float in [-1.0, 1.0]:
		_box(parent, Vector3(side * w * 0.49, y + h * 0.20, -0.065), Vector3(0.051, 0.15, d * 0.86), PURPLE, 0.0, 0.017)
	var barrel := Vector3(w * 0.63, 0.19 if heavy else 0.13, 0.33 if heavy else 0.27)
	var nose := Vector3(0, y + 0.025, d * 0.51)
	_box(parent, nose, barrel, HULL, 0.0, 0.03)
	var tip := nose + Vector3(0, 0, barrel.z * 0.51)
	_box(parent, tip, Vector3(barrel.x * 0.84, barrel.y * 0.87, 0.037), EDGE)
	_box(parent, tip + Vector3(0, 0, 0.021), Vector3(barrel.x * 0.53, barrel.y * 0.50, 0.012), Color("#151a29"))
	if heavy:
		for z: float in [0.02, 0.24]:
			_cylinder(parent, Vector3(0, y + h * 0.5 + 0.025, z), 0.105, 0.073, LIME, 0.17)
		_sensor(parent, Vector3(0.354, y - 0.06, 0.13), 0.083)
		_mast(parent, Vector3(0, y - 0.07, -0.28), Vector3(0, y + 0.35, -0.72))
	elif infantry:
		_box(parent, Vector3(0, y + h * 0.5 + 0.03, 0.10), Vector3(0.20, 0.075, 0.31), STEEL, 0.0, 0.027)
		_box(parent, tip + Vector3(0, -0.095, 0), Vector3(0.16, 0.038, 0.037), LIME, 0.23)
		_mast(parent, Vector3(0, 0.39, -0.40), Vector3(0, 0.79, -0.58))
	else:
		for x: float in [-0.32, 0.32]:
			_sensor(parent, Vector3(x, 0.57, 0.17), 0.132)
		_box(parent, Vector3(0, y + 0.18, 0.1), Vector3(0.22, 0.035, 0.27), LIME, 0.18)

static func _sensor(parent: Node3D, at: Vector3, radius: float) -> void:
	_cylinder(parent, at - Vector3(0, radius * 0.25, 0), radius * 1.11, radius * 0.45, EDGE)
	var lens := SphereMesh.new()
	lens.radius = radius
	lens.height = radius * 1.55
	lens.radial_segments = 14
	lens.rings = 7
	_mesh(parent, lens, at, Color("#63b7ee"), 0.20)

static func _mast(parent: Node3D, start: Vector3, finish: Vector3) -> void:
	for x: float in [-0.063, 0.063]:
		var off := Vector3(x, 0, 0)
		_beam(parent, start + off, finish + off, 0.042, HULL)
		_beam(parent, start + off, finish.lerp(start, 0.20) - off, 0.029, STEEL)
	_box(parent, finish, Vector3(0.21, 0.112, 0.19), HULL, 0.0, 0.041)
	_box(parent, finish - Vector3(0, 0.033, 0), Vector3(0.215, 0.034, 0.195), PURPLE, 0.06, 0.029)

static func _wheel(parent: Node3D, at: Vector3, radius: float, side: float, role: String) -> void:
	var wheel := _cylinder(parent, at, radius, 0.19, Color("#232632"), 0.0, 16)
	wheel.rotation.z = PI * 0.5
	var rim_color := LIME if role == "heavy" else EDGE
	var rim := _cylinder(parent, at + Vector3(side * 0.104, 0, 0), radius * 0.62, 0.04, rim_color)
	rim.rotation.z = PI * 0.5
	var hub := _cylinder(parent, at + Vector3(side * 0.126, 0, 0), radius * 0.43, 0.032, ARMOR)
	hub.rotation.z = PI * 0.5
	for i in 10:
		var angle := TAU * i / 10.0
		var pos := at + Vector3(0, cos(angle), sin(angle)) * (radius - 0.004)
		var diagonal := role == "sentry"
		var tread := _box(parent, pos, Vector3(0.194, 0.052, radius * 0.37), EDGE if diagonal else ARMOR)
		tread.rotation = Vector3(angle, 0, 0.40 * side if diagonal else 0.0)

static func _at(tile: Vector2i) -> Vector3:
	return Vector3(tile.x - 3.5, 0, tile.y - 3.5)

static func _ring(parent: Node3D, at: Vector3, radius: float, width: float, count: int, color: Color) -> void:
	for i in count:
		var t := TAU * i / count
		var u := TAU * (i + 1) / count
		var a := at + Vector3(cos(t), 0, sin(t)) * radius
		var b := at + Vector3(cos(u), 0, sin(u)) * radius
		var line := _box(parent, a.lerp(b, 0.5), Vector3(a.distance_to(b) + 0.008, 0.008, width), color)
		line.rotation.y = -atan2(b.z - a.z, b.x - a.x)

static func _beam(parent: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var beam := _box(parent, a.lerp(b, 0.5), Vector3(width, a.distance_to(b), width), color)
	beam.quaternion = Quaternion(Vector3.UP, a.direction_to(b))

static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, glow := 0.0, cut := 0.0) -> MeshInstance3D:
	if cut > 0.0:
		return _mesh(parent, _chamfered(size, cut), at, color, glow)
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, at, color, glow)

static func _chamfered(size: Vector3, cut: float) -> ArrayMesh:
	var x := size.x * 0.5
	var z := size.z * 0.5
	var y := size.y * 0.5
	var profile := PackedVector2Array([Vector2(-x + cut, -z), Vector2(x - cut, -z), Vector2(x, -z + cut), Vector2(x, z - cut),
		Vector2(x - cut, z), Vector2(-x + cut, z), Vector2(-x, z - cut), Vector2(-x, -z + cut)])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		var p := Vector3(a.x, y, a.y)
		var q := Vector3(b.x, y, b.y)
		var r := Vector3(b.x, -y, b.y)
		var s := Vector3(a.x, -y, a.y)
		for point in [Vector3(0, y, 0), p, q, Vector3(0, -y, 0), r, s, p, r, q, p, s, r]:
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()

static func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, glow := 0.0, sides := 18) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 0
	return _mesh(parent, mesh, at, color, glow)

static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, color: Color, glow: float) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.91
	material.metallic_specular = 0.12
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	parent.add_child(part)
	return part
