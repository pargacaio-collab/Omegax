extends "res://scripts/ui/tela_base.gd"
## Histórico: gráfico do dia, exposição por nível, alertas, exportar CSV e limpar.

const Grafico := preload("res://scripts/ui/grafico_dia.gd")
const Barras := preload("res://scripts/ui/barras_exposicao.gd")

var _grafico: Control
var _barras: Control
var _lbl_total: Label
var _lista_alertas: VBoxContainer
var _lbl_export: Label
var _confirmar: ConfirmationDialog
var _pendente := false


func _ready() -> void:
	montar_base("Histórico", "historico")
	# Gráfico
	var card := UI.card()
	conteudo.add_child(card)
	var v := UI.vbox(12)
	card.add_child(v)
	v.add_child(UI.label("Índice UV de hoje", "Subtitulo"))
	_grafico = Grafico.new()
	v.add_child(_grafico)
	# Exposição
	var card2 := UI.card()
	conteudo.add_child(card2)
	var v2 := UI.vbox(12)
	card2.add_child(v2)
	v2.add_child(UI.label("Tempo de exposição por nível", "Subtitulo"))
	_lbl_total = UI.label("Total: 0 s", "Titulo")
	v2.add_child(_lbl_total)
	_barras = Barras.new()
	v2.add_child(_barras)
	# Alertas
	var card3 := UI.card()
	conteudo.add_child(card3)
	var v3 := UI.vbox(12)
	card3.add_child(v3)
	v3.add_child(UI.label("Alertas disparados (7 dias)", "Subtitulo"))
	_lista_alertas = UI.vbox(10)
	v3.add_child(_lista_alertas)
	# Ações
	var btn_csv := UI.botao("Exportar CSV")
	btn_csv.pressed.connect(_exportar)
	conteudo.add_child(btn_csv)
	_lbl_export = UI.label("", "Pequeno")
	_lbl_export.visible = false
	conteudo.add_child(_lbl_export)
	var btn_limpar := UI.botao("Limpar histórico", "BotaoSecundario")
	btn_limpar.pressed.connect(func(): _confirmar.popup_centered())
	conteudo.add_child(btn_limpar)
	_confirmar = ConfirmationDialog.new()
	_confirmar.title = "Limpar histórico"
	_confirmar.dialog_text = "Apagar todas as leituras, alertas e o tempo de exposição?"
	_confirmar.ok_button_text = "Apagar"
	_confirmar.cancel_button_text = "Cancelar"
	_confirmar.confirmed.connect(Registro.limpar)
	add_child(_confirmar)
	Registro.atualizado.connect(func(): _pendente = true)
	visibility_changed.connect(_atualizar)
	_atualizar()


func _process(_d: float) -> void:
	if _pendente and is_visible_in_tree():
		_atualizar()


func _atualizar() -> void:
	_pendente = false
	if not is_visible_in_tree():
		return
	_grafico.definir(Registro.leituras_de_hoje())
	_barras.definir(Registro.exposicao["por_nivel"])
	_lbl_total.text = "Total: " + UI.formatar_duracao(Registro.exposicao["total"])
	for c in _lista_alertas.get_children():
		c.queue_free()
	var lista := Registro.alertas_recentes()
	if lista.is_empty():
		_lista_alertas.add_child(UI.label("Nenhum alerta registrado.", "Pequeno"))
	for i in mini(lista.size(), 30):
		var a: Dictionary = lista[i]
		var linha := UI.hbox(16)
		var cor := UvLevels.cor(a["i"])
		var marca := ColorRect.new()
		marca.color = cor
		marca.custom_minimum_size = Vector2(16, 56)
		linha.add_child(marca)
		var txt := "%s %s  -  %s (índice %d)" % [Registro.data_local(a["t"]).substr(8, 2) + "/" + Registro.data_local(a["t"]).substr(5, 2), Registro.hora_local(a["t"]), a["n"], UvLevels.indice_arredondado(a["i"])]
		var l := UI.label(txt, "", 34)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		linha.add_child(l)
		_lista_alertas.add_child(linha)


func _exportar() -> void:
	Registro.salvar()
	var caminho := Registro.exportar_csv()
	_lbl_export.visible = true
	if caminho == "":
		_lbl_export.text = "Não foi possível exportar o CSV."
	else:
		_lbl_export.text = "CSV salvo em:\n" + caminho
