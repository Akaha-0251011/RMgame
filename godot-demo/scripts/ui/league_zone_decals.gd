extends RefCounted
## Deck markings rasterized from the silhouettes in previews/bake_arena.gd.

const ALLY := Color("#5dbdff")
const ENEMY := Color("#ff6979")
const NEUTRAL := Color("#80ffd0")
const AMBER := Color("#ffca55")
const ICON_OUTLINE := Color("#111d29", 0.92)
const SWORD := [Vector2(0, -1), Vector2(0.19, -0.65), Vector2(0.19, 0.29),
	Vector2(0.39, 0.29), Vector2(0.39, 0.43), Vector2(0.11, 0.43), Vector2(0.11, 0.78),
	Vector2(0.16, 0.78), Vector2(0.16, 0.92), Vector2(-0.16, 0.92), Vector2(-0.16, 0.78),
	Vector2(-0.11, 0.78), Vector2(-0.11, 0.43), Vector2(-0.39, 0.43), Vector2(-0.39, 0.29),
	Vector2(-0.19, 0.29), Vector2(-0.19, -0.65)]
const WRENCH := [Vector2(-0.36, -0.68), Vector2(-0.36, -0.99), Vector2(-0.17, -0.82),
	Vector2(-0.17, -0.62), Vector2(0.17, -0.62), Vector2(0.17, -0.82), Vector2(0.36, -0.99),
	Vector2(0.36, -0.68), Vector2(0.29, -0.44), Vector2(0.15, -0.32), Vector2(0.15, 0.87),
	Vector2(0.06, 0.97), Vector2(-0.06, 0.97), Vector2(-0.15, 0.87), Vector2(-0.15, -0.32),
	Vector2(-0.29, -0.44)]
const DRIVER := [Vector2(-0.07, -0.95), Vector2(0.07, -0.95), Vector2(0.07, 0.12),
	Vector2(0.20, 0.19), Vector2(0.20, 0.83), Vector2(0.12, 0.91), Vector2(-0.12, 0.91),
	Vector2(-0.20, 0.83), Vector2(-0.20, 0.19), Vector2(-0.07, 0.12)]

var _textures := {}


func texture(kind: String, ink: Color, large: bool, icon_offset := Vector2.ZERO) -> ImageTexture:
	var key := [kind, ink, large, icon_offset]
	if _textures.has(key):
		return _textures[key]
	var pixels := 512 if large else 256
	var image := Image.create_empty(pixels * 2, pixels * 2, false, Image.FORMAT_RGBA8)
	var field := Color(ink, 0.24 if kind == "supply" else 0.14)
	if kind == "bench":
		field = Color("#1b2733", 0.94)
	elif kind == "capture" and not large:
		field = Color("#18232d", 0.88)
	_octagon(image, 0.013, Color("#111d29", 0.98))
	_octagon(image, 0.030, ink)
	_octagon(image, 0.049, Color("#152536", 0.97))
	_octagon(image, 0.067, Color(ink, 0.74))
	_octagon(image, 0.078, field)
	var center := Vector2(0.5, 0.5) + icon_offset
	if kind == "bench":
		_bench(image, center, ink)
	elif kind == "supply":
		_stamp(image, DRIVER, center, 0.246 * 1.10, PI * 0.26, ICON_OUTLINE)
		_stamp(image, WRENCH, center, 0.246 * 1.10, -PI * 0.25, ICON_OUTLINE)
		_stamp(image, DRIVER, center, 0.246, PI * 0.26, ink.lightened(0.26))
		_stamp(image, WRENCH, center, 0.246, -PI * 0.25, ink.lightened(0.26))
		for x in [0.15, 0.85]:
			for y in [0.12, 0.88]:
				_line(image, Vector2(x - 0.029, y), Vector2(x + 0.029, y), 0.018, ink)
	else:
		var size := 0.285 if large else 0.245
		_stamp(image, SWORD, center, size * 1.10, PI * 0.24, ICON_OUTLINE)
		_stamp(image, SWORD, center, size * 1.10, -PI * 0.24, ICON_OUTLINE)
		_stamp(image, SWORD, center, size, PI * 0.24, ink.lightened(0.26))
		_stamp(image, SWORD, center, size, -PI * 0.24, ink.lightened(0.26))
	image.resize(pixels, pixels, Image.INTERPOLATE_LANCZOS)
	image.fix_alpha_edges()
	image.generate_mipmaps()
	var decal := ImageTexture.create_from_image(image)
	_textures[key] = decal
	return decal


func _bench(image: Image, center: Vector2, ink: Color) -> void:
	for side in [-1.0, 1.0]:
		var rail := center + Vector2(side * 0.28, 0)
		_line(image, rail + Vector2(0, -0.19), rail + Vector2(0, 0.19), 0.063, ink.darkened(0.53))
		_line(image, rail + Vector2(0, -0.135), rail + Vector2(0, 0.135), 0.027, ink)
		for end in [-1.0, 1.0]:
			var tick := center + Vector2(side * 0.17, end * 0.17)
			_line(image, tick, tick - Vector2(side * 0.047, 0), 0.016, ink)
			_line(image, tick, tick - Vector2(0, end * 0.047), 0.016, ink)
	for i in 32:
		var a := Vector2.from_angle(TAU * i / 32.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 32.0)
		_line(image, center + a * 0.126, center + b * 0.126, 0.024, ink)
	_line(image, center - Vector2(0.064, 0), center + Vector2(0.064, 0), 0.028, ink)
	_line(image, center - Vector2(0, 0.064), center + Vector2(0, 0.064), 0.028, ink)


func _octagon(image: Image, inset: float, ink: Color) -> void:
	var far := 1.0 - inset
	var cut := 0.125 - inset * 0.4
	_polygon(image, PackedVector2Array([
		Vector2(inset + cut, inset), Vector2(far - cut, inset), Vector2(far, inset + cut),
		Vector2(far, far - cut), Vector2(far - cut, far), Vector2(inset + cut, far),
		Vector2(inset, far - cut), Vector2(inset, inset + cut),
	]), ink)


func _stamp(image: Image, shape: Array, center: Vector2, size: float, angle: float, ink: Color) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in shape:
		points.append(center + point.rotated(angle) * size)
	_polygon(image, points, ink)


func _line(image: Image, a: Vector2, b: Vector2, width: float, ink: Color) -> void:
	var n := a.direction_to(b).orthogonal() * width * 0.5
	_polygon(image, PackedVector2Array([a - n, a + n, b + n, b - n]), ink)


func _polygon(image: Image, points: PackedVector2Array, ink: Color) -> void:
	var pixels := image.get_width()
	var low := 1.0
	var high := 0.0
	for p in points:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	for row in range(maxi(0, floori(low * pixels)), mini(pixels, ceili(high * pixels))):
		var sample_y := (row + 0.5) / pixels
		var cuts := PackedFloat32Array()
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			if (a.y <= sample_y and b.y > sample_y) or (b.y <= sample_y and a.y > sample_y):
				cuts.append(lerpf(a.x, b.x, (sample_y - a.y) / (b.y - a.y)))
		cuts.sort()
		for i in range(0, cuts.size() - 1, 2):
			var left := clampi(ceili(cuts[i] * pixels - 0.5), 0, pixels)
			var right := clampi(ceili(cuts[i + 1] * pixels - 0.5), left, pixels)
			if right > left:
				image.fill_rect(Rect2i(left, row, right - left, 1), ink)
