extends SceneTree
## Run in a window with the Compatibility renderer to read back the orthographic atlas.

const TileArt = preload("res://scripts/roguelike/tile_art.gd")
const Lighting = preload("res://previews/roguelike_module_lighting.gd")

# Slots 0–6 follow Layout; slot 7 is reserved for the coordinate-selected deck variant.
const MODELS: Array[PackedScene] = [
	preload("res://assets/models/roguelike/F01_floor_base.glb"),
	preload("res://assets/models/roguelike/F01_floor_grate.glb"),
	preload("res://assets/models/roguelike/H01_highland.glb"),
	preload("res://assets/models/roguelike/T01_tunnel_ud.glb"),
	preload("res://assets/models/roguelike/W01_wall.glb"),
	preload("res://assets/models/roguelike/S01_supply.glb"),
	preload("res://assets/models/roguelike/B01_boundary_board.glb"),
	preload("res://assets/models/roguelike/F01_floor_quad.glb"),
	preload("res://assets/models/roguelike/T01_tunnel_lr.glb"),
	preload("res://assets/models/roguelike/T01_tunnel_cross.glb"),
]
const OUTPUT := "res://assets/arena/roguelike_tiles.png"
const RAISED_HEIGHT := {
	TileArt.Layout.HIGH: 0.25,
	TileArt.Layout.TUNNEL: 0.45,
	TileArt.Layout.WALL: 0.50,
	TileArt.Layout.SUPPLY: 0.40,
	TileArt.TUNNEL_LR_SLOT: 0.45,
	TileArt.TUNNEL_CROSS_SLOT: 0.45,
}


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Tile baking requires a rendered viewport.")
		quit(1)
		return

	var tile := TileArt.TILE
	var columns := TileArt.COLUMNS
	var view := SubViewport.new()
	view.size = Vector2i(tile, tile)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var scene := Node3D.new()
	view.add_child(scene)
	Lighting.light_stage(scene, Color("#233040"))

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	scene.add_child(camera)
	camera.current = true

	var atlas := Image.create_empty(tile * columns, tile * TileArt.ROWS, false, Image.FORMAT_RGBA8)
	atlas.fill(Color("#233040"))
	for kind in MODELS.size():
		var raised := RAISED_HEIGHT.has(kind)
		var side_view := kind in [TileArt.TUNNEL_LR_SLOT, TileArt.TUNNEL_CROSS_SLOT]
		camera.position = Vector3(0.95 if side_view else 0.0, 4, 2.85 if raised else 1.52)
		camera.look_at(Vector3.ZERO)
		camera.size = 1.18 if raised else 1.004
		if side_view:
			camera.size = 1.33
		if raised:
			var height: float = RAISED_HEIGHT[kind]
			camera.position += camera.basis.y * (height - 0.08) * 0.29
		elif kind == TileArt.Layout.BOUNDARY:
			camera.position += camera.basis.y * 0.10
		var mount := Node3D.new()
		scene.add_child(mount)
		var module := MODELS[kind].instantiate() as Node3D
		mount.add_child(module)
		if raised and kind != TileArt.Layout.SUPPLY:
			mount.add_child(MODELS[0].instantiate())
		if kind == TileArt.Layout.TUNNEL:
			_add_tunnel_floor(mount)
		elif kind == TileArt.TUNNEL_LR_SLOT:
			_add_tunnel_floor(mount, true)
		elif kind == TileArt.TUNNEL_CROSS_SLOT:
			_add_tunnel_floor(mount)
			_add_tunnel_floor(mount, true, true)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if image.is_empty():
			push_error("Tile framebuffer is empty")
			quit(1)
			return
		image.convert(Image.FORMAT_RGBA8)
		var slot := Vector2i(kind % columns, kind >> 2)
		atlas.blit_rect(image, Rect2i(0, 0, tile, tile), slot * tile)
		mount.free()

	var paths := OS.get_cmdline_user_args()
	if paths.is_empty():
		paths.append(ProjectSettings.globalize_path(OUTPUT))
	for path in paths:
		if atlas.save_png(path) != OK:
			push_error("Could not save tile atlas to " + path)
			quit(1)
			return
	print("AGENT_RESULT: ", JSON.stringify({"ok": true, "tiles": MODELS.size(), "paths": paths}))
	quit()


func _add_tunnel_floor(mount: Node3D, horizontal := false, split := false) -> void:
	if split:
		# The central strip is already covered by the vertical floor.
		_add_tunnel_floor_strip(mount, Vector3(-0.4245, 0, 0), Vector3(0.149, 0.002, 0.70))
		_add_tunnel_floor_strip(mount, Vector3(0.4245, 0, 0), Vector3(0.149, 0.002, 0.70))
		return
	var size := Vector3(0.998, 0.002, 0.70) if horizontal else Vector3(0.70, 0.002, 0.998)
	_add_tunnel_floor_strip(mount, Vector3.ZERO, size)


func _add_tunnel_floor_strip(mount: Node3D, at: Vector3, size: Vector3) -> void:
	# Capture the occluded tunnel floor as a dark recess in the board sprite.
	var inset := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = size
	inset.mesh = plate
	inset.position = at
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("#1c2734")
	surface.roughness = 1.0
	inset.material_override = surface
	mount.add_child(inset)

