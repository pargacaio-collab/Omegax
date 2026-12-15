extends SceneTree
## Exercises actual viewport input and the main-scene spectator after authority death.
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
var world: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func frames(count: int = 2) -> void:
	for index in count: await process_frame
func touch(point: Vector2, pressed: bool, index: int = 41) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point; event.index = index; event.pressed = pressed
	root.push_input(event,true)
func drag(point: Vector2, relative: Vector2, index: int = 41) -> void:
	var event := InputEventScreenDrag.new()
	event.position = point; event.relative = relative; event.index = index
	root.push_input(event,true)
func run() -> void:
	root.size = Vector2i(1280,720)
	set_meta("graphics_quality","economy"); set_meta("grass_quality",0)
	if not Profile.has_nick(): Profile.create_nick("OrbitAudio")
	var session: Node = root.get_node("Session")
	session.set_game_mode("battle_royale")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	await frames(3)
	var bridge: Node = world.battle
	bridge.set_process(false); bridge.rules.phase = "active"; bridge.elapsed = 49.0
	for id in bridge.rules.actors:
		bridge.rules.actors[id].flight_state = "ground"
		bridge.registry.get_state(id).protected_until = 0.0
	bridge.registry.damage_player(2,100,bridge.elapsed,100001)
	bridge._process(.11)
	await frames()
	world.spectator._process(1.1)
	var rig: Node3D = world.camera_rig
	var actor: Node3D = world.flight.get_actor(100001)
	check(rig.get_spectator_target() == actor,"Observa a entidade real do eliminador")
	check(world.controls.input_blocked,"Os controles de combate continuam bloqueados")
	check(rig._listener.is_current(),"Ouvido espacial explícito é atual durante espectação")
	rig._process(.1)
	check(rig._listener.global_position.distance_to(actor.global_position + Vector3.UP*1.5) < .01,"Ouvido acompanha cabeça observada em vez do corpo morto")
	var original_rotation := actor.rotation
	var prior_yaw: float = rig._target_yaw
	# Event goes through viewport GUI, not a direct camera.add_look shortcut.
	touch(Vector2(400,300),true); await frames()
	drag(Vector2(510,300),Vector2(110,0)); await frames()
	touch(Vector2(510,300),false); await frames()
	check(absf(angle_difference(prior_yaw,rig._target_yaw)) > .1,"Arrasto real de touch gira a câmera apesar de MobileControls bloqueado")
	var orbit_yaw: float = rig._target_yaw
	for index in 25: rig._process(.1)
	check(absf(angle_difference(orbit_yaw,rig._target_yaw)) < .001,"Direção escolhida permanece após expirar antigo recentralizador")
	var turned := 0.0
	for index in 4:
		var previous: float = rig._target_yaw
		touch(Vector2(400,300),true)
		drag(Vector2(400,300),Vector2(-PI/(2.0*rig.look_sensitivity*rig.camera_sensitivity),0))
		touch(Vector2(400,300),false)
		turned += absf(angle_difference(previous,rig._target_yaw))
	check(absf(turned-TAU) < .01,"Touch permite órbita completa360° sem limite horizontal")
	touch(Vector2(400,300),true); drag(Vector2(400,300),Vector2(0,-100000)); touch(Vector2(400,300),false)
	check(is_equal_approx(rig._target_pitch,deg_to_rad(55)),"Pitch superior é limitado sem inverter horizonte")
	touch(Vector2(400,300),true); drag(Vector2(400,300),Vector2(0,100000)); touch(Vector2(400,300),false)
	check(is_equal_approx(rig._target_pitch,deg_to_rad(-75)),"Pitch inferior é limitado")
	check(actor.rotation.is_equal_approx(original_rotation),"Órbita não controla nem gira personagem observado")
	var audio: Node3D = world.online_world._world_audio
	check(audio._observer == actor,"Áudio seleciona o mesmo ator da câmera")
	check(not world.movement_audio.enabled,"Foley do corpo morto está desativado")
	check(world.world_environment._player == actor,"Oceano e fogo usam posição observada")
	check(world.stage_one.presentation._observer == actor,"Baús e explosões usam posição observada")
	check(world.settlements._audio._player == actor,"Ambiência das casas acompanha observado")
	# A legitimate shot event produces one positional sound; far sounds are culled.
	var origin := actor.global_position + Vector3.UP*1.4
	var before := int(audio.played.get("shot",0))
	var shot := {"event_id":"patch2-observed-shot","shooter":100001,"weapon_id":"rifle","origin":origin,"end":origin+Vector3.FORWARD*10,"damage":0}
	world.online_world._on_shot(shot)
	check(int(audio.played.get("shot",0)) == before+1,"Disparo autoritativo do observado realmente inicia áudio")
	world.online_world._on_shot(shot)
	check(int(audio.played.get("shot",0)) == before+1,"Evento de disparo duplicado não duplica som")
	var voice: AudioStreamPlayer3D = audio._voices[posmod(audio._cursor-1,audio.VOICES)]
	check(voice.playing and voice.stream != null and voice.bus == &"SFX","Voz espacial reproduz recurso de arma no volumeSFX existente")
	check(voice.global_position.distance_to(origin) < .01,"Som nasce na origem do disparo")
	var distant := shot.duplicate(true); distant.event_id = "far-shot"; distant.origin = origin+Vector3(200,0,0)
	audio.play_shot(distant)
	check(int(audio.played.get("shot",0)) == before+1,"Disparo fora da distância de audição não vira som global")
	var reload_before := int(audio.played.get("reload",0))
	world.online_world.handle_stage_event({"kind":"reload_started","player":100001,"weapon_id":"rifle","position":origin})
	check(int(audio.played.get("reload",0)) == reload_before+1,"Recarga confirmada reproduz áudio do bot observado")
	var step_before := int(audio.played.get("step",0))
	actor._flight_state = "ground"; actor._motion = 2
	audio._last_at = actor.global_position; audio._last_grounded = true; audio._step_distance = 0.0
	# Correndo (motion 2) a passada é a mesma do jogador local: 1,48 m (MovementAudio.stride_for_motion).
	actor.global_position += Vector3(.8,0,0); audio._process(.1)
	actor.global_position += Vector3(.8,0,0); audio._process(.1)
	check(int(audio.played.get("step",0)) == step_before+1,"Foley segue distância real percorrida pelo observado")
	check(audio._voices.size() == 10,"Pool fixo limita custo do áudio multiplayer")
	# The same camera path is used by real online/PVP remotes, not bot-only code.
	var replacement: Node3D = world.flight.get_actor(100002)
	rig.set_spectator_target(replacement)
	check(audio._observer == replacement and rig._listener.is_current(),"Troca de alvo transfere áudio/controle de órbita para qualquer réplica")
	rig.set_spectator_target(null)
	check(not rig._listener.is_current() and not world.movement_audio.enabled,"Saída restaura ouvinte e mantém foley do jogador morto desligado")
	world.queue_free(); await frames(3)
	print("Patch2 espectador áudio/órbita: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
