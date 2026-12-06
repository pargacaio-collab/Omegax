@tool
extends Control
## Ícones simples desenhados com _draw (sem imagens nem emojis).

@export var tipo: String = "sol":
	set(v):
		tipo = v
		queue_redraw()
@export var cor: Color = Color("#FF7A00"):
	set(v):
		cor = v
		queue_redraw()
@export var cor_fundo: Color = Color(0, 0, 0, 0):
	set(v):
		cor_fundo = v
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size / 2.0
	if cor_fundo.a > 0.0:
		draw_circle(c, s * 0.5, cor_fundo)
		s *= 0.72
	var w := maxf(2.0, s * 0.07)
	match tipo:
		"sol":
			_sol(c, s, w)
		"radiacao":
			_radiacao(c, s)
		"monitor", "relogio":
			_relogio(c, s, w)
		"historico", "grafico_linha":
			_grafico_linha(c, s, w)
		"tabela":
			_tabela(c, s)
		"sunny", "chat":
			_chat(c, s, w)
		"sobre":
			_info(c, s, w)
		"engrenagem":
			_engrenagem(c, s)
		"detectar":
			_detectar(c, s, w)
		"processar":
			_chip(c, s, w)
		"exibir":
			_tela(c, s, w)
		"notificar", "sino":
			_sino(c, s, w)
		"proteger", "escudo":
			_escudo(c, s, w)
		"grafico":
			_barras(c, s)
		"usb":
			_usb(c, s, w)
		"vibracao":
			_vibracao(c, s, w)
		"alerta":
			_alerta(c, s, w)
		"enviar":
			_enviar(c, s)
		"lixeira":
			_lixeira(c, s, w)
		"uv":
			_uv(c, s, w)
		_:
			draw_circle(c, s * 0.3, cor)


func _sol(c: Vector2, s: float, w: float) -> void:
	draw_circle(c, s * 0.2, cor)
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector2.from_angle(a)
		draw_line(c + d * s * 0.29, c + d * s * 0.44, cor, w * 1.2, true)


func _uv(c: Vector2, s: float, w: float) -> void:
	for i in 8:
		var d := Vector2.from_angle(TAU * i / 8.0)
		draw_line(c + d * s * 0.36, c + d * s * 0.47, cor, w, true)
	draw_arc(c, s * 0.27, 0, TAU, 40, cor, w, true)
	var f := get_theme_default_font()
	var fs := int(s * 0.22)
	draw_string(f, c + Vector2(-s * 0.3, fs * 0.35), "UV", HORIZONTAL_ALIGNMENT_CENTER, s * 0.6, fs, cor)


func _radiacao(c: Vector2, s: float) -> void:
	draw_circle(c, s * 0.09, cor)
	for centro in [-150.0, -30.0, 90.0]:
		var pts := PackedVector2Array()
		var r_in := s * 0.15
		var r_out := s * 0.45
		for k in 13:
			var a := deg_to_rad(centro - 30.0 + 60.0 * k / 12.0)
			pts.append(c + Vector2.from_angle(a) * r_out)
		for k in 13:
			var a := deg_to_rad(centro + 30.0 - 60.0 * k / 12.0)
			pts.append(c + Vector2.from_angle(a) * r_in)
		draw_colored_polygon(pts, cor)


func _relogio(c: Vector2, s: float, w: float) -> void:
	var corpo := Rect2(c - Vector2(s * 0.26, s * 0.3), Vector2(s * 0.52, s * 0.6))
	draw_rect(Rect2(c.x - s * 0.16, c.y - s * 0.48, s * 0.32, s * 0.2), cor)
	draw_rect(Rect2(c.x - s * 0.16, c.y + s * 0.28, s * 0.32, s * 0.2), cor)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = cor
	sb.set_border_width_all(int(w * 1.1))
	sb.set_corner_radius_all(int(s * 0.1))
	sb.draw(get_canvas_item(), corpo)
	draw_circle(c, s * 0.07, cor)


func _grafico_linha(c: Vector2, s: float, w: float) -> void:
	var o := c + Vector2(-s * 0.4, s * 0.38)
	draw_line(o, o + Vector2(0, -s * 0.76), cor, w, true)
	draw_line(o, o + Vector2(s * 0.8, 0), cor, w, true)
	var pts := PackedVector2Array([o + Vector2(s * 0.08, -s * 0.15), o + Vector2(s * 0.28, -s * 0.38),
		o + Vector2(s * 0.48, -s * 0.28), o + Vector2(s * 0.74, -s * 0.62)])
	draw_polyline(pts, cor, w * 1.2, true)


func _tabela(c: Vector2, s: float) -> void:
	var h := s * 0.13
	for i in 4:
		var y := c.y - s * 0.38 + i * h * 1.55
		draw_rect(Rect2(c.x - s * 0.4, y, s * 0.18, h), cor)
		draw_rect(Rect2(c.x - s * 0.16, y, s * 0.56, h), cor * Color(1, 1, 1, 0.65))


func _chat(c: Vector2, s: float, w: float) -> void:
	var r := Rect2(c - Vector2(s * 0.42, s * 0.34), Vector2(s * 0.84, s * 0.56))
	var sb := StyleBoxFlat.new()
	sb.bg_color = cor
	sb.set_corner_radius_all(int(s * 0.16))
	sb.draw(get_canvas_item(), r)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.2, s * 0.2), c + Vector2(-s * 0.3, s * 0.42), c + Vector2(0, s * 0.2)]), cor)
	var bg := Color(0.1, 0.06, 0.04)
	for i in 3:
		draw_circle(c + Vector2((i - 1) * s * 0.2, -s * 0.06), s * 0.06, bg)


func _info(c: Vector2, s: float, w: float) -> void:
	draw_arc(c, s * 0.42, 0, TAU, 48, cor, w, true)
	draw_circle(c + Vector2(0, -s * 0.2), s * 0.06, cor)
	draw_line(c + Vector2(0, -s * 0.06), c + Vector2(0, s * 0.26), cor, w * 1.5, true)


func _engrenagem(c: Vector2, s: float) -> void:
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector2.from_angle(a)
		var p := d.orthogonal()
		var base := c + d * s * 0.3
		var ponta := c + d * s * 0.46
		draw_colored_polygon(PackedVector2Array([base - p * s * 0.08, ponta - p * s * 0.06, ponta + p * s * 0.06, base + p * s * 0.08]), cor)
	draw_circle(c, s * 0.33, cor)
	draw_circle(c, s * 0.13, Color("#1B100A"))


func _detectar(c: Vector2, s: float, w: float) -> void:
	draw_rect(Rect2(c - Vector2(s * 0.3, s * 0.22), Vector2(s * 0.6, s * 0.5)), cor, false, w)
	draw_circle(c + Vector2(0, s * 0.03), s * 0.1, cor)
	for i in 3:
		var a := deg_to_rad(-135 + i * 45)
		var d := Vector2.from_angle(a)
		draw_line(c + Vector2(0, -s * 0.3) + d * s * 0.04, c + Vector2(0, -s * 0.3) + d * s * 0.16, cor, w, true)


func _chip(c: Vector2, s: float, w: float) -> void:
	draw_rect(Rect2(c - Vector2(s * 0.26, s * 0.26), Vector2(s * 0.52, s * 0.52)), cor, false, w)
	draw_rect(Rect2(c - Vector2(s * 0.12, s * 0.12), Vector2(s * 0.24, s * 0.24)), cor)
	for i in 4:
		var o := -s * 0.18 + i * s * 0.12
		draw_line(Vector2(c.x + o, c.y - s * 0.26), Vector2(c.x + o, c.y - s * 0.42), cor, w, true)
		draw_line(Vector2(c.x + o, c.y + s * 0.26), Vector2(c.x + o, c.y + s * 0.42), cor, w, true)
		draw_line(Vector2(c.x - s * 0.26, c.y + o), Vector2(c.x - s * 0.42, c.y + o), cor, w, true)
		draw_line(Vector2(c.x + s * 0.26, c.y + o), Vector2(c.x + s * 0.42, c.y + o), cor, w, true)


func _tela(c: Vector2, s: float, w: float) -> void:
	draw_rect(Rect2(c - Vector2(s * 0.42, s * 0.32), Vector2(s * 0.84, s * 0.52)), cor, false, w * 1.2)
	draw_line(c + Vector2(0, s * 0.2), c + Vector2(0, s * 0.36), cor, w * 1.2, true)
	draw_line(c + Vector2(-s * 0.2, s * 0.38), c + Vector2(s * 0.2, s * 0.38), cor, w * 1.2, true)


func _sino(c: Vector2, s: float, w: float) -> void:
	var pts := PackedVector2Array()
	pts.append(c + Vector2(-s * 0.34, s * 0.22))
	for k in 17:
		var a := PI + PI * k / 16.0
		pts.append(c + Vector2(cos(a) * s * 0.24, -s * 0.06 + sin(a) * s * 0.28))
	pts.append(c + Vector2(s * 0.34, s * 0.22))
	draw_colored_polygon(pts, cor)
	draw_circle(c + Vector2(0, s * 0.3), s * 0.08, cor)
	draw_circle(c + Vector2(0, -s * 0.38), s * 0.05, cor)


func _escudo(c: Vector2, s: float, w: float) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -s * 0.44), c + Vector2(s * 0.36, -s * 0.3),
		c + Vector2(s * 0.32, s * 0.08), c + Vector2(0, s * 0.44), c + Vector2(-s * 0.32, s * 0.08),
		c + Vector2(-s * 0.36, -s * 0.3), c + Vector2(0, -s * 0.44)])
	draw_polyline(pts, cor, w * 1.2, true)
	draw_polyline(PackedVector2Array([c + Vector2(-s * 0.15, 0), c + Vector2(-s * 0.03, s * 0.12), c + Vector2(s * 0.18, -s * 0.12)]), cor, w * 1.4, true)


func _barras(c: Vector2, s: float) -> void:
	for i in 4:
		var h := s * (0.2 + 0.2 * i)
		draw_rect(Rect2(c.x - s * 0.4 + i * s * 0.21, c.y + s * 0.4 - h, s * 0.15, h), cor)


func _usb(c: Vector2, s: float, w: float) -> void:
	draw_line(c + Vector2(0, -s * 0.4), c + Vector2(0, s * 0.3), cor, w * 1.3, true)
	draw_circle(c + Vector2(0, s * 0.34), s * 0.09, cor)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.46), c + Vector2(-s * 0.09, -s * 0.32), c + Vector2(s * 0.09, -s * 0.32)]), cor)
	draw_polyline(PackedVector2Array([c + Vector2(0, s * 0.12), c + Vector2(-s * 0.22, -s * 0.02), c + Vector2(-s * 0.22, -s * 0.12)]), cor, w, true)
	draw_circle(c + Vector2(-s * 0.22, -s * 0.15), s * 0.06, cor)
	draw_polyline(PackedVector2Array([c + Vector2(0, s * 0.02), c + Vector2(s * 0.22, -s * 0.1), c + Vector2(s * 0.22, -s * 0.2)]), cor, w, true)
	draw_rect(Rect2(c + Vector2(s * 0.16, -s * 0.28), Vector2(s * 0.12, s * 0.1)), cor)


func _vibracao(c: Vector2, s: float, w: float) -> void:
	draw_rect(Rect2(c - Vector2(s * 0.14, s * 0.3), Vector2(s * 0.28, s * 0.6)), cor, false, w)
	for lado in [-1, 1]:
		draw_arc(c, s * 0.3, deg_to_rad(-30) if lado > 0 else deg_to_rad(150), deg_to_rad(30) if lado > 0 else deg_to_rad(210), 10, cor, w, true)
		draw_arc(c, s * 0.42, deg_to_rad(-30) if lado > 0 else deg_to_rad(150), deg_to_rad(30) if lado > 0 else deg_to_rad(210), 10, cor, w, true)


func _alerta(c: Vector2, s: float, w: float) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.42), c + Vector2(s * 0.45, s * 0.36), c + Vector2(-s * 0.45, s * 0.36)]), cor)
	var bg := Color("#1B100A")
	draw_line(c + Vector2(0, -s * 0.16), c + Vector2(0, s * 0.12), bg, w * 1.5, true)
	draw_circle(c + Vector2(0, s * 0.24), s * 0.05, bg)


func _enviar(c: Vector2, s: float) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.38), c + Vector2(s * 0.42, 0), c + Vector2(-s * 0.4, s * 0.38), c + Vector2(-s * 0.26, 0)]), cor)


func _lixeira(c: Vector2, s: float, w: float) -> void:
	draw_line(c + Vector2(-s * 0.32, -s * 0.28), c + Vector2(s * 0.32, -s * 0.28), cor, w, true)
	draw_rect(Rect2(c + Vector2(-s * 0.1, -s * 0.4), Vector2(s * 0.2, s * 0.1)), cor, false, w * 0.8)
	draw_rect(Rect2(c + Vector2(-s * 0.24, -s * 0.2), Vector2(s * 0.48, s * 0.6)), cor, false, w)
