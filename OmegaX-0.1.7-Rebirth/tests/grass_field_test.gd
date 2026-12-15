extends SceneTree
## Pool limitado, reciclagem determinística e aderência ao relevo.
## Executar: godot --headless --path . --script res://tests/grass_field_test.gd

const FieldScript = preload("res://scripts/grass_field.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _resource_ids(field: GrassField) -> Array:
	var result: Array = []
	for chunk in field._chunks:
		result.append([chunk.get_instance_id(), chunk.multimesh.get_rid(),
				chunk.multimesh.mesh.get_rid(), chunk.material_override.get_rid()])
	return result


func _instance_transform(field: GrassField, slot: int, instance: int) -> Transform3D:
	# O renderer dummy não retém transforms de MultiMesh; verificar o buffer real
	# enviado à GPU também cobre a ordem de armazenamento da matriz em lote.
	var data: PackedFloat32Array = field._chunk_buffers[slot]
	var at: int = instance * 16
	return Transform3D(Basis(Vector3(data[at], data[at + 4], data[at + 8]),
			Vector3(data[at + 1], data[at + 5], data[at + 9]),
			Vector3(data[at + 2], data[at + 6], data[at + 10])),
			Vector3(data[at + 3], data[at + 7], data[at + 11]))


func _instance_color(field: GrassField, slot: int, instance: int) -> Color:
	var data: PackedFloat32Array = field._chunk_buffers[slot]
	var at: int = instance * 16 + 12
	return Color(data[at], data[at + 1], data[at + 2], data[at + 3])


func _snapshot(field: GrassField) -> Dictionary:
	var result: Dictionary = {}
	for index in field._chunks.size():
		var chunk: MultiMeshInstance3D = field._chunks[index]
		var transforms: Array = []
		var colors: Array = []
		for instance in chunk.multimesh.instance_count:
			transforms.append(_instance_transform(field, index, instance))
			colors.append(_instance_color(field, index, instance))
		result[field._chunk_cells[index]] = {
			"world_position": chunk.position + field._world_offset,
			"transforms": transforms,
			"colors": colors,
		}
	return result


func _matches_snapshot(field: GrassField, snapshot: Dictionary) -> bool:
	for index in field._chunks.size():
		var coordinate: Vector2i = field._chunk_cells[index]
		if not snapshot.has(coordinate):
			return false
		var chunk: MultiMeshInstance3D = field._chunks[index]
		var saved: Dictionary = snapshot[coordinate]
		if not (chunk.position + field._world_offset).is_equal_approx(saved.world_position):
			return false
		for instance in chunk.multimesh.instance_count:
			if not _instance_transform(field, index, instance).is_equal_approx(saved.transforms[instance]):
				return false
			if not _instance_color(field, index, instance).is_equal_approx(saved.colors[instance]):
				return false
	return true


func _all_blades_inside_bounds(field: GrassField) -> bool:
	for slot in field._chunks.size():
		var chunk: MultiMeshInstance3D = field._chunks[slot]
		var multimesh: MultiMesh = chunk.multimesh
		var mesh_bounds: AABB = multimesh.mesh.get_aabb()
		for instance in multimesh.instance_count:
			var transform: Transform3D = _instance_transform(field, slot, instance)
			if absf(transform.basis.determinant()) < 0.00001:
				continue
			var transformed: AABB = transform * mesh_bounds
			# Inclui a maior amplitude permitida de vento em X/Z.
			transformed.position -= Vector3(0.08, 0.0, 0.08)
			transformed.size += Vector3(0.16, 0.0, 0.16)
			if not multimesh.custom_aabb.encloses(transformed):
				return false
	return true


func _refresh_at(field: GrassField, player: Node3D, position: Vector3) -> void:
	player.position = position
	field._physics_process(1.0 / 60.0)


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var player := Node3D.new()
	holder.add_child(player)
	var field: GrassField = FieldScript.new()
	holder.add_child(field)
	field.configure(player)
	field.set_physics_process(false)
	_check(field.get_active_chunk_count() == 25, "Deve existir um pool de 25 chunks.")
	_check(field.get_total_instance_count() == 1600, "A densidade padrão deve limitar o campo a 1600 tufos.")
	_check(field.get_child_count() == 25, "O pool não deve criar nós por tufo.")
	var original_ids: Array = _resource_ids(field)
	var origin_snapshot: Dictionary = _snapshot(field)
	var shared_mesh: RID = field._chunks[0].multimesh.mesh.get_rid()
	var shared_material: RID = field._chunks[0].material_override.get_rid()
	var shared: bool = true
	for chunk in field._chunks:
		shared = shared and chunk.multimesh.mesh.get_rid() == shared_mesh
		shared = shared and chunk.material_override.get_rid() == shared_material
	_check(shared, "Todos os chunks devem compartilhar uma malha e um material.")
	_check(_all_blades_inside_bounds(field), "Os bounds devem conter os tufos, escalas e vento.")
	var stayed_fixed: bool = true
	for step in 80:
		var x: float = float(step * 117 - 4000)
		var z: float = float((step % 13) * -193 + 1200)
		_refresh_at(field, player, Vector3(x, 0, z))
		stayed_fixed = stayed_fixed and _resource_ids(field) == original_ids
		stayed_fixed = stayed_fixed and field.get_child_count() == 25
	_check(stayed_fixed, "Longos deslocamentos positivos/negativos devem reutilizar os mesmos nós e RIDs.")
	_refresh_at(field, player, Vector3.ZERO)
	_check(_matches_snapshot(field, origin_snapshot), "Revisitar a região deve reproduzir a mesma distribuição.")
	var stable_snapshot: Dictionary = _snapshot(field)
	_refresh_at(field, player, Vector3(0.2, 1.5, 0.4))
	_check(_matches_snapshot(field, stable_snapshot), "Mover e pular dentro da célula não deve regenerar os tufos.")
	var center: Vector3 = field._material.get_shader_parameter("grass_center")
	_check(center.is_equal_approx(Vector3(0.2, 0, 0.4)), "O centro do fade deve seguir X/Z, sem a altura do salto.")

	_refresh_at(field, player, Vector3(1031.75, 0, -1022.4))
	var before_rebase: Dictionary = _snapshot(field)
	var global_player: Vector3 = player.position + field._world_offset
	var offset := Vector3(1000.25, 0, -995.5)
	player.position -= offset
	field.rebase(offset)
	_check(_matches_snapshot(field, before_rebase), "Rebase deve conservar posições globais, sementes e transforms.")
	_check((player.position + field._world_offset).is_equal_approx(global_player), "Rebase deve conservar a posição lógica do jogador.")
	center = field._material.get_shader_parameter("grass_center")
	_check(center.is_equal_approx(Vector3(player.position.x, 0, player.position.z)), "Após rebase o fade deve usar o novo centro local.")
	_check(_resource_ids(field) == original_ids, "Rebase não deve recriar os recursos do pool.")
	field.enabled = false
	_check(not field.visible and not field.is_physics_processing(), "Desativar grama deve ocultar e suspender sua atualização.")
	_check(field.get_active_chunk_count() == 0 and field.get_total_instance_count() == 0,
			"Grama desativada não deve reportar instâncias ativas.")
	field.enabled = true
	_check(field.visible and field.is_physics_processing(), "Reativar grama deve retomar a atualização.")
	_check(_resource_ids(field) == original_ids, "Reativar grama deve reutilizar o pool existente.")
	field.set_physics_process(false)

	var initially_disabled: GrassField = FieldScript.new()
	initially_disabled.enabled = false
	initially_disabled.blades_per_side = 4
	holder.add_child(initially_disabled)
	initially_disabled.configure(player)
	_check(initially_disabled.get_child_count() == 0, "Grama inicialmente desativada não deve alocar o pool.")
	initially_disabled.enabled = true
	_check(initially_disabled.get_total_instance_count() == 400,
			"O perfil econômico deve criar somente 400 tufos ao ser ativado.")
	initially_disabled.set_physics_process(false)
	holder.queue_free()
	await process_frame

	# Integração com o mapa finito: tufos acompanham a superfície e seus limites.
	var landscape := Node3D.new()
	root.add_child(landscape)
	var terrain: CartoonTerrain = load("res://scripts/terrain.gd").new()
	landscape.add_child(terrain)
	terrain.setup(StandardMaterial3D.new())
	var terrain_player := Node3D.new()
	landscape.add_child(terrain_player)
	var terrain_field: GrassField = FieldScript.new()
	landscape.add_child(terrain_field)
	terrain_field.configure(terrain_player, terrain)
	terrain_field.set_physics_process(false)
	var terrain_ids: Array = _resource_ids(terrain_field)
	var correct_height: bool = true
	var correct_slopes: bool = true
	var correct_bounds: bool = true
	var stable_resources: bool = true
	var active_tufts: int = 0
	var hidden_tufts: int = 0
	for point in [Vector3.ZERO, Vector3(36, 0, -20), Vector3(-108, 0, -92),
			Vector3(155, 0, 40), Vector3(-175, 0, 130), Vector3(247, 0, 247)]:
		_refresh_at(terrain_field, terrain_player, point)
		stable_resources = stable_resources and _resource_ids(terrain_field) == terrain_ids
		correct_bounds = correct_bounds and _all_blades_inside_bounds(terrain_field)
		for slot in terrain_field._chunks.size():
			var chunk: MultiMeshInstance3D = terrain_field._chunks[slot]
			for instance in chunk.multimesh.instance_count:
				var transform: Transform3D = _instance_transform(terrain_field, slot, instance)
				if absf(transform.basis.determinant()) < 0.00001:
					hidden_tufts += 1
					continue
				active_tufts += 1
				var at: Vector3 = chunk.position + transform.origin
				correct_height = correct_height and absf(at.y - terrain.get_height(at.x, at.z) - 0.012) < 0.002
				var normal: Vector3 = terrain.get_normal(at.x, at.z).normalized()
				correct_slopes = correct_slopes and terrain.is_inside_map(at.x, at.z, 0.3)
				correct_slopes = correct_slopes and normal.y >= 0.799 and terrain.get_height(at.x, at.z) <= 32.001
				var angle: float = acos(clampf(normal.y, -1.0, 1.0))
				if angle > deg_to_rad(35.0):
					normal = Vector3.UP.slerp(normal, deg_to_rad(35.0) / angle)
				correct_slopes = correct_slopes and transform.basis.y.normalized().dot(normal) > 0.999
	_check(active_tufts > 0, "Regiões caminháveis devem ter grama visível.")
	_check(hidden_tufts > 0, "Picos, encostas fortes e bordas devem excluir tufos inadequados.")
	_check(correct_height, "Cada tufo visível deve apoiar sua raiz na altura exata do terreno.")
	_check(correct_slopes, "Tufos devem respeitar limites e inclinar no máximo 35 graus.")
	_check(correct_bounds, "Bounds locais devem acompanhar as alturas e inclinações das colinas.")
	_check(stable_resources, "Acompanhar relevo e limites não deve recriar nós ou recursos.")
	var outside: float = terrain.get_map_half_extent() + terrain_field.get_render_distance() + terrain_field.get_chunk_size() * 2.0
	_refresh_at(terrain_field, terrain_player, Vector3(outside, 0, -outside))
	var outside_hidden: bool = true
	for chunk in terrain_field._chunks:
		outside_hidden = outside_hidden and not chunk.visible
	_check(outside_hidden, "Fora do mapa os chunks sem tufos devem ficar ocultos.")
	_refresh_at(terrain_field, terrain_player, Vector3.ZERO)
	_check(terrain_field._chunks[0].multimesh.custom_aabb.position.y < 0.5,
			"Ao voltar ao centro, os bounds devem abandonar a altura das montanhas.")
	landscape.queue_free()
	await process_frame
	print("Campo de grama: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
