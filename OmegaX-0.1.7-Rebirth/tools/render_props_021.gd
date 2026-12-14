extends SceneTree
## 0.2.1: folha de contato dos objetos do mapa (baú aberto/fechado, arbustos, pedras, carros).
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/render_props_021.gd -- saida.png
const Props = preload("res://scripts/world_props_009.gd")
const ChestModel = preload("res://scripts/chest_model_021.gd")
const MetalShader = preload("res://art/chest_metal_patch3_015.gdshader")
var out_path := "res://docs/validacao-021/objetos.png"
func _initialize() -> void: call_deferred("run")

func chest(open: float) -> Node3D:
	var node := Node3D.new()
	var material := ShaderMaterial.new(); material.shader = MetalShader
	var base := MeshInstance3D.new(); base.mesh = ChestModel.base_mesh(); base.material_override = material; node.add_child(base)
	var hinge := Node3D.new(); hinge.position = ChestModel.HINGE; hinge.rotation.x = open; node.add_child(hinge)
	var lid := MeshInstance3D.new(); lid.mesh = ChestModel.lid_mesh(); lid.material_override = material; hinge.add_child(lid)
	return node

func shot(content: Node3D, focus: Vector3, direction: Vector3, distance: float, size: Vector2i) -> Image:
	var viewport := SubViewport.new()
	viewport.size = size; viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X; viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := Node3D.new(); viewport.add_child(world)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("8DBCE6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("D9E5F3"); env.ambient_light_energy = .45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, -35, 0); sun.light_energy = 0.95; sun.light_color = Color("FFF2DF"); sun.shadow_enabled = true; world.add_child(sun)
	var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-20, 140, 0); fill.light_energy = .45; fill.light_color = Color("A8C8FF"); world.add_child(fill)
	var ground := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(60, 60); ground.mesh = plane
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("6E9A4A"); gm.roughness = 1; ground.material_override = gm; world.add_child(ground)
	world.add_child(content)
	var camera := Camera3D.new(); camera.fov = 38; world.add_child(camera)
	camera.look_at_from_position(focus + direction.normalized() * distance, focus, Vector3.UP)
	camera.make_current()
	for frame in 6: await process_frame
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image

func mesh_node(mesh: Mesh) -> Node3D:
	var node := MeshInstance3D.new(); node.mesh = mesh; return node

func run() -> void:
	if OS.get_cmdline_user_args().size() > 0: out_path = OS.get_cmdline_user_args()[0]
	var props: Node3D = Props.new()
	props._prepare_meshes()
	var view := Vector3(-0.8, 0.55, -1.0)
	var cells := [
		[chest(0.0), Vector3(0, .42, 0), Vector3(-0.6, 0.5, -1.0), 2.6],
		[chest(0.0), Vector3(0.3, .55, 0.1), Vector3(1.0, 0.35, 0.3), 1.6],
		[chest(1.7), Vector3(0, .45, 0), Vector3(-0.4, 0.9, -1.0), 2.8],
		[chest(0.0), Vector3(0, .55, 0.2), Vector3(0.2, 0.5, 1.0), 2.2],
		[mesh_node(props._meshes.bush0), Vector3(0, .6, 0), view, 4.4],
		[mesh_node(props._meshes.bush1), Vector3(0, .6, 0), view, 4.4],
		[mesh_node(props._meshes.rock0), Vector3(0, .5, 0), view, 4.0],
		[mesh_node(props._meshes.rock1), Vector3(0, .5, 0), view, 4.0],
		[mesh_node(props._meshes.car0), Vector3(0, .9, 0), view, 8.5],
		[mesh_node(props._meshes.car1), Vector3(0, .9, 0), Vector3(0.9, 0.5, 0.9), 8.5],
		[mesh_node(props._meshes.car2), Vector3(0, .9, 0), Vector3(1.0, 0.45, -0.4), 8.5],
		[mesh_node(props._meshes.car3), Vector3(0, .9, 0), Vector3(-0.3, 0.6, 1.0), 8.5],
	]
	var cell := Vector2i(400, 280)
	var columns := 2
	var sheet := Image.create(cell.x * columns, cell.y * ceili(cells.size() / float(columns)), false, Image.FORMAT_RGBA8)
	for i in cells.size():
		var c: Array = cells[i]
		var image: Image = await shot(c[0], c[1], c[2], c[3], cell)
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, cell), Vector2i((i % columns) * cell.x, (i / columns) * cell.y))
	var tris := {}
	for key in props._meshes:
		var count := 0
		var mesh: ArrayMesh = props._meshes[key]
		for s in mesh.get_surface_count(): count += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		tris[key] = count
	print("TRIS ", tris)
	props.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path).get_base_dir())
	sheet.save_png(out_path)
	print("saved ", out_path)
	quit()
