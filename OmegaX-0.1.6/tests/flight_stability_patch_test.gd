extends SceneTree
## Regressão do transporte real: passageiros ocultos, lente completa e reconciliação contínua.
const PlayerScene = preload("res://scenes/player.tscn")
const RemoteScene = preload("res://scenes/remote_player.tscn")
const CameraScene = preload("res://scenes/camera_rig.tscn")
const Controls = preload("res://scripts/mobile_controls.gd")
const Presentation = preload("res://scripts/flight_presentation_012.gd")
class FlatTerrain extends CartoonTerrain:
	func get_height(_x: float, _z: float) -> float: return 0.0
	func get_normal(_x: float, _z: float) -> Vector3: return Vector3.UP
class AerialStub extends Node:
	var aerial := false
	func set_aerial_view(active: bool) -> void: aerial = active
class WorldStub extends Node3D:
	var player: FlatPlayer
	var controls: MobileControls
	var terrain: CartoonTerrain
	var camera_rig: OrbitCamera
	var match_ui: Node
	var world_environment: Node
	var environment: Node
class CombatStub extends Node:
	var _remotes: Dictionary = {}
var failures := 0
var checks := 0
var world: WorldStub
var flight: Node3D
var remote: RemotePlayer
var capture := false
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func snapshot(state: String, point: Vector3, clock := 0.0) -> Dictionary:
	var entries: Array = [{"id":2,"bot":false,"alive":true,"skin":"kuro","health":100,"position":[point.x,point.y,point.z],"velocity":[0,-6 if state == "glide" else -18,0],"flight_state":state,"weapon_id":"rifle"}]
	for index in 25:
		var offset := Vector3(index*0.1,0,0) if state=="ship" else Vector3(cos(float(index)*TAU/25.0)*(22+index),-float(index%4)*2,sin(float(index)*TAU/25.0)*(22+index))
		entries.append({"id":100001+index,"bot":true,"alive":true,"skin":["mr_shadow","tuneco","martin","kuro","maino"][index%5],"health":100,"position":[point.x+offset.x,point.y+offset.y,point.z+offset.z],"velocity":[0,0,-14],"flight_state":state,"weapon_id":"rifle"})
	entries.append({"id":7,"bot":false,"alive":true,"health":100,"position":[point.x,point.y,point.z],"flight_state":state,"weapon_id":"rifle"})
	return {"phase":"transport" if state=="ship" else "active","elapsed":clock,"server_time":clock,"route":{"start":[0,90,0],"end":[0,90,-350],"position":[point.x,90,point.z],"speed":14.0,"jump_enabled":true},"participants":entries}
func step(count: int) -> void:
	for _i in count:
		flight._process(1.0/60.0)
		world.camera_rig._process(1.0/60.0)
func save_capture(name: String) -> void:
	if not capture: return
	for _i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var folder := "/tmp/omega-flight-verification/captures"
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder+"/"+name+".png")
	print("CAPTURE ",folder+"/"+name+".png")
func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	root.size = Vector2i(1280,720)
	world = WorldStub.new(); root.add_child(world)
	world.terrain = FlatTerrain.new(); world.add_child(world.terrain)
	world.controls = Controls.new(); root.add_child(world.controls)
	world.player = PlayerScene.instantiate(); world.add_child(world.player)
	world.camera_rig = CameraScene.instantiate(); world.add_child(world.camera_rig)
	world.player.configure(world.controls,world.camera_rig,world.terrain)
	world.camera_rig.configure(world.player,world.terrain)
	world.camera_rig.camera.make_current()
	world.world_environment = AerialStub.new(); world.add_child(world.world_environment)
	world.environment = world.world_environment
	var combat := CombatStub.new(); world.add_child(combat)
	remote = RemoteScene.instantiate(); remote.peer_id = 7; world.add_child(remote)
	remote.set_snapshot(Vector3(0,90,0),0,0,100,true,0)
	combat._remotes[7] = remote
	flight = Presentation.new(); world.add_child(flight); flight.configure(world,null,combat)
	world.player.set_physics_process(false)
	world.camera_rig.set_process(false)
	flight.set_process(false); flight.set_physics_process(false)
	var environment := WorldEnvironment.new(); world.add_child(environment)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("87B3CC")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color.WHITE; env.ambient_light_energy = 0.8
	environment.environment = env
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45,-30,0); sun.light_energy = 1.5; world.add_child(sun)
	var ground := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size=Vector2(900,900); ground.mesh=plane
	var material := StandardMaterial3D.new(); material.albedo_color=Color("557C4C"); ground.material_override=material; world.add_child(ground)
	flight.apply_snapshot(snapshot("ship",Vector3(0,90,0)))
	step(100)
	await physics_frame
	await physics_frame
	check(not world.player.mannequin.visible and not world.player.contact_shadow.visible,"Passageiro local e sombra ficam ocultos no transporte.")
	var bots_hidden := true
	for id in flight.battle_actors.actors:
		var bot: RemotePlayer = flight.battle_actors.actors[id]
		bots_hidden = bots_hidden and not bot.mannequin.visible and not bot.gun.visible and not bot.get_node("ContactShadow").visible and not bot._life_active
	check(flight.battle_actors.actors.size()==25 and bots_hidden,"Os 25 bots embarcados ocultam corpo, arma, sombra e ciclo de vida.")
	check(not remote.mannequin.visible and not remote.gun.visible and not remote.get_node("ContactShadow").visible and not remote._life_active,"Humano remoto embarcado não produz sobreposição nem materialização.")
	check(flight.has_method("get_actor") and flight.get_actor(2)==world.player and flight.get_actor(7)==remote and flight.get_actor(100001)==flight.battle_actors.actors[100001],"Espectador resolve jogador local, humano remoto e bot no mesmo contrato.")
	check(world.camera_rig.has_method("set_transport_target"),"Câmera fornece alvo exclusivo de transporte.")
	check(absf(world.camera_rig.camera.fov-68)<0.4,"Transporte usa FOV 68 para enquadrar a nave.")
	var framed := true
	for x in [-8.2,8.2]:
		for y in [-1.8,2.0]:
			for z in [-11.6,11.6]:
				framed = framed and world.camera_rig.camera.is_position_in_frustum(flight.ship.to_global(Vector3(x,y,z)))
	check(framed,"Toda a nave cabe na imagem, inclusive proa, asas e propulsores.")
	await save_capture("01-transporte-real-25-bots-ocultos")
	var previous: Vector3 = flight.ship.global_position
	var transport_origin: Vector3 = previous
	var transport_time: float = flight._render_server_time
	var monotonic := true
	var bounded := true
	for frame in 120:
		if frame%6==0:
			flight.apply_snapshot(snapshot("ship",transport_origin+Vector3(0,0,-float(frame)*14.0/60.0),transport_time+float(frame)/60.0))
		step(1)
		var now: Vector3 = flight.ship.global_position
		monotonic = monotonic and now.z <= previous.z+0.02
		bounded = bounded and now.distance_to(previous)<1.0
		previous = now
	check(monotonic and bounded,"Snapshots a 10 Hz não causam retorno ou salto na trajetória da nave.")
	flight.apply_snapshot(snapshot("fall",Vector3(0,125,-30),transport_time+3.0))
	check(world.player.mannequin.visible and remote.mannequin.visible,"Saltar revela imediatamente os avatares local e remoto.")
	world.player.global_position = Vector3(0,120,-30)
	var before: Vector3 = world.player.global_position
	flight.apply_snapshot(snapshot("fall",Vector3(0,123,-30),transport_time+3.1))
	check(world.player.global_position.distance_to(before)<0.2,"Snapshot atrasado corrige a queda sem teletransportar a câmera.")
	for _i in 120: world.player._physics_process(1.0/60.0)
	check(world.player.global_position.is_finite() and world.player.velocity.y>=-36.01,"Predição de queda permanece finita e respeita a velocidade terminal.")
	flight.apply_snapshot(snapshot("glide",world.player.global_position,transport_time+5.0))
	world.player.mannequin.rotation.y=1.1
	step(100)
	check(world.player.mannequin.visible and flight.glider.visible,"Planagem mostra uma skin e um planador.")
	check(absf(angle_difference(flight.glider.global_rotation.y,world.player.mannequin.global_rotation.y))<0.03,"Planador acompanha a orientação da skin local.")
	await save_capture("02-planagem-real")
	for id in ["mr_shadow","tuneco","martin","kuro","maino"]:
		world.player.apply_cosmetics(id)
		check(world.player.mannequin.get_children().filter(func(n):return n.name=="SkinnedModel").size()==1 and world.player.mannequin.find_children("*","Skeleton3D",true,false).size()==1,"Trocar para "+id+" preserva exatamente um modelo e um rig.")
	var observed := flight.get_actor(100001) as Node3D
	observed.rotation.y=1.2
	var camera_before: Vector3 = world.camera_rig.global_position
	world.camera_rig.set_spectator_target(observed)
	check(world.camera_rig.global_position.distance_to(camera_before)<0.01,"Troca do alvo espectador inicia uma transição sem corte.")
	step(240)
	check(absf(angle_difference(world.camera_rig.rotation.y,observed.global_rotation.y))<0.25,"Espectador acompanha o rumo observado e mantém o horizonte nivelado.")
	var ground_snapshot:=snapshot("ground",Vector3(0,20,-30),transport_time+6.0)
	for actor in ground_snapshot.participants:
		if int(actor.id)==7:actor.motion=2
	flight.apply_snapshot(ground_snapshot)
	check(remote._flight_state=="ground" and remote._motion==2,"Humano BR pousado usa caminhada recebida em vez de salto permanente.")
	for actor in ground_snapshot.participants:
		if int(actor.id)==7:actor.motion=0
	ground_snapshot.server_time=transport_time+6.1
	flight.apply_snapshot(ground_snapshot)
	check(remote._motion==0,"Snapshot terrestre permite idle após caminhar sem disputa de transformações.")
	print("Estabilidade do voo patch: ",checks-failures,"/",checks," verificações aprovadas.")
	world.controls.queue_free(); world.queue_free()
	await process_frame
	var event_audio := root.get_node_or_null("EventAudio014")
	if is_instance_valid(event_audio): event_audio.clear()
	await create_timer(0.15).timeout
	quit(1 if failures else 0)
