extends "res://scripts/ui/tela_base.gd"
## Sobre o projeto UVWATCH (somente fatos oficiais).

const ETAPAS := [
	["detectar", "1  Detectar", "O sensor UV capta a radiação solar."],
	["processar", "2  Processar", "O sinal é processado pelo microcontrolador."],
	["exibir", "3  Exibir", "O resultado é mostrado no display (ex.: \"Radiação UV: 8.5 mW/cm², Alerta: Alto!\")."],
	["notificar", "4  Notificar", "O app envia uma notificação quando o nível estiver alto."],
	["proteger", "5  Proteger", "O usuário é alertado e pode tomar as devidas precauções."],
]
const COMPONENTES := [
	["sensor_uv", "Sensor UV"], ["esp32", "ESP32"], ["display_oled", "Display OLED"], ["motor_vibracao", "Motor de vibração"],
]
const ENTREGA := [
	["uv", "Mede o índice UV"], ["exibir", "Mostra no display"], ["notificar", "Emite alerta"],
	["grafico", "Registra os dados"], ["proteger", "Orienta a proteção"],
]


func _ready() -> void:
	montar_base("Sobre", "sobre")
	_secao_texto("UVWATCH", [
		"O UVWATCH é um relógio inteligente experimental, criado para monitorar a intensidade da radiação ultravioleta (UV) e alertar o usuário sobre os níveis de exposição solar.",
		"Ele usa a tecnologia como ferramenta de conscientização e prevenção, facilitando identificar quando são necessárias medidas de proteção contra o Sol.",
	])
	var img_relogio := _imagem("res://assets/componentes/relogio_uvwatch.png", 620)
	if img_relogio:
		conteudo.add_child(img_relogio)
	_secao_texto("Radiação UV", [
		"A radiação UV é uma radiação eletromagnética emitida principalmente pelo Sol, que os olhos humanos não percebem. A exposição excessiva pode causar danos à pele e aos olhos, por isso é importante acompanhar a intensidade.",
		"O UV pode ficar alto mesmo em dias nublados ou com temperatura amena. Não dá para avaliar o risco só pela sensação de calor ou pela aparência do céu.",
	])
	_secao_texto("A solução", [
		"O UVWATCH apresenta a intensidade UV, a classificação e o tempo de exposição registrado. Com sensor, microcontrolador e visor, acompanha as medições, organiza os dados e emite alerta por vibração quando atinge níveis que exigem atenção.",
		"Objetivo: unir ciência, eletrônica e programação para transformar dados de uma radiação invisível em informação acessível, incentivando a prevenção e o cuidado com a saúde.",
	])
	# Etapas
	conteudo.add_child(UI.label("Como funciona", "Titulo"))
	for e in ETAPAS:
		var card := UI.card()
		conteudo.add_child(card)
		var h := UI.hbox(24)
		card.add_child(h)
		var ic := UI.icone(e[0], 120, Color("#1B100A"))
		ic.cor_fundo = UI.LARANJA
		h.add_child(ic)
		var v := UI.vbox(4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UI.label(e[1], "Subtitulo"))
		v.add_child(UI.label(e[2], "", 36))
	# Componentes
	conteudo.add_child(UI.label("Componentes principais", "Titulo"))
	var grade := GridContainer.new()
	grade.columns = 2
	grade.add_theme_constant_override("h_separation", 24)
	grade.add_theme_constant_override("v_separation", 24)
	conteudo.add_child(grade)
	for c in COMPONENTES:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.caixa(Color("#FFF6EC"), 32, UI.LARANJA, 3, 20))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grade.add_child(p)
		var v := UI.vbox(8)
		p.add_child(v)
		var img := _imagem("res://assets/componentes/%s.png" % c[0], 220)
		if img:
			v.add_child(img)
		v.add_child(UI.label_centro(c[1], "", 38, Color("#1A1A1A")))
	# Aplicativo
	_secao_texto("Aplicativo \"Alerta de Radiação\"", [
		"O Sun Time é o app do UVWATCH. Ele recebe os dados do ESP32 do relógio e envia uma notificação sempre que o nível de radiação estiver acima do limite seguro. Neste protótipo, o ESP32 envia os dados ao app por cabo USB.",
		"Quem mede a radiação é o sensor UV do relógio. A Sunny é a mascote, uma assistente simples que só responde o que está programado nela.",
	])
	# Entrega
	conteudo.add_child(UI.label("O protótipo entrega", "Titulo"))
	var card_e := UI.card(Color("#102A4C"))
	conteudo.add_child(card_e)
	var grade_e := GridContainer.new()
	grade_e.columns = 3
	grade_e.add_theme_constant_override("h_separation", 12)
	grade_e.add_theme_constant_override("v_separation", 24)
	card_e.add_child(grade_e)
	for e in ENTREGA:
		var v := UI.vbox(8)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cc := CenterContainer.new()
		cc.add_child(UI.icone(e[0], 110, Color("#29D4E8")))
		v.add_child(cc)
		v.add_child(UI.label_centro(e[1], "", 32, Color.WHITE))
		grade_e.add_child(v)
	# Resultado geral
	var card_r := PanelContainer.new()
	card_r.add_theme_stylebox_override("panel", UI.caixa(Color("#FFF6EC"), 36, UI.LARANJA, 4, 32))
	conteudo.add_child(card_r)
	var h_r := UI.hbox(24)
	card_r.add_child(h_r)
	var vr := UI.vbox(4)
	vr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_r.add_child(vr)
	vr.add_child(UI.label("Resultado geral", "Subtitulo"))
	vr.add_child(UI.label("Protótipo funcional que informa o nível de radiação UV e incentiva a proteção solar.", "", 38, Color("#1A1A1A")))
	conteudo.add_child(UI.label("Sun Time %s  |  Fonte Nunito (SIL OFL)" % ProjectSettings.get_setting("application/config/version", "1.0"), "Pequeno"))


func _secao_texto(titulo: String, paragrafos: Array) -> void:
	var card := UI.card()
	conteudo.add_child(card)
	var v := UI.vbox(16)
	card.add_child(v)
	v.add_child(UI.label(titulo, "Subtitulo"))
	for p in paragrafos:
		v.add_child(UI.label(p, "", 36))


func _imagem(caminho: String, altura: int) -> Control:
	if not ResourceLoader.exists(caminho):
		return null
	var t := TextureRect.new()
	t.texture = load(caminho)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(0, altura)
	return t
