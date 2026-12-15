extends SceneTree
## 0.2.1: botões redondos do HUD (COLETAR, ABRIR, GRANADA, USAR) sem o "tracinho" escuro
## no meio. A causa era o raio do canto igual à metade do botão (faixa central de largura 0).
var checks := 0
var failures := 0
class Painter extends Control:
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 400, 200), Color(0.5, 0.85, 0.85))
		HudStyle.pill(self, Rect2(20, 20, 70, 70), HudStyle.GLASS, HudStyle.EDGE)
		HudStyle.pill(self, Rect2(120, 20, 71, 70), HudStyle.GLASS, HudStyle.EDGE)
		HudStyle.pill(self, Rect2(220, 40, 150, 36), HudStyle.GLASS, HudStyle.EDGE)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1; push_error(label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("HUD sem emenda 0.2.1: 0/0 (precisa de tela; rode com xvfb-run e opengl3)")
		quit(0)
		return
	var painter := Painter.new()
	painter.size = Vector2(400, 200)
	root.add_child(painter)
	for i in 3: await process_frame
	var image := root.get_texture().get_image()
	for center_x in [55, 155]:
		# Coluna do meio x coluna vizinha: a emenda deixava a do meio bem mais escura.
		var worst := 0.0
		for y in range(32, 78):
			var middle := image.get_pixel(center_x, y).get_luminance()
			var side := image.get_pixel(center_x + 6, y).get_luminance()
			worst = maxf(worst, side - middle)
		check(worst < 0.06, "Botão redondo em x=%d sem linha escura no meio (diferença %.3f)" % [center_x, worst])
	var worst_row := 0.0
	for x in range(240, 350):
		worst_row = maxf(worst_row, image.get_pixel(x, 64).get_luminance() - image.get_pixel(x, 58).get_luminance())
		worst_row = maxf(worst_row, image.get_pixel(x, 58).get_luminance() - image.get_pixel(x, 64).get_luminance())
	check(worst_row < 0.06, "Botão comprido sem linha horizontal (diferença %.3f)" % worst_row)
	print("HUD sem emenda 0.2.1: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
