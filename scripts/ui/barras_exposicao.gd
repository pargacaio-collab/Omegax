extends Control
## Barras horizontais com o tempo de exposição de hoje por nível.

const UI := preload("res://scripts/ui/ui.gd")

var por_nivel: Array = [0.0, 0.0, 0.0, 0.0, 0.0]


func _ready() -> void:
	custom_minimum_size = Vector2(0, 5 * 64)


func definir(valores: Array) -> void:
	por_nivel = valores.duplicate()
	queue_redraw()


func _draw() -> void:
	var f := get_theme_default_font()
	var maximo := 1.0
	for v in por_nivel:
		maximo = maxf(maximo, float(v))
	var col_nome := 230.0
	var col_tempo := 190.0
	var larg := maxf(10.0, size.x - col_nome - col_tempo - 20)
	for i in 5:
		var y := i * 64.0
		var n: Dictionary = UvLevels.NIVEIS[i]
		draw_string(f, Vector2(0, y + 42), n["nome"], HORIZONTAL_ALIGNMENT_LEFT, col_nome, 32, Color("#FFE8CC"))
		var fundo := Rect2(col_nome, y + 14, larg, 36)
		draw_rect(fundo, Color("#2A190E"))
		var w := larg * clampf(float(por_nivel[i]) / maximo, 0.0, 1.0)
		if float(por_nivel[i]) > 0.0:
			w = maxf(w, 8.0)
		draw_rect(Rect2(fundo.position, Vector2(w, 36)), n["cor"])
		draw_string(f, Vector2(col_nome + larg + 16, y + 42), UI.formatar_duracao(float(por_nivel[i])), HORIZONTAL_ALIGNMENT_RIGHT, col_tempo, 30, Color("#CDB59A"))
