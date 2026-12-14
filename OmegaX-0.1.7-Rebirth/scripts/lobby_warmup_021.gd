class_name LobbyWarmup021
extends Node
## 0.2.1: pré-carrega o lobby enquanto a tela "Carregando lobby…" está aberta.
## Monta uma vez, numa mini-tela escondida, cada skin, arma, faca, envelope,
## emote e cor de asa-delta. Assim os modelos ficam guardados na memória e os
## efeitos visuais (shaders) já ficam prontos: o primeiro clique no guarda-roupa
## não trava. Também guarda as miniaturas do guarda-roupa.
## Roda só uma vez por abertura do jogo (voltar de uma partida não repete).

signal progressed(value: float)
signal finished

const Avatar = preload("res://scripts/skin_avatar.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const FlightModels = preload("res://scripts/flight_models_012.gd")
const Palette = preload("res://scripts/glider_palette_015.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const THUMBNAILS := "res://art/ui/wardrobe/%s_%s.png"
const VIEW_SIZE := Vector2i(96, 96)

static var done := false
static var _kept: Array = []
var _viewport: SubViewport
var _stage: Node3D
var _steps: Array[Callable] = []
var _index := 0
var _running := false


static func needed() -> bool:
	return not done


## Lista de etapas (cada uma cabe num quadro, para a barra continuar andando).
func _plan() -> void:
	_steps.clear()
	_steps.append(_load_thumbnails)
	for skin in Cosmetics.SKINS:
		var id := str(skin.id)
		_steps.append(func(): _show_avatar(id, ""))
	for emote in Cosmetics.EMOTES:
		var id := str(emote.id)
		_steps.append(func(): _show_avatar("mr_shadow", id))
	for weapon_id in Weapons.all_ids():
		var id := str(weapon_id)
		if id == "melee": continue
		_steps.append(func(): _show_gun(id, "classic", "classic"))
	for melee in Cosmetics.MELEE_SKINS:
		var id := str(melee.id)
		_steps.append(func(): _show_gun("melee", "classic", id))
	for wrap in Cosmetics.WRAPS:
		var id := str(wrap.id)
		_steps.append(func(): _show_gun("rifle", id, "classic"))
	_steps.append(_show_gliders)


func get_step_count() -> int:
	if _steps.is_empty(): _plan()
	return _steps.size()


## Roda todas as etapas, um quadro por etapa. Emite progressed(0..1) e finished.
func run() -> void:
	if _running: return
	_running = true
	if done:
		progressed.emit(1.0)
		finished.emit()
		return
	_plan()
	# Os modelos de arma/faca ficam guardados enquanto o lobby estiver aberto.
	Gun.retain_shared(true)
	_build_stage()
	var tree := get_tree()
	for index in _steps.size():
		_index = index
		_clear_stage()
		_steps[index].call()
		# Dois quadros: um para montar, outro para desenhar (compila os shaders).
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await tree.process_frame
		await tree.process_frame
		progressed.emit(float(index + 1) / float(_steps.size()))
	_clear_stage()
	if is_instance_valid(_viewport): _viewport.queue_free()
	done = true
	_running = false
	finished.emit()


func _build_stage() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "LobbyWarmupView"
	_viewport.size = VIEW_SIZE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	var world := Node3D.new()
	_viewport.add_child(world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.75, 0.9)
	var holder := WorldEnvironment.new()
	holder.environment = environment
	world.add_child(holder)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 200, 0)
	world.add_child(sun)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.0, -3.2)
	world.add_child(camera)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.current = true
	_stage = Node3D.new()
	_stage.name = "WarmupItems"
	world.add_child(_stage)


func _clear_stage() -> void:
	if not is_instance_valid(_stage): return
	for child in _stage.get_children():
		child.queue_free()


func _load_thumbnails() -> void:
	for spec in [["skin", Cosmetics.SKINS], ["emote", Cosmetics.EMOTES], ["wrap", Cosmetics.WRAPS],
			["melee", Cosmetics.MELEE_SKINS], ["glider_color", Cosmetics.GLIDER_COLORS]]:
		for entry in spec[1]:
			var path := THUMBNAILS % [str(spec[0]), str(entry.id)]
			if ResourceLoader.exists(path): _kept.append(load(path))
	for id in Weapons.all_ids():
		var path := THUMBNAILS % ["weapon", str(id)]
		if ResourceLoader.exists(path): _kept.append(load(path))


func _show_avatar(skin: String, emote: String) -> void:
	var avatar: SkinAvatar = Avatar.new()
	avatar.set_skin(skin)
	_stage.add_child(avatar)
	if not emote.is_empty():
		avatar.play_emote(emote)
		var clip := StringName("emote_" + emote)
		if avatar.animation_player.has_animation(clip):
			avatar.animation_player.play(clip)
			avatar.animation_player.seek(0.5, true)
	else:
		avatar.animation_player.play(StringName("presentation_idle_" + skin) if avatar.animation_player.has_animation(StringName("presentation_idle_" + skin)) else &"presentation_idle")


func _show_gun(weapon: String, wrap: String, melee: String) -> void:
	var gun: SimpleGun = Gun.new()
	gun.audio_enabled = false
	_stage.add_child(gun)
	gun.set_weapon(weapon)
	gun.set_cosmetics(wrap, melee)
	gun.position = Vector3(0, 0.9, 0)


func _show_gliders() -> void:
	for index in Cosmetics.GLIDER_COLORS.size():
		var glider := FlightModels.glider(str(Cosmetics.GLIDER_COLORS[index].id))
		glider.position = Vector3((index - 3.5) * 0.4, 1.4, 2.0)
		glider.scale = Vector3.ONE * 0.2
		_stage.add_child(glider)
