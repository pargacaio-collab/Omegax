class_name WeaponModels015
extends RefCounted
## Equipped source geometry, including knife variants, in one static loot batch.
const Gun = preload("res://scripts/simple_gun.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const LOOT_SHADER := "shader_type spatial;\n#include \"res://art/wrap_patterns_021.gdshaderinc\"\nuniform vec4 base_color : source_color;\nuniform vec4 accent_color : source_color;\nuniform int pattern = 0;\nvoid fragment(){\nvec3 tint=COLOR.rgb;\nif(UV2.y>0.5){ vec4 w=wrap_pattern(vec3(UV,UV2.x),pattern,base_color.rgb,accent_color.rgb); tint=w.rgb; EMISSION=accent_color.rgb*w.a*0.55; }\nALBEDO=tint; METALLIC=0.50; ROUGHNESS=0.43;\n}"
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
static var _shader: Shader

static func create_weapon(id: String, wrap: String = "classic", melee: String = "classic") -> Node3D:
	var root := Node3D.new()
	root.name = "LootWeapon_" + id
	if not id in Gun.WEAPON_IDS: return root
	wrap = str(Cosmetics.get_wrap(wrap).id)
	melee = str(Cosmetics.get_melee(melee).id)
	var key := id + ":" + wrap + ":" + melee
	if not _meshes.has(key): _meshes[key] = _bake(id, wrap, melee)
	if not _materials.has(wrap):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = LOOT_SHADER
		var material := ShaderMaterial.new()
		material.shader = _shader
		var selected: Dictionary = Cosmetics.get_wrap(wrap)
		material.set_shader_parameter("base_color", selected.color)
		material.set_shader_parameter("accent_color", selected.accent)
		material.set_shader_parameter("pattern", {"ember":0,"arctic":1,"nebula":2}.get(wrap,0))
		_materials[wrap] = material
	var model := MeshInstance3D.new()
	model.name = "WeaponSurface"
	model.mesh = _meshes[key]
	model.material_override = _materials[wrap]
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.visibility_range_end = 85.0
	root.add_child(model)
	return root

static func _bake(id: String, wrap: String, melee: String) -> ArrayMesh:
	Gun._prepare_resources()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts: Array = (Gun.melee_parts(melee) if id == "melee" else Gun._shared_meshes[id]).duplicate()
	for part in parts:
		var mesh: Mesh = part[1]
		var transform := Transform3D(Basis.from_euler(part[4]),part[3])
		var material: StandardMaterial3D = Gun._shared_materials.get(str(part[2]))
		var tint := material.albedo_color if material != null else Color.WHITE
		var wrapped := wrap != "classic" and str(part[2]) in Gun.BODY_KEYS
		if id == "melee" and melee != "classic":
			if str(part[2]) == "blade": tint = Cosmetics.get_melee(melee).color
			elif str(part[2]) == "melee_accent": tint = Cosmetics.get_melee(melee).accent
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if indices.is_empty():
				indices.resize(points.size())
				for i in points.size(): indices[i] = i
			for index in indices:
				tool.set_color(tint)
				tool.set_normal((transform.basis*normals[index]).normalized())
				# Retain source coordinates for the exact equipped procedural wrap.
				tool.set_uv(Vector2(points[index].x,points[index].y))
				tool.set_uv2(Vector2(points[index].z,1.0 if wrapped else 0.0))
				tool.add_vertex(transform*points[index])
	tool.index()
	return tool.commit()
