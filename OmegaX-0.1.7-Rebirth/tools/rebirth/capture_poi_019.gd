extends SceneTree
## 0.1.9: foto de cada local novo do mapa, para revisão visual.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/capture_poi_019.gd -- <pasta>
const Layout = preload("res://scripts/world_layout.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp"
	root.size = Vector2i(960, 540)
	var world := Node3D.new(); root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var mat := ProceduralSkyMaterial.new(); sky.sky_material = mat; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.light_energy = 1.3; sun.shadow_enabled = true; world.add_child(sun)
	var terrain := CartoonTerrain.new(); terrain.name = "Terrain"; world.add_child(terrain)
	var forest := CartoonForest.new(); forest.name = "Forest"; world.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new(); houses.name = "AbandonedSettlements"; world.add_child(houses); houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new(); props.name = "WorldProps009"; world.add_child(props); props.setup(terrain, houses, forest)
	props.configure_quality("high")
	var cam := Camera3D.new(); cam.fov = 60; world.add_child(cam); cam.make_current()
	for site in Layout.POI_SITES:
		var c := Vector3(site.at.x, terrain.get_height(site.at.x, site.at.y), site.at.y)
		var r := float(site.radius)
		var dir := Vector3(sin(float(site.yaw) + 0.7), 0, cos(float(site.yaw) + 0.7))
		cam.position = c + dir * (r * 1.7 + 8.0) + Vector3.UP * (r * 0.75 + 4.0)
		cam.look_at(c + Vector3.UP * 2.0)
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/poi_%s.png" % [out, site.id])
		print("POI_SHOT ", site.id)
	quit()
