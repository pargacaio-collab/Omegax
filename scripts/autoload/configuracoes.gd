extends Node
## Configurações persistentes (user://config.cfg).

signal mudou

const CAMINHO := "user://config.cfg"
const FONTE_DEMO := "demonstracao"
const FONTE_USB := "usb"
const FONTE_HTTP := "http"

var fonte: String = FONTE_DEMO
var baud: int = 115200
var limiar: int = 6
var http_url: String = "http://127.0.0.1:8765/uv"
var primeira_abertura: bool = true


func _ready() -> void:
	carregar()


func carregar() -> void:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(CAMINHO) or cfg.load(CAMINHO) != OK:
		primeira_abertura = true
		fonte = FONTE_DEMO
		return
	primeira_abertura = false
	fonte = str(cfg.get_value("dados", "fonte", FONTE_DEMO))
	if not fonte in [FONTE_DEMO, FONTE_USB, FONTE_HTTP]:
		fonte = FONTE_DEMO
	baud = int(cfg.get_value("dados", "baud", 115200))
	limiar = clampi(int(cfg.get_value("alertas", "limiar", 6)), 1, 12)
	http_url = str(cfg.get_value("dados", "http_url", http_url))


func salvar() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("dados", "fonte", fonte)
	cfg.set_value("dados", "baud", baud)
	cfg.set_value("dados", "http_url", http_url)
	cfg.set_value("alertas", "limiar", limiar)
	cfg.save(CAMINHO)
	primeira_abertura = false
	mudou.emit()
