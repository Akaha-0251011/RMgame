extends RefCounted
## The arena is an opaque baked background. Each ownership change replaces the
## affected regions with their pre-rendered art and uploads a single map texture.

const Board := preload("res://scripts/core/board.gd")
const SIZE := 1024
const CELL := int(float(SIZE) / Board.SIZE)
const PATCH_WIDTH := CELL * 2
const BASE_PATH := "res://assets/arena/arena_baked.png"
const PATCH_PATH := "res://assets/arena/arena_ownership.png"
const MODEL_BASE_PATH := "res://assets/arena/arena_3d_deck.png"
const MODEL_PATCH_PATH := "res://assets/arena/arena_3d_ownership.png"

static var neutral: Image
static var variants: Image
static var map_texture: ImageTexture
static var current := ""
static var requests: Array[String] = []
static var loading := false

static func _paths() -> Array[String]:
	if ResourceLoader.exists(MODEL_BASE_PATH, "Texture2D") and ResourceLoader.exists(MODEL_PATCH_PATH, "Texture2D"):
		return [MODEL_BASE_PATH, MODEL_PATCH_PATH]
	return [BASE_PATH, PATCH_PATH]

static func warm() -> void:
	if neutral != null or loading:
		return
	for path in _paths():
		if ResourceLoader.exists(path, "Texture2D") and ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
			requests.append(path)
	loading = not requests.is_empty()

static func poll() -> void:
	if not loading:
		return
	for path in requests:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var textures: Array[Texture2D] = []
	for path in requests:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			textures.append(ResourceLoader.load_threaded_get(path) as Texture2D)
	requests.clear()
	loading = false
	if textures.size() == 2 and textures[0] != null and textures[1] != null:
		_prepare(textures[0], textures[1])

static func _prepare(base: Texture2D, atlas: Texture2D) -> void:
	if base == null or atlas == null:
		return
	neutral = base.get_image()
	variants = atlas.get_image()
	neutral.convert(Image.FORMAT_RGBA8)
	variants.convert(Image.FORMAT_RGBA8)

static func zone_rect(name: String) -> Rect2i:
	var cells: Array = Board.CAPTURE_ZONES[name]
	var first := Board.cell(cells.front())
	var last := Board.cell(cells.back())
	return Rect2i(first * CELL, (last - first + Vector2i.ONE) * CELL)

static func patch_rect(name: String, owner: String) -> Rect2i:
	var y := 0
	for zone: String in Board.CAPTURE_ZONES:
		if zone == name:
			break
		y += zone_rect(zone).size.y
	return Rect2i(Vector2i(PATCH_WIDTH if owner == "enemy" else 0, y), zone_rect(name).size)

static func get_map(zones: Dictionary) -> Texture2D:
	if neutral == null:
		if loading:
			return null
		var paths := _paths()
		if not ResourceLoader.exists(paths[0], "Texture2D") or not ResourceLoader.exists(paths[1], "Texture2D"):
			return null
		_prepare(load(paths[0]), load(paths[1]))
		if neutral == null:
			return null
	var key := ""
	for name: String in Board.CAPTURE_ZONES:
		key += zones.get(name, {}).get("owner", "none").left(1)
	if key == current:
		return map_texture
	var composed: Image = neutral.duplicate()
	for name: String in Board.CAPTURE_ZONES:
		var owner: String = zones.get(name, {}).get("owner", "none")
		if owner in ["ally", "enemy"]:
			composed.blit_rect(variants, patch_rect(name, owner), zone_rect(name).position)
	if map_texture == null:
		map_texture = ImageTexture.create_from_image(composed)
	else:
		map_texture.update(composed)
	current = key
	return map_texture
