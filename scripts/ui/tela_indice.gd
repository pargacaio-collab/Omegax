extends "res://scripts/ui/tela_base.gd"
## Tabela do índice UV com a linha do nível atual destacada em tempo real.

var _linhas: Array[PanelContainer] = []
var _estilos: Array[StyleBoxFlat] = []
var _marcas: Array[Label] = []
var _lbl_atual: Label
var _atual := -2
var _pulso: Tween


func _ready() -> void:
	montar_base("Índice UV", "tabela")
	_lbl_atual = UI.label("Nível atual: --", "Titulo")
	conteudo.add_child(_lbl_atual)
	# Cabeçalho
	var cab := PanelContainer.new()
	cab.add_theme_stylebox_override("panel", UI.caixa(Color("#102A4C"), 24, Color.TRANSPARENT, 0, 16))
	conteudo.add_child(cab)
	cab.add_child(_linha_textos(["Índice", "Nível", "Alerta", "Ação"], Color.WHITE, true))
	for i in UvLevels.NIVEIS.size():
		var n: Dictionary = UvLevels.NIVEIS[i]
		var p := PanelContainer.new()
		var cor: Color = n["cor"]
		var est := UI.caixa(cor.darkened(0.62), 24, cor, 2, 16)
		p.add_theme_stylebox_override("panel", est)
		p.pivot_offset = Vector2(0, 0)
		var v := UI.vbox(4)
		p.add_child(v)
		var marca := UI.label("AGORA", "", 26, UI.LARANJA)
		marca.add_theme_font_override("font", UI.FONTE_NEGRITO)
		marca.visible = false
		v.add_child(marca)
		v.add_child(_linha_textos([n["faixa"], n["nome"], n["alerta"], n["acao"]], cor.lightened(0.55), false, cor))
		conteudo.add_child(p)
		_linhas.append(p)
		_estilos.append(est)
		_marcas.append(marca)
	conteudo.add_child(UI.label("O índice vem pronto do sensor UV do relógio (ESP32). O app só classifica e orienta.", "Pequeno"))
	FonteDeDados.nova_leitura.connect(func(i, _m, _b): _destacar(UvLevels.nivel_idx(i)))
	_destacar(UvLevels.nivel_idx(FonteDeDados.ultimo_indice))


func _linha_textos(textos: Array, cor: Color, negrito: bool, cor_nivel = null) -> HBoxContainer:
	var h := UI.hbox(10)
	var pesos := [0.8, 1.1, 1.2, 1.4]
	for k in textos.size():
		var l := UI.label(textos[k], "", 32 if not negrito else 34, cor)
		if negrito or k == 1:
			l.add_theme_font_override("font", UI.FONTE_NEGRITO)
		if k == 1 and cor_nivel != null:
			l.add_theme_color_override("font_color", cor_nivel.lightened(0.2))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_stretch_ratio = pesos[k]
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
	return h


func _destacar(idx: int) -> void:
	if idx == _atual:
		return
	_atual = idx
	_lbl_atual.text = "Nível atual: " + ("--" if idx < 0 else "%s (índice %d)" % [UvLevels.NIVEIS[idx]["nome"], UvLevels.indice_arredondado(FonteDeDados.ultimo_indice)])
	if _pulso and _pulso.is_valid():
		_pulso.kill()
	for i in _linhas.size():
		var cor: Color = UvLevels.NIVEIS[i]["cor"]
		var ativo := i == idx
		_estilos[i].bg_color = cor.darkened(0.25) if ativo else cor.darkened(0.62)
		_estilos[i].set_border_width_all(8 if ativo else 2)
		_estilos[i].border_color = UI.CREME if ativo else cor
		_marcas[i].visible = ativo
		_marcas[i].add_theme_color_override("font_color", UI.CREME)
		_linhas[i].modulate = Color.WHITE
	if idx >= 0:
		_pulso = create_tween().set_loops()
		_pulso.tween_property(_linhas[idx], "modulate", Color(1.15, 1.15, 1.15), 0.7)
		_pulso.tween_property(_linhas[idx], "modulate", Color.WHITE, 0.7)
