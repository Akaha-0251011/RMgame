extends Node3D
## Press 1–3 to switch looks, or pass an absolute output directory after -- to render the set.

const SIZE := Vector2i(1600, 900)
const DECK = preload("res://assets/models/roguelike/F01_floor_base.glb")
const QUAD = preload("res://assets/models/roguelike/F01_floor_quad.glb")
const GRATE = preload("res://assets/models/roguelike/F01_floor_grate.glb")
const HIGH = preload("res://assets/models/roguelike/H01_highland.glb")
const TUNNEL = preload("res://assets/models/roguelike/T01_tunnel_ud.glb")
const TUNNEL_LR = preload("res://assets/models/roguelike/T01_tunnel_lr.glb")
const TUNNEL_CROSS = preload("res://assets/models/roguelike/T01_tunnel_cross.glb")
const WALL = preload("res://assets/models/roguelike/W01_wall.glb")
const SUPPLY = preload("res://assets/models/roguelike/S01_supply.glb")
const RIM = preload("res://assets/models/roguelike/B01_boundary.glb")
const RAMP = preload("res://assets/models/roguelike/R01_ramp.glb")
const INFANTRY = preload("res://assets/robots/infantry-tunnel-battle.png")
const SENTRY = preload("res://assets/robots/sentry-battle.png")
const HEAVY = preload("res://assets/robots/heavy-battle.png")
const FONT = preload("res://assets/ui/fonts/NotoSansSC.ttf")
const FILES := ["A_HD2D_立体光影舞台.png", "B_PBR_微缩战术沙盘.png", "C_25D_等距立体浮岛.png"]
const TITLES := ["A   HD-2D 立体光影舞台", "B   PBR 微缩战术沙盘", "C   2.5D 等距立体浮岛"]
const REFERENCES := [
	"暖色侧光 · 纸片机甲 · 三角战略 / 歧路旅人",
	"冷暖聚光 · 重装沙盘 · 钢岚 / XCOM 2",
	"等距硬影 · 桌游棋盘 · Into the Breach / Tactical Breach Wizards",
]
const BLUE := Color("#59d6ff")
const RED := Color("#ff545f")
const GOLD := Color("#ffb65a")

var view: SubViewport
var arena: Node3D
var rig: Node3D
var camera: Camera3D
var atmosphere: Environment
var backdrop: ShaderMaterial
var vignette: ShaderMaterial
var surface_materials: Dictionary = {}
var units := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	view = SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.positional_shadow_atlas_size = 2048
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)

	arena = Node3D.new()
	view.add_child(arena)
	_build_arena()
	_build_environment()
	_apply_look(0)

	if DisplayServer.get_name() == "headless":
		print("LOOKDEV_CHECK units=%d renderer=%s" % [units, RenderingServer.get_current_rendering_method()])
		get_tree().quit(0 if args.is_empty() and units == 4 else 1)
		return

	var display := TextureRect.new()
	display.texture = view.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not args.is_empty():
		await _capture_all(args[0])


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3]:
		_apply_look(event.keycode - KEY_1)


func _build_arena() -> void:
	for z in range(-3, 4):
		for x in range(-4, 5):
			if Vector2i(x, z) == Vector2i(-3, 0):
				continue
			var floor_piece := DECK
			if z == 2 and x in [-1, 0, 1] or x == -4 and z % 2 == 0:
				floor_piece = GRATE
			elif posmod(x * 3 + z, 7) in [1, 4]:
				floor_piece = QUAD
			_module(floor_piece, Vector3(x, 0, z), 1.0, 0.0, false)

	for cell: Vector3 in [Vector3(-2, 0, -1), Vector3(-1, 0, -1), Vector3(-2, 0, -2), Vector3(-1, 0, -2)]:
		_module(HIGH, cell, 1.6)
	for x in [-2, -1]:
		_module(HIGH, Vector3(x, 0.4, -2), 1.6)
	_module(RAMP, Vector3(-1, 0, 0), 1.6)
	_module(TUNNEL, Vector3(1, 0, 0), 1.45)
	_module(TUNNEL_LR, Vector3(-1, 0, 2), 1.45)
	_module(TUNNEL_CROSS, Vector3(3, 0, 2), 1.45)
	_module(WALL, Vector3(3, 0, -2), 1.7)
	_module(WALL, Vector3(2, 0, -2), 1.7)
	_module(WALL, Vector3(0, 0, -3), 1.7, PI / 2.0)
	_module(SUPPLY, Vector3(-3, 0, 0))

	for x in range(-4, 5):
		_module(RIM, Vector3(x, 0, -3.5), 1.3)
	for z in range(-3, 4):
		_module(RIM, Vector3(-4.5, 0, z), 1.3, PI / 2.0)
	for z in [-3, -2, 1, 3]:
		_module(RIM, Vector3(4.5, 0, z), 1.3, -PI / 2.0)
	for x in [-4, 4]:
		_module(RIM, Vector3(x, 0, 3.5), 1.3, PI)

	_build_plinth()
	_unit(INFANTRY, 1, Vector3(-2.8, 0, 1.95), BLUE, 0.91)
	_unit(SENTRY, 1, Vector3(-1, 0.4, -1), BLUE, 0.83)
	_unit(HEAVY, 3, Vector3(3.25, 0, -0.72), RED, 1.00)
	_unit(SENTRY, 3, Vector3(1.15, 0, 1.37), GOLD, 0.80)


func _module(asset: PackedScene, at: Vector3, height := 1.0, angle := 0.0, casts := true) -> void:
	var module := asset.instantiate() as Node3D
	arena.add_child(module)
	module.position = at
	module.scale.y = height
	module.rotation.y = angle
	for child in module.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for slot in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(slot) as StandardMaterial3D
			if original == null or original.emission_enabled or original.albedo_color.r > 0.8:
				continue
			if not surface_materials.has(original):
				surface_materials[original] = original.duplicate()
			mesh.set_surface_override_material(slot, surface_materials[original])


func _build_plinth() -> void:
	var frame := _steel(Color("#26394e"), 0.38, 0.47)
	var edge := _steel(Color("#536b80"), 0.46, 0.41)
	var recess := _steel(Color("#172638"), 0.22, 0.60)
	var lamps := _steel(Color("#357c98"), 0.21, 0.39, Color("#46bbd9"), 0.56)
	var amber := _steel(Color("#9f672d"), 0.25, 0.42, Color("#ffab50"), 0.42)
	_box(Vector3(0, -0.42, 0), Vector3(9.12, 0.63, 7.12), frame)
	_box(Vector3(0, -0.155, 0), Vector3(9.39, 0.15, 7.39), edge)
	_box(Vector3(0, -0.735, 0), Vector3(8.99, 0.12, 6.99), edge)
	_box(Vector3(0, -0.43, 3.58), Vector3(8.93, 0.37, 0.12), recess)
	_box(Vector3(4.58, -0.43, 0), Vector3(0.12, 0.37, 6.94), recess)
	for x in range(-4, 5):
		_box(Vector3(float(x) - 0.42, -0.441, 3.64), Vector3(0.15, 0.49, 0.22), frame)
		_box(Vector3(x, -0.535, 3.654), Vector3(0.68, 0.04, 0.055), amber if x > 1 else lamps)
		for i in 5:
			_box(Vector3(float(x) - 0.25 + i * 0.11, -0.39, 3.65), Vector3(0.028, 0.13, 0.04), edge)
	for z in range(-3, 4):
		_box(Vector3(4.64, -0.441, float(z) - 0.42), Vector3(0.22, 0.49, 0.15), frame)
		_box(Vector3(4.65, -0.49, z), Vector3(0.055, 0.039, 0.67), lamps if z > 0 else amber)
	for x in [-4.53, 4.53]:
		_box(Vector3(x, -0.43, 3.56), Vector3(0.33, 0.62, 0.34), edge)


func _steel(color: Color, metal: float, roughness: float, emit := Color.BLACK, strength := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = roughness
	if strength > 0.0:
		material.emission_enabled = true
		material.emission = emit
		material.emission_energy_multiplier = strength
	return material


func _box(at: Vector3, dimensions: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	arena.add_child(instance)


func _unit(sheet: Texture2D, direction: int, foot: Vector3, ring: Color, height: float) -> void:
	var source := sheet.get_image()
	if source.is_compressed():
		source.decompress()
	var half := source.get_size() / 2
	var frame := source.get_region(Rect2i(Vector2i(direction % 2, direction >> 1) * half, half))
	var crop := frame.get_used_rect()
	if not crop.has_area():
		push_error("Missing pixels in selected mech frame")
		return
	# The cutout threshold can hide faint pixels at the edge of the atlas frame.
	# Trim the lower transparent rows so the visible wheel edge anchors at the foot.
	while crop.size.y > 1:
		var bottom := crop.end.y - 1
		var opaque := false
		for x in range(crop.position.x, crop.end.x):
			if frame.get_pixel(x, bottom).a >= 0.18:
				opaque = true
				break
		if opaque:
			break
		crop.size.y -= 1
	frame = frame.get_region(crop)
	_ground_marker(foot, ring)

	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(frame)
	sprite.pixel_size = height / frame.get_height()
	sprite.position = foot + Vector3.UP * (height * 0.5 + 0.002)
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = 0.18
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	arena.add_child(sprite)
	units += 1


func _ground_marker(foot: Vector3, ring: Color) -> void:
	var shader := Shader.new()
	shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_disabled, shadows_disabled;
		uniform vec4 team : source_color;
		void fragment() {
			vec2 p = (UV - vec2(0.5)) * 2.0;
			float r = length(p);
			float contact = (1.0 - smoothstep(0.16, 0.92, length(p * vec2(1.0, 1.65)))) * 0.84;
			float edge = 1.0 - smoothstep(0.023, 0.052, abs(r - 0.72));
			float halo = exp(-pow((r - 0.72) * 13.0, 2.0)) * 0.33;
			float light = max(edge, halo);
			ALBEDO = mix(vec3(0.012, 0.020, 0.032), team.rgb, clamp(light * 2.5, 0.0, 1.0));
			EMISSION = team.rgb * edge * 0.8;
			ALPHA = max(contact, light);
		}
	"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("team", ring)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.04, 1.04)
	var marker := MeshInstance3D.new()
	marker.mesh = mesh
	marker.material_override = material
	marker.position = foot + Vector3.UP * 0.007
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(marker)


func _build_environment() -> void:
	atmosphere = Environment.new()
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_sky_contribution = 0.0
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_ACES
	var shader := Shader.new()
	shader.code = """
		shader_type sky;
		uniform vec3 sight;
		uniform vec4 core : source_color;
		uniform vec4 rim : source_color;
		void sky() {
			float radial = smoothstep(0.83, 1.0, dot(EYEDIR, sight));
			float overhead = pow(max(EYEDIR.y, 0.0), 8.0);
			COLOR = mix(rim.rgb, core.rgb, radial * radial) + vec3(0.20, 0.23, 0.30) * overhead;
		}
	"""
	backdrop = ShaderMaterial.new()
	backdrop.shader = shader
	var sky := Sky.new()
	sky.sky_material = backdrop
	atmosphere.sky = sky
	var environment := WorldEnvironment.new()
	environment.environment = atmosphere
	view.add_child(environment)
	camera = Camera3D.new()
	camera.near = 0.15
	camera.far = 55.0
	view.add_child(camera)
	camera.current = true
	var overlay := CanvasLayer.new()
	view.add_child(overlay)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.size = Vector2(SIZE)
	overlay.add_child(shade)
	var gradient := Shader.new()
	gradient.code = """
		shader_type canvas_item;
		uniform float strength;
		void fragment() {
			vec2 offset = (UV - vec2(0.5, 0.46)) * vec2(1.3, 1.0);
			float edge = smoothstep(0.14, 0.77, length(offset));
			COLOR = vec4(0.02, 0.032, 0.054, edge * strength);
		}
	"""
	vignette = ShaderMaterial.new()
	vignette.shader = gradient
	shade.material = vignette


func _apply_look(index: int) -> void:
	if is_instance_valid(rig):
		rig.free()
	rig = Node3D.new()
	view.add_child(rig)
	var orthographic := index == 2
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = [27.0, 33.0, 16.0][index]
	camera.size = 8.9
	var yaw := deg_to_rad([24.0, 38.0, 45.0][index])
	var pitch := deg_to_rad([40.0, 33.0, 35.264][index])
	var target := Vector3(0.0, -0.60 if index < 2 else -0.37, 0.0)
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = target + direction * [19.8, 16.85, 16.0][index]
	camera.look_at(target)

	backdrop.set_shader_parameter("sight", -direction)
	backdrop.set_shader_parameter("core", [Color("#36485e"), Color("#2d364e"), Color("#596c80")][index])
	backdrop.set_shader_parameter("rim", [Color("#131e2e"), Color("#111421"), Color("#25354b")][index])
	vignette.set_shader_parameter("strength", [0.16, 0.19, 0.54][index])
	atmosphere.ambient_light_color = [Color("#5b7ca8"), Color("#314968"), Color("#a2bdd6")][index]
	atmosphere.ambient_light_energy = [0.22, 0.12, 0.24][index]
	atmosphere.tonemap_white = [1.45, 1.52, 1.40][index]
	atmosphere.tonemap_exposure = [0.91, 0.98, 1.00][index]
	atmosphere.glow_enabled = not orthographic
	atmosphere.glow_intensity = 0.25 if index == 0 else 0.38
	atmosphere.glow_hdr_threshold = 0.85
	atmosphere.fog_enabled = index == 0
	atmosphere.fog_light_color = Color("#35445a")
	atmosphere.fog_density = 0.007
	atmosphere.fog_sky_affect = 0.0

	for material: StandardMaterial3D in surface_materials.values():
		material.metallic = [0.39, 0.49, 0.23][index]
		material.roughness = [0.47, 0.39, 0.58][index]

	var key_direction: Vector3 = [Vector3(-6, 6, 3.0), Vector3(5, 3.3, -4), Vector3(-5, 8, 2)][index]
	_sun(key_direction, [Color("#ffd1a0"), Color("#bcd7ff"), Color("#fff1de")][index],
		[1.85, 2.1, 1.9][index], true)
	var fill_direction: Vector3 = [Vector3(5, 2, -6), Vector3(-5, 3, 7), Vector3(6, 4, 1)][index]
	_sun(fill_direction, Color("#87c6ff"), [0.35, 0.31, 0.22][index], false)
	if index == 0:
		_omni(Vector3(1, 0.30, 0.44), Color("#ffad55"), 1.45, 1.65)
		_omni(Vector3(-3, 0.48, 0.12), Color("#7dff9d"), 0.7, 1.15)
		_omni(Vector3(-1.45, 0.51, -0.58), Color("#75ff86"), 0.42, 1.35)
	elif index == 1:
		var spot := SpotLight3D.new()
		spot.light_color = Color("#ffe5d3")
		spot.light_energy = 2.45
		spot.spot_range = 11.0
		spot.spot_angle = 42
		spot.spot_angle_attenuation = 0.85
		spot.shadow_enabled = true
		spot.shadow_bias = 0.045
		spot.shadow_normal_bias = 0.28
		spot.shadow_reverse_cull_face = true
		rig.add_child(spot)
		spot.position = Vector3(-2.6, 6.3, 3.4)
		spot.look_at(Vector3(0.1, 0.0, 0.0))
		_omni(Vector3(3.2, 0.85, -1.4), Color("#ff6356"), 1.6, 3.3)
		_omni(Vector3(-2.8, 0.85, 1.0), Color("#57cfff"), 0.9, 3.45)
		_omni(Vector3(1, 0.29, 0.45), Color("#ffb15c"), 0.8, 1.55)


func _sun(from: Vector3, color: Color, energy: float, shadows: bool) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.shadow_bias = 0.05
	light.shadow_normal_bias = 0.35
	light.shadow_reverse_cull_face = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 23
	rig.add_child(light)
	light.position = from
	light.look_at(Vector3.ZERO)


func _omni(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.position = at
	rig.add_child(lamp)


func _capture_all(directory: String) -> void:
	var status := DirAccess.make_dir_recursive_absolute(directory)
	if status != OK:
		push_error("Cannot create lookdev output: " + directory)
		get_tree().quit(1)
		return
	var shots: Array[ImageTexture] = []
	for i in FILES.size():
		_apply_look(i)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		if frame.get_size() != SIZE or frame.save_png(directory.path_join(FILES[i])) != OK:
			push_error("Lookdev capture failed: " + FILES[i])
			get_tree().quit(1)
			return
		shots.append(ImageTexture.create_from_image(frame))

	var sheet := SubViewport.new()
	sheet.size = Vector2i(1240, 2370)
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sheet)
	var layout := Node2D.new()
	sheet.add_child(layout)
	layout.draw.connect(func(): _draw_sheet(layout, sheet.size, shots))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	status = sheet.get_texture().get_image().save_png(directory.path_join("00_三方案横向对照.png"))
	print("LOOKDEV_CAPTURE status=%d images=%d units=%d renderer=%s" %
		[status, shots.size() + 1 if status == OK else shots.size(), units, RenderingServer.get_current_rendering_method()])
	get_tree().quit(0 if status == OK else 1)


func _draw_sheet(canvas: Node2D, dimensions: Vector2i, shots: Array[ImageTexture]) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(dimensions)), Color("#101925"))
	canvas.draw_string(FONT, Vector2(40, 70), "Roguelike  /  立体光影与视角", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("#eff5fb"))
	canvas.draw_string(FONT, Vector2(41, 112), "同一张 9 × 7 战区 · 四台实战机甲 · 三种视角", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("#9bb1c7"))
	var accents := [Color("#f5bd79"), Color("#82d7f9"), Color("#a7dfbe")]
	for i in shots.size():
		var at := Vector2(40, 151 + 735 * i)
		var extent := Vector2(1160, 652.5)
		canvas.draw_rect(Rect2(at, Vector2(extent.x, 3)), accents[i])
		canvas.draw_string(FONT, at + Vector2(0, 34), TITLES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#eff5fb"))
		canvas.draw_string(FONT, at + Vector2(0, 63), REFERENCES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#a5bacf"))
		canvas.draw_texture_rect(shots[i], Rect2(at + Vector2(0, 78), extent), false)

