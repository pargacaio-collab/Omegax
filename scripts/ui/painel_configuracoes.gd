extends Control
## Configurações (engrenagem): fonte de dados, baud e limiar de alerta.

const UI := preload("res://scripts/ui/ui.gd")
const BAUDS := [9600, 57600, 115200, 230400]

var _opt_fonte: OptionButton
var _opt_baud: OptionButton
var _slider_limiar: HSlider
var _lbl_limiar: Label
var _lbl_usb: Label
var _lbl_disp: Label
var _fontes: Array[String] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var fundo := ColorRect.new()
	fundo.color = Color(0, 0, 0, 0.7)
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: fechar())
	add_child(fundo)
	var m := UI.margem(40)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	var centro := CenterContainer.new()
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(centro)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.caixa(UI.PAINEL, 40, UI.LARANJA, 3, 40))
	card.custom_minimum_size.x = 960
	centro.add_child(card)
	var v := UI.vbox(24)
	card.add_child(v)
	v.add_child(UI.label("Configurações", "TituloGrande"))

	v.add_child(UI.label("Fonte de dados", "Subtitulo"))
	_opt_fonte = OptionButton.new()
	_opt_fonte.custom_minimum_size.y = 96
	_opt_fonte.add_item("Demonstração")
	_fontes.append(Configuracoes.FONTE_DEMO)
	_opt_fonte.add_item("USB (relógio pelo cabo OTG)")
	_fontes.append(Configuracoes.FONTE_USB)
	if not FonteDeDados.usb_disponivel():
		_opt_fonte.set_item_disabled(1, true)
	if OS.has_feature("pc"):
		_opt_fonte.add_item("PC (ponte serial HTTP)")
		_fontes.append(Configuracoes.FONTE_HTTP)
	v.add_child(_opt_fonte)
	_lbl_usb = UI.label("USB indisponível nesta build: o plugin SunTimeUsb não está no APK.\n" + _diagnostico(), "Pequeno", 0, Color("#FFD600"))
	_lbl_usb.visible = not FonteDeDados.usb_disponivel()
	v.add_child(_lbl_usb)
	_lbl_disp = UI.label("", "Pequeno")
	_lbl_disp.visible = false
	v.add_child(_lbl_disp)

	v.add_child(UI.label("Velocidade da serial (baud)", "Subtitulo"))
	_opt_baud = OptionButton.new()
	_opt_baud.custom_minimum_size.y = 96
	for b in BAUDS:
		_opt_baud.add_item(str(b))
	v.add_child(_opt_baud)

	v.add_child(UI.label("Limiar de alerta", "Subtitulo"))
	var h := UI.hbox(20)
	v.add_child(h)
	_slider_limiar = HSlider.new()
	_slider_limiar.min_value = 1
	_slider_limiar.max_value = 12
	_slider_limiar.step = 1
	_slider_limiar.custom_minimum_size.y = 72
	_slider_limiar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_limiar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_slider_limiar)
	_lbl_limiar = UI.label("", "", 36)
	_lbl_limiar.custom_minimum_size.x = 300
	h.add_child(_lbl_limiar)
	_slider_limiar.value_changed.connect(func(val): _lbl_limiar.text = "%d (%s)" % [int(val), UvLevels.nome(val)])
	v.add_child(UI.label("O alerta dispara quando o índice atinge o limiar e quando sobe de nível depois disso.", "Pequeno"))

	var btn_notif := UI.botao("Permitir notificações", "BotaoSecundario")
	btn_notif.pressed.connect(NotificationService.pedir_permissao)
	v.add_child(btn_notif)
	var btn_vib := UI.botao("Testar alerta", "BotaoSecundario")
	btn_vib.pressed.connect(func(): Alertas.testar())
	v.add_child(btn_vib)

	var hb := UI.hbox(20)
	v.add_child(hb)
	var cancelar := UI.botao("Cancelar", "BotaoSecundario")
	cancelar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancelar.pressed.connect(fechar)
	hb.add_child(cancelar)
	var salvar := UI.botao("Salvar")
	salvar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	salvar.pressed.connect(_salvar)
	hb.add_child(salvar)
	visible = false


## Lista os plugins Android que o app encontrou (ajuda a ver se o plugin entrou no APK).
func _diagnostico() -> String:
	var plugins: PackedStringArray = []
	for nome in Engine.get_singleton_list():
		if not ClassDB.class_exists(nome) and not nome in ["GodotSharp"]:
			plugins.append(nome)
	var gradle := "sim" if OS.has_feature("android") and plugins.size() > 0 else "?"
	return "Diagnóstico: plugins encontrados nesta build: %s (Gradle: %s)" % [
		", ".join(plugins) if not plugins.is_empty() else "nenhum", gradle]


func abrir() -> void:
	_opt_fonte.select(maxi(0, _fontes.find(Configuracoes.fonte)))
	var bi := BAUDS.find(Configuracoes.baud)
	_opt_baud.select(bi if bi >= 0 else 2)
	_slider_limiar.value = Configuracoes.limiar
	_lbl_limiar.text = "%d (%s)" % [Configuracoes.limiar, UvLevels.nome(Configuracoes.limiar)]
	var disp := FonteDeDados.listar_dispositivos()
	_lbl_disp.visible = FonteDeDados.usb_disponivel()
	_lbl_disp.text = "Dispositivos USB: " + (", ".join(disp) if not disp.is_empty() else "nenhum encontrado")
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)


func fechar() -> void:
	visible = false


func _salvar() -> void:
	Configuracoes.fonte = _fontes[_opt_fonte.selected]
	Configuracoes.baud = BAUDS[_opt_baud.selected]
	Configuracoes.limiar = int(_slider_limiar.value)
	Configuracoes.salvar()
	fechar()
