extends VBoxContainer
## Chat com a Sunny (respostas pré-salvas, offline).

const UI := preload("res://scripts/ui/ui.gd")
const Maquina := preload("res://scripts/sunny/maquina_escrever.gd")
const CENA_SUNNY := preload("res://cenas/sunny/Sunny.tscn")

var avatar: Control
var _lista: VBoxContainer
var _scroll: ScrollContainer
var _chips: HFlowContainer
var _campo: LineEdit
var _enviar: Button
var _ocupado := false
# máquina de escrever
var _lbl_digitando: Label
var _tempos: PackedFloat32Array
var _t_escrita := 0.0
var _escrevendo := false
var _confirmar: ConfirmationDialog


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	# Topo
	var barra := PanelContainer.new()
	barra.add_theme_stylebox_override("panel", UI.caixa(UI.PAINEL, 0, Color.TRANSPARENT, 0, 24))
	add_child(barra)
	var h := UI.hbox(20)
	barra.add_child(h)
	h.add_child(UI.icone("sunny", 72))
	var titulo := UI.label("Sunny", "TituloGrande")
	titulo.autowrap_mode = TextServer.AUTOWRAP_OFF
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(titulo)
	var limpar := Button.new()
	limpar.flat = true
	limpar.custom_minimum_size = Vector2(96, 96)
	limpar.tooltip_text = "Limpar conversa"
	var ic := UI.icone("lixeira", 64, UI.CREME)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	limpar.add_child(ic)
	limpar.pressed.connect(func(): _confirmar.popup_centered())
	h.add_child(limpar)
	# Avatar
	var area := PanelContainer.new()
	var estilo := UI.caixa(Color("#160C06"), 0, Color.TRANSPARENT, 0, 0)
	area.add_theme_stylebox_override("panel", estilo)
	add_child(area)
	var centro := CenterContainer.new()
	area.add_child(centro)
	avatar = CENA_SUNNY.instantiate()
	avatar.tamanho = Vector2(470, 520)
	centro.add_child(avatar)
	avatar.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: avatar.tocar())
	# Mensagens
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_lista = UI.vbox(18)
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := UI.margem(24, _lista)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(m)
	# Chips
	var mc := UI.margem(16)
	mc.add_theme_constant_override("margin_top", 6)
	mc.add_theme_constant_override("margin_bottom", 6)
	add_child(mc)
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 14)
	_chips.add_theme_constant_override("v_separation", 14)
	mc.add_child(_chips)
	# Entrada
	var entrada := PanelContainer.new()
	entrada.add_theme_stylebox_override("panel", UI.caixa(UI.PAINEL, 0, Color.TRANSPARENT, 0, 18))
	add_child(entrada)
	var he := UI.hbox(16)
	entrada.add_child(he)
	_campo = LineEdit.new()
	_campo.placeholder_text = "Pergunte algo para a Sunny..."
	_campo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_campo.custom_minimum_size.y = 100
	_campo.max_length = 200
	_campo.text_submitted.connect(func(_t): _enviar_texto())
	he.add_child(_campo)
	_enviar = Button.new()
	_enviar.custom_minimum_size = Vector2(110, 100)
	_enviar.tooltip_text = "Enviar"
	var ie := UI.icone("enviar", 56, Color("#1A0D00"))
	ie.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enviar.add_child(ie)
	_enviar.pressed.connect(_enviar_texto)
	he.add_child(_enviar)
	_confirmar = ConfirmationDialog.new()
	_confirmar.title = "Limpar conversa"
	_confirmar.dialog_text = "Apagar o histórico do chat?"
	_confirmar.ok_button_text = "Apagar"
	_confirmar.cancel_button_text = "Cancelar"
	_confirmar.confirmed.connect(_limpar)
	add_child(_confirmar)
	# Histórico salvo
	for item in SunnyBrain.historico:
		_adicionar_bolha(item["de"], item["texto"])
	if SunnyBrain.historico.is_empty():
		_mensagem_inicial()
	else:
		_mostrar_chips(SunnyBrain.sugestoes_iniciais())
	_rolar_fim()


func _mensagem_inicial() -> void:
	var r: Dictionary = SunnyBrain.responder("oi")
	_adicionar_bolha("sunny", r["texto"])
	_mostrar_chips(SunnyBrain.sugestoes_iniciais())


func _limpar() -> void:
	SunnyBrain.limpar_historico()
	for c in _lista.get_children():
		c.queue_free()
	_mensagem_inicial()
	avatar.definir_pose("sunny_falando")


func _enviar_texto(texto: String = "") -> void:
	if texto == "":
		texto = _campo.text.strip_edges()
	if texto == "" or _ocupado:
		return
	_pular_escrita()
	_campo.text = ""
	_adicionar_bolha("voce", texto)
	SunnyBrain.adicionar_historico("voce", texto)
	_mostrar_chips([])
	_ocupado = true
	# "digitando..." de 0.6 a 1.2 s
	avatar.pensar()
	var digitando := _adicionar_bolha("sunny", "digitando...")
	digitando.modulate.a = 0.7
	_rolar_fim()
	await get_tree().create_timer(randf_range(0.6, 1.2)).timeout
	digitando.queue_free()
	var r: Dictionary = SunnyBrain.responder(texto)
	var pose: String = r["pose"]
	if r["fallback"] and r["nao_sei_seguidos"] >= 2:
		pose = "sunny_triste"
	var bolha := _adicionar_bolha("sunny", r["texto"])
	SunnyBrain.adicionar_historico("sunny", r["texto"])
	_iniciar_escrita(bolha, r["texto"], pose)
	_mostrar_chips(r["sugestoes"])
	_ocupado = false
	_rolar_fim()


func _iniciar_escrita(bolha: Control, texto: String, pose: String) -> void:
	var tempos: Dictionary = Maquina.calcular(texto)
	_lbl_digitando = bolha.find_child("Texto", true, false)
	_lbl_digitando.visible_characters = 0
	_tempos = tempos["tempos"]
	_t_escrita = 0.0
	_escrevendo = true
	avatar.falar(pose, tempos)


func _process(delta: float) -> void:
	if not _escrevendo:
		return
	if not is_instance_valid(_lbl_digitando):
		_escrevendo = false
		return
	_t_escrita += delta
	var n := Maquina.visiveis(_tempos, _t_escrita)
	_lbl_digitando.visible_characters = n
	if n >= _tempos.size():
		_escrevendo = false
		_lbl_digitando.visible_characters = -1


## Tocar no balão pula a digitação.
func _pular_escrita() -> void:
	if _escrevendo and is_instance_valid(_lbl_digitando):
		_lbl_digitando.visible_characters = -1
	_escrevendo = false
	avatar.parar_fala()


func _adicionar_bolha(de: String, texto: String) -> Control:
	var linha := UI.hbox(0)
	var painel := PanelContainer.new()
	var minha := de == "voce"
	var estilo := UI.caixa(UI.LARANJA if minha else UI.PAINEL_2, 32, Color.TRANSPARENT if minha else UI.BORDA, 2, 26)
	if minha:
		estilo.corner_radius_bottom_right = 6
	else:
		estilo.corner_radius_bottom_left = 6
	painel.add_theme_stylebox_override("panel", estilo)
	painel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	painel.size_flags_stretch_ratio = 4.0
	var l := UI.label(texto, "", 38, Color("#1A0D00") if minha else UI.CREME)
	l.name = "Texto"
	painel.add_child(l)
	var espaco := Control.new()
	espaco.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	espaco.size_flags_stretch_ratio = 1.0
	espaco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if minha:
		linha.add_child(espaco)
		linha.add_child(painel)
	else:
		linha.add_child(painel)
		linha.add_child(espaco)
		painel.gui_input.connect(func(e):
			if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
				_pular_escrita())
	_lista.add_child(linha)
	_rolar_fim()
	return linha


func _mostrar_chips(sugestoes: Array) -> void:
	for c in _chips.get_children():
		c.queue_free()
	for s in sugestoes:
		var b := Button.new()
		b.theme_type_variation = "Chip"
		b.text = s["pergunta"]
		b.custom_minimum_size.y = 80
		var pergunta: String = s["pergunta"]
		b.pressed.connect(func(): _enviar_texto(pergunta))
		_chips.add_child(b)


func _rolar_fim() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
