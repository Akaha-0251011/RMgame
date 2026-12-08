extends RefCounted
## Shared stage lighting for the tile baker and the module preview.

static func light_stage(stage: Node3D, background: Color, shadows := false) -> void:
	var world := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = background
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#b8cce9")
	settings.ambient_light_energy = 0.63
	world.environment = settings
	stage.add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-54, -32, 0)
	key.light_color = Color("#ffe3bf")
	key.light_energy = 0.78
	key.shadow_enabled = shadows
	key.shadow_bias = 0.28
	key.shadow_normal_bias = 1.2
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 14.0
	stage.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-33, 133, 0)
	fill.light_color = Color("#9ecaff")
	fill.light_energy = 0.57
	stage.add_child(fill)

