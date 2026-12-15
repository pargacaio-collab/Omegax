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
	# 0.2.0: entrada e interior dos prédios com porta aberta (coordenadas locais do local).
	var inside := {"lab": [Vector3(0, 2.0, 7.0), Vector3(0, 1.2, -4.0), Vector3(-1.5, 1.6, -1.0), Vector3(-2.2, 0.6, -6.9)],
		"bunker": [Vector3(0, 2.0, -9.0), Vector3(0, 1.2, 0.0), Vector3(-1.0, 1.5, -2.8), Vector3(1.5, 0.6, 2.2)],
		"power_plant": [Vector3(7, 2.2, 7.0), Vector3(7, 1.4, -3.0), Vector3(7.0, 1.7, -0.2), Vector3(4.2, 0.6, -1.6)]}
	for site in Layout.POI_SITES:
		if not inside.has(site.id): continue
		var base := Transform3D(Basis(Vector3.UP, float(site.yaw)), Vector3(site.at.x, terrain.get_height(site.at.x, site.at.y), site.at.y))
		var spec: Array = inside[site.id]
		for shot in [["porta", spec[0], spec[1]], ["dentro", spec[2], spec[3]]]:
			cam.position = base * (shot[1] as Vector3)
			cam.look_at(base * (shot[2] as Vector3))
			for i in 6: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/poi_%s_%s.png" % [out, site.id, shot[0]])
			print("POI_SHOT ", site.id, " ", shot[0])
	# 0.2.0: Floresta Corrompida — vista geral, entre as árvores e a árvore-mãe.
	var center := Layout.corrupted_center()
	var g := terrain.get_height(center.x, center.y)
	var c3 := Vector3(center.x, g, center.y)
	for shot in [["geral", Vector3(60, 34, 50), Vector3(0, 4, 0)], ["trilha", Vector3(26, 2.2, 14), Vector3(0, 6, 0)],
			["mae", Vector3(11, 3.0, 9), Vector3(0, 9, 0)], ["copa", Vector3(-18, 1.8, -20), Vector3(-30, 6, -32)]]:
		var at: Vector3 = c3 + (shot[1] as Vector3)
		at.y = maxf(at.y, terrain.get_height(at.x, at.z) + 1.7)
		cam.position = at
		cam.look_at(c3 + (shot[2] as Vector3))
		for i in 30: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/corrompida_%s.png" % [out, shot[0]])
		print("POI_SHOT corrompida ", shot[0])
	quit()
