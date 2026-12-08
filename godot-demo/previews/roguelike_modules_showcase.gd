extends Node3D
## Launch this scene to inspect the kit or pass -- <absolute PNG path> for auto-capture.

const Lighting = preload("res://previews/roguelike_module_lighting.gd")
const DECK = preload("res://assets/models/roguelike/F01_floor_base.glb")
const GRATE = preload("res://assets/models/roguelike/F01_floor_grate.glb")
const QUAD = preload("res://assets/models/roguelike/F01_floor_quad.glb")
const HIGH = preload("res://assets/models/roguelike/H01_highland.glb")
const TUNNEL = preload("res://assets/models/roguelike/T01_tunnel_ud.glb")
const TUNNEL_LR = preload("res://assets/models/roguelike/T01_tunnel_lr.glb")
const TUNNEL_CROSS = preload("res://assets/models/roguelike/T01_tunnel_cross.glb")
const WALL = preload("res://assets/models/roguelike/W01_wall.glb")
const SUPPLY = preload("res://assets/models/roguelike/S01_supply.glb")
const BOUNDARY = preload("res://assets/models/roguelike/B01_boundary.glb")
const RAMP = preload("res://assets/models/roguelike/R01_ramp.glb")


func _ready() -> void:
	var paths := OS.get_cmdline_user_args()
	if not paths.is_empty() and DisplayServer.get_name() == "headless":
		push_error("Showcase PNG capture requires a rendered window.")
		get_tree().quit(1)
		return

	get_viewport().msaa_3d = Viewport.MSAA_4X
	Lighting.light_stage(self, Color("#121c2a"), true)
	for z in range(-2, 3):
		for x in range(-3, 4):
			var floor_scene := DECK
			if x == -2 and z in [0, 1]:
				continue
			if x == -2:
				floor_scene = GRATE
			elif posmod(x * 3 + z, 7) in [1, 4]:
				floor_scene = QUAD
			_place(floor_scene, Vector3(x, 0, z))

	for x in [-1, 0]:
		_place(HIGH, Vector3(x, 0, -1))
	_place(RAMP, Vector3(0, 0, 0))
	_place(WALL, Vector3(2, 0, -1))
	_place(TUNNEL, Vector3(2, 0, 1))
	_place(TUNNEL_LR, Vector3(1, 0, 2))
	_place(TUNNEL_CROSS, Vector3(-1, 0, 2))
	_place(SUPPLY, Vector3(-2, 0, 1))
	_place(SUPPLY, Vector3(-2, 0, 0), PI / 2.0)

	for x in range(-3, 4):
		_place(BOUNDARY, Vector3(x, 0, -2.5))
	for z in range(-2, 3):
		_place(BOUNDARY, Vector3(-3.5, 0, z), PI / 2.0)
	_place(BOUNDARY, Vector3(3.5, 0, -2), -PI / 2.0)
	_place(BOUNDARY, Vector3(3.5, 0, -1), -PI / 2.0)
	for x in [-3.59, 3.59]:
		_place(BOUNDARY, Vector3(x, 0, -2.5), 0.0, 0.18)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.25
	add_child(camera)
	camera.position = Vector3(4.7, 6.1, 9.0)
	camera.look_at(Vector3(0, 0, -0.1))
	camera.current = true

	if DisplayServer.get_name() == "headless":
		print("AGENT_RESULT: ", JSON.stringify({"ok": true, "modules": get_child_count() - 4}))
		get_tree().quit()
	elif not paths.is_empty():
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		var ok := not frame.is_empty() and frame.save_png(paths[0]) == OK
		print("AGENT_RESULT: ", JSON.stringify({"ok": ok, "path": paths[0]}))
		get_tree().quit(0 if ok else 1)


func _place(scene: PackedScene, at: Vector3, angle := 0.0, width := 1.0) -> void:
	var module := scene.instantiate() as Node3D
	module.position = at
	module.rotation.y = angle
	module.scale.x = width
	add_child(module)
	if scene in [DECK, GRATE, QUAD, RAMP]:
		for child in module.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

