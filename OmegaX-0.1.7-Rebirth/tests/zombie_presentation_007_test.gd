extends SceneTree
## Geometria compartilhada, colisão, snapshots e sangue com pools fixos.
const Presentation = preload("res://scripts/zombie_presentation.gd")
const Avatar = preload("res://scripts/zombie_avatar.gd")
const Blood = preload("res://scripts/blood_effects.gd")

var checks := 0
var failures := 0
var stage: Node3D


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func enemy(id: int, point: Vector3 = Vector3.ZERO, hp: int = 60, state: int = 1) -> Dictionary:
	return {"id": id, "position": [point.x, point.y, point.z], "yaw": 0.0,
			"hp": hp, "alive": hp > 0, "state": state}


func advance(avatar: Node3D, count: int = 60) -> void:
	for tick in count:
		avatar._process(1.0 / 60.0)


func run() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var presentation: Node3D = Presentation.new()
	stage.add_child(presentation)
	check(presentation.get_pool_size() == 18, "A apresentação constrói um pool fixo de dezoito zumbis.")
	check(presentation.get_zombie_count() == 0 and presentation.get_alive_count() == 0, "O pool começa sem inimigos fictícios.")
	check(presentation._blood.get_pool_size() == 60, "Sangue usa quarenta e oito gotas e doze manchas reutilizadas.")
	presentation.apply_snapshot({"sequence": 1, "enemies": [enemy(3, Vector3(0, 0, -4)), enemy(8, Vector3(4, 0, -4))]})
	check(presentation.get_zombie_count() == 2 and presentation.get_alive_count() == 2, "Snapshot cria somente os inimigos recebidos do domínio.")
	var first: Node3D = presentation._avatars[3]
	var second: Node3D = presentation._avatars[8]
	check(first._hit_body.collision_layer == 8 and first._hit_body.get_meta("zombie_id") == 3,
			"O corpo de acerto identifica o zumbi na camada própria.")
	check(first.global_position.is_equal_approx(Vector3(0, 0, -4)), "Um zumbi novo aparece na posição autoritativa.")
	check(is_equal_approx(first._hit_shape.shape.height, 1.65) and is_equal_approx(first._hit_shape.shape.radius, 0.31),
			"A cápsula visual coincide com os limites usados pelo domínio.")
	check(first.get_node("Body/Head").mesh == second.get_node("Body/Head").mesh,
			"As malhas são compartilhadas entre inimigos.")
	check(first.get_node("Body/Head").material_override == second.get_node("Body/Head").material_override,
			"Os materiais são compartilhados, sem cópias por inimigo.")
	var skin: StandardMaterial3D = first.get_node("Body/Head").material_override
	check(skin.albedo_color.g > skin.albedo_color.r and skin.albedo_color.g > skin.albedo_color.b,
			"A pele usa a paleta verde solicitada.")
	check(first.find_children("*", "Light3D").is_empty() and first.find_children("*", "GPUParticles3D").is_empty(),
			"O zumbi não cria luzes nem emissores GPU.")
	presentation.apply_snapshot({"sequence": 2, "enemies": [enemy(3, Vector3(0, 0, -5)), enemy(8, Vector3(4, 0, -4))]})
	check(first.global_position.z > -5.0, "Snapshots seguintes iniciam interpolação em vez de teletransportar.")
	advance(first, 35)
	check(absf(first.global_position.z + 5.0) < 0.002, "A interpolação converge à posição recebida.")
	check(absf(first._left_leg.rotation.x) > 0.01, "O estado numérico de caminhar anima as pernas.")
	presentation.apply_snapshot({"sequence": 1, "enemies": []})
	check(presentation.get_alive_count() == 2, "Um snapshot antigo não desfaz inimigos mais novos.")
	presentation.apply_snapshot({"sequence": 3, "enemies": [enemy(3, Vector3(0, 0, -5), 0, 3), enemy(8, Vector3(4, 0, -4))]})
	check(not first.alive and first._hit_body.collision_layer == 0, "Morte desliga o alvo físico imediatamente.")
	check(first.visible, "O corpo permanece brevemente para a animação de queda.")
	advance(first)
	check(not first.visible and not first.is_processing(), "Após a queda, corpo e processamento ficam desligados.")
	presentation.apply_snapshot({"sequence": 4, "enemies": [enemy(8, Vector3(4, 0, -4)), enemy(9, Vector3(0, 0, -6))]})
	check(presentation._avatars[9].alive and not presentation._avatars.has(3),
			"Reutilizar um corpo expirado remove o ID antigo sem matar o novo zumbi na limpeza.")
	presentation.play_event({"id": 8, "position": [4.0, 1.0, -4.0], "damage": 20, "killed": false})
	var active: int = presentation._blood.get_active_count()
	check(active == 6, "Acerto confirmado gera cinco gotas e uma mancha de sangue.")
	presentation.play_event({"id": 8, "position": [4.0, 1.0, -4.0], "damage": 0, "killed": false})
	check(presentation._blood.get_active_count() == active, "Dano zero não produz sangue falso.")
	presentation.play_event({"id": 8, "position": [4.0, 1.0, -4.0], "damage": 40, "killed": true})
	check(not second.alive and second._hit_body.collision_layer == 0, "Evento de morte também remove a colisão sem aguardar o próximo snapshot.")
	check(presentation._blood.get_active_count() > active, "Morte produz uma emissão maior de sangue.")
	for index in 180:
		presentation._blood._process(1.0 / 60.0)
	check(presentation._blood.get_active_count() == 0 and not presentation._blood.is_processing(),
			"Sangue expira e não mantém processamento ocioso.")
	presentation.set_blood_enabled(false)
	presentation.play_event({"position": [4.0, 1.0, -4.0], "damage": 10})
	check(presentation._blood.get_active_count() == 0, "A opção de sangue pode ser desligada sem alterar o combate.")
	presentation.set_blood_enabled(true)
	var crowded: Array = []
	for id in range(1, 19):
		crowded.append(enemy(100 + id, Vector3(id, 0, -6)))
	presentation.clear()
	presentation.apply_snapshot({"sequence": 4, "enemies": crowded})
	check(presentation.get_alive_count() == 18, "Dezoito inimigos são exibidos com os mesmos nós do pool.")
	var original_children: int = presentation.get_child_count()
	for cycle in 5:
		presentation.apply_snapshot({"sequence": 5 + cycle * 2, "enemies": []})
		presentation.apply_snapshot({"sequence": 6 + cycle * 2, "enemies": crowded})
	check(presentation.get_child_count() == original_children and presentation.get_pool_size() == 18,
			"Recomeçar ondas nunca cria mais avatares.")
	var oversized := crowded.duplicate(true)
	oversized.append(enemy(500))
	presentation.apply_snapshot({"sequence": 999, "enemies": oversized})
	presentation.apply_snapshot({"sequence": 20, "enemies": []})
	check(presentation.get_alive_count() == 0, "Um pacote excessivo é recusado sem bloquear as sequências válidas.")
	presentation.apply_snapshot({"sequence": 21, "enemies": [enemy(1, Vector3.INF), enemy(2, Vector3(0, 0, -4))]})
	check(presentation.get_zombie_count() == 1 and presentation._avatars.has(2), "Posições inválidas não chegam à física.")
	presentation._blood.clear()
	for index in 50:
		presentation._blood.emit_hit(Vector3(0, 1, 0), Vector3.UP, true)
	check(presentation._blood.get_active_count() <= 60 and presentation._blood.get_pool_size() == 60,
			"Rajadas simultâneas respeitam o limite de sangue sem crescer a árvore.")
	presentation.clear()
	check(presentation.get_alive_count() == 0 and presentation.get_zombie_count() == 0 and presentation._blood.get_active_count() == 0,
			"Sair limpa inimigos e efeitos.")
	stage.queue_free()
	await process_frame
	check(Avatar._live_count == 0 and Avatar._meshes.is_empty(), "Liberar a última instância solta os recursos compartilhados.")
	print("Zumbis e sangue 0.0.7: ", checks - failures, "/", checks, " verificações aprovadas (sem GPU/rede).")
	await create_timer(0.3, true).timeout
	quit(1 if failures > 0 else 0)
