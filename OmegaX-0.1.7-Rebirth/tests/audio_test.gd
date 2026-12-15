extends SceneTree
## Verifica assets e eventos de áudio; o driver dummy não valida a audição.

class FlatTestTerrain:
	extends CartoonTerrain
	var wet: bool = false
	func get_height(_x: float, _z: float) -> float:
		return 0.0
	func get_normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP
	func is_water(_x: float, _z: float) -> bool:
		return wet
	func get_water_level(_x: float, _z: float) -> float:
		return 0.4 if wet else -INF
	func get_water_depth(_x: float, _z: float) -> float:
		return 0.4 if wet else 0.0

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func steps(count: int) -> void:
	for tick in count:
		await physics_frame
	await process_frame


func total_sounds(audio: MovementAudio) -> int:
	var count: int = 0
	for kind in audio._sound_counts:
		count += audio.get_sound_count(kind)
	return count


func run() -> void:
	var source_bytes: int = 0
	var all_pcm: bool = true
	var all_nonzero: bool = true
	var all_short: bool = true
	var all_headroom: bool = true
	var streams: Array[AudioStream] = []
	streams.append_array(MovementAudio.GRASS_STEPS)
	streams.append_array(MovementAudio.WATER_STEPS)
	streams.append_array(MovementAudio.WOOD_STEPS)
	streams.append(MovementAudio.JUMP)
	streams.append(MovementAudio.LAND)
	for stream in streams:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		all_pcm = all_pcm and wav != null and wav.mix_rate == 44100 \
				and not wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS
		all_short = all_short and stream.get_length() > 0.12 and stream.get_length() < 0.5
		var peak: int = 0
		var samples: PackedByteArray = wav.data
		for offset in range(0, samples.size(), 2):
			peak = maxi(peak, absi(samples.decode_s16(offset)))
		all_nonzero = all_nonzero and peak > 3000
		all_headroom = all_headroom and peak < 28000
	for filename in ["grass_step_1.wav", "grass_step_2.wav", "water_step_1.wav", "water_step_2.wav", "water_step_3.wav", "water_step_4.wav", "wood_step_1.wav", "wood_step_2.wav", "wood_step_3.wav", "wood_step_4.wav", "jump.wav", "land.wav"]:
		source_bytes += FileAccess.get_file_as_bytes("res://audio/" + filename).size()
	check(all_pcm, "Os sons de movimento devem ser PCM16 mono de 44.100 Hz.")
	check(all_nonzero and all_short, "Os sons devem ter amostras audíveis e duração curta.")
	check(all_headroom and source_bytes < 300000, "Os sons devem manter headroom e ocupar menos de 300 KB.")

	var stage := Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 2
	stage.add_child(ground)
	var collision := CollisionShape3D.new()
	collision.shape = WorldBoundaryShape3D.new()
	ground.add_child(collision)
	var terrain := FlatTestTerrain.new()
	stage.add_child(terrain)
	var player: FlatPlayer = load("res://scenes/player.tscn").instantiate()
	stage.add_child(player)
	var controls := MobileControls.new()
	root.add_child(controls)
	var camera: OrbitCamera = load("res://scenes/camera_rig.tscn").instantiate()
	stage.add_child(camera)
	player.configure(controls, camera, terrain)
	camera.configure(player, terrain)
	var audio := MovementAudio.new()
	stage.add_child(audio)
	audio.configure(player, terrain)
	await steps(6)
	check(player.is_on_floor(), "O personagem de teste deve apoiar-se no chão.")
	check(audio.get_voice_count() == 3, "O pool de áudio deve ter três vozes fixas.")
	var voice_ids: Array[int] = []
	for voice in audio._voices:
		voice_ids.append(voice.get_instance_id())
	check(player.has_signal(&"jumped") and player.has_signal(&"landed"), "O áudio deve receber os sinais reais de salto e pouso.")

	controls.move_vector = Vector2(0, -0.72)
	audio.reset_motion()
	await steps(120)
	var walking_steps: int = audio.get_sound_count(&"walk_grass")
	check(walking_steps >= 3 and walking_steps <= 6, "A caminhada deve gerar passos pela distância percorrida.")
	controls.move_vector = Vector2(0, -1)
	audio.reset_motion()
	await steps(120)
	var running_steps: int = audio.get_sound_count(&"run_grass")
	check(running_steps > walking_steps and running_steps <= 9, "A corrida deve ter cadência maior que a caminhada.")
	controls.move_vector = Vector2.ZERO
	await steps(20)
	var stopped_count: int = total_sounds(audio)
	await steps(30)
	check(total_sounds(audio) == stopped_count, "Não deve tocar passos enquanto o personagem está parado.")

	terrain.wet = true
	controls.move_vector = Vector2(0, -0.72)
	await steps(100)
	check(audio.get_sound_count(&"walk_water") > 0 and audio.get_last_sound() == &"walk_water", "A caminhada na água deve usar splash.")
	controls.move_vector = Vector2(0, -1)
	await steps(100)
	check(audio.get_sound_count(&"run_water") > 0, "A corrida na água deve ter sua cadência e timbre.")
	controls.move_vector = Vector2.ZERO
	await steps(15)
	var jump_before: int = audio.get_sound_count(&"jump")
	var splash_before: int = audio.get_sound_count(&"jump_water")
	player.request_jump()
	# O salto tem preparação de Player.JUMP_PREPARATION (0,085 s ≈ 6 quadros de física)
	# antes da decolagem; o som acompanha a decolagem real, não o toque.
	await steps(9)
	check(audio.get_sound_count(&"jump") == jump_before + 1, "Pular deve disparar uma vez o som de salto.")
	check(audio.get_sound_count(&"jump_water") == splash_before + 1, "Saltar da água deve adicionar um splash curto.")
	await steps(80)
	check(audio.get_sound_count(&"land_water") > 0, "Pousar na água deve usar splash de impacto.")

	terrain.wet = false
	var land_before: int = audio.get_sound_count(&"land")
	player.request_jump()
	await steps(80)
	check(audio.get_sound_count(&"land") == land_before + 1, "Pousar na grama deve usar impacto suave.")
	var before_teleport: int = total_sounds(audio)
	player.position.x += 12.0
	audio._physics_process(1.0 / 60.0)
	check(total_sounds(audio) == before_teleport and is_zero_approx(audio._distance_since_step), "Teleporte não deve criar passos em sequência.")

	player.position.y = 2.0
	terrain.wet = true
	check(not audio._is_water_contact(), "Um personagem acima da água não deve emitir passos molhados.")
	await steps(80)
	audio.enabled = false
	var muted_count: int = total_sounds(audio)
	controls.move_vector = Vector2(0, -1)
	player.request_jump()
	await steps(80)
	check(total_sounds(audio) == muted_count, "Desativar o áudio deve bloquear passos, salto e pouso.")
	audio.enabled = true
	paused = true
	await process_frame
	check(not audio._has_position and is_zero_approx(audio._distance_since_step), "Pausar deve limpar a distância acumulada.")
	paused = false
	await steps(3)
	var same_pool: bool = audio.get_voice_count() == 3
	for index in voice_ids.size():
		same_pool = same_pool and audio._voices[index].get_instance_id() == voice_ids[index]
	check(same_pool, "Movimento e toggles devem reutilizar as mesmas três vozes.")
	print("Áudio de movimento: ", checks - failures, "/", checks, " verificações aprovadas.")
	controls.queue_free()
	stage.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
