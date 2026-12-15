extends Button
## Botão vetorial: ícone legível sem depender de fontes/emoji no Android.

func _ready() -> void:
	text = ""
	tooltip_text = "Emotes"
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	resized.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.47
	draw_circle(center, radius, Color(1, 1, 1, 0.82) if is_pressed() else Color(0.03, 0.04, 0.07, 0.34))
	draw_arc(center, radius - 0.75, 0, TAU, 64, Color(1, 1, 1, 0.42 if is_hovered() else 0.22), 1.5, true)
	var unit := radius * 2.0
	var at := center - Vector2.ONE * unit * 0.5
	var ink := Color(0.05, 0.06, 0.09) if is_pressed() else Color(1, 1, 1, 0.92)
	var unit_scale := 0.78
	at = center - Vector2.ONE * unit * unit_scale * 0.5
	unit *= unit_scale
	var width := maxf(2.0, unit * 0.05)
	draw_circle(at + Vector2(0.49, 0.24) * unit, unit * 0.075, ink)
	for segment in [[Vector2(0.48, 0.36), Vector2(0.53, 0.58)],
		[Vector2(0.49, 0.4), Vector2(0.32, 0.46), Vector2(0.2, 0.34)],
		[Vector2(0.49, 0.4), Vector2(0.66, 0.33), Vector2(0.7, 0.19)],
		[Vector2(0.53, 0.58), Vector2(0.36, 0.7), Vector2(0.24, 0.77)],
		[Vector2(0.53, 0.58), Vector2(0.65, 0.69), Vector2(0.6, 0.84)]]:
		var points := PackedVector2Array()
		for point in segment:
			points.append(at + point * unit)
		draw_polyline(points, ink, width, true)


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= minf(size.x, size.y) * 0.5
