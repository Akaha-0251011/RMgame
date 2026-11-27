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
		var modeled := ResourceLoader.exists(MODEL_BASE_PATH, "Texture2D") and ResourceLoader.exists(MODEL_PATCH_PATH, "Texture2D")
		var base_path := MODEL_BASE_PATH if modeled else BASE_PATH
		var patch_path := MODEL_PATCH_PATH if modeled else PATCH_PATH
		if not ResourceLoader.exists(base_path, "Texture2D") or not ResourceLoader.exists(patch_path, "Texture2D"):
			return null
		var base: Texture2D = load(base_path)
		var atlas: Texture2D = load(patch_path)
		neutral = base.get_image()
		variants = atlas.get_image()
		neutral.convert(Image.FORMAT_RGBA8)
		variants.convert(Image.FORMAT_RGBA8)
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
