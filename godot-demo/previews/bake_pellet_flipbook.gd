extends SceneTree
## Desktop bake: godot --path godot-demo --script res://previews/bake_pellet_flipbook.gd

const SHADER := preload("res://previews/pellet_flipbook.gdshader")
const FRAME_SIZE := 128
const FRAME_COUNT := 12
const ROWS := 5
const OUTPUT := "res://assets/vfx/pellet_flipbook.png"

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Flipbook baking needs the desktop renderer.")
		quit(1)
		return
	var view := SubViewport.new()
	view.size = Vector2i.ONE * FRAME_SIZE
	view.disable_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	var surface := ColorRect.new()
	surface.size = Vector2.ONE * FRAME_SIZE
	surface.material = shader_material
	view.add_child(surface)
	var atlas := Image.create_empty(FRAME_SIZE * FRAME_COUNT, FRAME_SIZE * ROWS, false, Image.FORMAT_RGBA8)
	for row in ROWS:
		shader_material.set_shader_parameter("effect", row)
		for column in FRAME_COUNT:
			shader_material.set_shader_parameter("frame_phase", column / float(FRAME_COUNT))
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var frame := view.get_texture().get_image()
			frame.convert(Image.FORMAT_RGBA8)
			if not frame.get_used_rect().has_area():
				push_error("Empty effect frame %d/%d." % [row, column])
				quit(1)
				return
			frame.fix_alpha_edges()
			atlas.blit_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), Vector2i(column, row) * FRAME_SIZE)
	var result := atlas.save_png(ProjectSettings.globalize_path(OUTPUT))
	print("PELLET_FLIPBOOK ", "OK" if result == OK else error_string(result))
	quit(0 if result == OK else 1)
