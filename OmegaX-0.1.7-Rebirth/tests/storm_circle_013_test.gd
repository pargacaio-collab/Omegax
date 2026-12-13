extends SceneTree
const Map = preload("res://scripts/minimap_009.gd")
var failures := 0
var checks := 0
func _initialize() -> void:call_deferred("run")
func check(ok:bool,message:String)->void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run()->void:
	var player := Node3D.new()
	root.add_child(player)
	var map := Map.new()
	root.add_child(map)
	map._player = player
	for expanded in [false,true]:
		map.expanded = expanded
		player.position = Vector3(31,0,-19)
		for dimensions in [Vector2(184,208),Vector2(800,600),Vector2(320,700)]:
			map.size = dimensions
			var rect:Rect2 = map._map_rect()
			var bounds:Rect2 = map._visible_world()
			var visible_center:Vector2 = bounds.get_center()
			for example in [[visible_center,38.0],[visible_center+Vector2(-105,0),100.0],[visible_center,110.0],[visible_center+Vector2(10000,0),10000.0],[visible_center,100000.0],[visible_center,0.0]]:
				var center:Vector2 = example[0]
				var radius:float = example[1]
				var projected:Vector2 = map.world_to_map(Vector3(center.x,0,center.y))
				var pixel_radius:float = radius/bounds.size.x*rect.size.x
				for dashed in [false,true]:
					var lines:PackedVector2Array = map.storm_ring_segments(center,radius,dashed,rect)
					var bounded := lines.size()%2==0
					var circular := true
					for index in range(0,lines.size(),2):
						var a := lines[index]
						var b := lines[index+1]
						bounded = bounded and rect.grow(.005).has_point(a) and rect.grow(.005).has_point(b)
						circular = circular and absf(a.distance_to(projected)-pixel_radius)<.16 and absf(b.distance_to(projected)-pixel_radius)<.16
						circular = circular and absf(((a+b)*.5).distance_to(projected)-pixel_radius)<.16
					check(bounded,"Every actual draw_multiline pair is clipped to the map")
					check(circular,"Clipped ring segments stay on the circle without cross-map chords")
					if radius==0 or radius==100000:
						check(lines.is_empty(),"Zero radius and enclosing offscreen circumference draw no invented boundary")
					if dashed or radius<=0:continue
					var complete := true
					for index in 720:
						var point:Vector2 = map.storm_perimeter_to_map(center,radius,float(index)*TAU/720)
						if not rect.grow(-.01).has_point(point):continue
						var distance := INF
						for segment in range(0,lines.size(),2):
							distance = minf(distance,point.distance_to(Geometry2D.get_closest_point_to_segment(point,lines[segment],lines[segment+1])))
						complete = complete and distance<.18
					check(complete,"All visible circle arcs survive clipping in local and expanded maps")
	map.free()
	player.free()
	print("Storm circle 0.1.5: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
