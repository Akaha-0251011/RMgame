extends RefCounted
## Load source art on demand and key its paper background off the render thread.

const TOP_VIEW := {
	"infantry": Rect2i(130, 7, 360, 534),
	"sentry": Rect2i(190, 9, 429, 440),
	"heavy": Rect2i(180, 0, 464, 521),
}

static var cache := {}
static var pending := {}
static var workers := {}
static var ready_at := {}

const FADE_MSEC := 180
const MODEL_DIRECTIONS := 8
const MODEL_ATLAS_COLUMNS := 4
const BATTLE_TILE := 256
const ART_KEYS := ["infantry", "infantry-tunnel", "infantry-dogleg", "sentry", "sentry-tunnel", "heavy"]
const SPEC_ART := {
	"infantry": {"tunnel": "infantry-tunnel", "dogleg": "infantry-dogleg"},
	"sentry": {"tunnel": "sentry-tunnel"},
}

static func art_key(type: String, spec: String) -> String:
	return SPEC_ART.get(type, {}).get(spec, type)

static func warm(view: String) -> void:
	for key: String in ART_KEYS:
		get_art(key, view)

static func is_warming(view: String) -> bool:
	var kind := _art_kind(view)
	for art: String in ART_KEYS:
		var key := art + "-" + kind
		if pending.has(key) or workers.has(key):
			return true
	return false

static func get_art(type: String, view: String) -> Texture2D:
	var kind := _art_kind(view)
	var key := type + "-" + kind
	if not cache.has(key) and not pending.has(key) and not workers.has(key):
		var path := "res://assets/robots/" + key + ".png"
		if ResourceLoader.exists(path, "Texture2D") and ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
			pending[key] = {"path": path, "type": type, "kind": kind}
		else:
			cache[key] = {}
	var textures: Dictionary = cache.get(key, {})
	return textures.get(view)

static func poll() -> void:
	for key in workers.keys():
		var thread: Thread = workers[key]
		if not thread.is_alive():
			var images: Dictionary = thread.wait_to_finish()
			var textures := {}
			for view in images:
				textures[view] = ImageTexture.create_from_image(images[view])
			cache[key] = textures
			ready_at[key] = Time.get_ticks_msec()
			workers.erase(key)
	for key in pending.keys():
		if workers.size() >= 2:
			break
		var request: Dictionary = pending[key]
		var status := ResourceLoader.load_threaded_get_status(request["path"])
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		pending.erase(key)
		var texture: Texture2D = ResourceLoader.load_threaded_get(request["path"]) if status == ResourceLoader.THREAD_LOAD_LOADED else null
		if texture == null:
			cache[key] = {}
			continue
		var thread := Thread.new()
		if thread.start(_prepare.bind(texture.get_image(), request)) == OK:
			workers[key] = thread
		else:
			cache[key] = {}

static func finish() -> void:
	for thread: Thread in workers.values():
		thread.wait_to_finish()
	workers.clear()

static func opacity(type: String, view: String) -> float:
	var key := type + "-" + _art_kind(view)
	return smoothstep(0.0, float(FADE_MSEC), Time.get_ticks_msec() - int(ready_at.get(key, 0)))

static func _art_kind(view: String) -> String:
	if view == "portrait":
		return "portrait"
	if view.begins_with("battle_3d"):
		return "battle-3d"
	if view.begins_with("battle"):
		return "battle"
	return "reference"

static func is_loading() -> bool:
	if has_pending():
		return true
	for timestamp: int in ready_at.values():
		if Time.get_ticks_msec() - timestamp < FADE_MSEC:
			return true
	return false

static func has_pending() -> bool:
	return not pending.is_empty() or not workers.is_empty()

static func _prepare(source: Image, request: Dictionary) -> Dictionary:
	match request["kind"]:
		"portrait":
			return {"portrait": _remove_paper(source, 890, true)}
		"battle", "battle-3d":
			var modeled: bool = request["kind"] == "battle-3d"
			var columns := MODEL_ATLAS_COLUMNS if modeled else 2
			var width := columns * BATTLE_TILE
			var height := 2 * BATTLE_TILE
			if source.get_size() != Vector2i(width, height):
				source.resize(width, height, Image.INTERPOLATE_LANCZOS)
			source.convert(Image.FORMAT_RGBA8)
			var prefix := "battle_3d" if modeled else "battle"
			var frames := {}
			for i in (MODEL_DIRECTIONS if modeled else 4):
				var part := source.get_region(Rect2i((i % columns) * BATTLE_TILE, (i / columns) * BATTLE_TILE, BATTLE_TILE, BATTLE_TILE))
				var bounds := part.get_used_rect()
				if bounds.has_area():
					part = part.get_region(bounds.grow(2).intersection(Rect2i(0, 0, BATTLE_TILE, BATTLE_TILE)))
					part.fix_alpha_edges()
					frames["%s_%s" % [prefix, i]] = part
					frames["%s_gray_%s" % [prefix, i]] = _grayscale(part)
			return frames
	var top := _remove_paper(source.get_region(TOP_VIEW[request["type"]]), 192)
	return {"top": top, "top_gray": _grayscale(top)}

static func _grayscale(source: Image) -> Image:
	var pixels := source.get_data()
	for i in range(0, pixels.size(), 4):
		var gray := roundi(0.21 * pixels[i] + 0.72 * pixels[i + 1] + 0.07 * pixels[i + 2])
		pixels[i] = gray
		pixels[i + 1] = gray
		pixels[i + 2] = gray
	return Image.create_from_data(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8, pixels)

static func _remove_paper(image: Image, target_width: int, portrait := false) -> Image:
	image.resize(target_width, roundi(float(image.get_height()) * target_width / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	var width := image.get_width()
	var height := image.get_height()
	var pixels := image.get_data()
	var possible := PackedByteArray()
	possible.resize(width * height)
	var floor_start := roundi(height * 0.86) * width
	for i in possible.size():
		var offset := i * 4
		var low := mini(pixels[offset], mini(pixels[offset + 1], pixels[offset + 2]))
		var high := maxi(pixels[offset], maxi(pixels[offset + 1], pixels[offset + 2]))
		var paper := low >= 222 and high - low <= 24
		# The portrait renders also baked a cool grey contact shadow into the paper.
		var floor_shadow := portrait and i >= floor_start and low >= 126 and high - low <= 34
		possible[i] = int(paper or floor_shadow)
	var frontier := PackedInt32Array()
	for x in width:
		_mark_paper(x, possible, frontier)
		_mark_paper((height - 1) * width + x, possible, frontier)
	for y in height:
		_mark_paper(y * width, possible, frontier)
		_mark_paper(y * width + width - 1, possible, frontier)
	var cursor := 0
	while cursor < frontier.size():
		var index := frontier[cursor]
		pixels[index * 4 + 3] = 0
		if index % width > 0:
			_mark_paper(index - 1, possible, frontier)
		if index % width < width - 1:
			_mark_paper(index + 1, possible, frontier)
		if index >= width:
			_mark_paper(index - width, possible, frontier)
		if index < (height - 1) * width:
			_mark_paper(index + width, possible, frontier)
		cursor += 1
	var result := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels)
	result.fix_alpha_edges()
	return result

static func _mark_paper(index: int, possible: PackedByteArray, frontier: PackedInt32Array) -> void:
	if possible[index] == 1:
		possible[index] = 0
		frontier.append(index)
