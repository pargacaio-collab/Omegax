class_name WorldEnvironment012
extends Node3D
## Oceano, litoral e figueiras: geometria compartilhada, estado fornecido pela autoridade.
signal ocean_contact(body: Node3D)
const EventAudio = preload("res://scripts/event_audio_014.gd")
const Coast = preload("res://scripts/coastline_012.gd")
const Models=preload("res://scripts/flight_models_012.gd")
const FigSculpture=preload("res://scripts/mystic_fig_sculpture_015.gd")
const OCEAN_SHADER=preload("res://art/ocean_012.gdshader")
const ENERGY_SHADER=preload("res://art/fig_energy_012.gdshader")
const FIRE_SHADER=preload("res://art/fig_fire_012.gdshader")
const SEA_AUDIO=preload("res://audio/world_012/ocean_waves.wav")
const FIRE_AUDIO=preload("res://audio/world_012/fig_fire.wav")
const NatureAmbience=preload("res://scripts/nature_ambience_021.gd")
var _world:Node3D
var _terrain:Node3D
var _player:Node3D
var _ocean_material:ShaderMaterial
var _figs:Dictionary={}
var _fig_states:Dictionary={}
var _sea:AudioStreamPlayer
var _fire:AudioStreamPlayer3D
var _clock:=0.0
var _fire_mesh:SphereMesh
var nature:Node3D
const AURA_ACTIVE_DISTANCE:=110.0
const OCEAN_VISUAL_HALF := 12000.0
var _ocean_boundary_angles:=PackedFloat64Array()

func configure(world:Node3D) -> void:
	_world=world
	_terrain=world.get("terrain")
	_player=world.get("player")
	for index in 4:
		var border:=_terrain.get_node_or_null("MapBoundary%d"%index)
		if border is CollisionObject3D:border.collision_layer=0
	_build_ocean()
	# Não desenhar fitas sobre as rotas de navegação: eram as faixas grossas
	# pretas/brancas vistas nas encostas. A malha do terreno e rotas ficam intactas.
	_sea=AudioStreamPlayer.new()
	_sea.bus=&"Ambient"
	_sea.stream=_loop(SEA_AUDIO)
	_sea.volume_db=-80
	add_child(_sea)
	_sea.play()
	_fire=AudioStreamPlayer3D.new()
	_fire.bus=&"Ambient"
	_fire.stream=_loop(FIRE_AUDIO)
	_fire.unit_size=7
	_fire.max_distance=45
	_fire.volume_db=-23
	add_child(_fire)
	_fire_mesh=SphereMesh.new()
	_fire_mesh.radius=3.5
	_fire_mesh.height=6.0
	_fire_mesh.radial_segments=12
	_fire_mesh.rings=6
	# 0.2.1: sons de natureza, som de cura e clima místico da Floresta Corrompida.
	nature=NatureAmbience.new()
	nature.name="NatureAmbience021"
	add_child(nature)
	nature.configure(world,self)

func set_observer_target(target: Node3D) -> void:
	# A perspectiva sonora acompanha o participante espectado, não o corpo morto.
	if is_instance_valid(target):
		_player=target
		if is_instance_valid(nature):nature.set("_player",target)

## 0.2.1: árvores de cura vivas (não queimando nem carbonizadas), para o som de cura.
func get_healing_fig_positions() -> Array[Vector3]:
	var result:Array[Vector3]=[]
	for id in _figs:
		if str(_fig_states.get(id,{}).get("state","healthy"))=="healthy":
			result.append((_figs[id].root as Node3D).global_position)
	return result


var _aerial_key := Vector2i(-1, -1)

func set_aerial_view(value:bool) -> void:
	if not is_instance_valid(_world):return
	# Os recursos próximos já foram criados durante o carregamento. Retomar
	# os LODs de solo antes do pouso elimina a troca de toda a cena ao tocar chão.
	var high_altitude:=value
	if value and is_instance_valid(_player) and is_instance_valid(_terrain):
		high_altitude=_player.global_position.y-_terrain.get_height(_player.global_position.x,_player.global_position.z)>55.0
	# 0.2.1: chamado a cada atualização da partida; só mexe nas florestas, casas e
	# objetos quando o modo céu/chão realmente muda (antes custava ~0,3 ms sempre).
	var key := Vector2i(int(value), int(high_altitude))
	if key == _aerial_key: return
	_aerial_key = key
	for member in ["forest","settlements","world_props","grass"]:
		var node:Node=_world.get(member)
		if is_instance_valid(node) and node.has_method("set_aerial_view"):
			node.set_aerial_view(value if member=="grass" else high_altitude)

func _build_ocean() -> void:
	_ocean_material=ShaderMaterial.new()
	_ocean_material.shader=OCEAN_SHADER
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The terrain is triangulated every 4.5 m: its height at the analytic
	# shoreline is not exactly OCEAN_Y. A flat two-triangle plane left a
	# hairline opening there, and its 24 km interpolants lost precision.
	# This one connected surface meets the actual terrain at the coast,
	# then returns to sea level across a narrow, fixed three-metre apron.
	_ocean_boundary_angles=_shoreline_angles()
	var segments:=_ocean_boundary_angles.size()
	var rings:Array[PackedVector3Array]=[]
	for ring in 3:
		var points:=PackedVector3Array()
		for index in segments:
			var angle:=_ocean_boundary_angles[index]
			var direction:=Vector2.from_angle(angle)
			var edge:=Coast.radius(angle)
			var distance:=edge-0.005 if ring==0 else (edge+3.0 if ring==1 else OCEAN_VISUAL_HALF)
			var point:=direction*distance
			var height:=Coast.OCEAN_Y
			if ring==0:
				height=_terrain.get_height(point.x,point.y)
			points.append(Vector3(point.x,height,point.y))
		rings.append(points)
	for ring in 2:
		for index in segments:
			var next:=(index+1)%segments
			for point in [rings[ring][index],rings[ring][next],rings[ring+1][index],rings[ring][next],rings[ring+1][next],rings[ring+1][index]]:
				tool.set_normal(Vector3.UP)
				tool.set_uv(Vector2(point.x,point.z)*0.01)
				tool.add_vertex(point)
	var area:=Area3D.new()
	area.name="FatalOcean"
	area.collision_layer=0
	area.collision_mask=2
	var ocean_shape:=BoxShape3D.new()
	ocean_shape.size=Vector3(1808,1,1808)
	var ocean_collision:=CollisionShape3D.new()
	ocean_collision.shape=ocean_shape
	ocean_collision.position=Vector3(0,Coast.OCEAN_Y-0.25,0)
	area.add_child(ocean_collision)
	area.body_entered.connect(_on_ocean_body_entered)
	add_child(area)
	var water:=MeshInstance3D.new()
	water.name="HorizonOcean"
	water.mesh=tool.commit()
	water.material_override=_ocean_material
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	for index in 4:
		var body:=StaticBody3D.new()
		body.name="TechnicalFarBoundary%d"%index
		var shape:=BoxShape3D.new()
		shape.size=Vector3(4,650,1800) if index<2 else Vector3(1800,650,4)
		var sign_value:float=-1 if index%2==0 else 1
		body.position=Vector3(sign_value*900,0,0) if index<2 else Vector3(0,0,sign_value*900)
		var collision:=CollisionShape3D.new()
		collision.shape=shape
		body.add_child(collision)
		add_child(body)

func _shoreline_angles()->PackedFloat64Array:
	# Split at every terrain triangle boundary as well as the visual angular
	# samples. Interpolating across a terrain crease otherwise leaves a gap
	# even with a dense ring. Each shoreline edge now lies on one ground face.
	var angles:Array[float]=[]
	const samples:=2048
	for index in samples:
		var low:=float(index)*TAU/float(samples)
		var high:=float(index+1)*TAU/float(samples)
		angles.append(low)
		var a:=Vector2.from_angle(low)*Coast.radius(low)
		var b:=Vector2.from_angle(high)*Coast.radius(high)
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			var first:float=a.dot(axis)
			var last:float=b.dot(axis)
			var threshold:float=(floorf(minf(first,last)/CartoonTerrain.GRID_STEP)+1.0)*CartoonTerrain.GRID_STEP
			while threshold<maxf(first,last):
				var left:=low
				var right:=high
				for _iteration in 24:
					var middle:=(left+right)*0.5
					var projection:float=(Vector2.from_angle(middle)*Coast.radius(middle)).dot(axis)
					if (projection<threshold)==(first<last):left=middle
					else:right=middle
				angles.append((left+right)*0.5)
				threshold+=CartoonTerrain.GRID_STEP
	angles.sort()
	var result:=PackedFloat64Array()
	for angle in angles:
		if result.is_empty() or angle-result[-1]>0.0000001:result.append(angle)
	return result

func _on_ocean_body_entered(body: Node3D) -> void:
	# A broad phase area covers bays too, but only the shared shoreline rule
	# may eliminate. Feet touching a dry low beach never count as ocean.
	if Coast.is_ocean(body.global_position): ocean_contact.emit(body)

func apply_state(data:Variant) -> void:
	var list:Array=data if data is Array else (data.get("figs",[]) if data is Dictionary else [])
	for entry in list:
		if not entry is Dictionary:continue
		var id:=int(entry.get("id",0))
		if not _figs.has(id):_create_fig(id,_vector(entry.get("position",[])))
		var previous_entry: Dictionary = _fig_states.get(id,{})
		var previous:String=str(previous_entry.get("state",""))
		var state:String=str(entry.get("state","healthy"))
		if not previous_entry.is_empty() and is_instance_valid(_player):
			var point := _vector(entry.get("position",[]))
			if _player.global_position.distance_squared_to(point) < 45.0*45.0:
				if state != previous and state in ["burning","charred"]:
					EventAudio.play_at(self,&"fig_ignited" if state == "burning" else &"fig_charred",point)
				elif int(entry.get("health",100)) < int(previous_entry.get("health",100)):
					EventAudio.play_at(self,&"fig_hit",point)
		_fig_states[id]=entry
		if previous!=state:
			var record:Dictionary=_figs[id]
			record.healthy.visible=state!="charred"
			record.charred.visible=state=="charred"
			record.energy.visible=state!="charred"
			record.fire.visible=state=="burning"
			FigSculpture.set_burning(record.healthy,state=="burning")
			(record.energy.material_override as ShaderMaterial).set_shader_parameter("burning",1.0 if state=="burning" else 0.0)

func _create_fig(id:int,point:Vector3) -> void:
	var tree:=Node3D.new()
	tree.name="MysticFig%d"%id
	tree.position=point
	add_child(tree)
	var healthy:=Models.fig_tree(false)
	var charred:=Models.fig_tree(true)
	tree.add_child(healthy)
	tree.add_child(charred)
	var slope := Vector2(_terrain.get_height(point.x+1.5,point.z)-_terrain.get_height(point.x-1.5,point.z),_terrain.get_height(point.x,point.z+1.5)-_terrain.get_height(point.x,point.z-1.5))/3.0
	FigSculpture.conform_roots(healthy,slope)
	FigSculpture.conform_roots(charred,slope)
	var quality_level:=int(_world.get("graphics_level")) if is_instance_valid(_world) and _world.get("graphics_level")!=null else 1
	FigSculpture.apply_draw_range(healthy,quality_level)
	FigSculpture.apply_draw_range(charred,quality_level)
	charred.hide()
	var body:=StaticBody3D.new()
	body.set_meta("fig_id",id)
	var shape:=CylinderShape3D.new()
	shape.radius=.85
	shape.height=6
	var collision:=CollisionShape3D.new()
	collision.shape=shape
	collision.position.y=3
	body.add_child(collision)
	tree.add_child(body)
	var energy:=MeshInstance3D.new()
	energy.mesh=_build_ground_ring(point)
	var material:=ShaderMaterial.new()
	material.shader=ENERGY_SHADER
	# 0.2.1: anel de cura mais vivo (destaca a árvore das outras).
	material.set_shader_parameter("energy_color",Color(0.74,0.30,1.0,0.85))
	energy.material_override=material
	energy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.add_child(energy)
	var flame:=MeshInstance3D.new()
	flame.mesh=_fire_mesh
	flame.position.y=3.8
	var fire_material:=ShaderMaterial.new()
	fire_material.shader=FIRE_SHADER
	flame.material_override=fire_material
	flame.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.hide()
	tree.add_child(flame)
	_figs[id]={"root":tree,"healthy":healthy,"charred":charred,"energy":energy,"fire":flame}

func _process(delta:float) -> void:
	_clock+=delta
	if _clock<.25 or not is_instance_valid(_player):return
	_clock=0
	var coast_distance := Coast.signed_distance(_player.global_position.x,_player.global_position.z)
	var volume:=clampf((coast_distance+50.0)/65.0,0,1)*sea_altitude_gain(_player.global_position)
	# 0.2.1: mar calmo de 20 s; 4 dB abaixo para ficar de fundo, sem estourar.
	_sea.volume_db=linear_to_db(maxf(.0001,volume)) - 27.5
	var atmosphere:Node=_world.get("atmosphere")
	if is_instance_valid(atmosphere):
		_ocean_material.set_shader_parameter("daylight",atmosphere.get_daylight())
		_ocean_material.set_shader_parameter("sun_direction",atmosphere.get_sun_direction())
	var nearest:=INF
	var burning:=false
	for id in _figs:
		var entry:Dictionary=_figs[id]
		var distance:float=_player.global_position.distance_to(entry.root.global_position)
		var state:=str(_fig_states.get(id,{}).get("state","healthy"))
		# 0.2.1: faíscas da aura só simulam perto (longe só o brilho e as flores aparecem).
		FigSculpture.Aura021.set_active((entry.healthy as Node3D).get_node_or_null("HealingAura") as Node3D,distance<AURA_ACTIVE_DISTANCE)
		if state=="burning" and distance<nearest:
			nearest=distance
			_fire.global_position=entry.root.global_position+Vector3.UP*3
			burning=distance<45
	if burning and not _fire.playing:_fire.play()
	elif not burning:_fire.stop()

## 0.2.1: o mar só é ouvido perto do chão/da água. Na nave do Battle Royale (110 m)
## e caindo alto ele fica mudo; volta suave ao descer abaixo de ~45 m.
func sea_altitude_gain(at:Vector3) -> float:
	var floor_y:=0.0
	if is_instance_valid(_terrain) and _terrain.has_method("get_height"):
		floor_y=maxf(float(_terrain.get_height(at.x,at.z)),0.0)
	return 1.0-smoothstep(18.0,45.0,at.y-floor_y)

static func _loop(source:AudioStreamWAV) -> AudioStreamWAV:
	var stream:=source.duplicate() as AudioStreamWAV
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
	return stream

static func _vector(raw:Variant) -> Vector3:
	if raw is Vector3:return raw
	if raw is Array and raw.size()>=3:return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
	return Vector3.ZERO


func _exit_tree() -> void:
	if is_instance_valid(_sea):_sea.stop()
	if is_instance_valid(_fire):_fire.stop()


func _clip_trail_polygon(polygon:Array[Vector2],a:Vector2,b:Vector2) -> Array[Vector2]:
	var result:Array[Vector2]=[]
	if polygon.is_empty():return result
	var edge:=b-a
	var previous:Vector2=polygon[-1]
	var previous_side:=edge.cross(previous-a)
	for point in polygon:
		var side:=edge.cross(point-a)
		if (side>=0)!=(previous_side>=0):
			result.append(previous.lerp(point,previous_side/(previous_side-side)))
		if side>=0:result.append(point)
		previous=point
		previous_side=side
	return result


func _build_ground_ring(origin:Vector3) -> ArrayMesh:
	# Halo projetado sobre os mesmos triângulos físicos, sem enterrar trechos.
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center:=Vector2(origin.x,origin.z)
	var grid:float=CartoonTerrain.GRID_STEP
	var half:float=CartoonTerrain.HALF_EXTENT
	for segment in 96:
		var first:=Vector2.from_angle(float(segment)*TAU/96.0)
		var second:=Vector2.from_angle(float(segment+1)*TAU/96.0)
		var ribbon:Array[Vector2]=[center+first*.60,center+first*8.0,center+second*8.0,center+second*.60]
		var low:Vector2=ribbon[0]
		var high:Vector2=ribbon[0]
		for point in ribbon:low=low.min(point);high=high.max(point)
		for z in range(maxi(0,floori((low.y+half)/grid)),mini(CartoonTerrain.GRID_CELLS-1,floori((high.y+half)/grid))+1):
			for x in range(maxi(0,floori((low.x+half)/grid)),mini(CartoonTerrain.GRID_CELLS-1,floori((high.x+half)/grid))+1):
				var at:=Vector2(x*grid-half,z*grid-half)
				for face in [[at,at+Vector2(grid,0),at+Vector2(0,grid)],[at+Vector2(grid,0),at+Vector2(grid,grid),at+Vector2(0,grid)]]:
					var polygon:Array[Vector2]=ribbon.duplicate()
					for edge in 3:polygon=_clip_trail_polygon(polygon,face[edge],face[(edge+1)%3])
					for fan in range(1,polygon.size()-1):
						var points:Array[Vector2]=[polygon[0],polygon[fan],polygon[fan+1]]
						if absf((points[1]-points[0]).cross(points[2]-points[0]))<.000001:continue
						if (points[1]-points[0]).cross(points[2]-points[0])<0:points.reverse()
						for point in points:
							var relative:=point-center
							var ratio:=clampf(relative.length()/8.0,0.0,1.0)
							tool.set_uv(Vector2(float(segment)/96.0,ratio))
							tool.set_normal(Vector3.UP)
							tool.add_vertex(Vector3(point.x-origin.x,_terrain.get_height(point.x,point.y)+.06-origin.y,point.y-origin.z))
	return tool.commit()
