extends Control
## Azimute em graus, norte fixo e os mesmos pontos azuis do mapa/mundo.
var _player: Node3D
var _map: Control
var _heading := 0.0
var _clock := 0.0
var _signature := 0
var _points: Array = []

func _ready() -> void:
	process_priority = 110
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func configure(player: Node3D, map: Control) -> void:
	_player = player
	_map = map

func _process(delta: float) -> void:
	_clock += delta
	if not is_instance_valid(_player):
		return
	_clock = 0.0
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_basis.z if camera != null else -_player.global_basis.z
	_heading = fposmod(rad_to_deg(float(_map.get_view_yaw()) if is_instance_valid(_map) and _map.has_method("get_view_yaw") else atan2(forward.x, -forward.z)), 360.0)
	_points.clear()
	if is_instance_valid(_map) and _map.has_method("get_markers"):
		for marker in _map.get_markers().values():
			var offset: Vector3 = marker.position - _player.global_position
			_points.append(fposmod(rad_to_deg(atan2(offset.x, -offset.z)), 360.0))
	var signature := hash([roundi(_heading * 4.0), _points, size])
	if signature != _signature:
		_signature = signature
		queue_redraw()

func _draw() -> void:
	var scale_factor := size.y / 42.0
	var extent := size / maxf(0.01, scale_factor)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * scale_factor)
	var font := ThemeDB.fallback_font
	HudStyle.panel(self, Rect2(Vector2.ZERO, extent), Color(0.03, 0.04, 0.065, 0.34), extent.y * 0.5, Color(1, 1, 1, 0.10), 1)
	var directions := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	for angle in range(0, 360, 15):
		var relative := wrapf(float(angle) - _heading, -180.0, 180.0)
		if absf(relative) > 78.0:
			continue
		var x := extent.x * (0.5 + relative / 160.0)
		# Escala some nas bordas: bússola limpa, foco no centro.
		var alpha := 1.0 - smoothstep(40.0, 78.0, absf(relative))
		var cardinal := angle % 45 == 0
		draw_line(Vector2(x, 28), Vector2(x, 32), Color(1, 1, 1, 0.45 * alpha), 1.0)
		var caption: String = directions[int(angle / 45.0)] if cardinal else str(angle)
		HudStyle.text_centered(self, font, Vector2(x, 17), caption, 13 if cardinal else 9, Color(1, 0.84, 0.32, alpha) if angle == 0 else Color(1, 1, 1, (0.95 if cardinal else 0.55) * alpha))
	draw_colored_polygon(PackedVector2Array([Vector2(extent.x * 0.5 - 4, 1),Vector2(extent.x * 0.5 + 4, 1),Vector2(extent.x * 0.5, 6)]), HudStyle.ACCENT)
	for angle in _points:
		var relative := wrapf(float(angle) - _heading, -180.0, 180.0)
		var x := extent.x * (0.5 + clampf(relative, -76.0, 76.0) / 160.0)
		var point := Vector2(x, 35)
		draw_colored_polygon(PackedVector2Array([point+Vector2(0,-4),point+Vector2(3,0),point+Vector2(0,4),point+Vector2(-3,0)]), Color("45bdff"))

	draw_set_transform(Vector2.ZERO)


func set_observer_target(target: Node3D) -> void:
	if is_instance_valid(target): _player = target
