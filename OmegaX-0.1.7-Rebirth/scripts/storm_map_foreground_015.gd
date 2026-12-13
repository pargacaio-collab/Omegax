extends Control
## Symbols sit above the analytic storm layer and never inherit its tint.
var map: Control
func _draw() -> void:
 if is_instance_valid(map): map.draw_map_symbols()
