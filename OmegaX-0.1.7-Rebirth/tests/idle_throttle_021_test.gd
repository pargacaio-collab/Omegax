extends SceneTree
## 0.2.1: lobby parado reduz o FPS; um toque devolve o limite do jogador.
const Throttle = preload("res://scripts/idle_throttle_021.gd")
const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1; push_error(label); print("FAIL ", label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var previous := int(Settings.get_value("fps_limit", 60))
	Engine.max_fps = 60
	var node: Node = Throttle.new()
	root.add_child(node)
	node._process(5.0)
	check(not node.throttled and Engine.max_fps == 60, "Antes de 10 s nada muda")
	for i in 30: node._process(0.5)
	check(node.throttled and Engine.max_fps == Throttle.IDLE_FPS, "Parado: 30 FPS (%d)" % Engine.max_fps)
	var touch := InputEventScreenTouch.new(); touch.pressed = true; touch.position = Vector2(100, 100)
	node._input(touch)
	check(not node.throttled and Engine.max_fps == previous, "Toque volta ao limite do jogador (%d)" % Engine.max_fps)
	var still := InputEventMouseMotion.new()
	for i in 30: node._process(0.5)
	node._input(still)
	check(node.throttled, "Movimento parado do mouse não acorda")
	node.queue_free()
	await process_frame
	check(Engine.max_fps == previous, "Sair do lobby devolve o limite")
	# O lobby real cria o redutor.
	var launcher = load("res://scenes/launcher.tscn").instantiate()
	root.add_child(launcher)
	await process_frame
	check(launcher.get_node_or_null("IdleThrottle021") != null, "Lobby usa o redutor de FPS parado")
	launcher.queue_free()
	await process_frame
	print("IDLE_THROTTLE_021 %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
