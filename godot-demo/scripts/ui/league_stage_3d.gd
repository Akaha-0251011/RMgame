extends Node
## The League board uses the same terrain modules and light palette as the Roguelike stage.

const Board := preload("res://scripts/core/board.gd")
const Camera := preload("res://scripts/ui/league_camera.gd")
const Robot := preload("res://scripts/ui/robot_presentation.gd")
const Textures := preload("res://scripts/ui/robot_textures.gd")
const ZoneDecals := preload("res://scripts/ui/league_zone_decals.gd")
const FLOOR := preload("res://assets/models/roguelike/F01_floor_base.glb")
const MECHS := {
	"infantry": preload("res://assets/robots/infantry-battle.png"),
	"infantry-tunnel": preload("res://assets/robots/infantry-tunnel-battle.png"),
	"infantry-dogleg": preload("res://assets/robots/infantry-dogleg-battle.png"),
	"sentry": preload("res://assets/robots/sentry-battle.png"),
	"sentry-tunnel": preload("res://assets/robots/sentry-tunnel-battle.png"),
	"heavy": preload("res://assets/robots/heavy-battle.png"),
}
const ALLY_BAY := Rect2i(0, 0, 2, 2)
const ENEMY_BAY := Rect2i(6, 6, 2, 2)
const CENTRAL_ZONE := Rect2i(3, 3, 2, 2)
const HIGH := preload("res://assets/models/roguelike/H01_highland.glb")
const TUNNEL := preload("res://assets/models/roguelike/T01_tunnel_lr.glb")
const APRON := preload("res://assets/models/roguelike/B01_boundary_board.glb")
const WALL := preload("res://assets/models/roguelike/B01_boundary.glb")
const CORNER := preload("res://assets/models/roguelike/B01_boundary_corner.glb")
const BLUE := Color("#57cfff")
const RED := Color("#ff5c54")
const AMBER := Color("#ffc467")
const OWNERS := {"ally": ZoneDecals.ALLY, "enemy": ZoneDecals.ENEMY}

var view: SubViewport
var lens: Camera3D
var anchors := {}
var ready_to_capture := false

var _world := Node3D.new()
var _deck := Node3D.new()
var _mechs := Node3D.new()
var _spot := SpotLight3D.new()
var _sky := ShaderMaterial.new()
var _decals := ZoneDecals.new()
var _markings := Node3D.new()
var _frames := {}
var _decal_materials := {}
var _ring_shader := Shader.new()
var _lamps: Array[OmniLight3D] = []
var _lights: Array[Dictionary] = []
var _tiles := {}
var _figures := {}
var _materials := {}
var _area := Rect2i()
var _terrain_key: Array = []
var _synced := false
var _awaiting_frame := false


func _ready() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.positional_shadow_atlas_size = 2048
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	view.add_child(_world)
	_world.add_child(_deck)
	_world.add_child(_markings)
	_world.add_child(_mechs)
	lens = Camera3D.new()
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	lens.fov = Camera.FOV
	lens.near = Camera.NEAR
	lens.far = 90.0
	_world.add_child(lens)
	lens.current = true
	_build_lighting()
	_build_surface_shaders()


func _build_lighting() -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_SKY
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#6c8db7")
	settings.ambient_light_energy = 0.32
	settings.ambient_light_sky_contribution = 0.0
	settings.tonemap_mode = Environment.TONE_MAPPER_ACES
	settings.tonemap_white = 1.45
	settings.tonemap_exposure = 1.01
	settings.glow_enabled = true
	settings.glow_intensity = 0.34
	settings.glow_hdr_threshold = 0.85
	var shader := Shader.new()
	shader.code = """
		shader_type sky;
		uniform vec3 sight;
		void sky() {
			float radial = smoothstep(0.78, 1.0, dot(EYEDIR, sight));
			COLOR = mix(vec3(0.004, 0.008, 0.017), vec3(0.037, 0.061, 0.114), radial * radial);
		}
	"""
	_sky.shader = shader
	settings.sky = Sky.new()
	settings.sky.sky_material = _sky
	environment.environment = settings
	_world.add_child(environment)
	var key := DirectionalLight3D.new()
	key.light_color = Color("#ffe0be")
	key.light_energy = 1.36
	key.rotation_degrees = Vector3(-53, 131, 0)
	key.shadow_enabled = true
	key.shadow_bias = 0.045
	key.shadow_normal_bias = 0.28
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 36.0
	_world.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("#87caff")
	rim.light_energy = 0.48
	rim.rotation_degrees = Vector3(-34, -47, 0)
	_world.add_child(rim)
	_spot.light_color = Color("#d4e6ff")
	_spot.light_energy = 0.68
	_spot.spot_range = 8.0
	_spot.spot_angle = 29.0
	_spot.hide()
	_world.add_child(_spot)
	for i in 14:
		var lamp := OmniLight3D.new()
		lamp.hide()
		_world.add_child(lamp)
		_lamps.append(lamp)


func _build_surface_shaders() -> void:
	_ring_shader.code = """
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


func sync(s: Dictionary, camera: Camera) -> void:
	var area: Rect2i = s["board_area"]
	var prep: bool = s["prep_route_edit"]
	var size := Vector2i(camera.clip_rect(prep).size)
	var transform := camera.camera_transform(area, prep)
	var resized := view.size != size
	var dirty := not _synced or resized or lens.transform != transform
	if resized:
		view.size = size
		ready_to_capture = false
	if dirty:
		lens.transform = transform
		_sky.set_shader_parameter("sight", -transform.basis.z)
	if _sync_terrain(s, area, prep):
		dirty = true
	if _sync_mechs(s, camera, prep):
		dirty = true
	_synced = true
	if dirty:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not ready_to_capture and not _awaiting_frame:
		_awaiting_frame = true
		RenderingServer.frame_post_draw.connect(_on_frame_drawn, CONNECT_ONE_SHOT)


func _on_frame_drawn() -> void:
	_awaiting_frame = false
	ready_to_capture = true


func _sync_terrain(s: Dictionary, area: Rect2i, prep: bool) -> bool:
	var visible: Dictionary = s["visible"] if s["fog"] and not prep else {}
	var fog: bool = s["fog"] and not prep
	var owners := {}
	for zone in s["capture_zones"]:
		owners[zone] = s["capture_zones"][zone]["owner"]
	var key := [area, fog, visible, owners]
	if key == _terrain_key:
		return false
	_terrain_key = key
	if area != _area:
		for child in _deck.get_children():
			child.free()
		_tiles.clear()
		_area = area
		_build_perimeter(area)
	_lights.clear()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var state := 2 if not fog or visible.has(cell) else 1
			var zone := Board.capture_zone(cell)
			var owner: String = owners.get(zone, "none")
			var signature := state
			if not _tiles.has(cell) or _tiles[cell].signature != signature:
				if _tiles.has(cell):
					_tiles[cell].node.free()
				_tiles[cell] = {"node": _build_tile(cell, state), "signature": signature}
			if state == 2:
				_tile_lights(cell, owner)
	_sync_decals(area, owners, fog, visible)
	for i in _lamps.size():
		var lamp := _lamps[i]
		lamp.visible = i < _lights.size()
		if lamp.visible:
			var entry: Dictionary = _lights[i]
			lamp.position = entry.at
			lamp.light_color = entry.color
			lamp.light_energy = entry.energy
			lamp.omni_range = entry.reach
	return true


func _build_tile(cell: Vector2i, state: int) -> Node3D:
	var tile := Node3D.new()
	tile.position = Vector3(cell.x, 0, cell.y)
	_deck.add_child(tile)
	var kind := Board.terrain(cell)
	_module(tile, FLOOR, state)
	if kind == "highland":
		_module(tile, HIGH, state, Vector3.ZERO, 0.0, Vector3(1, Camera.HIGHLAND_HEIGHT / 0.25, 1))
	elif kind == "tunnel":
		_module(tile, TUNNEL, state)
	return tile


func _build_perimeter(area: Rect2i) -> void:
	var left := area.position.x - 0.5
	var right := area.end.x - 0.5
	var top := area.position.y - 0.5
	var bottom := area.end.y - 0.5
	for x in range(area.position.x, area.end.x):
		_boundary(Vector3(x, 0, top), Vector3.FORWARD, 0.0)
		_boundary(Vector3(x, 0, bottom), Vector3.BACK, PI)
	for y in range(area.position.y, area.end.y):
		_boundary(Vector3(left, 0, y), Vector3.LEFT, PI * 0.5)
		_boundary(Vector3(right, 0, y), Vector3.RIGHT, -PI * 0.5)
	for x in [left, right]:
		for z in [top, bottom]:
			var out := Vector3(-1 if x == left else 1, 0, -1 if z == top else 1)
			_module(_deck, APRON, 2, Vector3(x, -0.32, z) + out * 0.27, 0.0, Vector3(0.48, 1.0, 0.45))
			_module(_deck, CORNER, 2, Vector3(x, -0.02, z) + out * 0.14, 0.0, Vector3(1, 0.75, 1))


func _boundary(at: Vector3, out: Vector3, yaw: float) -> void:
	_module(_deck, APRON, 2, at + out * 0.27 + Vector3.DOWN * 0.32, yaw, Vector3(1.0 / 1.14, 1.0, 0.45))
	_module(_deck, WALL, 2, at + out * 0.14 + Vector3.DOWN * 0.02, yaw, Vector3(1, 0.65, 1))


func _module(parent: Node3D, scene: PackedScene, state: int, at := Vector3.ZERO, yaw := 0.0,
		scale_factor := Vector3.ONE) -> void:
	var module := scene.instantiate() as Node3D
	module.position = at
	module.rotation.y = yaw
	module.scale = scale_factor
	parent.add_child(module)
	for mesh: MeshInstance3D in module.find_children("*", "MeshInstance3D", true, false):
		if state == 1:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if original == null:
				continue
			var key := [original, state]
			if not _materials.has(key):
				var material := original.duplicate() as StandardMaterial3D
				if state == 1:
					material.albedo_color *= Color("#52709a")
					material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					material.emission_enabled = false
					material.disable_receive_shadows = true
				elif not material.emission_enabled:
					material.metallic = 0.36
					material.roughness = 0.49
				_materials[key] = material
			mesh.set_surface_override_material(i, _materials[key])


func _plane(parent: Node3D, size: float, height: float, shader: Shader) -> ShaderMaterial:
	var instance := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * size
	instance.mesh = plane
	instance.position.y = height
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	instance.material_override = material
	parent.add_child(instance)
	return material


func _sync_decals(area: Rect2i, owners: Dictionary, fog: bool, visible: Dictionary) -> void:
	for child in _markings.get_children():
		child.free()
	_bay(area, ALLY_BAY, "supply", ZoneDecals.ALLY, 1.94, 0.006, fog, visible, Vector2(0.21, 0.21))
	_bay(area, ENEMY_BAY, "supply", ZoneDecals.ENEMY, 1.94, 0.006, fog, visible, Vector2(-0.21, -0.21))
	var central_ink: Color = OWNERS.get(owners.get(Board.capture_zone(Vector2i(3, 3))), ZoneDecals.NEUTRAL)
	_bay(area, CENTRAL_ZONE, "capture", central_ink, 1.92, 0.008, fog, visible)
	for id: String in Board.WORKBENCH:
		var cell := Board.cell(id)
		if area.has_point(cell):
			var texture := _decals.texture("bench", ZoneDecals.AMBER, false)
			_decal(Camera.surface(cell, 0.010), 0.86, texture, fog and not visible.has(cell), 2)
	for id in ["C4", "F5"]:
		var cell := Board.cell(id)
		if area.has_point(cell):
			var ink: Color = OWNERS.get(owners.get(Board.capture_zone(cell)), ZoneDecals.NEUTRAL)
			var texture := _decals.texture("capture", ink, false)
			_decal(Camera.surface(cell, 0.008), 0.92, texture, fog and not visible.has(cell), 1)


func _bay(area: Rect2i, bay: Rect2i, kind: String, ink: Color, size: float, height: float,
		fog: bool, visible: Dictionary, icon_offset := Vector2.ZERO) -> void:
	var active := area.intersection(bay)
	if not active.has_area():
		return
	var full := active == bay
	var texture := _decals.texture(kind, ink, full, icon_offset if full else Vector2.ZERO)
	var half := size * 0.5
	var position := Vector2(bay.position) + Vector2(0.5, 0.5)
	if full:
		var lit := 0
		for y in range(bay.position.y, bay.end.y):
			for x in range(bay.position.x, bay.end.x):
				lit += int(not fog or visible.has(Vector2i(x, y)))
		if lit in [0, 4]:
			_decal(Vector3(position.x, height, position.y), size, texture, lit == 0, 1)
			return
	for y in range(active.position.y, active.end.y):
		for x in range(active.position.x, active.end.x):
			var cell := Vector2i(x, y)
			var dark := fog and not visible.has(cell)
			if full:
				# Same atlas and frame across all four quadrants, with fog applied per cell.
				var quadrant := Vector2(cell - bay.position)
				var center := position + (quadrant - Vector2(0.5, 0.5)) * half
				_decal(Vector3(center.x, height, center.y), half, texture, dark, 1, quadrant * 0.5, 0.5)
			else:
				_decal(Camera.surface(cell, height), size - 1.0, texture, dark, 1)


func _decal(at: Vector3, size: float, texture: Texture2D, dark: bool, priority: int,
		uv_offset := Vector2.ZERO, uv_scale := 1.0) -> void:
	var key := [texture, dark, priority, uv_offset, uv_scale]
	if not _decal_materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = texture
		material.albedo_color = Color(0.58, 0.67, 0.82, 0.72) if dark else Color.WHITE
		material.uv1_offset = Vector3(uv_offset.x, uv_offset.y, 0)
		material.uv1_scale = Vector3(uv_scale, uv_scale, 1)
		material.render_priority = priority
		_decal_materials[key] = material
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * size
	var instance := MeshInstance3D.new()
	instance.mesh = plane
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position = at
	instance.material_override = _decal_materials[key]
	_markings.add_child(instance)


func _supply_color(cell: Vector2i) -> Color:
	if Board.on_supply("ally", cell):
		return BLUE
	if Board.on_supply("enemy", cell):
		return RED
	return Color.TRANSPARENT


func _tile_lights(cell: Vector2i, owner: String) -> void:
	var at := Camera.surface(cell)
	if Board.terrain(cell) == "tunnel":
		for x in [-0.37, 0.37]:
			_light(at + Vector3(x, 0.22, 0), AMBER, 0.92, 1.35)
	if Board.cid(cell) in Board.WORKBENCH:
		_light(at + Vector3.UP * 0.47, _supply_color(cell), 0.75, 2.15)
	elif Board.is_capture(cell):
		_light(at + Vector3.UP * 0.32, OWNERS.get(owner, Color("#8bbcca")), 0.22, 1.03)


func _light(at: Vector3, color: Color, energy: float, reach: float) -> void:
	_lights.append({"at": at, "color": color, "energy": energy, "reach": reach})


func _sync_mechs(s: Dictionary, camera: Camera, prep: bool) -> bool:
	var dirty := false
	var present := {}
	var active := Vector3.ZERO
	var show_spot := false
	for i in s["units"].size():
		if not Robot.on_board(s, i):
			continue
		var unit: Dictionary = s["units"][i]
		var id: String = unit["id"]
		present[id] = true
		var pose := Robot.board_pose(s, i)
		var hp: int = pose["hp"]
		var reaction: Dictionary = s["piece_fx"].get(id, {})
		var at: Vector3 = pose["world"]
		var heading: float = pose["heading"]
		var selected: bool = i == s["selected"] and s["grid_focus"]
		var yaw := deg_to_rad(Camera.PRESETS[0].x if prep else camera.yaw_deg)
		var drafted: Dictionary = s["drafts"].get(i, {})
		var aiming: bool = (i == s["selected"] and not s["attack_preview"].is_empty())
		if aiming:
			var target: Vector2i = s["attack_preview"]["cell"]
			if target != unit["cell"]:
				heading = Vector2(target - unit["cell"]).angle()
		var directed: bool = aiming or drafted.has("cell") or s["motion"].tracks.has(id) or s["motion"].attack_headings.has(id)
		var faces_right: bool = cos(heading + yaw) >= 0.0 if directed else unit["side"] == "ally"
		var frame := Robot.side_frame(unit["type"], faces_right)
		var art := Textures.art_key(unit["type"], unit.get("spec", ""))
		var texture := _mech_frame(art, frame, hp <= 0) if not unit.has("glyph") else null
		var offset_px: Vector2 = reaction.get("recoil", Vector2.ZERO) + reaction.get("flinch", Vector2.ZERO)
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var back := Vector3(sin(yaw), 0, cos(yaw))
		var offset := (right * offset_px.x + back * offset_px.y) / 70.0
		var height: float = {"heavy": 0.99, "infantry": 0.91, "sentry": 0.84}[unit["type"]]
		if unit["cell"] == Vector2i(Vector2(pose["cell"]).round()) and Board.terrain(unit["cell"]) == "tunnel":
			height *= 0.85
		if hp <= 0:
			height *= 0.64
		var center := at + offset + Vector3.UP * (height * 0.5 + 0.012)
		var muzzle := center
		if texture != null:
			var uv: Vector2 = Robot.MUZZLE_UV[art][frame] - Vector2.ONE * 0.5
			muzzle += right * uv.x * height * texture.get_width() / texture.get_height() - Vector3.UP * uv.y * height
		anchors[id] = {"body": center, "head": center + Vector3.UP * height * 0.5, "muzzle": muzzle}
		if selected and hp > 0:
			show_spot = true
			active = at
		var signature := [at, offset, heading, texture, height, hp <= 0, selected, reaction.get("flash", 0.0)]
		if not _figures.has(id):
			_figures[id] = _new_figure()
		var figure: Dictionary = _figures[id]
		if signature == figure.signature and figure.node.visible:
			continue
		dirty = true
		figure.signature = signature
		figure.node.position = at
		figure.node.show()
		var sprite: Sprite3D = figure.sprite
		sprite.texture = texture
		sprite.visible = texture != null
		if texture != null:
			sprite.pixel_size = height / texture.get_height()
			sprite.position = center - at
			sprite.modulate = Color("#a5aebd") if hp <= 0 else Color.WHITE.lerp(Color(1.3, 1.13, 0.92), reaction.get("flash", 0.0))
		var ring: ShaderMaterial = figure.ring
		ring.set_shader_parameter("team", Color("#7a808d") if hp <= 0 else (BLUE if unit["side"] == "ally" else RED))
	for id in _figures.keys():
		if not present.has(id):
			_figures[id].node.free()
			_figures.erase(id)
			anchors.erase(id)
			dirty = true
	var spot_at := active + Vector3(1.15, 4.0, -1.2)
	if _spot.visible != show_spot or (show_spot and _spot.position != spot_at):
		_spot.visible = show_spot
		if show_spot:
			_spot.position = spot_at
			_spot.look_at(active)
		dirty = true
	return dirty


func _new_figure() -> Dictionary:
	var node := Node3D.new()
	_mechs.add_child(node)
	var sprite := Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = 0.18
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(sprite)
	var ring := _plane(node, 0.98, 0.01, _ring_shader)
	ring.render_priority = 3
	return {"node": node, "sprite": sprite, "ring": ring, "signature": []}


func _mech_frame(art: String, direction: int, fallen: bool) -> Texture2D:
	var key := [art, direction, fallen]
	if _frames.has(key):
		return _frames[key]
	var sheet: Texture2D = MECHS[art]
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
	frame = frame.get_region(crop)
	frame.convert(Image.FORMAT_RGBA8)
	if fallen:
		var rgba := frame.get_data()
		for i in range(0, rgba.size(), 4):
			var gray := roundi(0.21 * rgba[i] + 0.72 * rgba[i + 1] + 0.07 * rgba[i + 2])
			rgba[i] = gray
			rgba[i + 1] = gray
			rgba[i + 2] = gray
		frame = Image.create_from_data(frame.get_width(), frame.get_height(), false, Image.FORMAT_RGBA8, rgba)
	_frames[key] = ImageTexture.create_from_image(frame)
	return _frames[key]
