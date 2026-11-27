extends SceneTree
## Run with the desktop renderer: --script res://previews/bake_tactical_3d.gd

const Board := preload("res://scripts/core/board.gd")
const Map := preload("res://scripts/ui/arena_texture.gd")
const Painter := preload("res://previews/bake_arena.gd").DeckPainter
const Models := preload("res://previews/tactical_models.gd")
const Sprites := preload("res://scripts/ui/robot_textures.gd")
const ROBOT_PATH := "res://assets/robots/%s-battle-3d.png"
const ROOF_PATH := "res://assets/arena/arena_3d_roof.png"
const SPRITE_FRAME := Sprites.BATTLE_TILE

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The tactical art bake needs the desktop renderer.")
		quit(1)
		return
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#e2e5eb")
	world.environment.ambient_light_energy = 0.52
	view.add_child(world)
	_add_light(view, Vector3(-49, -38, 0), Color("#fff2e5"), 0.89, true)
	_add_light(view, Vector3(-32, 143, 0), Color("#c2cee0"), 0.23, false)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(camera)
	camera.current = true
	var model := Node3D.new()
	view.add_child(model)
	var deck_angle := deg_to_rad(29.0)
	model.scale.z = 1.0 / cos(deck_angle)
	view.size = Vector2i.ONE * Map.SIZE
	_place_camera(camera, Vector3.ZERO, 8.0, deck_angle)
	Models.arena(model)
	var result := await _bake_map(await _frame(view))
	if result != OK:
		_finish(result)
		return
	_clear(model)
	view.size = Vector2i.ONE * SPRITE_FRAME
	_place_camera(camera, Vector3.ZERO, 1.0, deck_angle)
	Models.roof(model)
	var roof := await _frame(view)
	roof.fix_alpha_edges()
	result = _save(roof, ROOF_PATH)
	if result == OK and "--robots" in OS.get_cmdline_user_args():
		result = await _bake_robots(view, model, camera)
	_finish(result)

func _bake_robots(view: SubViewport, model: Node3D, camera: Camera3D) -> Error:
	_place_camera(camera, Vector3(0, 0.48, 0), 2.10, deg_to_rad(43.0))
	model.scale = Vector3.ONE
	for type: String in ["infantry", "sentry", "heavy"]:
		_clear(model)
		Models.robot(model, type)
		var columns := Sprites.MODEL_ATLAS_COLUMNS
		var atlas := Image.create_empty(SPRITE_FRAME * columns, SPRITE_FRAME * 2, false, Image.FORMAT_RGBA8)
		for i in Sprites.MODEL_DIRECTIONS:
			model.rotation.y = i * TAU / Sprites.MODEL_DIRECTIONS
			var frame := await _frame(view)
			if not frame.get_used_rect().has_area():
				return ERR_INVALID_DATA
			frame.fix_alpha_edges()
			atlas.blit_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), Vector2i(i % columns, i / columns) * SPRITE_FRAME)
		var result := _save(atlas, ROBOT_PATH % type)
		if result != OK:
			return result
	return OK

func _bake_map(image: Image) -> Error:
	var view := SubViewport.new()
	view.size = Vector2i.ONE * Map.SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var painter := Painter.new()
	painter.source = ImageTexture.create_from_image(image)
	painter.model_deck = true
	view.add_child(painter)
	var atlas_height := 0
	for zone: String in Board.CAPTURE_ZONES:
		atlas_height += Map.zone_rect(zone).size.y
	var atlas := Image.create_empty(Map.PATCH_WIDTH * 2, atlas_height, false, Image.FORMAT_RGBA8)
	for owner: String in ["none", "ally", "enemy"]:
		painter.capture_state = owner
		painter.queue_redraw()
		var frame := await _frame(view)
		if owner == "none":
			var result := _save(frame, Map.MODEL_BASE_PATH)
			if result != OK:
				return result
		else:
			for name: String in Board.CAPTURE_ZONES:
				atlas.blit_rect(frame, Map.zone_rect(name), Map.patch_rect(name, owner).position)
	view.queue_free()
	return _save(atlas, Map.MODEL_PATCH_PATH)

func _place_camera(camera: Camera3D, target: Vector3, size: float, tilt: float) -> void:
	camera.size = size
	camera.position = target + Vector3(0, cos(tilt), sin(tilt)) * 12.0
	camera.look_at(target)

func _add_light(view: SubViewport, angles: Vector3, tint: Color, energy: float, shadows: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 27.0
	view.add_child(light)

func _clear(model: Node3D) -> void:
	for part in model.get_children():
		model.remove_child(part)
		part.queue_free()

func _frame(view: SubViewport) -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image

func _save(image: Image, path: String) -> Error:
	return image.save_png(ProjectSettings.globalize_path(path))

func _finish(result: Error) -> void:
	print("TACTICAL_3D_BAKE ", "OK" if result == OK else error_string(result))
	quit(0 if result == OK else 1)
