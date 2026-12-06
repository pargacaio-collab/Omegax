extends VBoxContainer
## Tela inicial: alerta de radiação, visor UVWATCH, exposição de hoje e modo demonstração.

signal abrir_configuracoes

const UI := preload("res://scripts/ui/ui.gd")
const Visor := preload("res://scripts/ui/visor_relogio.gd")
const Barras := preload("res://scripts/ui/barras_exposicao.gd")
const CENA_SUNNY := preload("res://cenas/sunny/Sunny.tscn")

var _selo: PanelContainer
var _caixa_nivel: StyleBoxFlat
var _card_alerta_estilo: StyleBoxFlat
var _lbl_nivel: Label
var _lbl_indice: Label
var _lbl_mw: Label
var _lbl_acao: Label
var _icone_radiacao: Control
var _visor: Control
var _lbl_exposicao: Label
var _barras: Control
var _card_demo: PanelContainer
var _slider: HSlider
var _lbl_slider: Label
var _btn_auto: Button
var _cor_atual := Color("#5A4A3A")
var _tween_cor: Tween
var _sunny: Control
var _lbl_dica: Label
var _nivel_sunny := -2


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	_montar_topo()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var conteudo := UI.vbox(32)
	conteudo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(UI.margem(32, conteudo))
	(conteudo.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_montar_alerta(conteudo)
	_montar_sunny(conteudo)
	_montar_visor(conteudo)
	_montar_demo(conteudo)
	_montar_exposicao(conteudo)

	FonteDeDados.nova_leitura.connect(_on_leitura)
	FonteDeDados.estado_mudou.connect(_on_estado)
	Registro.atualizado.connect(_atualizar_exposicao)
	_on_estado(FonteDeDados.estado)
	_on_leitura(FonteDeDados.ultimo_indice, FonteDeDados.ultimo_mw, FonteDeDados.ultima_bateria)
	_atualizar_exposicao()


func _montar_topo() -> void:
	var barra := PanelContainer.new()
	barra.add_theme_stylebox_override("panel", UI.caixa(UI.PAINEL, 0, Color.TRANSPARENT, 0, 24))
	add_child(barra)
	var h := UI.hbox(20)
	barra.add_child(h)
	var logo := UI.icone("sol", 72)
	h.add_child(logo)
	var titulo := UI.label("Sun Time", "TituloGrande")
	titulo.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(titulo)
	h.add_child(UI.espaco())
	_selo = UI.selo("Demonstração", Color("#8E7CC3"))
	_selo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_selo)
	var eng := Button.new()
	eng.flat = true
	eng.custom_minimum_size = Vector2(96, 96)
	eng.tooltip_text = "Configurações"
	var ic := UI.icone("engrenagem", 72, UI.CREME)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eng.add_child(ic)
	eng.pressed.connect(func(): abrir_configuracoes.emit())
	h.add_child(eng)


func _montar_alerta(pai: Control) -> void:
	var card := PanelContainer.new()
	_card_alerta_estilo = UI.caixa(UI.PAINEL, 40, _cor_atual, 4, 32)
	card.add_theme_stylebox_override("panel", _card_alerta_estilo)
	pai.add_child(card)
	var v := UI.vbox(22)
	card.add_child(v)
	v.add_child(UI.label_centro("Alerta de Radiação", "Titulo"))
	var centro := CenterContainer.new()
	v.add_child(centro)
	_icone_radiacao = UI.icone("radiacao", 220, Color("#1B100A"))
	_icone_radiacao.cor_fundo = UI.LARANJA
	centro.add_child(_icone_radiacao)
	var caixa := PanelContainer.new()
	_caixa_nivel = UI.caixa(_cor_atual, 28, Color.TRANSPARENT, 0, 24)
	caixa.add_theme_stylebox_override("panel", _caixa_nivel)
	v.add_child(caixa)
	var vc := UI.vbox(6)
	caixa.add_child(vc)
	_lbl_nivel = UI.label_centro("Aguardando leitura", "Titulo")
	vc.add_child(_lbl_nivel)
	_lbl_indice = UI.label_centro("Índice UV: --", "", 56)
	_lbl_indice.add_theme_font_override("font", UI.FONTE_NEGRITO)
	vc.add_child(_lbl_indice)
	_lbl_mw = UI.label_centro("", "", 40)
	vc.add_child(_lbl_mw)
	var faixa := PanelContainer.new()
	faixa.add_theme_stylebox_override("panel", UI.caixa(UI.PAINEL_2, 28, UI.BORDA, 2, 22))
	v.add_child(faixa)
	var vf := UI.vbox(4)
	faixa.add_child(vf)
	vf.add_child(UI.label_centro("Tome as devidas precauções.", "", 38))
	_lbl_acao = UI.label_centro("", "Subtitulo")
	vf.add_child(_lbl_acao)


## Sunny pequena com uma dica curta conforme o nível.
func _montar_sunny(pai: Control) -> void:
	var card := UI.card(UI.PAINEL, 20)
	pai.add_child(card)
	var h := UI.hbox(12)
	card.add_child(h)
	_sunny = CENA_SUNNY.instantiate()
	_sunny.tamanho = Vector2(250, 280)
	h.add_child(_sunny)
	var balao := PanelContainer.new()
	balao.add_theme_stylebox_override("panel", UI.caixa(Color("#FFF6EC"), 32, UI.LARANJA, 3, 26))
	balao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	balao.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(balao)
	_lbl_dica = UI.label("Aguardando leituras do relógio...", "", 38, Color("#1A1A1A"))
	_lbl_dica.add_theme_font_override("font", UI.FONTE_NEGRITO)
	balao.add_child(_lbl_dica)


func _atualizar_sunny(indice: float) -> void:
	var n := UvLevels.nivel_idx(indice)
	if n == _nivel_sunny:
		return
	_nivel_sunny = n
	var r: Dictionary = SunnyBrain.reacao_nivel(n)
	_lbl_dica.text = r["texto"]
	if n >= 0:
		_sunny.reagir_nivel(n, r["pose"])


func _montar_visor(pai: Control) -> void:
	var card := UI.card()
	pai.add_child(card)
	var v := UI.vbox(16)
	card.add_child(v)
	v.add_child(UI.label_centro("Visor UVWATCH", "Subtitulo"))
	var centro := CenterContainer.new()
	v.add_child(centro)
	_visor = Visor.new()
	centro.add_child(_visor)


func _montar_demo(pai: Control) -> void:
	_card_demo = UI.card()
	pai.add_child(_card_demo)
	var v := UI.vbox(16)
	_card_demo.add_child(v)
	v.add_child(UI.label("Modo demonstração", "Subtitulo"))
	v.add_child(UI.label("Leituras simuladas para testar o app sem o relógio. Arraste para escolher um índice.", "Pequeno"))
	var h := UI.hbox(24)
	v.add_child(h)
	_slider = HSlider.new()
	_slider.min_value = 0
	_slider.max_value = 12
	_slider.step = 1
	_slider.value = FonteDeDados.demo_valor_manual
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.custom_minimum_size.y = 72
	h.add_child(_slider)
	_lbl_slider = UI.label("7", "Titulo")
	_lbl_slider.custom_minimum_size.x = 70
	_lbl_slider.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_lbl_slider)
	_slider.value_changed.connect(func(val: float):
		_lbl_slider.text = str(int(val))
		FonteDeDados.definir_valor_manual(val)
		_btn_auto.disabled = false)
	_btn_auto = UI.botao("Voltar à simulação automática", "BotaoSecundario")
	_btn_auto.disabled = not FonteDeDados.demo_manual
	_btn_auto.pressed.connect(func():
		FonteDeDados.usar_simulacao_automatica()
		_btn_auto.disabled = true)
	v.add_child(_btn_auto)


func _montar_exposicao(pai: Control) -> void:
	var card := UI.card()
	pai.add_child(card)
	var v := UI.vbox(16)
	card.add_child(v)
	var h := UI.hbox(16)
	v.add_child(h)
	h.add_child(UI.icone("sol", 56))
	var lt := UI.label("Tempo de exposição hoje", "Subtitulo")
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(lt)
	_lbl_exposicao = UI.label("0 s", "Destaque")
	v.add_child(_lbl_exposicao)
	_barras = Barras.new()
	v.add_child(_barras)
	v.add_child(UI.label("Conta o tempo com índice UV 1 ou mais enquanto o app recebe leituras.", "Pequeno"))


func _on_leitura(indice: float, mw: float, bateria: int) -> void:
	var n := UvLevels.nivel_idx(indice)
	if n < 0:
		_lbl_nivel.text = "Aguardando leitura"
		_lbl_indice.text = "Índice UV: --"
		_lbl_mw.visible = false
		_lbl_acao.text = "Conecte o relógio ou use a demonstração."
	else:
		var nivel: Dictionary = UvLevels.NIVEIS[n]
		_lbl_nivel.text = "Nível de radiação %s!" % nivel["nome"].to_lower()
		_lbl_indice.text = "Índice UV: %d" % UvLevels.indice_arredondado(indice)
		_lbl_mw.visible = mw >= 0.0
		_lbl_mw.text = "%s mW/cm²" % UI.formatar_numero(mw, 1)
		_lbl_acao.text = nivel["acao"]
		var cor_txt := UvLevels.cor_texto_sobre(n)
		for l in [_lbl_nivel, _lbl_indice, _lbl_mw]:
			l.add_theme_color_override("font_color", cor_txt)
	_animar_cor(UvLevels.cor(indice))
	_atualizar_sunny(indice)
	_visor.atualizar(indice, bateria, FonteDeDados.estado in [FonteDeDados.CONECTADO, FonteDeDados.DEMO])


func _animar_cor(alvo: Color) -> void:
	if alvo == _cor_atual:
		return
	if _tween_cor and _tween_cor.is_valid():
		_tween_cor.kill()
	_tween_cor = create_tween()
	_tween_cor.tween_method(_aplicar_cor, _cor_atual, alvo, 0.6).set_trans(Tween.TRANS_SINE)


func _aplicar_cor(c: Color) -> void:
	_cor_atual = c
	_caixa_nivel.bg_color = c
	_card_alerta_estilo.border_color = c
	_icone_radiacao.cor_fundo = c if c != Color("#5A4A3A") else UI.LARANJA


func _on_estado(estado: String) -> void:
	var cor := FonteDeDados.cor_estado()
	var s := UI.caixa(cor.darkened(0.55), 40, cor, 3, 14)
	s.content_margin_left = 24
	s.content_margin_right = 24
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	_selo.add_theme_stylebox_override("panel", s)
	var l: Label = _selo.get_node("Texto")
	l.text = FonteDeDados.texto_estado()
	l.add_theme_color_override("font_color", cor.lightened(0.45))
	_card_demo.visible = estado == FonteDeDados.DEMO


func _atualizar_exposicao() -> void:
	_lbl_exposicao.text = UI.formatar_duracao(Registro.exposicao["total"])
	_barras.definir(Registro.exposicao["por_nivel"])
