extends RefCounted
## Ícones dos modelos jogáveis com margens alfa mínimas; alternativa vetorial proporcional.

static var _rendered: Dictionary = {}

static func draw_icon(canvas: CanvasItem, id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	if not _rendered.has(id):
		var path := "res://art/ui/wardrobe/weapon_" + id + ".png"
		_rendered[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	var rendered: Texture2D = _rendered[id]
	if rendered != null:
		var size := rendered.get_size()
		var factor := minf(rect.size.x / size.x, rect.size.y / size.y)
		canvas.draw_texture_rect(rendered, Rect2(rect.get_center()-size*factor*.5,size*factor), false,tint)
		return
	var vector_size := Vector2(128, 64)
	var vector_scale := minf(rect.size.x / vector_size.x, rect.size.y / vector_size.y)
	canvas.draw_set_transform(rect.get_center() - vector_size * vector_scale * 0.5, 0.0, Vector2.ONE * vector_scale)
	var steel := Color(0.79, 0.86, 0.91) * tint
	var dark := Color(0.12, 0.19, 0.27) * tint
	var tan := Color(0.64, 0.46, 0.26) * tint
	if id == "melee":
		_poly(canvas, [Vector2(35, 45), Vector2(85, 9), Vector2(112, 6), Vector2(95, 30), Vector2(48, 48)], steel)
		_poly(canvas, [Vector2(20, 51), Vector2(38, 36), Vector2(49, 47), Vector2(29, 60)], tan)
		canvas.draw_line(Vector2(32, 34), Vector2(53, 56), dark, 5, true)
	elif id == "rifle":
		_poly(canvas, [Vector2(8, 30), Vector2(28, 24), Vector2(43, 28), Vector2(39, 43), Vector2(11, 45)], tan)
		_poly(canvas, [Vector2(32, 22), Vector2(80, 22), Vector2(91, 27), Vector2(88, 37), Vector2(34, 38)], dark)
		canvas.draw_rect(Rect2(78, 25, 25, 8), steel)
		canvas.draw_rect(Rect2(100, 27, 20, 4), dark)
		_poly(canvas, [Vector2(52, 35), Vector2(67, 36), Vector2(64, 56), Vector2(54, 53)], tan)
		_poly(canvas, [Vector2(37, 36), Vector2(45, 37), Vector2(42, 52), Vector2(33, 49)], dark)
		canvas.draw_line(Vector2(42, 20), Vector2(75, 20), steel, 3, true)
	elif id == "smg":
		canvas.draw_rect(Rect2(22, 20, 63, 20), Color(0.23, 0.63, 0.62) * tint)
		canvas.draw_rect(Rect2(83, 25, 28, 9), dark)
		canvas.draw_line(Vector2(8, 29), Vector2(27, 29), steel, 6, true)
		_poly(canvas, [Vector2(48, 38), Vector2(60, 38), Vector2(62, 59), Vector2(49, 59)], dark)
		canvas.draw_rect(Rect2(26, 38, 11, 16), dark)
		canvas.draw_line(Vector2(30, 25), Vector2(74, 25), steel, 3, true)
	elif id == "shotgun":
		_poly(canvas, [Vector2(6, 33), Vector2(30, 27), Vector2(49, 28), Vector2(46, 42), Vector2(8, 48)], tan)
		canvas.draw_rect(Rect2(35, 24, 40, 13), dark)
		canvas.draw_rect(Rect2(70, 24, 49, 5), steel)
		canvas.draw_rect(Rect2(72, 31, 42, 4), dark)
		canvas.draw_rect(Rect2(76, 34, 26, 8), Color(0.69, 0.30, 0.17) * tint)
		_poly(canvas, [Vector2(43, 35), Vector2(54, 38), Vector2(48, 52), Vector2(39, 47)], tan)
	elif id == "sniper":
		_poly(canvas, [Vector2(5, 35), Vector2(29, 28), Vector2(66, 29), Vector2(76, 35), Vector2(62, 42), Vector2(7, 48)], tan)
		canvas.draw_rect(Rect2(33, 27, 54, 9), Color(0.43, 0.31, 0.59) * tint)
		canvas.draw_rect(Rect2(80, 28, 42, 4), dark)
		canvas.draw_rect(Rect2(43, 13, 29, 10), dark)
		canvas.draw_rect(Rect2(39, 12, 7, 13), steel)
		canvas.draw_rect(Rect2(68, 12, 7, 13), steel)
		canvas.draw_line(Vector2(53, 22), Vector2(53, 28), dark, 4, true)
		canvas.draw_rect(Rect2(40, 38, 10, 16), dark)
	else:
		canvas.draw_rect(Rect2(23, 20, 66, 21), Color(0.39, 0.47, 0.22) * tint)
		canvas.draw_rect(Rect2(82, 25, 38, 9), dark)
		canvas.draw_rect(Rect2(48, 39, 26, 20), Color(0.72, 0.56, 0.23) * tint)
		_poly(canvas, [Vector2(5, 26), Vector2(27, 26), Vector2(27, 39), Vector2(8, 48)], tan)
		canvas.draw_line(Vector2(37, 19), Vector2(64, 19), steel, 4, true)
		canvas.draw_line(Vector2(85, 41), Vector2(101, 54), dark, 3, true)
	canvas.draw_set_transform(Vector2.ZERO)


static func _poly(canvas: CanvasItem, points: Array, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array(points), color)
