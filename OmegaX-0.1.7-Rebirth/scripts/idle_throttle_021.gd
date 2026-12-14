class_name IdleThrottle021
extends Node
## 0.2.1: economia de bateria/calor nas telas de menu. Depois de IDLE_SECONDS sem
## toque, mouse ou tecla, o jogo desenha no máximo IDLE_FPS quadros por segundo.
## Qualquer entrada devolve na hora o limite escolhido nas configurações.
## Não é usado dentro da partida.
const Settings = preload("res://scripts/user_settings.gd")
const IDLE_SECONDS := 10.0
const IDLE_FPS := 30
var _idle := 0.0
var throttled := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length_squared() < 0.01: return
	_idle = 0.0
	if throttled: _restore()


func _process(delta: float) -> void:
	if throttled: return
	_idle += minf(delta, 0.5)
	if _idle < IDLE_SECONDS: return
	var limit := int(Settings.get_value("fps_limit", 60))
	if limit == 0 or limit > IDLE_FPS:
		Engine.max_fps = IDLE_FPS
		throttled = true


func _restore() -> void:
	throttled = false
	Engine.max_fps = int(Settings.get_value("fps_limit", 60))


func _exit_tree() -> void:
	if throttled: _restore()
