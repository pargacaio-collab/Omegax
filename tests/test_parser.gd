extends SceneTree
## godot --headless -s res://tests/test_parser.gd

var falhas := 0
var total := 0


func checar(cond: bool, nome: String) -> void:
	total += 1
	if not cond:
		falhas += 1
		printerr("FALHOU: ", nome)


func _init() -> void:
	var P = load("res://scripts/dados/serial_parser.gd")
	# Linha JSON completa
	var d: Dictionary = P.interpretar_linha('{"indice_uv": 7, "uv_mw_cm2": 8.5, "bateria": 80}')
	checar(d.get("indice") == 7.0 and is_equal_approx(d.get("mw"), 8.5) and d.get("bateria") == 80, "json completo")
	# Campos opcionais ausentes
	d = P.interpretar_linha('{"indice_uv": 3}')
	checar(d.get("indice") == 3.0 and d.get("mw") == -1.0 and d.get("bateria") == -1, "só indice_uv")
	d = P.interpretar_linha('{"uv_mw_cm2": 8.5, "bateria": 80}')
	checar(d.is_empty(), "sem indice_uv é ignorado")
	# Número solto
	d = P.interpretar_linha("7")
	checar(d.get("indice") == 7.0, "número solto")
	d = P.interpretar_linha("  6.4  ")
	checar(is_equal_approx(d.get("indice", -1.0), 6.4), "número com espaços")
	# CRLF
	d = P.interpretar_linha('{"indice_uv": 5}\r')
	checar(d.get("indice") == 5.0, "CRLF")
	# Lixo
	checar(P.interpretar_linha("ets Jul 29 2019 12:21:46").is_empty(), "log de boot")
	checar(P.interpretar_linha("rst:0x1 (POWERON_RESET),boot:0x13").is_empty(), "log rst")
	checar(P.interpretar_linha("").is_empty(), "linha vazia")
	checar(P.interpretar_linha("abc").is_empty(), "texto qualquer")
	d = P.interpretar_linha('xx#@{"indice_uv": 9, "bateria": 50}yy')
	checar(d.get("indice") == 9.0 and d.get("bateria") == 50, "lixo antes e depois")
	d = P.interpretar_linha(String.chr(0) + String.chr(7) + '{"indice_uv": 4}')
	checar(d.get("indice") == 4.0, "caracteres de controle")
	# JSON quebrado
	checar(P.interpretar_linha('{"indice_uv": 7, "uv_mw').is_empty(), "json quebrado")
	checar(P.interpretar_linha('{"indice_uv": }').is_empty(), "json inválido")
	checar(P.interpretar_linha('{"indice_uv": "abc"}').is_empty(), "índice não numérico")
	checar(P.interpretar_linha('{"indice_uv": -3}').is_empty(), "índice negativo")
	checar(P.interpretar_linha("999").is_empty(), "índice absurdo")
	checar(P.interpretar_linha("[1,2,3]").is_empty(), "array")
	# Campos opcionais inválidos viram ausentes
	d = P.interpretar_linha('{"indice_uv": 2, "uv_mw_cm2": "x", "bateria": 300}')
	checar(d.get("indice") == 2.0 and d.get("mw") == -1.0 and d.get("bateria") == -1, "opcionais inválidos")

	# Linha partida em vários pedaços
	var p = P.new()
	var r: Array = p.alimentar('{"indice_')
	checar(r.is_empty(), "pedaço 1 sem leitura")
	r = p.alimentar('uv": 8, "uv_mw')
	checar(r.is_empty(), "pedaço 2 sem leitura")
	r = p.alimentar('_cm2": 9.1}\r\n{"indice_uv": 1')
	checar(r.size() == 1 and r[0]["indice"] == 8.0 and is_equal_approx(r[0]["mw"], 9.1), "linha remontada")
	r = p.alimentar('0}\r\nboot log\r\n7\n')
	checar(r.size() == 2 and r[0]["indice"] == 10.0 and r[1]["indice"] == 7.0, "várias linhas e log no meio")
	# Lixo sem fim de linha não trava e é descartado
	p.alimentar("x".repeat(5000))
	r = p.alimentar('\n{"indice_uv": 6}\n')
	checar(r.size() == 1 and r[0]["indice"] == 6.0, "buffer cheio de lixo descartado")

	print("test_parser: %d/%d ok" % [total - falhas, total])
	quit(1 if falhas > 0 else 0)
