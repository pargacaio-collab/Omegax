extends SceneTree
## Reproduz as falhas da 0.0.9 nas skins reais e nos estados de partida.

const Avatar = preload("res://scripts/skin_avatar.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const PlayerScene = preload("res://scenes/player.tscn")
const CameraScene = preload("res://scenes/camera_rig.tscn")
const RemoteScene = preload("res://scenes/remote_player.tscn")
const Profile = preload("res://scripts/profile_009.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)


func _frames() -> void:
	await process_frame
	await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	if not Profile.has_nick():
		Profile.create_nick("Gameplay_010")
	var stage := Node3D.new()
	root.add_child(stage)
	for skin in ["mr_shadow", "tuneco", "martin"]:
		var avatar := Avatar.new()
		avatar.set_skin(skin)
		stage.add_child(avatar)
		var gun := Gun.new()
		gun.audio_enabled = false
		avatar.add_child(gun)
		var model: Node3D = gun.get_node("Model")
		for weapon in Gun.WEAPON_IDS:
			gun.set_weapon(weapon)
			for pose in ["idle", "walk", "run", "crouch_idle", "crouch_walk", "jump"]:
				avatar.set_motion(0.0 if pose.ends_with("idle") else (5.2 if pose == "run" else 1.35), pose == "jump", pose.begins_with("crouch"))
				avatar.animation_player.play(pose, 0)
				avatar.animation_player.seek(avatar.animation_player.current_animation_length * 0.25, true)
				var right_ok := true
				var left_ok := true
				for pitch in [-0.7, 0.0, 0.7]:
					for reload in [0.0, 0.5]:
						gun.set_aim_pitch(pitch)
						gun.set_reload_progress(reload)
						gun._process(0)
						var hand: Node3D = avatar.get_node("Body/RightShoulder/Elbow/Hand")
						right_ok = right_ok and hand.global_position.distance_to(model.to_global(gun.get_grip_local_position("Right"))) < 0.014
						if weapon != "melee":
							var support: Node3D = avatar.get_node("Body/LeftShoulder/Elbow/Hand")
							left_ok = left_ok and support.global_position.distance_to(model.to_global(gun.get_grip_local_position("Left"))) < 0.014
				_check(right_ok, "%s/%s/%s: mão direita permanece na empunhadura." % [skin, weapon, pose])
				if weapon != "melee":
					_check(left_ok, "%s/%s/%s: mão esquerda apoia a arma também na skin real." % [skin, weapon, pose])
		avatar.animation_player.play("crouch_idle", 0)
		avatar.animation_player.seek(0.6, true)
		var head: Node3D = avatar.get_node("Body/Head")
		var foot: Node3D = avatar.get_node("Body/LeftHip/Knee/Foot")
		_check(head.position.y > 1.63, "%s: agachar mantém proporção do pescoço e coluna, sem esmagar a cabeça." % skin)
		_check(absf(foot.global_position.y - 0.045) < 0.006 and absf(foot.global_position.z) < 0.006,
				"%s: a sola agachada fica no chão, sem deslizar para trás." % skin)
		avatar.set_skin("martin" if skin != "martin" else "tuneco")
		avatar.set_motion(0, false, true)
		avatar.animation_player.advance(0)
		_check(avatar.animation_player.current_animation == "crouch_idle", "Trocar a skin durante agachamento conserva a postura.")
		avatar.free()
	var hidden := Gun.new()
	stage.add_child(hidden)
	hidden.set_enabled(false)
	hidden.set_locomotion(7.8, true)
	_check(not hidden.is_processing(), "A perspectiva oculta não executa callback de animação ou IK.")
	hidden.free()
	await _test_combat(stage)
	stage.queue_free()
	await _frames()
	await create_timer(0.20).timeout
	print("Gameplay 0.1.0: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures else 0)


func _test_combat(stage: Node3D) -> void:
	var session: Node = root.get_node("Session")
	var terrain := CartoonTerrain.new()
	stage.add_child(terrain)
	var player := PlayerScene.instantiate() as FlatPlayer
	stage.add_child(player)
	var camera := CameraScene.instantiate() as OrbitCamera
	stage.add_child(camera)
	var layer := CanvasLayer.new()
	stage.add_child(layer)
	var controls := MobileControls.new()
	layer.add_child(controls)
	player.configure(controls, camera, terrain)
	camera.configure(player, terrain)
	var combat_script: Script = load("res://scripts/online_world.gd")
	var online: Node3D = combat_script.new()
	stage.add_child(online)
	online.configure(player, terrain, camera, controls, layer)
	for index in 8:
		player._process(0.1)
	player.set_physics_process(false)
	for skin in ["mr_shadow", "tuneco", "martin"]:
		player.apply_cosmetics(skin, "classic", "circuit")
		online.play_emote("fusion_011")
		_check(not online._gun.visible and player.is_emoting(), "Emote esconde equipamento antes da troca.")
		online.select_weapon("melee")
		_check(not player.is_emoting() and online._active_emote.is_empty() and online._gun.is_visible_in_tree(),
				"%s: selecionar ferramenta após emote cancela a dança e mostra a lâmina." % skin)
		_check(online._gun.get_node("Model/Blade").is_visible_in_tree(), "A geometria real da lâmina equipada aparece em terceira pessoa.")
		camera.set_first_person(true)
		for frame in 12:
			camera._process(0.05)
		online._update_viewmodels()
		_check(online._view_gun.get_node("Model/Blade").is_visible_in_tree() and not online._gun.visible,
				"%s: ferramenta e mãos locais aparecem em primeira pessoa." % skin)
		online.play_emote("shuffle_011")
		_check(not camera.is_first_person(), "O emote sai da primeira pessoa para mostrar o personagem.")
		for frame in 12:
			camera._process(0.05)
		online._update_viewmodels()
		_check(player.mannequin.is_visible_in_tree(), "O personagem e seu emote ficam visíveis durante a câmera de terceira pessoa.")
		online.play_emote("fusion_011")
		_check(not camera.is_first_person(), "Trocar livremente de emote mantém a câmera de apresentação.")
		online.play_emote("")
		_check(not player.is_emoting() and camera.is_first_person(), "PARAR restaura a perspectiva de primeira pessoa escolhida antes do primeiro emote.")
		for frame in 12:
			camera._process(0.05)
		online._update_viewmodels()
		_check(online._view_gun.is_visible_in_tree(), "A ferramenta retorna com a câmera, sem precisar mover ou trocar novamente.")
		online.play_emote("robot_011")
		player.mannequin.animation_player.advance(4.0)
		online._process(0)
		online.stop_emote()
		_check(not player.is_emoting() and online._active_emote.is_empty() and camera.is_first_person(),
				"Parar a nova dança em loop restaura a câmera, os braços e o equipamento.")
		camera.set_first_person(false)
		for frame in 12:
			camera._process(0.05)
		online._update_viewmodels()
	online._solo_protection = 0
	online.apply_enemy_damage(100)
	var peer := RemoteScene.instantiate()
	peer.peer_id = 3
	online.add_child(peer)
	peer.set_snapshot(Vector3(5, 0, 0), 0, 0, 100, true, 0)
	online._remotes[3] = peer
	session.room_code = "TEST010"
	session.peer_id = 1
	for mode in ["explore", "zombies"]:
		session.game_mode = mode
		online.spectate_next()
		_check(online._spectating_peer == 0 and not camera.is_spectating(), mode + ": morte não entra em espectador.")
	session.game_mode = "pvp"
	online.spectate_next()
	_check(online._spectating_peer == 3 and camera.is_spectating(), "PVP online mantém espectador funcional.")
	session.room_code = ""
	session.peer_id = 0
	session.game_mode = "explore"
	online._tick_solo_health(3.1)
	_check(not online.is_local_alive(), "A morte aguarda o pedido de renascer após a contagem.")
	online.request_respawn()
	_check(online.is_local_alive() and online._solo_health == 100 and player.is_physics_processing() and not camera.is_spectating(),
			"Renascer no modo exploração restaura vida, câmera e física.")
	online._gun.stop_sounds()
	online._view_gun.stop_sounds()
	await _frames()
