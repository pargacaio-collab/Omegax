extends SceneTree
## 0.2.1: animação de abrir do baú novo no código real do jogo (LootWorld):
## fechado começa fechado, ao abrir a tampa gira para trás (sem entrar no corpo),
## chega a 1,9 rad e a boca fica livre para os itens saírem.
const Loot = preload("res://scripts/loot_world_011.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1; push_error(label); print("FAIL ", label)
func _initialize() -> void: call_deferred("run")
func lid_bounds(chest: Node3D) -> AABB:
	var lid := chest.get_node("Lid") as Node3D
	var mesh := lid.get_child(0) as MeshInstance3D
	return (lid.transform * mesh.transform) * mesh.mesh.get_aabb()
func run() -> void:
	var world: Node3D = Loot.new()
	root.add_child(world)
	await process_frame
	world.apply_state({"seed": 7, "now": 0.0, "chests": [{"id": 1, "position": [0, 0, 0], "yaw": 0.0, "opened": false}], "drops": []})
	var chest: Node3D = world._chests[1]
	var lid := chest.get_node("Lid") as Node3D
	check(absf(lid.rotation.x) < 0.001, "Baú fechado começa com a tampa fechada")
	var closed := lid_bounds(chest)
	check(closed.position.y > 0.45 and closed.end.y < 1.08, "Tampa fechada (com a aba da fechadura) fica em cima do corpo (%.2f..%.2f)" % [closed.position.y, closed.end.y])
	world.apply_state({"seed": 7, "now": 1.0, "chests": [{"id": 1, "position": [0, 0, 0], "yaw": 0.0, "opened": true}], "drops": []})
	var angles: Array = []
	var into_body := false
	for i in 40:
		world._process(1.0 / 30.0)
		angles.append(lid.rotation.x)
		var front := lid.transform * Vector3(0, 0, -0.67)
		if front.y < 0.5 and front.z < 0.30: into_body = true
	var monotonic := true
	for i in range(1, angles.size()):
		if float(angles[i]) + 0.0001 < float(angles[i - 1]): monotonic = false
	check(float(angles[3]) > 0.3 and float(angles[3]) < 1.85, "A tampa gira aos poucos, não pula (%.2f no 4º quadro)" % float(angles[3]))
	check(monotonic, "Abertura contínua, sem voltar")
	check(absf(lid.rotation.x - 1.9) < 0.02, "Termina aberta em 1,9 rad (%.2f)" % lid.rotation.x)
	check(not into_body, "A frente da tampa nunca entra no corpo do baú")
	var front_open := lid.transform * Vector3(0, 0, -0.67)
	check(front_open.z > 0.30 and front_open.y > 0.55, "Aberta, a tampa fica atrás da dobradiça (%s)" % front_open)
	var open_bounds := lid_bounds(chest)
	check(open_bounds.position.z > -0.05, "Boca do baú livre: tampa aberta não cobre a abertura (z mín %.2f)" % open_bounds.position.z)
	# Baú que já chega aberto (entrar na partida depois) aparece aberto de uma vez.
	world.apply_state({"seed": 7, "now": 2.0, "chests": [{"id": 1, "position": [0, 0, 0], "opened": true}, {"id": 2, "position": [3, 0, 0], "opened": true}], "drops": []})
	check(absf((world._chests[2].get_node("Lid") as Node3D).rotation.x - 1.9) < 0.001, "Baú já aberto aparece aberto sem animar")
	check(str(world._base_mesh.get_meta("design", "")).contains("0.2.1"), "Jogo usa o modelo novo do baú")
	print("CHEST_OPEN_021 %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
