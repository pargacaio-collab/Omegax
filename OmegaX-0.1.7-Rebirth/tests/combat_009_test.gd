extends SceneTree
## Acertos, envelopes independentes, pools móveis e animações 0.0.9.
const Catalog = preload("res://scripts/weapon_catalog.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const Feedback = preload("res://scripts/combat_feedback_009.gd")
const Zombie = preload("res://scripts/zombie_avatar.gd")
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
	var stage := Node3D.new()
	root.add_child(stage)
	var shotgun: Dictionary = Catalog.get_weapon("shotgun")
	var sniper: Dictionary = Catalog.get_weapon("sniper")
	check(float(shotgun.range) > 32.0 and int(shotgun.pellets) > 8, "Escopeta amplia alcance e região de projéteis.")
	check(float(shotgun.hit_radius_bonus) > 0.0 and float(shotgun.spread) > 0.065, "A região de acerto da escopeta é maior.")
	check(int(shotgun.damage) * int(shotgun.pellets) * float(shotgun.headshot_multiplier) >= 100,
			"Escopeta permite eliminação com acertos concentrados na cabeça.")
	check(int(sniper.damage) * float(sniper.headshot_multiplier) >= 100, "Sniper permite eliminação na cabeça.")
	for id in Catalog.all_ids():
		check(Catalog.get_weapon(str(id)).has("headshot_multiplier"), "Todos os equipamentos têm multiplicador definido: " + str(id))
	var normal := Gun.new()
	var wrapped := Gun.new()
	stage.add_child(normal)
	stage.add_child(wrapped)
	var normal_material: Material = normal.get_node("Model/Receiver").material_override
	var muzzle := wrapped.get_muzzle_global_position()
	wrapped.set_cosmetics("nebula", "circuit")
	check(wrapped.get_node("Model/Receiver").material_override is ShaderMaterial, "Envelope aplica padrão por shader na arma.")
	check(normal.get_node("Model/Receiver").material_override == normal_material, "Envelope individual não modifica o material compartilhado de outro jogador.")
	check(wrapped.get_muzzle_global_position().is_equal_approx(muzzle), "Envelope preserva a origem física do tiro.")
	wrapped.set_cosmetics("classic", "classic")
	check(wrapped.get_node("Model/Receiver").material_override == normal_material, "Voltar ao original remove o envelope.")
	wrapped.set_weapon("melee")
	# 0.2.1: cada faca é um modelo inteiro próprio (não enfeites sobre a mesma lâmina).
	var classic_blade: Mesh = wrapped.get_node("Model/Blade").mesh
	wrapped.set_cosmetics("classic", "circuit")
	check(wrapped.get_node("Model").has_node("Ring") and wrapped.get_node("Model/Blade").mesh != classic_blade,
			"Garra Neon tem lâmina curva e anel próprios.")
	wrapped.set_cosmetics("classic", "solstice")
	check(not wrapped.get_node("Model").has_node("Ring") and wrapped.get_node("Model/Guard").get_meta("material_key") == "melee_accent",
			"Aurora tem guarda em meia-lua própria e troca remove o anel da faca anterior.")
	var lengths := {}
	for id in Catalog.all_ids():
		wrapped.set_weapon(str(id))
		var stream: AudioStream = Gun._shared_sounds[str(id) + "_shot"]
		lengths[snappedf(stream.get_length(), 0.01)] = true
	# 0.1.9: nove armas (três novas), todas com disparo de duração própria.
	check(lengths.size() == Catalog.all_ids().size() and lengths.size() == 9, "As nove armas usam efeitos individuais de duração diferente.")
	wrapped.set_weapon("shotgun")
	wrapped.flash_shot()
	check(wrapped.get_node("ShotAudio").volume_db > wrapped.shot_volume_db, "O estrondo da escopeta recebe ganho próprio.")
	var feedback := Feedback.new()
	stage.add_child(feedback)
	var node_count := feedback.get_child_count()
	feedback.emit_damage(Vector3(2, 1.7, -4), 14, false)
	feedback.emit_damage(Vector3(2, 1.7, -4), 31, true)
	check(feedback._labels[0].text == "45" and feedback._label_headshots[0] == 1,
			"Projéteis próximos se somam num número dourado quando há tiro na cabeça.")
	feedback.emit_damage(Vector3.INF, 100, true)
	feedback.emit_damage(Vector3.ZERO, -10)
	check(feedback._next_label == 1, "Dano inválido não ocupa elementos do pool.")
	for index in 45:
		feedback.emit_damage(Vector3(index * 2, 1.7, -8), 10, false)
		feedback.emit_lifecycle(Vector3(index, 0, -5), "spawn" if index % 2 == 0 else "death")
	check(feedback.get_child_count() == node_count and feedback._labels.size() == 16 and feedback._life_nodes.size() == 6,
			"Rajadas e eliminações reutilizam o pool sem criar nós adicionais.")
	for index in 20:
		feedback._process(0.1)
	check(not feedback.is_processing(), "Os efeitos desligam o processamento quando todos expiram.")
	for label in feedback._labels:
		check(not label.visible and label.position.is_finite(), "Número de dano expirado fica oculto e mantém posição válida.")
	feedback.emit_lifecycle(Vector3.ZERO, "death")
	feedback.play_cue("spawn")
	# O mixer precisa consumir o início da voz antes de testar o cancelamento.
	await create_timer(0.06).timeout
	feedback.clear()
	check(not feedback.is_processing() and not feedback._voice.playing, "Limpar cena cancela também os efeitos e áudio transitórios.")
	var zombie := Zombie.new()
	stage.add_child(zombie)
	zombie.set_snapshot({"id": 1, "position": [0, 0, -5], "hp": 60, "alive": true, "state": 0})
	check(zombie.visible and zombie._body.scale.x < 0.1 and zombie._hit_body.collision_layer == 8,
			"Spawn começa a materialização do zumbi mantendo o alvo autoritativo.")
	for index in 40:
		zombie._process(1.0 / 60.0)
	check(zombie._body.scale.is_equal_approx(Vector3.ONE), "Materialização termina na escala física original.")
	zombie.retire()
	for index in 15:
		zombie._process(1.0 / 60.0)
	check(zombie._body.scale.x < 1.0 and zombie._body.position.y > 0.0,
			"Eliminação recolhe e eleva o corpo com a animação original de energia.")
	for index in 60:
		zombie._process(1.0 / 60.0)
	check(not zombie.visible and not zombie.is_processing() and zombie._hit_body.collision_layer == 0,
			"Morte concluída desativa imagem, colisão e processamento.")
	var player := load("res://scenes/player.tscn").instantiate() as FlatPlayer
	stage.add_child(player)
	check(player.mannequin.has_method("set_skin"), "A cena do jogador usa as skins integradas ao manequim.")
	check(player.mannequin.has_node("Body/LeftHip/Knee/Foot")
			and player.mannequin.has_node("Body/RightShoulder/Elbow/Hand"), "As skins preservam os sockets dos pés e mãos do manequim.")
	var player_gun := Gun.new()
	player.mannequin.add_child(player_gun)
	var body_id := player.mannequin.get_node("Body").get_instance_id()
	player.apply_cosmetics("martin", "arctic", "solstice")
	check(player.mannequin.get_node("Body").get_instance_id() == body_id
			and player.mannequin.get_node("Body") == player_gun._body,
			"Trocar a skin preserva os pivôs e o vínculo de empunhadura da arma.")
	check(player.get_cosmetics().skin == "martin" and player_gun.get_cosmetics().wrap == "arctic",
			"Aplicar cosméticos ao jogador atualiza também a arma em terceira pessoa.")
	player_gun._process(0.0)
	var hand: Node3D = player.mannequin.get_node("Body/RightShoulder/Elbow/Hand")
	check(hand.global_position.distance_to(player_gun.get_node("Model").to_global(Gun.RIGHT_GRIP)) < 0.015,
			"A mão da skin Martin segura a empunhadura sem flutuar.")
	check(player.play_emote("fusion_011") and player.is_emoting(), "O jogador parado pode executar o emote original.")
	player.request_jump()
	check(not player.is_emoting(), "Pular cancela o emote antes de executar a ação.")
	player.play_lifecycle("spawn")
	check(player.is_lifecycle_playing() and player.mannequin.scale.x < 0.1, "O jogador se materializa ao nascer.")
	for index in 10:
		player._process(0.1)
	check(not player.is_lifecycle_playing() and player.mannequin.scale.is_equal_approx(Vector3.ONE),
			"O spawn do jogador termina com a escala original.")
	player.play_lifecycle("death")
	player._process(0.1)
	check(player.mannequin.scale.x < 1.0 and player.mannequin.position.y > 0.0,
			"A eliminação do jogador anima o próprio modelo.")
	for index in 10:
		player._process(0.1)
	check(not player.is_lifecycle_playing() and not player.mannequin.visible,
			"A animação de morte termina oculta, aguardando a autoridade do respawn.")
	normal.stop_sounds()
	wrapped.stop_sounds()
	player_gun.stop_sounds()
	# Libera playbacks no mixer antes de remover o último dono dos recursos.
	await create_timer(0.08).timeout
	stage.queue_free()
	await process_frame
	await create_timer(0.06).timeout
	print("Combate 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
