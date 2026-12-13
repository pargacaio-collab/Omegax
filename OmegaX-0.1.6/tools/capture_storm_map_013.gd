extends SceneTree
const Map=preload("res://scripts/minimap_009.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	root.size=Vector2i(1140,860)
	root.content_scale_size=root.size
	root.get_node("Session").set_game_mode("battle_royale")
	var canvas:=Control.new()
	root.add_child(canvas)
	var examples: Array = [
		[true,Vector2.ZERO,180.0,"Full map: centered circle"],
		[false,Vector2.ZERO,50.0,"Local map: centered circle"],
		[false,Vector2(150,0),150.0,"Local map: offscreen center"],
		[true,Vector2(220,0),200.0,"Full map: clipped circle"],
		[false,Vector2(10000,0),10000.0,"Local map: huge radius"],
		[false,Vector2.ZERO,110.0,"Local map: separate corner arcs"]]
	for index in examples.size():
		var example:Array=examples[index]
		var label:=Label.new()
		label.text=example[3]
		label.position=Vector2(15+(index%3)*380,8+(index/3)*430)
		canvas.add_child(label)
		var player:=Node3D.new()
		root.add_child(player)
		var map:=Map.new()
		canvas.add_child(map)
		map._player=player
		map.expanded=example[0]
		map.position=Vector2(15+(index%3)*380,38+(index/3)*430)
		map.size=Vector2(350,378)
		map._texture=load(Map.INSTALLED_MAP)
		map._raster_size=512
		map.set_storm_state({"active":true,"state":"WAITING","center":example[1],"current_radius":example[2],"next_center":example[1],"next_radius":100000.0})
	for frame in 6:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/storm-map-013-gl.png")
	print("STORM_MAP_GL_CAPTURE /tmp/storm-map-013-gl.png")
	quit()
