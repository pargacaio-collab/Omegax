class_name HealingTreeAura021
extends RefCounted
## 0.2.1: aura roxa de cura da árvore mística, para ela se destacar das outras árvores:
##   * HealingHalo  — brilho roxo em volta da copa (borda de uma esfera, aditivo);
##   * HealingCurtain — cortina de luz baixa exatamente no raio de cura (8 m);
##   * HealingMotes — faíscas roxas subindo dentro da área de cura;
##   * HealingPetals — pétalas de luz caindo devagar da copa;
##   * HealingGlow  — luz roxa suave (só Alto/Ultra).
## Só visual: a cura continua decidida pela autoridade (world_rules_012 / world012.mjs).

const AURA_SHADER = preload("res://art/healing_aura_021.gdshader")
const HEAL_RADIUS := 8.0
const CROWN_CENTER := Vector3(0, 7.3, .2)
const CROWN_SIZE := Vector3(7.4, 3.8, 7.2)
const MOTES := [16, 32, 48, 64]
const PETALS := [8, 16, 24, 32]
const DRAW_RANGE := [150.0, 220.0, 320.0, 420.0]

static var _halo_mesh: SphereMesh
static var _curtain_mesh: ArrayMesh
static var _halo_material: ShaderMaterial
static var _curtain_material: ShaderMaterial
static var _spark_material: StandardMaterial3D
static var _spark_texture: ImageTexture


static func create() -> Node3D:
	_ensure()
	var aura := Node3D.new()
	aura.name = "HealingAura"
	var halo := MeshInstance3D.new()
	halo.name = "HealingHalo"
	halo.mesh = _halo_mesh
	halo.material_override = _halo_material
	halo.position = CROWN_CENTER
	halo.scale = CROWN_SIZE
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.add_child(halo)
	var curtain := MeshInstance3D.new()
	curtain.name = "HealingCurtain"
	curtain.mesh = _curtain_mesh
	curtain.material_override = _curtain_material
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.add_child(curtain)
	aura.add_child(_particles("HealingMotes", true))
	aura.add_child(_particles("HealingPetals", false))
	var light := OmniLight3D.new()
	light.name = "HealingGlow"
	light.light_color = Color(0.72, 0.38, 1.0)
	light.light_energy = 1.5
	light.omni_range = 11.0
	light.position = Vector3(0, 3.2, 0)
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60.0
	light.distance_fade_length = 15.0
	light.visible = false
	aura.add_child(light)
	return aura


## Qualidade: menos partículas no Mínimo, luz só no Alto/Ultra, alcance de desenho.
static func apply_quality(aura: Node3D, quality_level: int) -> void:
	if aura == null: return
	var level := clampi(quality_level, 0, 3)
	for child in aura.get_children():
		if child is CPUParticles3D:
			(child as CPUParticles3D).amount = (MOTES if child.name == "HealingMotes" else PETALS)[level]
			(child as CPUParticles3D).visibility_range_end = DRAW_RANGE[level] * 0.6
		elif child is GeometryInstance3D:
			(child as GeometryInstance3D).visibility_range_end = DRAW_RANGE[level]
		elif child is OmniLight3D:
			child.visible = level >= 2


## Liga/desliga a simulação das faíscas (longe do jogador elas param de gastar processador).
static func set_active(aura: Node3D, active: bool) -> void:
	if aura == null: return
	for child in aura.get_children():
		if child is CPUParticles3D:
			var particles := child as CPUParticles3D
			if particles.emitting == active and particles.visible == active: continue
			particles.emitting = active
			particles.visible = active
			particles.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
			if active: particles.restart()


static func _ensure() -> void:
	if _halo_mesh != null: return
	_halo_mesh = SphereMesh.new()
	_halo_mesh.radius = 1.0
	_halo_mesh.height = 2.0
	_halo_mesh.radial_segments = 20
	_halo_mesh.rings = 10
	_halo_material = ShaderMaterial.new()
	_halo_material.shader = AURA_SHADER
	_halo_material.set_shader_parameter("mode", 0)
	_halo_material.set_shader_parameter("strength", 0.40)
	_halo_material.set_shader_parameter("aura_color", Color(0.62, 0.16, 1.0))
	_curtain_material = ShaderMaterial.new()
	_curtain_material.shader = AURA_SHADER
	_curtain_material.set_shader_parameter("mode", 1)
	_curtain_material.set_shader_parameter("strength", 0.34)
	_curtain_material.set_shader_parameter("aura_color", Color(0.66, 0.20, 1.0))
	_curtain_mesh = _build_curtain(HEAL_RADIUS, 2.4, 48)
	_spark_texture = _make_spark_texture()
	_spark_material = StandardMaterial3D.new()
	_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spark_material.vertex_color_use_as_albedo = true
	_spark_material.albedo_texture = _spark_texture
	_spark_material.disable_receive_shadows = true


## Anel vertical aberto: UV.x dá a volta (0..1), UV.y sobe (0 no chão, 1 no topo).
static func _build_curtain(radius: float, height: float, sides: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in sides:
		var a0 := float(n) / float(sides)
		var a1 := float(n + 1) / float(sides)
		var p0 := Vector3(cos(a0 * TAU) * radius, -0.5, sin(a0 * TAU) * radius)
		var p1 := Vector3(cos(a1 * TAU) * radius, -0.5, sin(a1 * TAU) * radius)
		var q0 := p0 + Vector3.UP * height
		var q1 := p1 + Vector3.UP * height
		var normal := Vector3(cos(a0 * TAU), 0, sin(a0 * TAU))
		for vertex in [[p0, Vector2(a0, 0)], [q0, Vector2(a0, 1)], [q1, Vector2(a1, 1)], [p0, Vector2(a0, 0)], [q1, Vector2(a1, 1)], [p1, Vector2(a1, 0)]]:
			tool.set_normal(normal)
			tool.set_uv(vertex[1])
			tool.add_vertex(vertex[0])
	return tool.commit()


static func _particles(label: String, rising: bool) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.26, 0.26) if rising else Vector2(0.20, 0.20)
	quad.material = _spark_material
	var particles := CPUParticles3D.new()
	particles.name = label
	particles.mesh = quad
	particles.local_coords = false
	particles.amount = 32 if rising else 16
	particles.lifetime = 4.5 if rising else 6.0
	particles.preprocess = particles.lifetime
	if rising:
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		particles.emission_ring_axis = Vector3.UP
		particles.emission_ring_radius = HEAL_RADIUS - 0.5
		particles.emission_ring_inner_radius = 0.9
		particles.emission_ring_height = 0.3
		particles.position = Vector3(0, 0.3, 0)
		particles.direction = Vector3.UP
		particles.spread = 12.0
		particles.gravity = Vector3(0, 0.35, 0)
		particles.initial_velocity_min = 0.6
		particles.initial_velocity_max = 1.4
	else:
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		particles.emission_box_extents = Vector3(5.0, 0.6, 5.0)
		particles.position = Vector3(0, 6.2, 0)
		particles.direction = Vector3.DOWN
		particles.spread = 40.0
		particles.gravity = Vector3(0, -0.18, 0)
		particles.initial_velocity_min = 0.15
		particles.initial_velocity_max = 0.45
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.70, 1.0, 0.0))
	ramp.set_color(1, Color(0.62, 0.25, 1.0, 0.0))
	ramp.add_point(0.18, Color(0.88, 0.50, 1.0, 1.0))
	ramp.add_point(0.65, Color(0.64, 0.22, 1.0, 0.85))
	particles.color_ramp = ramp
	particles.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 14, 20))
	return particles


## Brilho em forma de estrela de quatro pontas (centro forte e raios finos).
static func _make_spark_texture() -> ImageTexture:
	var size := 32
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - size * 0.5, y + 0.5 - size * 0.5) / (size * 0.5)
			var core := clampf(1.0 - d.length() * 1.6, 0.0, 1.0)
			var rays := clampf(1.0 - absf(d.x) * 9.0, 0.0, 1.0) * clampf(1.0 - absf(d.y), 0.0, 1.0)
			rays = maxf(rays, clampf(1.0 - absf(d.y) * 9.0, 0.0, 1.0) * clampf(1.0 - absf(d.x), 0.0, 1.0))
			var a := clampf(core * core + rays * 0.8, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(image)
