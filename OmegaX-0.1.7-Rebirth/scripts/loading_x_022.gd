extends Control
## 0.2.2: X decorativo do Omega X nas telas de carregamento (lobby, partidas e
## preparação do mundo). Só desenho: não recebe toques nem atrasa o carregamento.
## Mesmo estilo do X da tela de instalação (install_screen_021.gd), menor e à direita,
## com brilho pulsando e uma faixa de luz atravessando as hastes.

const ACCENT := Color(0.66, 0.36, 1.0)
const ACCENT_LIGHT := Color(0.86, 0.70, 1.0)
var _time := 0.0


func _init() -> void:
	name = "LoadingX022"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_time += minf(delta, 0.1)
	queue_redraw()


func get_logo_center() -> Vector2:
	# Retrato (celular em pé) usa o centro; paisagem fica à direita do texto.
	return Vector2(size.x * (0.5 if size.x < size.y else 0.74), size.y * 0.44)


func get_logo_half() -> float:
	return minf(size.x, size.y) * 0.27


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0: return
	var center := get_logo_center()
	var half := get_logo_half()
	for ring in 5:
		draw_circle(center, half * (0.55 + 0.22 * ring), Color(ACCENT, 0.03))
	var glow := 0.80 + 0.20 * sin(_time * 1.6)
	var thickness := half * 0.34
	var bars: Array = []
	for angle in [PI * 0.25, -PI * 0.25]:
		var along := Vector2.from_angle(angle)
		bars.append([center - along * half, center + along * half, along, Vector2(-along.y, along.x)])
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness * 1.8, 10.0, 0.0, 1.0), Color(ACCENT, 0.10 * glow))
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness + 6.0, 3.0, 0.0, 1.0), Color(ACCENT_LIGHT, 0.50 * glow))
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness, 0.0, 0.0, 1.0), Color(0.24, 0.12, 0.42))
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness * 0.45, -half * 0.08, 0.0, 1.0), Color(0.36, 0.20, 0.60))
	# Faixa de luz que corre pelas hastes a cada ~2,5 s.
	var sweep := fmod(_time * 0.4, 1.0)
	if sweep < 0.7:
		var from := clampf(sweep / 0.7 - 0.1, 0.0, 1.0)
		var to := clampf(sweep / 0.7 + 0.02, 0.0, 1.0)
		for bar in bars:
			if to - from < 0.01: break
			draw_colored_polygon(_quad(bar, thickness * 0.8, 0.0, from, to), Color(ACCENT_LIGHT, 0.28))


## Quadrilátero ao longo de uma haste, do trecho `from` até `to` (0..1).
func _quad(bar: Array, width: float, extend: float, from: float, to: float) -> PackedVector2Array:
	var start: Vector2 = bar[0] - bar[2] * extend
	var finish: Vector2 = bar[1] + bar[2] * extend
	var a := start.lerp(finish, from)
	var b := start.lerp(finish, to)
	var side: Vector2 = bar[3] * width * 0.5
	return PackedVector2Array([a + side, b + side, b - side, a - side])
