extends Control
## Avatar da Sunny: troca de poses + Tween (respiração, bounce, squash a cada palavra, crossfade).

signal speech_started(duracao: float)
signal speech_finished

const PASTA := "res://assets/sunny/"
const POSE_IDLE := "sunny_falando"
const INATIVIDADE := 30.0
const UI := preload("res://scripts/ui/ui.gd")

@export var tamanho: Vector2 = Vector2(400, 450):
	set(v):
		tamanho = v
		custom_minimum_size = v

var pose_atual := ""
var falando := false

var _corpo: Control
var _tex_a: TextureRect
var _tex_b: TextureRect
var _efeito_tex: TextureRect
var _efeito_lbl: Label
var _cache := {}
var _t := 0.0
var _squash := Vector2.ONE
var _bounce := 1.0
var _fala_pose := ""
var _fala_inicios: Array = []
var _fala_t := 0.0
var _fala_dur := 0.0
var _beat_n := 0
var _t_inativo := 0.0
var _entediada := false
var _tw_fade: Tween
var _tw_efeito: Tween
var _sequencia := 0


func _ready() -> void:
	custom_minimum_size = tamanho
	mouse_filter = Control.MOUSE_FILTER_PASS
	_corpo = Control.new()
	_corpo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corpo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_corpo)
	_tex_a = _nova_textura()
	_tex_b = _nova_textura()
	_tex_b.modulate.a = 0.0
	_efeito_tex = TextureRect.new()
	_efeito_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_efeito_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_efeito_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_efeito_tex.visible = false
	add_child(_efeito_tex)
	_efeito_lbl = Label.new()
	_efeito_lbl.add_theme_font_override("font", UI.FONTE_NEGRITO)
	_efeito_lbl.add_theme_color_override("font_color", UI.LARANJA)
	_efeito_lbl.add_theme_color_override("font_outline_color", Color("#1B100A"))
	_efeito_lbl.add_theme_constant_override("outline_size", 12)
	_efeito_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_efeito_lbl.visible = false
	add_child(_efeito_lbl)
	resized.connect(_posicionar)
	_posicionar()
	definir_pose(POSE_IDLE, 0.0)


func _nova_textura() -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_corpo.add_child(t)
	return t


func _posicionar() -> void:
	_corpo.pivot_offset = Vector2(size.x / 2.0, size.y)
	var lado := size.y * 0.22
	_efeito_tex.size = Vector2(lado, lado)
	_efeito_tex.position = Vector2(size.x * 0.68, size.y * 0.02)
	_efeito_lbl.add_theme_font_size_override("font_size", int(size.y * 0.2))
	_efeito_lbl.position = Vector2(size.x * 0.72, size.y * 0.0)


func _textura(nome: String) -> Texture2D:
	if not _cache.has(nome):
		var c := PASTA + nome + ".png"
		_cache[nome] = load(c) if ResourceLoader.exists(c) else null
	return _cache[nome]


## Troca de pose com crossfade (0.05 a 0.1 s) e um pequeno bounce.
func definir_pose(nome: String, fade: float = 0.08, bounce: bool = true) -> void:
	var tex := _textura(nome)
	if tex == null:
		tex = _textura(POSE_IDLE)
	if nome == pose_atual and _tex_a.texture == tex:
		return
	pose_atual = nome
	if _tw_fade and _tw_fade.is_valid():
		_tw_fade.kill()
	if fade <= 0.0:
		_tex_a.texture = tex
		_tex_a.modulate.a = 1.0
		_tex_b.modulate.a = 0.0
	else:
		_tex_b.texture = tex
		_tex_b.modulate.a = 0.0
		_tw_fade = create_tween().set_parallel()
		_tw_fade.tween_property(_tex_b, "modulate:a", 1.0, fade)
		_tw_fade.tween_property(_tex_a, "modulate:a", 0.0, fade)
		_tw_fade.chain().tween_callback(func():
			_tex_a.texture = tex
			_tex_a.modulate.a = 1.0
			_tex_b.modulate.a = 0.0)
	if bounce:
		_bounce = 1.05


func _process(delta: float) -> void:
	_t += delta
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, delta * 12.0))
	_bounce = lerpf(_bounce, 1.0, minf(1.0, delta * 8.0))
	var resp := 1.0 + 0.012 * sin(_t * 2.2)
	_corpo.scale = Vector2(_squash.x * _bounce, _squash.y * resp * _bounce)
	if _efeito_lbl.visible:
		_efeito_lbl.position.y = size.y * 0.0 + sin(_t * 4.0) * 8.0
	if falando:
		_fala_t += delta
		while _beat_n < _fala_inicios.size() and _fala_inicios[_beat_n] <= _fala_t:
			_beat()
			_beat_n += 1
		if _fala_t >= _fala_dur:
			_terminar_fala()
	else:
		_t_inativo += delta
		if _t_inativo > INATIVIDADE and not _entediada:
			_entediada = true
			definir_pose("sunny_entediada")
			mostrar_efeito("espiral")


## Marca atividade do usuário (sai do "entediada").
func tocar() -> void:
	_t_inativo = 0.0
	if _entediada:
		_entediada = false
		esconder_efeito()
		definir_pose(POSE_IDLE)


func pensar() -> void:
	tocar()
	_sequencia += 1
	definir_pose("sunny_pensando")
	mostrar_texto_efeito("?")


## Começa a falar: alterna a pose da resposta com sunny_falando no início de cada palavra.
func falar(pose: String, tempos: Dictionary) -> void:
	tocar()
	_sequencia += 1
	esconder_efeito()
	_fala_pose = pose
	_fala_inicios = tempos.get("inicios", [])
	_fala_dur = float(tempos.get("duracao", 0.0))
	_fala_t = 0.0
	_beat_n = 0
	falando = true
	definir_pose(pose)
	if pose == "sunny_pensando":
		mostrar_texto_efeito("?")
	speech_started.emit(_fala_dur)


func parar_fala() -> void:
	if falando:
		_terminar_fala()


func _beat() -> void:
	_squash = Vector2(1.04, 0.95)
	if _fala_pose == POSE_IDLE:
		return
	# alterna entre a pose da resposta e sunny_falando
	definir_pose(_fala_pose if _beat_n % 2 == 1 else POSE_IDLE, 0.05, false)


func _terminar_fala() -> void:
	falando = false
	_t_inativo = 0.0
	definir_pose(_fala_pose, 0.08, false)
	speech_finished.emit()


## Reação ao nível UV (0 Baixo .. 4 Extremo).
func reagir_nivel(idx: int, pose: String) -> void:
	tocar()
	_sequencia += 1
	var minha := _sequencia
	esconder_efeito()
	if idx == 4:
		definir_pose("sunny_surpresa")
		mostrar_texto_efeito("!")
		await get_tree().create_timer(0.8).timeout
		if minha == _sequencia:
			esconder_efeito()
			definir_pose("sunny_brava")
	else:
		definir_pose(pose)


func mostrar_efeito(nome: String) -> void:
	var c := PASTA + "efeitos/" + nome + ".png"
	if not ResourceLoader.exists(c):
		return
	_efeito_lbl.visible = false
	_efeito_tex.texture = load(c)
	_efeito_tex.visible = true
	_pop(_efeito_tex)


func mostrar_texto_efeito(txt: String) -> void:
	_efeito_tex.visible = false
	_efeito_lbl.text = txt
	_efeito_lbl.visible = true
	_pop(_efeito_lbl)


func esconder_efeito() -> void:
	_efeito_tex.visible = false
	_efeito_lbl.visible = false


func _pop(c: Control) -> void:
	if _tw_efeito and _tw_efeito.is_valid():
		_tw_efeito.kill()
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(0.3, 0.3)
	_tw_efeito = create_tween()
	_tw_efeito.tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
