extends SceneTree
## Transição real: preparar efeitos atrás da tela sem iniciar a jogabilidade.

const Loader = preload("res://scripts/scene_loader.gd")
const Profile = preload("res://scripts/profile_009.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	if not Profile.has_nick():
		Profile.create_nick("Loading_Test")
	set_meta("graphics_quality", "economy")
	set_meta("grass_quality", 0)
	root.get_node("Session").set_game_mode("explore")
	_check(Loader.go(self, "res://scenes/main.tscn") == OK, "A partida usa o carregador real.")
	var saw_warmup := false
	var blocked_during_warmup := true
	var silent_warmup := true
	var shortcuts_blocked := true
	var world: Node
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene == null or not current_scene.has_node("Player"):
			continue
		world = current_scene
		var warmup := world.get_node_or_null("VisualWarmup010")
		if warmup != null:
			saw_warmup = true
			blocked_during_warmup = blocked_during_warmup and paused and root.has_node("LoadingOverlay010")
			silent_warmup = silent_warmup and warmup._cue_count == 0
			var hud: Node = world.online_world._hud
			for key in [KEY_H, KEY_TAB]:
				var event := InputEventKey.new()
				event.pressed = true
				event.keycode = key
				hud._input(event)
			shortcuts_blocked = shortcuts_blocked and world.controls.input_blocked \
					and not hud._inventory_editing and not is_instance_valid(hud._editor)
		if not root.has_node("LoadingOverlay010"):
			break
	_check(is_instance_valid(world), "A cena de jogo termina de carregar.")
	_check(saw_warmup and blocked_during_warmup, "Os materiais são preparados com a tela cobrindo a partida pausada.")
	_check(silent_warmup, "A preparação não reproduz sons de teste.")
	_check(shortcuts_blocked, "Os atalhos de inventário e editor de HUD ficam bloqueados durante a preparação.")
	_check(not paused and not root.has_node("LoadingOverlay010"), "A tela e a pausa temporárias são liberadas.")
	if is_instance_valid(world):
		_check(not world.has_node("VisualWarmup010"), "O pool temporário não permanece na partida.")
		_check(not world.controls.input_blocked, "Os controles voltam após o carregamento.")
		_check(root.find_children("*", "SubViewport", true, false).is_empty(), "Nenhum viewport de lobby permanece na partida.")
		world.queue_free()
	await process_frame
	await create_timer(0.15, true).timeout
	print("Carregamento 0.1.0: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures else 0)
