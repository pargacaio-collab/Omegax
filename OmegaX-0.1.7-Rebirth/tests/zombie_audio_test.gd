extends SceneTree
## Áudio real com driver dummy: transições/rede/pool; audição exige aparelho real.

const Presentation = preload("res://scripts/zombie_presentation.gd")
const Audio = preload("res://scripts/zombie_audio.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func enemy(id: int, hp: int = 60, point := Vector3(0, 0, -4)) -> Dictionary:
	return {"id": id, "position": [point.x, point.y, point.z], "hp": hp, "alive": hp > 0, "state": 0}


func event(id: int, hp: int, killed := false) -> Dictionary:
	return {"id": id, "hp": hp, "damage": 25, "position": [0.0, 1.2, -4.0], "killed": killed}


func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	var presentation := Presentation.new()
	stage.add_child(presentation)
	var audio: Node3D = presentation._audio
	check(audio.get_voice_count() == 6, "Seis vozes 3D compartilhadas limitam o custo em celulares.")
	check(audio._voices[0] is AudioStreamPlayer3D and audio._voices[0].max_distance == 48.0,
			"As vozes usam posição e atenuação de distância reais.")
	var bytes := 0
	for stream in Audio.IDLE + Audio.HURT + Audio.DEATH:
		var wav := stream as AudioStreamWAV
		check(wav != null and wav.mix_rate == 44100 and not wav.stereo and wav.get_length() < 1.6,
				"As vozes curtas mono de 44.100 Hz (banco 0.1.8) têm custo previsível.")
		bytes += wav.data.size()
	# 0.1.8: 44,1 kHz dobra o PCM das mesmas durações; o orçamento acompanha.
	check(bytes < 600000, "Todos os seis sons ocupam menos de 600 kB de PCM.")
	presentation.apply_snapshot({"sequence": 1, "enemies": [enemy(1)]})
	for tick in 20:
		audio._process(0.25)
	check(audio.get_sound_count(&"idle") > 0, "Um zumbi parado continua emitindo ambiente em seu scheduler próprio.")
	audio._stop_voices()
	presentation.play_event(event(1, 35))
	check(audio.get_sound_count(&"hurt") == 1, "Dano autoritativo dispara uma reação de dor.")
	presentation.apply_snapshot({"sequence": 2, "enemies": [enemy(1, 60)]})
	audio._process(0.3)
	check(audio._records[1].hp == 35, "Snapshot que atravessou outro canal não desfaz o HP do evento confiável.")
	presentation.apply_snapshot({"sequence": 3, "enemies": [enemy(1, 35)]})
	check(audio.get_sound_count(&"hurt") == 1, "Snapshots do mesmo HP não duplicam o evento de dor.")
	audio._process(0.3)
	presentation.apply_snapshot({"sequence": 4, "enemies": [enemy(1, 10)]})
	check(audio.get_sound_count(&"hurt") == 2, "Uma queda de HP sem evento também produz dor.")
	audio._process(0.3)
	presentation.play_event(event(1, 10))
	check(audio.get_sound_count(&"hurt") == 2, "Evento confiável tardio não repete a dor já indicada pelo snapshot.")
	presentation.play_event(event(1, 0, true))
	audio.apply_snapshot([enemy(1, 10)])
	check(not audio._records[1].alive and audio._records[1].hp == 0,
			"Snapshot vivo anterior à morte não reativa o ambiente do cadáver.")
	presentation.apply_snapshot({"sequence": 5, "enemies": [enemy(1, 0)]})
	presentation.play_event(event(1, 0, true))
	check(audio.get_sound_count(&"death") == 1, "Morte aparece uma vez mesmo recebendo evento, snapshot e evento repetido.")
	var death_voice: AudioStreamPlayer3D
	for index in audio._voices.size():
		if audio._voice_kinds[index] == &"death":
			death_voice = audio._voices[index]
	var old_avatar: Node3D = presentation._avatars[1]
	old_avatar.clear()
	presentation.apply_snapshot({"sequence": 6, "enemies": [enemy(2)]})
	check(presentation._avatars[2] == old_avatar and is_instance_valid(death_voice) and death_voice.playing,
			"Reutilizar o avatar para outra onda preserva a voz de morte no pool independente.")
	audio._stop_voices()
	var original_children := audio.get_child_count()
	for id in range(10, 40):
		audio._play(&"idle", id, Vector3(0, 1.2, -4))
	var ambient := 0
	for index in audio._voices.size():
		if audio._voices[index].playing and audio._voice_kinds[index] == &"idle":
			ambient += 1
	check(ambient == 2, "No máximo duas vozes ambientais se sobrepõem mesmo com uma horda próxima.")
	for id in range(10, 40):
		audio._play(&"death", id, Vector3(0, 1.2, -4))
	check(audio.get_child_count() == original_children and audio.get_voice_count() == 6,
			"Rajadas e mortes simultâneas nunca criam nós extras.")
	audio._stop_voices()
	var before: int = audio.get_sound_count(&"death")
	audio._play(&"death", 50, Vector3(100, 0, -100))
	check(audio.get_sound_count(&"death") == before, "Zumbis distantes não gastam uma voz inaudível.")
	presentation.play_event({"id": 2, "damage": 0, "position": [0, 1, -4], "killed": true})
	check(audio.get_sound_count(&"death") == before, "Dano zero não dispara morte falsa.")
	audio.enabled = false
	audio._play(&"death", 51, Vector3(0, 1, -4))
	check(audio.get_sound_count(&"death") == before, "Desligar o componente silencia as reações.")
	audio.enabled = true
	audio._play(&"hurt", 52, Vector3(0, 1, -4))
	presentation.clear()
	var playing := false
	for voice in audio._voices:
		playing = playing or voice.playing
	check(not playing and audio._records.is_empty() and not audio.is_processing(),
			"Sair da sala interrompe vozes e limpa o scheduler.")
	presentation.apply_snapshot({"sequence": 1, "enemies": [enemy(1, 0)]})
	check(audio.get_sound_count(&"death") == before, "Entrar com um cadáver em cache não reproduz uma morte antiga.")
	stage.queue_free()
	await process_frame
	# O mixer libera playbacks interrompidos em outra thread antes de encerrar.
	await create_timer(0.30).timeout
	print("Áudio zumbi: ", checks - failures, "/", checks, " verificações aprovadas (driver dummy; sem avaliação auditiva).")
	quit(1 if failures else 0)
