class_name InstallScreen021
extends Control
## 0.2.1: tela própria da instalação de conteúdo (primeira abertura e depois de atualizar).
##
## Não é a tela de carregamento das partidas: tem o X do Omega X grande ao fundo, o
## título "INSTALANDO CONTEÚDO" e uma barra única do começo ao fim com a porcentagem
## exata (a mesma que a barra mostra). As três fases do trabalho real viram uma só:
##   carregar o mapa (0–35%), preparar o mundo (35–55%) e passear pelo mapa compilando
##   e guardando os efeitos (55–100%).
## O som do jogo fica mudo durante toda a instalação (ver GamePrepare020.start).

const Settings = preload("res://scripts/user_settings.gd")
const PHASES := {"load": Vector2(0.0, 0.35), "world": Vector2(0.35, 0.55), "sweep": Vector2(0.55, 1.0)}
const BACKGROUND := Color(0.020, 0.010, 0.055)
const ACCENT := Color(0.66, 0.36, 1.0)
const ACCENT_LIGHT := Color(0.86, 0.70, 1.0)

var _target := 0.0
var _shown := 0.0
var _time := 0.0
var _stage := ""
var _title: Label
var _status: Label
var _percent: Label
var _note: Label


func _init() -> void:
	name = "InstallScreen021"
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = _label(Settings.tr_text("INSTALANDO CONTEÚDO", "INSTALLING CONTENT"), 30, Color.WHITE)
	_title.name = "InstallTitle"
	_status = _label(Settings.tr_text("Preparando o mapa do Battle Royale", "Preparing the Battle Royale map"), 15, Color(0.80, 0.74, 0.95))
	_status.name = "InstallStatus"
	_percent = _label("0%", 22, Color.WHITE)
	_percent.name = "InstallPercent"
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note = _label(Settings.tr_text("Só acontece na primeira vez e depois de cada atualização. Não feche o jogo.",
			"Only happens the first time and after each update. Don't close the game."), 13, Color(1, 1, 1, 0.5))
	_note.name = "InstallNote"
	resized.connect(_layout)
	_layout()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


## Progresso de uma fase ("load", "world" ou "sweep"), de 0 a 1. A barra nunca volta.
func set_phase(phase: String, value: float, stage: String = "") -> void:
	var span: Vector2 = PHASES.get(phase, Vector2(0, 1))
	_target = maxf(_target, lerpf(span.x, span.y, clampf(value, 0.0, 1.0)))
	if not stage.is_empty(): _stage = stage


func complete() -> void:
	_target = 1.0
	_shown = 1.0
	_refresh()


func get_progress() -> float:
	return _shown


func get_percent() -> int:
	return floori(_shown * 100.0 + 0.0001)


func _process(delta: float) -> void:
	_time += minf(delta, 0.1)
	# Sobe suave até o progresso real, sem passar dele.
	_shown = minf(_target, _shown + maxf(0.002, (_target - _shown) * minf(1.0, delta * 6.0)))
	_refresh()
	queue_redraw()


func _refresh() -> void:
	if _percent == null: return
	_percent.text = "%d%%" % get_percent()
	if not _stage.is_empty(): _status.text = _stage


func _bar_rect() -> Rect2:
	var width := minf(size.x * 0.72, 900.0)
	return Rect2(Vector2((size.x - width) * 0.5, size.y * 0.80), Vector2(width, 14))


func _layout() -> void:
	if _title == null: return
	var bar := _bar_rect()
	_title.position = Vector2(bar.position.x, bar.position.y - 74)
	_title.size = Vector2(bar.size.x, 40)
	_status.position = Vector2(bar.position.x, bar.position.y - 32)
	_status.size = Vector2(bar.size.x - 90, 24)
	_percent.position = Vector2(bar.end.x - 120, bar.position.y - 38)
	_percent.size = Vector2(120, 30)
	_note.position = Vector2(bar.position.x, bar.end.y + 14)
	_note.size = Vector2(bar.size.x, 22)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	# Brilho roxo suave atrás do logo.
	var center := Vector2(size.x * 0.5, size.y * 0.40)
	var unit := minf(size.x, size.y)
	for ring in 6:
		var radius := unit * (0.18 + 0.07 * ring)
		draw_circle(center, radius, Color(ACCENT, 0.035))
	_draw_logo_x(center, unit * 0.30, 0.85 + 0.15 * sin(_time * 1.6))
	# Barra de instalação.
	var bar := _bar_rect()
	var radius := bar.size.y * 0.5 - 1.0
	draw_style_box(_box(Color(1, 1, 1, 0.08), radius), bar)
	if _shown > 0.0:
		var fill := Rect2(bar.position, Vector2(maxf(bar.size.y, bar.size.x * _shown), bar.size.y))
		draw_style_box(_box(ACCENT, radius), fill)
		# Faixa de luz andando dentro da parte cheia.
		var shine_x := fmod(_time * 260.0, maxf(1.0, fill.size.x + 120.0)) - 60.0
		var shine := Rect2(fill.position + Vector2(clampf(shine_x, 0.0, fill.size.x), 0), Vector2(clampf(60.0, 0.0, fill.size.x - clampf(shine_x, 0.0, fill.size.x)), fill.size.y))
		if shine.size.x > 1.0: draw_style_box(_box(Color(ACCENT_LIGHT, 0.35), radius), shine)


## O X do Omega X: duas hastes grossas cruzadas. Brilho e contorno primeiro, depois o
## miolo opaco das duas por cima: o X fica sólido, sem as bordas se cruzando no meio.
func _draw_logo_x(center: Vector2, half: float, glow: float) -> void:
	var thickness := half * 0.34
	var bars: Array = []
	for angle in [PI * 0.25, -PI * 0.25]:
		var along := Vector2.from_angle(angle)
		var across := Vector2(-along.y, along.x)
		bars.append([center - along * half, center + along * half, along, across])
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness * 1.8, 10.0), Color(ACCENT, 0.10 * glow))
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness + 6.0, 3.0), Color(ACCENT_LIGHT, 0.55 * glow))
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness, 0.0), Color(0.24, 0.12, 0.42))
	for bar in bars:
		draw_colored_polygon(_quad(bar, thickness * 0.45, -half * 0.08), Color(0.36, 0.20, 0.60))


func _quad(bar: Array, width: float, extend: float) -> PackedVector2Array:
	var a: Vector2 = bar[0] - bar[2] * extend
	var b: Vector2 = bar[1] + bar[2] * extend
	var side: Vector2 = bar[3] * width * 0.5
	return PackedVector2Array([a + side, b + side, b - side, a - side])


func _box(color: Color, radius: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(maxf(0.0, radius)))
	box.anti_aliasing = true
	return box
