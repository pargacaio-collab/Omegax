extends Control
## Gráfico do dia: índice UV x hora, com faixas coloridas por nível.

const FONTE_NEGRITO := preload("res://fontes/Nunito-ExtraBold.ttf")
const Y_MAX := 13.0

var pontos: Array = []   # [{h: horas decimais, i: índice}]


func _ready() -> void:
	custom_minimum_size = Vector2(0, 620)


func definir(leituras: Array) -> void:
	pontos.clear()
	for l in leituras:
		pontos.append({"h": Registro.hora_decimal(l["t"]), "i": float(l["i"])})
	queue_redraw()


func _draw() -> void:
	var f := get_theme_default_font()
	var area := Rect2(70, 20, size.x - 90, size.y - 80)
	# Faixas por nível
	for n in UvLevels.NIVEIS:
		var y0 := _y(area, minf(float(n["max"]) + 0.5, Y_MAX))
		var y1 := _y(area, maxf(float(n["min"]) - 0.5, 0.0))
		var c: Color = n["cor"]
		c.a = 0.2
		draw_rect(Rect2(area.position.x, y0, area.size.x, y1 - y0), c)
	# Eixo Y
	for v in [0, 3, 6, 8, 11]:
		var y := _y(area, v)
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(1, 1, 1, 0.08), 2)
		draw_string(f, Vector2(4, y + 10), str(v), HORIZONTAL_ALIGNMENT_RIGHT, 52, 28, Color("#CDB59A"))
	# Eixo X (horas)
	for h in [0, 6, 12, 18, 24]:
		var x := _x(area, h)
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(1, 1, 1, 0.08), 2)
		draw_string(f, Vector2(x - 40, area.end.y + 44), "%02dh" % h, HORIZONTAL_ALIGNMENT_CENTER, 80, 28, Color("#CDB59A"))
	draw_rect(area, Color("#3A2414"), false, 2)
	# Hora atual
	var agora_h := Registro.hora_decimal(Registro.agora())
	var xa := _x(area, agora_h)
	draw_dashed_line(Vector2(xa, area.position.y), Vector2(xa, area.end.y), Color("#FFE8CC", 0.5), 2, 10)
	if pontos.is_empty():
		draw_string(f, Vector2(area.position.x, area.get_center().y), "Sem leituras hoje", HORIZONTAL_ALIGNMENT_CENTER, area.size.x, 36, Color("#CDB59A"))
		return
	# Linha (quebra em lacunas maiores que 5 min)
	var trecho := PackedVector2Array()
	var ultimo_h := -1.0
	for p in pontos:
		if ultimo_h >= 0.0 and p["h"] - ultimo_h > 5.0 / 60.0:
			_desenhar_trecho(trecho)
			trecho = PackedVector2Array()
		trecho.append(Vector2(_x(area, p["h"]), _y(area, minf(p["i"], Y_MAX))))
		ultimo_h = p["h"]
	_desenhar_trecho(trecho)
	var ult = pontos[-1]
	draw_circle(Vector2(_x(area, ult["h"]), _y(area, minf(ult["i"], Y_MAX))), 10, UvLevels.cor(ult["i"]))


func _desenhar_trecho(t: PackedVector2Array) -> void:
	if t.size() >= 2:
		draw_polyline(t, Color("#FFE8CC"), 4, true)
	elif t.size() == 1:
		draw_circle(t[0], 4, Color("#FFE8CC"))


func _x(area: Rect2, h: float) -> float:
	return area.position.x + area.size.x * clampf(h / 24.0, 0.0, 1.0)


func _y(area: Rect2, v: float) -> float:
	return area.end.y - area.size.y * clampf(v / Y_MAX, 0.0, 1.0)
