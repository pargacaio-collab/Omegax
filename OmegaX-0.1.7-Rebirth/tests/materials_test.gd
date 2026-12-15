extends SceneTree
## Regressão dos atributos de material em árvores/nuvens geradas para MultiMesh.
## Valida dados da malha; a aparência ainda precisa ser conferida na GPU Android.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func check_mesh(mesh: ArrayMesh, label: String, triangle_budget: int, tree: bool) -> void:
	check(mesh.get_surface_count() == 1, label + ": deve manter uma superfície para o lote.")
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check(indices.size() > 0 and indices.size() <= triangle_budget * 3, label + ": geometria deve respeitar o orçamento do LOD.")
	check(uvs.size() == vertices.size() and normals.size() == vertices.size(),
			label + ": cada vértice deve ter gradiente UV e normal.")
	check(arrays[Mesh.ARRAY_COLOR] == null, label + ": as cores não devem depender do canal COLOR do MultiMesh.")
	var valid: bool = true
	var has_wood: bool = false
	var has_leaves: bool = false
	var darkest: float = INF
	var lightest: float = -INF
	for vertex in vertices.size():
		var uv: Vector2 = uvs[vertex]
		valid = valid and is_finite(uv.x) and is_finite(uv.y)
		valid = valid and uv.y >= 0.0 and uv.y <= 1.0 and (uv.x == 0.0 or uv.x == 1.0)
		valid = valid and vertices[vertex].is_finite() and normals[vertex].is_finite()
		valid = valid and is_equal_approx(normals[vertex].length(), 1.0)
		has_wood = has_wood or uv.x == 0.0
		has_leaves = has_leaves or uv.x == 1.0
		darkest = minf(darkest, uv.y)
		lightest = maxf(lightest, uv.y)
	check(valid, label + ": atributos devem ser finitos, normalizados e dentro da faixa da paleta.")
	check(lightest - darkest > 0.7, label + ": o gradiente pintado deve variar na malha.")
	if tree:
		check((arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).size() == vertices.size(), label + ": detalhes de casca e folhas precisam de UV2 próprios.")
		check((arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() == vertices.size() * 4, label + ": normal maps precisam de tangentes.")
		check(has_wood and has_leaves, label + ": tronco e folhas devem selecionar paletas diferentes.")
		var separate_materials: bool = true
		for triangle in range(0, indices.size(), 3):
			var first_material: float = uvs[indices[triangle]].x
			separate_materials = separate_materials and uvs[indices[triangle + 1]].x == first_material
			separate_materials = separate_materials and uvs[indices[triangle + 2]].x == first_material
		check(separate_materials, label + ": nenhum triângulo deve misturar madeira e folhas.")
	else:
		check(not has_leaves and darkest < 0.15 and lightest > 0.85,
				label + ": a nuvem deve preservar a base azulada e o topo claro.")


func run() -> void:
	var forest: CartoonForest = load("res://scripts/forest.gd").new()
	check_mesh(forest._build_oak(false), "Árvore redonda próxima", 800, true)
	check_mesh(forest._build_oak(true), "Árvore redonda distante", 80, true)
	check_mesh(forest._build_pine(false), "Pinheiro próximo", 340, true)
	check_mesh(forest._build_pine(true), "Pinheiro distante", 60, true)
	check_mesh(forest._build_birch(false), "Bétula próxima", 420, true)
	check_mesh(forest._build_birch(true), "Bétula distante", 80, true)
	# 0.1.7: modelos esculpidos (Equilibrado usa "near"; Alto/Ultra usam "hi").
	for kind in ["oak", "pine", "birch"]:
		for spec in [["near", 1000], ["far", 160], ["hi", 3000]]:
			var scene := load("res://art/models/trees/tree_%s_%s.glb" % [kind, spec[0]]) as PackedScene
			check(scene != null, "Árvore 0.1.7 %s/%s existe" % [kind, spec[0]])
			if scene == null: continue
			var node := scene.instantiate()
			var found := node.find_children("*", "MeshInstance3D", true, false)
			var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
			var tris := 0
			if mesh != null:
				for surface in mesh.get_surface_count():
					tris += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			check(mesh != null and tris > 0 and tris <= int(spec[1]), "Árvore 0.1.7 %s/%s respeita o orçamento (%d triângulos)" % [kind, spec[0], tris])
			node.free()
	var atmosphere: CartoonAtmosphere = load("res://scripts/atmosphere.gd").new()
	# 0.2.1: os volumes de nuvem 3D baixos saíram; as nuvens ficam no shader do céu.
	check(atmosphere.get_cloud_count() == 0 and atmosphere.get_triangle_count() == 0, "Sem volumes de nuvem 3D baixos sobre o mapa (0.2.1).")
	forest.free()
	atmosphere.free()
	print("Materiais: ", checks - failures, "/", checks, " verificações aprovadas (dados; sem validação visual de GPU).")
	quit(1 if failures > 0 else 0)
