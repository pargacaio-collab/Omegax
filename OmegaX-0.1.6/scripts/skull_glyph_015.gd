extends RefCounted
## Small original vector mark, shared by elimination and spectator interfaces.
static func draw_glyph(canvas: CanvasItem, at: Vector2, factor: float, accent: Color) -> void:
	canvas.draw_set_transform(at,0,Vector2.ONE*factor)
	var face := PackedVector2Array([Vector2(-15,-13),Vector2(-7,-19),Vector2(7,-19),Vector2(15,-13),Vector2(17,-1),Vector2(10,7),Vector2(8,16),Vector2(-8,16),Vector2(-10,7),Vector2(-17,-1)])
	canvas.draw_colored_polygon(face,Color(.055,.025,.10,.92*accent.a))
	var border := face.duplicate();border.append(face[0])
	canvas.draw_polyline(border,Color(accent,.20*accent.a),5,true)
	canvas.draw_polyline(border,accent,1.5,true)
	for side in [-1,1]:
		var eye := PackedVector2Array([Vector2(side*3,-6),Vector2(side*13,-8),Vector2(side*10,1),Vector2(side*4,0)])
		canvas.draw_colored_polygon(eye,accent.lightened(.25))
		canvas.draw_line(Vector2(side*17,-9),Vector2(side*24,-12),accent,1.3,true)
		canvas.draw_line(Vector2(side*19,-3),Vector2(side*26,-3),Color(accent,.7*accent.a),1.3,true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(0,0),Vector2(-3,6),Vector2(3,6)]),accent)
	for x in [-5,0,5]: canvas.draw_line(Vector2(x,10),Vector2(x,16),Color(accent,.85*accent.a),1.2,true)
	canvas.draw_set_transform(Vector2.ZERO)
