extends RefCounted
## Atalhos para montar a interface com Containers (sem posições fixas).

const LARANJA := Color("#FF7A00")
const CREME := Color("#FFE8CC")
const CREME_SUAVE := Color("#CDB59A")
const FUNDO := Color("#0D0D0D")
const PAINEL := Color("#1B100A")
const PAINEL_2 := Color("#2A190E")
const BORDA := Color("#3A2414")

const Icone := preload("res://scripts/ui/icone.gd")
const FONTE_NEGRITO := preload("res://fontes/Nunito-ExtraBold.ttf")


static func label(texto: String, variacao: String = "", tamanho: int = 0, cor = null) -> Label:
	var l := Label.new()
	l.text = texto
	if variacao != "":
		l.theme_type_variation = variacao
	if tamanho > 0:
		l.add_theme_font_size_override("font_size", tamanho)
	if cor != null:
		l.add_theme_color_override("font_color", cor)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func label_centro(texto: String, variacao: String = "", tamanho: int = 0, cor = null) -> Label:
	var l := label(texto, variacao, tamanho, cor)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func caixa(cor: Color, raio: int = 32, borda: Color = Color.TRANSPARENT, largura: int = 0, margem: int = 28) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.set_corner_radius_all(raio)
	s.border_color = borda
	s.set_border_width_all(largura)
	s.content_margin_left = margem
	s.content_margin_right = margem
	s.content_margin_top = margem
	s.content_margin_bottom = margem
	s.anti_aliasing = true
	return s


static func card(cor: Color = PAINEL, margem: int = 32) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", caixa(cor, 36, BORDA, 2, margem))
	return p


static func vbox(sep: int = 24) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 20) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func margem(m: int, filho: Control = null) -> MarginContainer:
	var mc := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + lado, m)
	if filho:
		mc.add_child(filho)
	return mc


static func espaco() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func icone(tipo: String, tam: int = 96, cor: Color = LARANJA) -> Control:
	var i: Control = Icone.new()
	i.tipo = tipo
	i.cor = cor
	i.custom_minimum_size = Vector2(tam, tam)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


static func botao(texto: String, variacao: String = "") -> Button:
	var b := Button.new()
	b.text = texto
	if variacao != "":
		b.theme_type_variation = variacao
	b.custom_minimum_size.y = 96
	return b


## Selo arredondado colorido (ex.: "Demonstração").
static func selo(texto: String, cor: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var s := caixa(cor.darkened(0.55), 40, cor, 3, 14)
	s.content_margin_left = 24
	s.content_margin_right = 24
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", s)
	var l := label(texto, "", 28, cor.lightened(0.45))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.name = "Texto"
	p.add_child(l)
	return p


static func formatar_duracao(segundos: float) -> String:
	var s := int(segundos)
	var h := s / 3600
	var m := (s % 3600) / 60
	if h > 0:
		return "%dh %02dmin" % [h, m]
	if m > 0:
		return "%d min" % m
	return "%d s" % s


static func formatar_numero(v: float, casas: int = 1) -> String:
	var t := String.num(v, casas)
	if casas > 0 and not "." in t:
		t += "." + "0".repeat(casas)
	return t
