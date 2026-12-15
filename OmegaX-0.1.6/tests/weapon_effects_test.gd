extends SceneTree
## Pool bounded under sustained fire; no allocation per shot and no idle work.

const EffectScript = preload("res://scripts/weapon_effects.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func run() -> void:
	for weapon in ["melee", "rifle", "smg", "shotgun", "sniper", "heavy"]:
		for event in ["shot", "reload", "empty"]:
			var stream: AudioStreamWAV = load("res://audio/weapons/" + weapon + "_" + event + ".wav")
			check(stream.mix_rate == 22050 and not stream.stereo and stream.format == AudioStreamWAV.FORMAT_16_BITS, "Som " + weapon + "/" + event + " deve manter PCM16 compatível com Godot4.2.")
	var effects := EffectScript.new()
	root.add_child(effects)
	check(effects.get_child_count() == effects.get_pool_size(), "Os efeitos devem alocar apenas os pools fixos ao iniciar.")
	check(not effects.is_processing(), "Efeitos ociosos devem suspender _process.")
	var ids: Array[int] = []
	for child in effects.get_children():
		ids.append(child.get_instance_id())
		check(child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Efeitos não devem projetar sombras.")
	for index in 400:
		effects.play_shot(Vector3.ZERO, Vector3(3, 1, -20), "heavy", true, Vector3.FORWARD)
		effects._process(0.002)
	check(effects.get_child_count() == ids.size(), "Disparos contínuos devem reciclar nós, sem aumentar memória.")
	var same_ids: bool = true
	for index in ids.size():
		same_ids = same_ids and ids[index] == effects.get_child(index).get_instance_id()
	check(same_ids, "O pool deve reutilizar exatamente os mesmos nós durante as rajadas.")
	check(effects.is_processing() and effects._traces[0].visible, "Tiros devem ativar rastro, fumaça e impactos.")
	check(effects._smoke[0].mesh.radial_segments <= 6 and effects._smoke[0].mesh.rings <= 3, "Fumaça deve usar geometria mínima.")
	var before: int = effects._impact_cursor
	effects.play_melee(Vector3.ZERO, Vector3(0, 1, -1.5), false)
	check(effects._impact_cursor == before, "Melee sem acerto não deve criar impacto.")
	effects.play_melee(Vector3.ZERO, Vector3(0, 1, -1.5), true)
	check(effects._impact_cursor != before, "Melee acertando deve produzir impacto próprio sem rastro de bala.")
	for index in 50:
		effects._process(0.02)
	check(not effects.is_processing(), "Pools devem suspender processamento ao terminar a última partícula.")
	var all_hidden: bool = true
	for child in effects.get_children():
		all_hidden = all_hidden and not child.visible
	check(all_hidden, "Nenhum efeito deve ficar preso visível após o tempo de vida.")
	effects.play_shot(Vector3.ZERO, Vector3(0, 10, 0), "sniper", true, Vector3.UP)
	check(effects._traces[(effects._trace_cursor + effects.TRACE_COUNT - 1) % effects.TRACE_COUNT].global_transform.is_finite(), "Tiro vertical deve produzir transformação válida.")
	effects.play_shot(Vector3(NAN, 0, 0), Vector3.ONE, "rifle", true)
	effects.play_shot(Vector3.ZERO, Vector3.ZERO, "rifle", true)
	effects.clear()
	check(not effects.is_processing(), "Limpar ao sair ou morrer deve parar todos os efeitos.")
	check(effects.find_children("*", "Light3D").is_empty() and effects.find_children("*", "GPUParticles3D").is_empty(), "Os efeitos não devem criar luzes ou emissores GPU.")
	effects.queue_free()
	await process_frame
	print("Efeitos 0.0.5: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
