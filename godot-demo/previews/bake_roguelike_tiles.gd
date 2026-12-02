extends SceneTree
## Bake modular orthographic 3D renders for the Roguelike board in a windowed Godot run.

const TILE := 128
const COLUMNS := 4
const BASE := Color("#34475d")
const FRAME := Color("#223448")
const METAL := Color("#536d86")
const CYAN := Color("#6ad7e3")
const GOLD := Color("#e7ad51")
const GREEN := Color("#98df95")
const OUTPUT := "res://assets/arena/roguelike_tiles.png"

func _initialize() -> void:
	call_deferred("_bake")

func _block(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color, luminous := false) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	node.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.83
	if luminous:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.3
	node.material_override = material
	node.position = at
	parent.add_child(node)

const MODELS := [
	"template-floor-layer", "template-floor-layer-hole", "template-floor-layer-raised",
	"corridor", "gate-door", "template-floor-detail-a", "template-wall-half",
]
const MODEL_TINTS := [
	Color("#7994ad"), Color("#728da5"), Color("#b69874"), Color("#72adbf"),
	Color("#ac7972"), Color("#80c9a4"), Color("#65778d"),
]
const HEIGHTS := [0.12, 0.14, 0.39, 0.44, 0.54, 0.10, 0.43]

func _tile(parent: Node3D, kind: int) -> bool:
	_block(parent, Vector3(0, -0.09, 0), Vector3(2.12, 0.16, 2.12), FRAME if kind == 6 else BASE)
	var state := GLTFState.new()
	var importer := GLTFDocument.new()
	var file: String = "res://previews/kenney_space/%s.glb" % MODELS[kind]
	if importer.append_from_file(ProjectSettings.globalize_path(file), state) != OK:
		return false
	var source: Node3D = importer.generate_scene(state)
	if source == null:
		return false
	parent.add_child(source)
	var bounds := AABB()
	var found := false
	for child in source.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var local := parent.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = bounds.merge(local) if found else local
		found = true
		for index in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(index) as StandardMaterial3D
			if original == null:
				continue
			var material := original.duplicate() as StandardMaterial3D
			material.albedo_color *= MODEL_TINTS[kind]
			material.roughness = 0.8
			material.metallic = 0.12
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mesh.set_surface_override_material(index, material)
	if not found:
		return false
	var width := 2.03 if kind in [0, 1, 6] else 1.79
	var depth := 1.92 if kind in [0, 1, 3, 6] else 1.66
	if kind in [4, 6]:
		depth = 0.50 if kind == 6 else 0.93
	var ratio := Vector3(width, HEIGHTS[kind], depth) / bounds.size.max(Vector3.ONE * 0.001)
	source.scale = ratio
	var center := bounds.get_center()
	source.position = Vector3(-center.x, -bounds.position.y, -center.z) * ratio
	if kind == 1:
		for line in 7:
			_block(parent, Vector3((line - 3) * 0.19, 0.155, 0), Vector3(0.055, 0.06, 1.42), METAL)
	elif kind == 5:
		_block(parent, Vector3(0, 0.13, 0), Vector3(1.20, 0.11, 1.20), GREEN.darkened(0.52))
		for z: float in [-0.58, 0.58]:
			_block(parent, Vector3(0, 0.197, z), Vector3(1.2, 0.024, 0.06), GREEN, true)
	elif kind == 3:
		for x: float in [-0.79, 0.79]:
			_block(parent, Vector3(x, 0.16, 0), Vector3(0.06, 0.05, 1.40), CYAN, true)
	elif kind == 4:
		for x: float in [-0.62, 0.62]:
			_block(parent, Vector3(x, 0.18, 0.49), Vector3(0.16, 0.12, 0.10), GOLD)
	return true

func _bake() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(TILE, TILE)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var scene := Node3D.new()
	view.add_child(scene)
	var world_environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = FRAME
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#cbdcf4")
	settings.ambient_light_energy = 0.68
	world_environment.environment = settings
	scene.add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -34, 0)
	light.light_energy = 1.11
	light.light_color = Color("#ffe5ce")
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 12.0
	light.shadow_bias = 0.22
	scene.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.04
	scene.add_child(camera)
	camera.position = Vector3(0, 6, 1.35)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var atlas := Image.create_empty(TILE * COLUMNS, TILE * 2, false, Image.FORMAT_RGBA8)
	atlas.fill(FRAME)
	var model := Node3D.new()
	scene.add_child(model)
	for kind in 7:
		for child in model.get_children():
			child.free()
		if not _tile(model, kind):
			push_error("Could not load source tile " + MODELS[kind])
			quit(1)
			return
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if image.is_empty():
			push_error("Tile framebuffer is empty")
			quit(1)
			return
		image.convert(Image.FORMAT_RGBA8)
		atlas.blit_rect(image, Rect2i(0, 0, TILE, TILE), Vector2i((kind % COLUMNS) * TILE, (kind >> 2) * TILE))
	var arguments := OS.get_cmdline_user_args()
	var output := ProjectSettings.globalize_path(OUTPUT) if arguments.is_empty() else arguments[0]
	var status := atlas.save_png(output)
	print("AGENT_RESULT: ", JSON.stringify({"ok": status == OK, "tiles": 7, "output": output}))
	quit(0 if status == OK else 1)


