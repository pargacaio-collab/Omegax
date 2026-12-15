extends SceneTree
## Reproduz os erros de cadência distintos da simulação e pacotes atrasados.
const Motion = preload("res://scripts/flight_motion_012.gd")
const PlayerScene = preload("res://scenes/player.tscn")
const RemoteScene = preload("res://scenes/remote_player.tscn")
const CameraScene = preload("res://scenes/camera_rig.tscn")
const Controls = preload("res://scripts/mobile_controls.gd")
class FlatTerrain extends CartoonTerrain:
	func get_height(_x: float,_z: float) -> float: return 0.0
	func get_normal(_x: float,_z: float) -> Vector3: return Vector3.UP
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func run() -> void:
	var world := Node3D.new();root.add_child(world)
	var terrain := FlatTerrain.new();world.add_child(terrain)
	var controls := Controls.new();root.add_child(controls)
	var player := PlayerScene.instantiate();world.add_child(player)
	var camera := CameraScene.instantiate();world.add_child(camera)
	player.configure(controls,camera,terrain);camera.configure(player,terrain)
	player.set_flight_state("fall",Vector3(0,1000,0),Vector3.DOWN,true)
	var config: Dictionary = player.flight_config
	var server_velocity := Vector3.DOWN
	var server_position := Vector3(0,1000,0)
	var previous: Vector3 = player.global_position
	var largest_step := 0.0
	var largest_error := 0.0
	var previous_vertical := -1.0
	var largest_brake := 0.0
	for frame in 180:
		if frame == 90:
			player.set_flight_state("glide",server_position,server_velocity,true)
		if frame%6 == 0:
			server_velocity=Motion.advance(server_velocity,Vector2.ZERO,frame>=90,0.1,config)
			server_position += server_velocity*0.1
			player.set_flight_state("glide" if frame>=90 else "fall",server_position,server_velocity,true)
		await physics_frame
		await process_frame
		largest_step=maxf(largest_step,player.global_position.distance_to(previous))
		largest_error=maxf(largest_error,player.global_position.distance_to(server_position))
		if frame>90: largest_brake=maxf(largest_brake,player.velocity.y-previous_vertical)
		previous=player.global_position;previous_vertical=player.velocity.y
	check(largest_step<0.85,"Queda60Hz+autoridade10Hz não teleporta: maior passo "+str(largest_step))
	check(largest_error<4.5,"Predição e autoridade convergem sem divergência persistente: "+str(largest_error))
	check(largest_brake<0.6,"Abertura do planador freia a velocidade gradualmente: "+str(largest_brake))
	check(absf(player.velocity.y+float(player.flight_config.glide_descend))<0.02,"Velocidade final de planagem respeita a configuração compartilhada.")
	var before: Vector3 = player.global_position
	player.set_flight_state("ground",before+Vector3(3,-2,0))
	check(player.global_position.is_equal_approx(before),"Confirmação de pouso atrasada não teletransporta.")
	check(player.is_flight_landing_settling(),"Pouso bloqueia correções genéricas antigas por0.6s.")
	for _frame in 40: await physics_frame
	check(not player.is_flight_landing_settling(),"Proteção de pouso termina e não desativa a autoridade indefinidamente.")
	var remote: RemotePlayer = RemoteScene.instantiate();world.add_child(remote)
	remote.set_flight_state("fall",false);remote.set_flight_motion(Vector3(3,-36,0))
	remote.set_snapshot(Vector3(0,200,0),0,3,100,true,1)
	remote.set_process(false)
	var remote_previous: Vector3=remote.global_position
	var remote_max_step := 0.0
	for frame in 60:
		if frame==10: remote.set_snapshot(Vector3(50,194,0),0,3,100,true,1)
		remote._process(1.0/60.0)
		remote_max_step=maxf(remote_max_step,remote.global_position.distance_to(remote_previous))
		remote_previous=remote.global_position
	check(remote_max_step<0.9,"Réplica sob perda de pacotes não salta50metros: maior passo "+str(remote_max_step))
	check(remote.has_flight_snapshot_owner(),"Réplica BR usa um único fluxo de posição.")
	for skin in ["mr_shadow","tuneco","martin","kuro","maino"]:
		player.apply_cosmetics(skin)
		var avatar: Node3D=player.mannequin
		avatar.set_air_pose("fall")
		for _frame in 8: avatar._process(0.05)
		var head: int=avatar._skeleton.find_bone("Head")
		var hips: int=avatar._skeleton.find_bone("Hips")
		var head_point: Vector3=avatar._model_to_avatar*avatar._last_poses[head].origin
		var hips_point: Vector3=avatar._model_to_avatar*avatar._last_poses[hips].origin
		var torso: Vector3=head_point-hips_point
		check(absf(torso.y)<0.48 and absf(torso.z)>0.42,"Queda com corpo horizontal e pernas alinhadas: "+skin)
		var fall_weight: float=avatar._freefall_weight
		avatar.set_air_pose("glide");avatar._process(1.0/60.0)
		check(absf(fall_weight-avatar._freefall_weight)<0.07,"Transição de queda para planador com blending: "+skin)
		for _frame in 24: avatar._process(1.0/60.0)
		check(avatar._last_poses.all(func(t):return t.origin.is_finite() and t.basis.is_finite()),"Rig estável na transição: "+skin)
	world.queue_free();controls.queue_free();await process_frame;await create_timer(0.15).timeout
	print("Voo patch2: ",checks-failures,"/",checks," verificações aprovadas.")
	quit(1 if failures else 0)
