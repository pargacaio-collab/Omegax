extends Control
## Réplica do visor do relógio UVWATCH (desenhada com _draw).

const FONTE_NEGRITO := preload("res://fontes/Nunito-ExtraBold.ttf")

var indice: float = -1.0
var bateria: int = -1
var conectado: bool = false
var cor_nivel: Color = Color("#5A4A3A")


func _ready() -> void:
	custom_minimum_size = Vector2(620, 700)
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(queue_redraw)
	add_child(t)


func atualizar(novo_indice: float, nova_bateria: int, esta_conectado: bool) -> void:
	indice = novo_indice
	bateria = nova_bateria
	conectado = esta_conectado
	var alvo := UvLevels.cor(indice)
	var tw := create_tween()
	tw.tween_method(func(c: Color): cor_nivel = c; queue_redraw(), cor_nivel, alvo, 0.4)


func _draw() -> void:
	var w := minf(size.x, 620.0)
	var h := minf(size.y, 700.0)
	var r := Rect2((size.x - w) / 2.0, (size.y - h) / 2.0, w, h)
	# Pulseira
	var pulseira := Color("#1E1E1E")
	draw_rect(Rect2(r.position.x + w * 0.22, r.position.y - 0.0, w * 0.56, h), pulseira)
	# Caixa do relógio (moldura laranja)
	var caixa := StyleBoxFlat.new()
	caixa.bg_color = Color("#050505")
	caixa.border_color = Color("#FF7A00")
	caixa.set_border_width_all(14)
	caixa.set_corner_radius_all(90)
	caixa.anti_aliasing = true
	var corpo := r.grow_individual(0, -h * 0.06, 0, -h * 0.06)
	caixa.draw(get_canvas_item(), corpo)
	var tela := corpo.grow(-34)
	var f_n := FONTE_NEGRITO
	var f_r := get_theme_default_font()
	var creme := Color.WHITE
	var x0 := tela.position.x
	var lw := tela.size.x
	var y := tela.position.y + 46
	# Linha de status: hora, conexão, bateria
	var hora := Time.get_time_string_from_system().substr(0, 5)
	draw_string(f_n, Vector2(x0 + 10, y), hora, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, creme)
	var dir := x0 + lw - 10
	if bateria >= 0:
		var txt := "%d%%" % bateria
		var tw := f_n.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		draw_string(f_n, Vector2(dir - tw, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, creme)
		dir -= tw + 12
		var bat := Rect2(dir - 22, y - 28, 20, 30)
		draw_rect(bat, Color("#3E9B3E") if bateria > 20 else Color("#E53935"), false, 3)
		var nivel_h := 26.0 * clampf(bateria / 100.0, 0.0, 1.0)
		draw_rect(Rect2(bat.position.x + 3, bat.end.y - 2 - nivel_h, 14, nivel_h), Color("#3E9B3E") if bateria > 20 else Color("#E53935"))
		dir -= 40
	# Ícone de conexão (sinal em arcos)
	var cc := Vector2(dir - 18, y - 4)
	var cor_con := creme if conectado else Color(1, 1, 1, 0.3)
	for i in 3:
		draw_arc(cc, 8.0 + i * 9.0, deg_to_rad(-135), deg_to_rad(-45), 10, cor_con, 4, true)
	draw_circle(cc, 4, cor_con)
	y += 74
	# UVWATCH
	draw_string(f_n, Vector2(x0, y), "UVWATCH", HORIZONTAL_ALIGNMENT_CENTER, lw, 58, creme)
	y += 30
	# Sol
	var sol_c := Vector2(x0 + lw / 2.0, y + 62)
	var amarelo := Color("#FFD600")
	draw_circle(sol_c, 34, amarelo)
	for i in 8:
		var d := Vector2.from_angle(TAU * i / 8.0)
		draw_line(sol_c + d * 46, sol_c + d * 64, amarelo, 9, true)
	y += 190
	# Índice
	var txt_indice := "Índice UV: --" if indice < 0 else "Índice UV: %d" % UvLevels.indice_arredondado(indice)
	draw_string(f_n, Vector2(x0, y), txt_indice, HORIZONTAL_ALIGNMENT_CENTER, lw, 54, creme)
	y += 30
	# Etiqueta do nível
	var etiqueta := Rect2(x0 + lw * 0.06, y, lw * 0.88, 74)
	var sb := StyleBoxFlat.new()
	sb.bg_color = cor_nivel
	sb.set_corner_radius_all(37)
	sb.anti_aliasing = true
	sb.draw(get_canvas_item(), etiqueta)
	var n := UvLevels.nivel_idx(indice)
	var nome_nivel: String = "SEM DADOS" if n < 0 else UvLevels.NIVEIS[n]["nome"].to_upper()
	draw_string(f_n, Vector2(etiqueta.position.x, etiqueta.position.y + 54), nome_nivel, HORIZONTAL_ALIGNMENT_CENTER, etiqueta.size.x, 46, UvLevels.cor_texto_sobre(n))
	y += 120
	# Mensagem com escudo
	var esc_c := Vector2(x0 + 56, y + 18)
	var pts := PackedVector2Array([esc_c + Vector2(0, -36), esc_c + Vector2(30, -24), esc_c + Vector2(26, 8), esc_c + Vector2(0, 36), esc_c + Vector2(-26, 8), esc_c + Vector2(-30, -24), esc_c + Vector2(0, -36)])
	draw_polyline(pts, creme, 5, true)
	draw_string(f_r, Vector2(x0 + 104, y + 30), UvLevels.mensagem_visor(indice), HORIZONTAL_ALIGNMENT_LEFT, lw - 110, 40, creme)
