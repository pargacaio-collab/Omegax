class_name GraphicsOverrides019
extends RefCounted
const SafeConfig = preload("res://scripts/safe_config_023.gd")
## 0.1.9: ajustes gráficos individuais por cima do preset (Mínimo/Equilibrado/Alto/Ultra).
## "auto" segue o preset, como nas versões anteriores. Fica em graphics.cfg, seção própria.

const PATH := "user://graphics.cfg"
const SECTION := "graphics_019"
const OPTIONS := {
	"shadows": ["auto", "off", "on"],
	"resolution": ["auto", "50", "75", "100"],
	"antialias": ["auto", "off", "2x", "4x"],
	"effects": ["auto", "off", "on"],
	"water": ["auto", "simple", "full"],
}
static var path_override := ""


static func _path() -> String:
	return path_override if not path_override.is_empty() else PATH


static func load_all() -> Dictionary:
	var config := ConfigFile.new()
	SafeConfig.read(config, _path())
	var values := {}
	for key in OPTIONS:
		var value := str(config.get_value(SECTION, key, "auto"))
		values[key] = value if value in OPTIONS[key] else "auto"
	return values


static func set_value(key: String, value: String) -> Error:
	if not OPTIONS.has(key) or value not in OPTIONS[key]:
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	SafeConfig.read(config, _path())
	config.set_value(SECTION, key, value)
	return SafeConfig.write(config, _path())


## Converte as escolhas em valores concretos para o nível do preset (0..3).
static func resolve(level: int, values: Dictionary = {}) -> Dictionary:
	if values.is_empty(): values = load_all()
	level = clampi(level, 0, 3)
	var shadows := level >= 2
	match str(values.get("shadows", "auto")):
		"off": shadows = false
		"on": shadows = true
	# 0.1.9: no Mínimo o 3D é desenhado a 80% e ampliado (HUD continua nítido):
	# 36% menos pixels para a GPU de entrada. "100%" volta ao tamanho cheio.
	var scale := 0.8 if level == 0 else 1.0
	match str(values.get("resolution", "auto")):
		"100": scale = 1.0
		"50": scale = 0.5
		"75": scale = 0.75
	var msaa := Viewport.MSAA_4X if level == 3 else (Viewport.MSAA_2X if level == 2 else Viewport.MSAA_DISABLED)
	match str(values.get("antialias", "auto")):
		"off": msaa = Viewport.MSAA_DISABLED
		"2x": msaa = Viewport.MSAA_2X
		"4x": msaa = Viewport.MSAA_4X
	var effects := level >= 2
	match str(values.get("effects", "auto")):
		"off": effects = false
		"on": effects = true
	# "auto" mantém a água como nas versões anteriores (ondas simples).
	var water := 1.0
	match str(values.get("water", "auto")):
		"simple": water = 1.0
		"full": water = 2.0
	return {"shadows": shadows, "scale": scale, "msaa": msaa, "effects": effects, "water_quality": water}
