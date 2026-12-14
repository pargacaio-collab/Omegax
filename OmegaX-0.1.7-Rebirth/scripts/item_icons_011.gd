class_name ItemIcons011
extends RefCounted
## Ícones vetoriais próprios, legíveis sem atlas nem textura de terceiros.

const Catalog = preload("res://scripts/item_catalog_011.gd")
const Weapons = preload("res://scripts/weapon_icons.gd")


static func draw_icon(canvas: CanvasItem, id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	if Catalog.is_weapon(id):
		Weapons.draw_icon(canvas, id, rect, tint)
		return
	var bounds := icon_bounds(id)
	var scale_fit := minf(rect.size.x / bounds.size.x, rect.size.y / bounds.size.y)*0.94
	canvas.draw_set_transform(rect.get_center() - bounds.get_center()*scale_fit, 0, Vector2.ONE*scale_fit)
	var dark := Color(0.08, 0.10, 0.16) * tint
	var steel := Color(0.72, 0.79, 0.83) * tint
	var purple := Color("A335EE") * tint
	if id in ["mini_shield", "big_shield"]:
		var wide := 20.0 if id == "big_shield" else 15.0
		_poly(canvas, [Vector2(64-wide, 54), Vector2(64-wide, 23), Vector2(57, 17), Vector2(57, 7), Vector2(71, 7), Vector2(71, 17), Vector2(64+wide, 23), Vector2(64+wide, 54), Vector2(64+wide-5, 59), Vector2(69-wide, 59)], Color(0.69, 0.76, 0.95, 0.85) * tint)
		canvas.draw_rect(Rect2(66-wide, 29, wide*2-4, 22), purple)
		canvas.draw_rect(Rect2(55, 5, 18, 8), dark)
		canvas.draw_rect(Rect2(56, 32, 16, 17), dark)
		canvas.draw_line(Vector2(59, 35), Vector2(69, 45), Color("E7C7FF")*tint, 2.5, true)
		canvas.draw_line(Vector2(69, 35), Vector2(59, 45), Color("E7C7FF")*tint, 2.5, true)
		canvas.draw_line(Vector2(51, 24), Vector2(51, 49), Color(1, 1, 1, 0.7) * tint, 2, true)
	elif id == "medkit":
		canvas.draw_style_box(_box(Color(0.89, 0.94, 0.96) * tint), Rect2(30, 19, 68, 37))
		canvas.draw_rect(Rect2(49, 10, 30, 12), steel)
		canvas.draw_rect(Rect2(55, 13, 18, 7), dark)
		canvas.draw_rect(Rect2(58, 25, 12, 25), purple)
		canvas.draw_rect(Rect2(51, 32, 26, 11), purple)
		canvas.draw_line(Vector2(35, 47), Vector2(93, 47), steel, 2, true)
	elif id == "grenade":
		canvas.draw_circle(Vector2(64, 37), 20, dark)
		canvas.draw_circle(Vector2(64, 37), 15, Color(0.22, 0.28, 0.26) * tint)
		canvas.draw_line(Vector2(47, 32), Vector2(81, 32), Color("4ADE45") * tint, 5, true)
		canvas.draw_rect(Rect2(56, 10, 17, 12), steel)
		canvas.draw_line(Vector2(64, 14), Vector2(82, 18), steel, 4, true)
		canvas.draw_arc(Vector2(79, 12), 6, 0, TAU, 12, steel, 2, true)
	elif id == "impulse_grenade":
		# Esfera azul com anéis de onda: "empurra", não explode.
		canvas.draw_circle(Vector2(64, 37), 19, dark)
		canvas.draw_circle(Vector2(64, 37), 14, Color(0.22, 0.62, 0.95) * tint)
		canvas.draw_circle(Vector2(64, 37), 6, Color(0.86, 0.96, 1.0) * tint)
		canvas.draw_arc(Vector2(64, 37), 24, -0.7, 0.7, 10, Color(0.55, 0.85, 1.0) * tint, 3, true)
		canvas.draw_arc(Vector2(64, 37), 24, PI - 0.7, PI + 0.7, 10, Color(0.55, 0.85, 1.0) * tint, 3, true)
		canvas.draw_rect(Rect2(57, 10, 14, 10), steel)
	elif id.begins_with("ammo_"):
		canvas.draw_rect(Rect2(26, 29, 76, 29), dark)
		for index in 3:
			var x := 40.0 + index * 23
			canvas.draw_rect(Rect2(x-7, 17, 14, 31), Color(0.69, 0.48, 0.23) * tint)
			_poly(canvas, [Vector2(x-7,17),Vector2(x,5),Vector2(x+7,17)], steel)
			canvas.draw_rect(Rect2(x-9, 44, 18, 5), Color(0.90, 0.70, 0.31) * tint)
	canvas.draw_set_transform(Vector2.ZERO)


static func icon_bounds(id: String) -> Rect2:
	if id == "mini_shield": return Rect2(49, 5, 30, 54)
	if id == "big_shield": return Rect2(44, 5, 40, 54)
	if id == "medkit": return Rect2(30, 10, 68, 46)
	if id == "grenade": return Rect2(44, 6, 45, 51)
	if id == "impulse_grenade": return Rect2(38, 8, 52, 50)
	if id.begins_with("ammo_"): return Rect2(26, 5, 76, 53)
	return Rect2(0, 0, 128, 64)


static func _poly(canvas: CanvasItem, points: Array, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array(points), color)


static func _box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	return style
