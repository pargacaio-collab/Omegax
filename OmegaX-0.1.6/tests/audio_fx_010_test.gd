extends SceneTree
## Pools visuais, mix e ritmo do céu; sem medição de FPS de celular.
const Feedback = preload("res://scripts/combat_feedback_009.gd")
const Audio = preload("res://scripts/zombie_audio.gd")
const Atmosphere = preload("res://scripts/atmosphere.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	var feedback := Feedback.new()
	world.add_child(feedback)
	var nodes := feedback.find_children("*", "GeometryInstance3D", true, false)
	check(nodes.size() == 28, "Dezesseis números e seis efeitos usam só28 instâncias geométricas.")
	for holder in feedback._life_nodes:
		check(holder.get_child_count() == 2 and holder.get_child(1) is MultiMeshInstance3D,
				"Anel e lote de fragmentos substituem treze nós por efeito.")
		var shards := holder.get_child(1) as MultiMeshInstance3D
		check(shards.multimesh.instance_count == 12, "Os doze fragmentos permanecem no lote.")
		check(shards.custom_aabb.size.y >= 2.5, "A caixa cobre todo o movimento do shader.")
	var child_count := feedback.get_child_count()
	for index in 45:
		feedback.emit_lifecycle(Vector3(index, 0, -4), "spawn" if index % 2 == 0 else "death")
		feedback.emit_damage(Vector3(index * 2, 1.8, -4), 20)
	check(feedback.get_child_count() == child_count, "Efeitos repetidos não criam nós fora dos pools.")
	feedback._process(0.1)
	check(float(feedback._life_materials[0].get_shader_parameter("progress")) > 0,
			"A animação continua no shader do lote.")
	for index in 20: feedback._process(0.1)
	check(not feedback.is_processing(), "Sem efeitos ativos, o controlador deixa de processar.")
	feedback.play_cue("spawn", Vector3(0, 0, -4))
	var first_count: int = feedback._cue_count
	for index in 18: feedback.play_cue("spawn", Vector3(0, 0, -4))
	check(feedback._cue_count == first_count, "Uma onda não empilha dezoito acentos de spawn.")
	check(feedback._voice.volume_db <= -26 and feedback._voice.max_polyphony == 1,
			"Materialização tem ganho limitado e uma voz.")
	feedback.play_cue("marker")
	check(feedback._cue_count == first_count + 1, "Marcação tem prioridade sobre acentos de spawn.")
	feedback.clear()
	feedback.play_cue("death", Vector3(0, 0, -80))
	check(not feedback._voice.playing, "Morte distante não toca um som global em volume cheio.")
	check(Feedback._make_cue("spawn") == Feedback._make_cue("spawn") and Feedback.CUE_BANK.size() == 5,
			"Os cinco acentos reutilizam WAVs prontos sem sintetizar milhares de amostras na partida.")
	var audio := Audio.new()
	world.add_child(audio)
	audio._play(&"idle", 1, Vector3(0, 1.2, -8))
	var ambient_gain := -100.0
	for index in audio._voices.size():
		if audio._voice_kinds[index] == &"idle": ambient_gain = audio._voices[index].volume_db
	check(ambient_gain > -10 and audio._voices[0].unit_size >= 9,
			"A voz ambiente do zumbi tem presença maior na mixagem.")
	audio._play(&"hurt", 1, Vector3(0, 1.2, -8))
	var hurt_gain := -100.0
	for index in audio._voices.size():
		if audio._voice_kinds[index] == &"hurt": hurt_gain = audio._voices[index].volume_db
	check(hurt_gain > -5, "A reação de dor mantém presença na mixagem.")
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	world.add_child(env)
	var atmosphere := Atmosphere.new()
	world.add_child(atmosphere)
	atmosphere.configure_quality("ultra")
	atmosphere.setup(sun, env)
	var before := atmosphere._sky_update_count
	for frame in 120: atmosphere._process(1.0 / 60.0)
	var writes: int = atmosphere._sky_update_count - before
	check(writes <= 5 and writes >= 4, "Dois segundos atualizam o cubemap no máximo5vezes, em vez de20.")
	check(atmosphere.get_time_of_day() > 9.5 and sun.shadow_enabled, "Ciclo e sombras funcionam entre atualizações do céu.")
	var previous_daylight := atmosphere.get_daylight()
	atmosphere.set_time_of_day(0)
	check(atmosphere.get_daylight() < previous_daylight and atmosphere._sky_update_count > before + writes,
			"Escolher horário atualiza o céu imediatamente.")
	feedback.clear()
	audio.clear()
	await create_timer(.12).timeout
	world.queue_free()
	await process_frame
	await create_timer(.12).timeout
	print("Áudio/VFX/céu 0.1.0: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
