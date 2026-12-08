extends TextureRect

const Camera = preload("res://scripts/roguelike/battle_camera.gd")
const Layout = Camera.Layout
const MODELS := {
	Layout.GRATE: preload("res://assets/models/roguelike/F01_floor_grate.glb"),
	Layout.WALL: preload("res://assets/models/roguelike/W01_wall.glb"),
	Layout.SUPPLY: preload("res://assets/models/roguelike/S01_supply.glb"),
	Layout.BOUNDARY: preload("res://assets/models/roguelike/B01_boundary_board.glb"),
	Layout.TUNNEL_CROSS: preload("res://assets/models/roguelike/T01_tunnel_cross.glb"),
}
const VARIANTS := {
	Layout.DECK: [
		preload("res://assets/models/roguelike/F01_floor_base.glb"),
		preload("res://assets/models/roguelike/F01_floor_base.glb"),
		preload("res://assets/models/roguelike/F01_floor_quad.glb"),
	],
	Layout.HIGH: [
		preload("res://assets/models/roguelike/H01_highland.glb"),
		preload("res://assets/models/roguelike/H01_highland_b.glb"),
		preload("res://assets/models/roguelike/H01_highland_c.glb"),
	],
	Layout.HIGH_TALL: [
		preload("res://assets/models/roguelike/H02_highland_tall.glb"),
		preload("res://assets/models/roguelike/H02_highland_tall_b.glb"),
		preload("res://assets/models/roguelike/H02_highland_tall_c.glb"),
	],
	Layout.RAMP: [
		preload("res://assets/models/roguelike/R01_ramp.glb"),
		preload("res://assets/models/roguelike/R01_ramp_b.glb"),
		preload("res://assets/models/roguelike/R01_ramp_c.glb"),
	],
	Layout.TUNNEL: [
		preload("res://assets/models/roguelike/T01_tunnel_ud.glb"),
		preload("res://assets/models/roguelike/T01_tunnel_ud_b.glb"),
		preload("res://assets/models/roguelike/T01_tunnel_ud_c.glb"),
	],
	Layout.TUNNEL_LR: [
		preload("res://assets/models/roguelike/T01_tunnel_lr.glb"),
		preload("res://assets/models/roguelike/T01_tunnel_lr_b.glb"),
		preload("res://assets/models/roguelike/T01_tunnel_lr_c.glb"),
	],
}
const GUARD_WALLS := [
	preload("res://assets/models/roguelike/B01_boundary.glb"),
	preload("res://assets/models/roguelike/B01_boundary_b.glb"),
	preload("res://assets/models/roguelike/B01_boundary_c.glb"),
]
const GUARD_CORNER := preload("res://assets/models/roguelike/B01_boundary_corner.glb")
const PROP_MODELS := {
	"L01_strip_light": preload("res://assets/models/roguelike/L01_strip_light.glb"),
	"D02_wall_fan": preload("res://assets/models/roguelike/D02_wall_fan.glb"),
	"P01_dual_fan": preload("res://assets/models/roguelike/P01_dual_fan.glb"),
	"P02_coolant_pipe": preload("res://assets/models/roguelike/P02_coolant_pipe.glb"),
	"P03_cable_tray": preload("res://assets/models/roguelike/P03_cable_tray.glb"),
	"P04_wall_switch": preload("res://assets/models/roguelike/P04_wall_switch.glb"),
	"P05_status_light": preload("res://assets/models/roguelike/P05_status_light.glb"),
	"P06_coolant_tank": preload("res://assets/models/roguelike/P06_coolant_tank.glb"),
	"P07_junction_box": preload("res://assets/models/roguelike/P07_junction_box.glb"),
	"P08_data_terminal": preload("res://assets/models/roguelike/P08_data_terminal.glb"),
}
const APRON_SCALE := 0.78
const APRON_TOP := 0.305 * APRON_SCALE
const GUARD_HEIGHT := 1.28
const GUARD_DEPTH := 0.18
const MECHS := {
	"infantry-tunnel": preload("res://assets/robots/infantry-tunnel-battle.png"),
	"infantry-dogleg": preload("res://assets/robots/infantry-dogleg-battle.png"),
	"infantry": preload("res://assets/robots/infantry-battle.png"),
	"sentry": preload("res://assets/robots/sentry-battle.png"),
	"heavy": preload("res://assets/robots/heavy-battle.png"),
}
const BLUE := Color("#57cfff")
const RED := Color("#ff5c54")
const GOLD := Color("#ffc467")

var view: SubViewport
var lens: Camera3D
var world := Node3D.new()
var terrain := Node3D.new()
var props_root := Node3D.new()
var props: Dictionary = {}
var mechs := Node3D.new()
var spot := SpotLight3D.new()
var tiles := {}
var figures := {}
var frame_cache := {}
var material_cache := {}
var lamps: Array[OmniLight3D] = []
var marker_shader := Shader.new()
var sky_material := ShaderMaterial.new()
var board_material := StandardMaterial3D.new()
var near_fog_material := StandardMaterial3D.new()
var far_fog_material := StandardMaterial3D.new()
var rim_material := StandardMaterial3D.new()
var _run
var _layout: Dictionary


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	size = Camera.CLIP.size
	view = SubViewport.new()
	view.size = Vector2i(Camera.CLIP.size)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.positional_shadow_atlas_size = 2048
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	texture = view.get_texture()
	# Match the surrounding HUD after the 3D viewport has applied tone mapping.
	var edge_shader := Shader.new()
	edge_shader.code = """
		shader_type canvas_item;
		uniform vec4 gutter : source_color;
		void fragment() {
			vec2 edge_pixels = min(UV, vec2(1.0) - UV) / TEXTURE_PIXEL_SIZE;
			float inside = smoothstep(0.0, 34.0, min(edge_pixels.x, edge_pixels.y));
			COLOR = mix(gutter, texture(TEXTURE, UV), inside);
		}
	"""
	var edge_material := ShaderMaterial.new()
	edge_material.shader = edge_shader
	edge_material.set_shader_parameter("gutter", Color("#0a101a"))
	material = edge_material
	view.add_child(world)
	world.add_child(terrain)
	props_root.name = "SceneProps"
	world.add_child(props_root)
	world.add_child(mechs)
	lens = Camera3D.new()
	lens.fov = 27.0
	lens.near = 0.15
	lens.far = 90.0
	world.add_child(lens)
	lens.current = true
	board_material.albedo_color = Color("#263849")
	for material in [near_fog_material, far_fog_material]:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	near_fog_material.albedo_color = Color(0.055, 0.095, 0.155, 0.62)
	far_fog_material.albedo_color = Color(0.04, 0.07, 0.12, 0.25)
	rim_material.albedo_color = Color("#2a4a5e")
	rim_material.emission_enabled = true
	rim_material.emission = Color("#1b5268")
	rim_material.emission_energy_multiplier = 0.28
	_build_lighting()
	marker_shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_disabled, shadows_disabled;
		uniform vec4 team : source_color;
		void fragment() {
			vec2 p = UV * 2.0 - 1.0;
			float r = length(p);
			float contact = (1.0 - smoothstep(0.1, 0.95, length(p * vec2(1.0, 1.45)))) * 0.85;
			float ring = 1.0 - smoothstep(0.022, 0.058, abs(r - 0.76));
			ALBEDO = mix(vec3(0.012, 0.019, 0.027), team.rgb, ring);
			EMISSION = team.rgb * ring * 0.65;
			ALPHA = max(contact, ring);
		}
	"""


func _build_lighting() -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_SKY
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#344b6a")
	settings.ambient_light_energy = 0.15
	settings.ambient_light_sky_contribution = 0.0
	settings.tonemap_mode = Environment.TONE_MAPPER_ACES
	settings.tonemap_white = 1.45
	settings.tonemap_exposure = 1.01
	settings.glow_enabled = true
	settings.glow_intensity = 0.34
	settings.glow_hdr_threshold = 0.85
	var sky_shader := Shader.new()
	sky_shader.code = """
		shader_type sky;
		uniform vec3 sight;
		void sky() {
			float radial = smoothstep(0.78, 1.0, dot(EYEDIR, sight));
			COLOR = mix(vec3(0.004, 0.008, 0.017), vec3(0.055, 0.092, 0.160), radial * radial);
		}
	"""
	sky_material.shader = sky_shader
	settings.sky = Sky.new()
	settings.sky.sky_material = sky_material
	environment.environment = settings
	world.add_child(environment)
	var key := DirectionalLight3D.new()
	key.light_color = Color("#ffe0be")
	key.light_energy = 1.83
	key.shadow_enabled = true
	key.shadow_bias = 0.045
	key.shadow_normal_bias = 0.28
	key.shadow_reverse_cull_face = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 44.0
	world.add_child(key)
	key.rotation_degrees = Vector3(-53, -49, 0)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("#87caff")
	rim.light_energy = 0.33
	world.add_child(rim)
	rim.rotation_degrees = Vector3(-34, 133, 0)
	spot.light_color = Color("#d4e6ff")
	spot.light_energy = 1.4
	spot.spot_range = 12.0
	spot.spot_angle = 45.0
	spot.spot_angle_attenuation = 1.15
	world.add_child(spot)
	for index in 6:
		var lamp := OmniLight3D.new()
		lamp.hide()
		world.add_child(lamp)
		lamps.append(lamp)


func sync(run, camera) -> void:
	if _run != run or not is_same(_layout, run.layout):
		for node in terrain.get_children():
			node.free()
		tiles.clear()
		for node in props_root.get_children():
			node.free()
		props.clear()
		_run = run
		_layout = run.layout
	camera.camera_3d = lens
	camera.follow(run)
	var dims: Vector2i = run.map_size()
	var near_lights: Array[Dictionary] = []
	for y in range(-1, dims.y + 1):
		for x in range(-1, dims.x + 1):
			var cell := Vector2i(x, y)
			if not run.has_map_cell(cell):
				if run.has_boundary_cell(cell) and _touches_explored(run, cell):
					_sync_tile(cell, Layout.BOUNDARY, 2 if _touches_visible(run, cell) else 1, true)
				if tiles.has(cell) and _layout.has("boundary_styles"):
					_sync_guards(run, cell, tiles[cell].node)
				continue
			var visible: bool = run.is_visible(cell)
			var state := 2 if visible else (1 if run.is_explored(cell) else 0)
			var kind: int = run.tile_at(cell)
			if kind == Layout.SUPPLY and run.state.event_used:
				kind = Layout.DECK
			if state == 0:
				kind = Layout.DECK
				var distance := _explored_distance(run, cell)
				state = -distance if distance < 3 else 0
			_sync_tile(cell, kind, state, state > 0 and _exposed_edge(run, cell))
			if visible and (Layout.is_tunnel(kind) or kind == Layout.SUPPLY):
				var offset := Vector3(0.39, 0.27, 0) if kind == Layout.TUNNEL_LR else Vector3(0, 0.27, 0.39)
				_add_light(near_lights, cell, offset, Color("#ffae55") if kind != Layout.SUPPLY else Color("#7dff9d"), 1.1, 1.65)

	_sync_props(run)
	for figure: Node3D in figures.values():
		figure.hide()
	for i in run.team.size():
		var ally: Dictionary = run.ally_state(i)
		if ally.hp <= 0:
			continue
		var art: String = ["infantry-tunnel", "infantry-dogleg", "infantry"][run.config.get("terrain", 0)] if i == 0 else "sentry"
		_mech("ally%d" % i, ally.cell, art, 1, BLUE, camera)
		if i == run.active_unit:
			_add_light(near_lights, ally.cell, Vector3(0, camera.height_at(ally.cell) + 0.7, 0), BLUE, 0.65, 2.8)
	for i in run.state.enemies.size():
		if not run.enemy_visible(i):
			continue
		var enemy: Dictionary = run.state.enemies[i]
		_mech("enemy%d" % i, enemy.cell, enemy.art, 3, GOLD if i == 2 else RED, camera)
		_add_light(near_lights, enemy.cell, Vector3(0, 0.66, 0), RED, 0.6, 2.6)
	var active := Vector3(run.state.cell.x, 0, run.state.cell.y)
	near_lights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return active.distance_squared_to(a.at) < active.distance_squared_to(b.at))
	for i in lamps.size():
		var lamp := lamps[i]
		lamp.visible = i < near_lights.size()
		if lamp.visible:
			var entry: Dictionary = near_lights[i]
			lamp.position = entry.at
			lamp.light_color = entry.color
			lamp.light_energy = entry.energy
			lamp.omni_range = entry.reach
	spot.position = active + Vector3(-2.0, 6.0, 2.4)
	spot.look_at(active)
	refresh_view()


func refresh_view() -> void:
	sky_material.set_shader_parameter("sight", -lens.global_basis.z)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _touches_explored(run, cell: Vector2i) -> bool:
	for direction: Vector2i in Layout.DIRECTIONS:
		if run.has_map_cell(cell + direction) and run.is_explored(cell + direction):
			return true
	for sources: Array in _corner_sources(run, cell).values():
		if _source_state(run, sources) > 0:
			return true
	return false


func _touches_visible(run, cell: Vector2i) -> bool:
	for direction: Vector2i in Layout.DIRECTIONS:
		var neighbor := cell + direction
		if run.has_map_cell(neighbor) and run.is_visible(neighbor):
			return true
	for sources: Array in _corner_sources(run, cell).values():
		if _source_state(run, sources) == 2:
			return true
	return false


func _explored_distance(run, cell: Vector2i) -> int:
	for distance in range(1, 3):
		for dy in range(-distance, distance + 1):
			for dx in range(-distance, distance + 1):
				if maxi(absi(dx), absi(dy)) != distance:
					continue
				var neighbor := cell + Vector2i(dx, dy)
				if run.has_map_cell(neighbor) and run.is_explored(neighbor):
					return distance
	return 3


func _exposed_edge(run, cell: Vector2i) -> bool:
	for direction: Vector2i in Layout.DIRECTIONS:
		var neighbor := cell + direction
		if not run.has_map_cell(neighbor) or not run.is_explored(neighbor):
			return true
	return false


func _sync_tile(cell: Vector2i, kind: int, state: int, edge: bool) -> void:
	var signature := Vector3i(kind, state, int(edge))
	if state == 0:
		if tiles.has(cell):
			tiles[cell].node.free()
			tiles.erase(cell)
		return
	if tiles.has(cell):
		var previous: Vector3i = tiles[cell].signature
		if previous == signature:
			return
		if previous.x == kind and previous.z == signature.z and previous.y > 0 and state > 0:
			for child in tiles[cell].node.get_children():
				if child.has_meta("terrain_kind"):
					_style_module(child, child.get_meta("terrain_kind"), state, child.get_meta("casts"))
			tiles[cell].signature = signature
			return
		tiles[cell].node.free()
	var tile := Node3D.new()
	tile.position = Vector3(cell.x, 0, cell.y)
	terrain.add_child(tile)
	tiles[cell] = {"node": tile, "signature": signature}
	if state < 0:
		var fog := near_fog_material if state == -1 else far_fog_material
		_box(tile, Vector3(0, -0.10, 0), Vector3(1.004, 0.16, 1.004), fog, false)
		return
	_box(tile, Vector3(0, -0.43, 0), Vector3(1, 0.70, 1), board_material, true)
	if edge:
		_box(tile, Vector3(0, -0.20, 0), Vector3(1.035, 0.12, 1.035), board_material, true)
		_box(tile, Vector3(0, -0.50, 0), Vector3(1.012, 0.036, 1.012), rim_material, false)
		_box(tile, Vector3(0, -0.53, 0), Vector3(1.037, 0.32, 0.10), board_material, true)
		_box(tile, Vector3(0, -0.53, 0), Vector3(0.10, 0.32, 1.037), board_material, true)
	var directional_boundary := kind == Layout.BOUNDARY and _layout.has("boundary_styles")
	var tall := kind in [Layout.HIGH, Layout.HIGH_TALL, Layout.RAMP, Layout.WALL, Layout.BOUNDARY] or Layout.is_tunnel(kind)
	if tall:
		if not directional_boundary and kind != Layout.RAMP:
			_module(tile, VARIANTS[Layout.DECK][0], Layout.DECK, 1, state, false)
	var height := 1.0
	if kind in [Layout.HIGH, Layout.HIGH_TALL, Layout.RAMP]:
		height = 1.6
	elif Layout.is_tunnel(kind):
		height = 1.45
	elif kind == Layout.WALL:
		height = 1.7
	elif kind == Layout.BOUNDARY:
		height = APRON_SCALE if directional_boundary else 1.3
	var scene: PackedScene = MODELS.get(kind)
	if VARIANTS.has(kind):
		var variant: int = _layout.get("variants", {}).get(cell, 0)
		if kind == Layout.DECK and not _layout.has("variants"):
			variant = 2 if posmod(cell.x * 13 + cell.y * 23 + cell.x * cell.y * 7, 11) in [1, 4, 6] else 0
		scene = VARIANTS[kind][variant]
	var module := _module(tile, scene, kind, height, state, tall or kind == Layout.SUPPLY)
	if kind == Layout.RAMP:
		module.rotation.y = _dir_yaw_neg_z(_layout.get("orientations", {}).get(cell, Vector2i.UP))
	elif directional_boundary:
		# The top of the apron sits at the guard's foot.
		module.position.y = -APRON_TOP
		module.scale.x = 1.0 / 1.14
		module.scale.z = 1.0 / 1.20


func _module(parent: Node3D, scene: PackedScene, kind: int, height: float, state: int, casts: bool) -> Node3D:
	var module := scene.instantiate() as Node3D
	module.scale.y = height
	module.set_meta("terrain_kind", kind)
	module.set_meta("casts", casts)
	parent.add_child(module)
	_style_module(module, kind, state, casts)
	return module


func _dir_yaw_pos_z(direction: Vector2i) -> float:
	return atan2(float(direction.x), float(direction.y))


func _dir_yaw_neg_z(direction: Vector2i) -> float:
	return _dir_yaw_pos_z(-direction)


func _offset(direction: Vector2i, distance: float, height := 0.0) -> Vector3:
	return Vector3(direction.x * distance, height, direction.y * distance)


func _source_state(run, sources: Array) -> int:
	var state := 0
	for source: Vector2i in sources:
		if run.is_visible(source):
			return 2
		if run.is_explored(source):
			state = 1
	return state


func _corner_sources(run, cell: Vector2i) -> Dictionary:
	var corners := {}
	if not _layout.has("boundary_styles"):
		return corners
	for i in Layout.DIRECTIONS.size():
		var a: Vector2i = Layout.DIRECTIONS[i]
		var b: Vector2i = Layout.DIRECTIONS[(i + 1) % Layout.DIRECTIONS.size()]
		var side_a: bool = run.has_map_cell(cell + a)
		var side_b: bool = run.has_map_cell(cell + b)
		if side_a and side_b:
			corners[a + b] = [cell + a, cell + b]
		elif not side_a and not side_b and run.has_map_cell(cell + a + b):
			corners[a + b] = [cell + a + b]
	return corners


func _sync_guards(run, cell: Vector2i, tile: Node3D) -> void:
	var group := tile.get_node_or_null("Guards") as Node3D
	if group == null:
		group = Node3D.new()
		group.name = "Guards"
		tile.add_child(group)
	var styles: Dictionary = _layout.boundary_styles
	for inward: Vector2i in Layout.DIRECTIONS:
		var edge := Layout.boundary_edge_key(cell, inward)
		if not styles.has(edge):
			continue
		var tangent := Vector2i(inward.y, -inward.x)
		# The corner square replaces the shared volume of the two perpendicular walls.
		var left := GUARD_DEPTH if run.has_map_cell(cell - tangent) else 0.0
		var right := GUARD_DEPTH if run.has_map_cell(cell + tangent) else 0.0
		_sync_fitting(group, "Edge%s" % Layout.DIRECTIONS.find(inward), GUARD_WALLS[styles[edge]],
			_source_state(run, [cell + inward]), _offset(inward, 0.5) + _offset(tangent, (left - right) / 2.0),
			_dir_yaw_pos_z(inward), Vector3(1.0 - left - right, GUARD_HEIGHT, 1.0))
	var corners := _corner_sources(run, cell)
	for corner: Vector2i in corners:
		_sync_fitting(group, "Corner_%d_%d" % [corner.x, corner.y], GUARD_CORNER,
			_source_state(run, corners[corner]), _offset(corner, 0.5 - GUARD_DEPTH / 2.0),
			0.0, Vector3(1.0, GUARD_HEIGHT, 1.0))


func _sync_props(run) -> void:
	if run.fixture:
		return
	var placements: Array = _layout.get("props", [])
	for i in placements.size():
		var prop: Dictionary = placements[i]
		var state := _source_state(run, [prop.source_cell])
		if prop.mount == "boundary_wall" and run.tile_at(prop.source_cell) not in [Layout.DECK, Layout.GRATE, Layout.SUPPLY]:
			# A boss-room gate can become solid after the layout has been generated.
			state = 0
		if not props.has(i) and state == 0:
			continue
		var cell: Vector2i = prop.cell
		var facing: Vector2i = prop.facing
		var at := Vector3(cell.x, 0, cell.y)
		var scale_factor := Vector3.ONE
		match prop.mount:
			"boundary_wall":
				at += _offset(facing, 0.501, 0.26)
				scale_factor = Vector3(1.0, 0.68, 0.68)
			"apron":
				at += _offset(facing, -0.145)
				scale_factor = Vector3.ONE * 0.90
			"interior_wall":
				var face := 0.499
				if run.tile_at(cell) == Layout.WALL:
					face = 0.491 if facing.x != 0 else 0.469
				at += _offset(facing, face, 0.53)
				scale_factor = Vector3.ONE * 0.72
		var node := _sync_fitting(props_root, "Prop%d" % i, PROP_MODELS[prop.id], state,
			at, _dir_yaw_pos_z(facing), scale_factor)
		props[i] = node


func _sync_fitting(parent: Node3D, label: String, scene: PackedScene, state: int, at: Vector3,
		yaw: float, fitting_scale: Vector3) -> Node3D:
	var node := parent.get_node_or_null(NodePath(label)) as Node3D
	if node == null:
		if state == 0:
			return null
		node = _module(parent, scene, Layout.BOUNDARY, fitting_scale.y, state, true)
		node.name = label
		node.position = at
		node.rotation.y = yaw
		node.scale = fitting_scale
		node.set_meta("fog_state", state)
	node.visible = state > 0
	if state > 0 and node.get_meta("fog_state") != state:
		_style_module(node, Layout.BOUNDARY, state, true)
		node.set_meta("fog_state", state)
	return node


func _style_module(module: Node3D, kind: int, state: int, casts: bool) -> void:
	for child in module.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts and state == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for index in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(index) as StandardMaterial3D
			if original == null:
				continue
			var cache_key := Vector2i(original.get_instance_id(), state)
			if not material_cache.has(cache_key):
				var material := original.duplicate() as StandardMaterial3D
				if state == 1:
					material.albedo_color *= Color("#52709a")
					material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					material.emission_enabled = false
				elif not material.emission_enabled and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					material.metallic = 0.42 if original.albedo_color.r < 0.8 or original.albedo_texture else 0.18
					material.roughness = 0.52 if Layout.is_tunnel(kind) else 0.44
				material_cache[cache_key] = material
			mesh.set_surface_override_material(index, material_cache[cache_key])


func _box(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material, casts: bool) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func _add_light(list: Array[Dictionary], cell: Vector2i, offset: Vector3, color: Color, energy: float, reach: float) -> void:
	list.append({"at": Vector3(cell.x, 0, cell.y) + offset, "color": color, "energy": energy, "reach": reach})


func _mech(id: String, cell: Vector2i, art: String, direction: int, color: Color, camera) -> void:
	if not figures.has(id):
		var node := Node3D.new()
		mechs.add_child(node)
		var sprite := Sprite3D.new()
		sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sprite.alpha_scissor_threshold = 0.18
		node.add_child(sprite)
		var ring := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 0.98
		ring.mesh = plane
		ring.position.y = 0.01
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = marker_shader
		ring.material_override = material
		node.add_child(ring)
		figures[id] = node
	var node: Node3D = figures[id]
	node.position = Vector3(cell.x, camera.height_at(cell), cell.y)
	node.show()
	var sprite := node.get_child(0) as Sprite3D
	var frame := _mech_frame(art, direction)
	var height := 0.84 if art == "sentry" else (0.99 if art == "heavy" else 0.91)
	sprite.texture = frame
	sprite.pixel_size = height / frame.get_height()
	sprite.position.y = height * 0.5 + 0.008
	node.get_child(1).material_override.set_shader_parameter("team", color)


func _mech_frame(art: String, direction: int) -> Texture2D:
	var key := "%s:%d" % [art, direction]
	if not frame_cache.has(key):
		var sheet: Texture2D = MECHS.get(art, MECHS["heavy"])
		var pixels := sheet.get_image()
		if pixels.is_compressed():
			pixels.decompress()
		var half := pixels.get_size() / 2
		var frame := pixels.get_region(Rect2i(Vector2i(direction % 2, direction >> 1) * half, half))
		var crop := frame.get_used_rect()
		while crop.size.y > 1:
			var opaque := false
			for x in range(crop.position.x, crop.end.x):
				if frame.get_pixel(x, crop.end.y - 1).a >= 0.18:
					opaque = true
					break
			if opaque:
				break
			crop.size.y -= 1
		frame_cache[key] = ImageTexture.create_from_image(frame.get_region(crop))
	return frame_cache[key]

