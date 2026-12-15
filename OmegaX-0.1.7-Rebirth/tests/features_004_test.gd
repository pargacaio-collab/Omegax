extends SceneTree
const Fixture = preload("res://tests/session_fixture.gd")
## Integração local da versão 0.0.4; snapshots/RPCs recebidas sem abrir sockets.

var checks: int = 0
var failures: int = 0
var session: Node
var game: Node3D
var world: Node3D
var camera_rig: OrbitCamera
var sounds: Dictionary = {&"shot": 0, &"reload": 0, &"empty": 0}


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func step_views(count: int = 45) -> void:
	# Controlador/câmera reais, com relógio determinístico e sem envio de rede.
	for tick in range(count):
		camera_rig._process(1.0 / 60.0)
		world._process(1.0 / 60.0)


func sound_event(kind: StringName) -> void:
	sounds[kind] = int(sounds.get(kind, 0)) + 1


func run() -> void:
	session = root.get_node("Session")
	set_meta("view_distance", 120.0)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for tick in range(8):
		await physics_frame
	await process_frame
	world = game.online_world
	camera_rig = game.camera_rig
	world.set_process(false)
	camera_rig.set_process(false)
	game.player.set_physics_process(false)
	world._gun.weapon_sound.connect(sound_event)
	world._view_gun.weapon_sound.connect(sound_event)
	check(world._view_gun.get_parent() == camera_rig.camera, "Arma de primeira pessoa pertence à lente local.")
	check(game.player.mannequin.visible and world._gun.visible and not world._view_gun.visible, "Solo inicia com corpo e arma de terceira pessoa.")
	check(game.find_children("*", "Camera3D", true, false).size() == 1, "A cena cria apenas uma câmera local.")
	game.controls.perspective_toggled.emit()
	step_views()
	check(camera_rig.is_first_person() and world._view_gun.visible, "Botão da interface ativa a primeira pessoa e sua arma.")
	check(not game.player.mannequin.visible and not world._gun.visible, "Primeira pessoa oculta o corpo e a arma externa locais.")
	game.controls.aim_held = true
	step_views()
	check(camera_rig.is_aiming() and absf(camera_rig.camera.fov - 45.0) < 0.02, "Segurar Mira aplica ADS na primeira pessoa.")
	check(world._view_gun._aiming and world._gun._aiming, "A pose das duas armas recebe o mesmo estado de mira.")
	game.controls.aim_held = false
	step_views()
	check(not camera_rig.is_aiming() and absf(camera_rig.camera.fov - 74.0) < 0.02, "Soltar Mira recupera o campo de visão da primeira pessoa.")
	game.controls.perspective_toggled.emit()
	game.controls.aim_held = true
	step_views()
	check(not camera_rig.is_first_person() and absf(camera_rig.camera.fov - 50.0) < 0.02, "Mira em terceira pessoa usa a câmera de ombro.")
	check(game.player.mannequin.visible and world._gun.visible and not world._view_gun.visible, "Retornar à terceira pessoa recupera o corpo e a arma externa.")
	check(camera_rig.spring_arm.position.x > 0.49, "ADS de terceira pessoa alcança o ombro direito.")
	game.controls.aim_held = false
	step_views()
	# Desde a 0.1.6 a câmera de quadril fica sobre o ombro (HIP_SHOULDER_OFFSET 0,5 m), não no centro.
	check(absf(camera_rig.camera.fov - 64.0) < 0.02 and absf(camera_rig.spring_arm.position.x - OrbitCamera.HIP_SHOULDER_OFFSET) < 0.01, "Soltar Mira recupera a órbita central.")
	# 0.1.5: plano de corte fixo (OrbitCamera.WORLD_CLIP_FAR) para nuvens/tempestade não serem cortadas;
	# a distância do menu controla só o orçamento de LOD. O contrato é o plano ficar estável.
	check(is_equal_approx(camera_rig.camera.far, OrbitCamera.WORLD_CLIP_FAR), "Visões e mira preservam a distância de renderização escolhida no menu.")

	for shot in range(5):
		check(world._try_fire(), "Tiro solo com munição deve disparar.")
	check(world._ammo == 25 and world._hud._ammo_label.text == "25 / 90", "Cinco tiros deixam 25 / 90 na HUD.")
	check(sounds[&"shot"] == 5, "Cada tiro solo emite exatamente um evento sonoro local.")
	game.controls.reload_requested.emit()
	check(world._reloading and not world._try_fire() and world._ammo == 25, "Botão de recarga bloqueia disparos sem consumir munição.")
	world._tick_reload(0.01)
	check(sounds[&"reload"] == 1, "Recarga manual emite som uma única vez.")
	world._tick_reload(RoomRegistry.RELOAD_TIME + 0.1)
	world._update_ammo_hud()
	check(not world._reloading and world._ammo == 30 and world._hud._ammo_label.text == "30 / 85", "A recarga completa o carregador e desconta cinco balas da reserva.")
	world.request_reload()
	world._tick_reload(0.1)
	check(not world._reloading and sounds[&"reload"] == 1, "Pedir recarga com carregador cheio não toca som nem inicia ação.")
	for shot in range(30):
		check(world._try_fire(), "O carregador cheio permite exatamente seus 30 tiros.")
	check(world._ammo == 0 and world._reloading and not world._try_fire(), "Último tiro inicia recarga automática e bloqueia novos disparos.")
	check(sounds[&"shot"] == 35 and sounds[&"empty"] == 1, "Carregador vazio toca clique seco uma vez após o último tiro.")
	world._tick_reload(0.06)
	check(sounds[&"reload"] == 1, "Recarga automática respeita pausa antes de seu som.")
	world._tick_reload(0.07)
	check(sounds[&"reload"] == 2, "Som de recarga automática começa após o clique seco.")
	world._tick_reload(2.0)
	world._update_ammo_hud()
	check(world._ammo == 30 and not world._reloading, "Recarga automática solo reabastece o carregador.")

	# O domínio produz os mesmos snapshots que o servidor, sem transporte UDP.
	var rules := RoomRegistry.new()
	rules.configure(game.terrain.get_height)
	var code: String = rules.create_room(2, 0.0).code
	rules.join_room(3, code, 0.0)
	session.peer_id = 2
	session.room_code = code
	session._apply_states(Fixture.states(rules.snapshot(code, 2.0)))
	game.player.set_physics_process(false)
	check(world._remotes.size() == 1 and world._hud._count_label.text.contains("2 / 32"), "Snapshot online cria o amigo e atualiza jogadores conectados.")
	var remote: RemotePlayer = world._remotes[3]
	check(not remote.gun.audio_enabled, "Arma remota mantém áudio desativado: os sons são locais.")
	camera_rig.toggle_perspective()
	for tick in range(45):
		camera_rig._process(1.0 / 60.0)
	world._update_viewmodels()
	check(camera_rig.is_first_person() and world._view_gun.visible and not game.player.mannequin.visible, "Primeira pessoa funciona também com a sala ativa.")
	check(game.find_children("*", "Camera3D", true, false).size() == 1, "Avatares remotos e a arma de visão não criam câmeras extras.")
	check(remote.mannequin.visible and remote.gun.visible, "A visão local não oculta corpo e arma do amigo.")

	# Duas previsões aguardam ACK: a primeira confirmação não pode devolver o segundo tiro.
	world._pending_shots.assign([101, 102])
	session._apply_weapon(Fixture.weapon(29, false, 0.0, world._generation, 101))
	check(world._ammo == 28 and world._pending_shots.size() == 1, "ACK parcial mantém o segundo tiro previsto descontado.")
	session._apply_weapon(Fixture.weapon(28, false, 0.0, world._generation, 102))
	check(world._ammo == 28 and world._pending_shots.is_empty(), "ACK completo remove previsões sem devolver munição.")
	# Estado de pedido em trânsito: relógio local não autoriza concluir recarga online.
	world._reloading = true
	world._reload_pending = true
	world._reload_remaining = RoomRegistry.RELOAD_TIME
	world._tick_reload(RoomRegistry.RELOAD_TIME + 1.0)
	check(world._reloading and not world._try_fire() and world._ammo == 28, "Recarga online continua bloqueada enquanto o servidor não confirmar.")
	session._apply_weapon(Fixture.weapon(28, true, 0.6, world._generation, 102))
	check(world._reloading and not world._reload_pending and absf(world._reload_remaining - 0.6) < 0.001, "Estado autoritativo confirma o início e o tempo de recarga.")
	world._tick_reload(1.0)
	check(world._reloading and not world._try_fire(), "Mesmo após o relógio zerar, a recarga online aguarda confirmação final.")
	session._apply_weapon(Fixture.weapon(30, false, 0.0, world._generation, 102))
	check(not world._reloading and world._ammo == 30, "Confirmação final do servidor libera o carregador completo.")
	world._reloading = true
	world._reload_pending = true
	world._reload_request_id = 23
	world._reload_remaining = 1.6
	session._handle_message({"type": "reload_ack", "request_id": 22, "weapon": Fixture.weapon(30, false, 0.0, world._generation, 102)})
	check(world._reloading and world._reload_pending, "ACK de outro pedido não pode cancelar a recarga em trânsito.")
	session._handle_message({"type": "reload_ack", "request_id": 23, "weapon": Fixture.weapon(30, false, 0.0, world._generation, 102)})
	check(not world._reloading and not world._reload_pending and world._ammo == 30,
			"Rejeição explícita de recarga cheia encerra o pedido correto sem travar o jogador.")

	world._reloading = true
	world._reload_remaining = 0.8
	var target: Vector3 = (rules.get_state(2).position - rules.get_state(3).position).normalized()
	for shot in range(4):
		rules.shoot(3, target, shot, 2.0 + float(shot) * 0.4)
	session._apply_states(Fixture.states(rules.snapshot(code, 3.3)))
	check(not world._alive and not world._reloading and world._ammo == 0, "Morte online cancela recarga e esvazia a HUD local.")
	check(not world._view_gun.visible and not game.player.mannequin.visible and not world._gun.visible, "Morte oculta as duas armas e o corpo local.")
	check(not world._try_fire() and not camera_rig.is_aiming(), "Jogador morto não pode disparar e sai da mira.")
	rules.tick(6.3)
	session._apply_states(Fixture.states(rules.snapshot(code, 6.3)))
	game.player.set_physics_process(false)
	check(world._alive and world._generation == 1 and world._ammo == 30 and not world._reloading, "Respawn renova geração e carregador, sem recarga pendente.")
	check(camera_rig.is_first_person() and world._view_gun.visible and not game.player.mannequin.visible, "Respawn preserva primeira pessoa e recupera sua arma.")
	# 0.1.5: plano de corte fixo (OrbitCamera.WORLD_CLIP_FAR) para nuvens/tempestade não serem cortadas;
	# a distância do menu controla só o orçamento de LOD. O contrato é o plano ficar estável.
	check(is_equal_approx(camera_rig.camera.far, OrbitCamera.WORLD_CLIP_FAR) and game.find_children("*", "Camera3D", true, false).size() == 1, "Respawn preserva distância de renderização e a única câmera.")
	session._apply_weapon(Fixture.weapon(0, true, 1.0, 0, 999))
	check(world._ammo == 30 and not world._reloading, "Estado atrasado da geração anterior não altera a arma após respawn.")
	world._leaving = true
	session.leave_room()
	game.queue_free()
	await process_frame
	# O mixer de áudio libera os playbacks em sua própria thread.
	await create_timer(0.1).timeout
	# O mixer libera playbacks interrompidos em outra thread antes de encerrar.
	await create_timer(0.30).timeout
	print("Integração 0.0.4: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets; headless).")
	quit(1 if failures > 0 else 0)
