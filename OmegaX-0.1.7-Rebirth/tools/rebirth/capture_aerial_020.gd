extends SceneTree
## 0.2.0: fotos da queda (vista do céu) em várias alturas, com o LOD contínuo.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/capture_aerial_020.gd -- <pasta>
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp"
	root.size = Vector2i(960, 540)
	var world := Node3D.new(); root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new(); env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true; env.fog_density = 0.0009; env.fog_aerial_perspective = 0.6
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.light_energy = 1.3; world.add_child(sun)
	var terrain := CartoonTerrain.new(); terrain.name = "Terrain"; world.add_child(terrain)
	var forest := CartoonForest.new(); forest.name = "Forest"; world.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new(); world.add_child(houses); houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new(); world.add_child(props); props.setup(terrain, houses, forest)
	props.configure_quality("balanced")
	for node in [forest, houses, props]: node.set_aerial_view(true)
	var cam := Camera3D.new(); cam.fov = 70; cam.far = 4000; world.add_child(cam); cam.make_current()
	var target := Vector3(-30, 0, 60)
	target.y = terrain.get_height(target.x, target.z)
	for altitude in [420, 220, 120, 60, 30]:
		cam.position = target + Vector3(0, altitude, altitude * 0.55)
		cam.look_at(target + Vector3(0, 0, -altitude * 0.25))
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/queda_%03d.png" % [out, altitude])
		print("AERIAL_SHOT ", altitude)
	quit()
