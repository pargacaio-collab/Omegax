extends Control
## Tela principal: conteúdo + barra inferior (Monitor | Histórico | Índice UV | Sunny | Sobre).

const UI := preload("res://scripts/ui/ui.gd")
const TELAS := [
	["Monitor", "monitor", "res://scripts/ui/tela_monitor.gd"],
	["Histórico", "historico", "res://scripts/ui/tela_historico.gd"],
	["Índice UV", "tabela", "res://scripts/ui/tela_indice.gd"],
	["Sunny", "sunny", "res://scripts/ui/tela_sunny.gd"],
	["Sobre", "sobre", "res://scripts/ui/tela_sobre.gd"],
]

var _telas: Array[Control] = []
var _botoes: Array[Button] = []
var _icones: Array[Control] = []
var _area: Control
var _config: Control
var _banner: Control
var _atual := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fundo := PanelContainer.new()
	fundo.theme_type_variation = "Fundo"
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fundo)
	var raiz := VBoxContainer.new()
	raiz.add_theme_constant_override("separation", 0)
	var seguro := _margem_segura()
	seguro.add_child(raiz)
	fundo.add_child(seguro)
	_area = Control.new()
	_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area.clip_contents = true
	raiz.add_child(_area)
	var barra := PanelContainer.new()
	barra.theme_type_variation = "BarraInferior"
	raiz.add_child(barra)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	barra.add_child(hb)
	var grupo := ButtonGroup.new()
	for i in TELAS.size():
		var t: Array = TELAS[i]
		var tela: Control
		if ResourceLoader.exists(t[2]):
			tela = load(t[2]).new()
		else:
			tela = _tela_pendente(t[0])
		tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tela.visible = false
		_area.add_child(tela)
		_telas.append(tela)
		if tela.has_signal("abrir_configuracoes"):
			tela.abrir_configuracoes.connect(func(): _config.abrir())
		var b := Button.new()
		b.theme_type_variation = "BotaoAba"
		b.toggle_mode = true
		b.button_group = grupo
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 150
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cc := CenterContainer.new()
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := UI.icone(t[1], 64, UI.CREME_SUAVE)
		cc.add_child(ic)
		v.add_child(cc)
		var l := UI.label_centro(t[0], "", 26)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		b.add_child(v)
		var idx := i
		b.pressed.connect(func(): mostrar(idx))
		hb.add_child(b)
		_botoes.append(b)
		_icones.append(ic)
	_config = load("res://scripts/ui/painel_configuracoes.gd").new()
	add_child(_config)
	_banner = load("res://scripts/ui/banner_alerta.gd").new()
	add_child(_banner)
	Alertas.alerta_disparado.connect(_banner.mostrar)
	mostrar(0)
	if Configuracoes.primeira_abertura:
		Configuracoes.salvar()  # grava o padrão (Demonstração)
		NotificationService.pedir_permissao()


func mostrar(idx: int) -> void:
	if idx == _atual:
		return
	_atual = idx
	for i in _telas.size():
		_telas[i].visible = i == idx
		_botoes[i].set_pressed_no_signal(i == idx)
		_icones[i].cor = UI.LARANJA if i == idx else UI.CREME_SUAVE
		var lbl: Label = _botoes[i].get_child(0).get_child(1)
		lbl.add_theme_color_override("font_color", UI.LARANJA if i == idx else UI.CREME_SUAVE)
	var t := _telas[idx]
	t.modulate.a = 0.0
	create_tween().tween_property(t, "modulate:a", 1.0, 0.18)


func _margem_segura() -> MarginContainer:
	var m := MarginContainer.new()
	var seguro := DisplayServer.get_display_safe_area()
	var tela := DisplayServer.screen_get_size()
	var topo := 0
	var baixo := 0
	if OS.has_feature("mobile") and tela.y > 0:
		var escala := get_viewport_rect().size.y / float(tela.y)
		topo = int(seguro.position.y * escala)
		baixo = int((tela.y - seguro.end.y) * escala)
	m.add_theme_constant_override("margin_top", topo)
	m.add_theme_constant_override("margin_bottom", baixo)
	return m


func _tela_pendente(nome: String) -> Control:
	var c := CenterContainer.new()
	c.add_child(UI.label_centro(nome + "\n(em construção)", "Titulo"))
	return c


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _config.visible:
			_config.fechar()
		elif _atual != 0:
			mostrar(0)
		else:
			get_tree().quit()
