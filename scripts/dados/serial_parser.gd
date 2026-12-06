extends RefCounted
## Interpreta as linhas que o ESP32 envia pela serial (115200 8N1).
## Formatos aceitos (uma leitura por linha):
##   {"indice_uv": 7, "uv_mw_cm2": 8.5, "bateria": 80}   (só indice_uv é obrigatório)
##   7
## Qualquer outra linha (logs de boot, lixo) é ignorada sem travar.
## Resultado de cada leitura válida: {"indice": float, "mw": float (-1 se ausente), "bateria": int (-1 se ausente)}

const MAX_BUFFER := 4096
const INDICE_MAX := 30.0

var _buffer: String = ""


## Recebe um pedaço de texto (pode conter linhas partidas, CRLF e lixo).
## Retorna as leituras válidas das linhas completas encontradas.
func alimentar(pedaco: String) -> Array[Dictionary]:
	var saida: Array[Dictionary] = []
	_buffer += pedaco
	var pos := _buffer.find("\n")
	while pos >= 0:
		var linha := _buffer.substr(0, pos)
		_buffer = _buffer.substr(pos + 1)
		var leitura := interpretar_linha(linha)
		if not leitura.is_empty():
			saida.append(leitura)
		pos = _buffer.find("\n")
	# Sem quebra de linha por muito tempo: é lixo, descarta.
	if _buffer.length() > MAX_BUFFER:
		_buffer = ""
	return saida


func limpar() -> void:
	_buffer = ""


## Interpreta UMA linha. Retorna {} se a linha não for uma leitura válida.
static func interpretar_linha(linha: String) -> Dictionary:
	var s := _so_imprimiveis(linha).strip_edges()
	if s.is_empty():
		return {}
	# Número solto (ex.: "7" ou "7.5")
	if s.is_valid_float() or s.is_valid_int():
		return _montar(s.to_float(), null, null)
	# JSON (pode ter lixo antes ou depois)
	var ini := s.find("{")
	var fim := s.rfind("}")
	if ini < 0 or fim <= ini:
		return {}
	var dados = _parse_json(s.substr(ini, fim - ini + 1))
	if dados == null:
		# Tenta o último objeto completo da linha (lixo com "{" no meio)
		var ini2 := s.rfind("{", fim)
		if ini2 > ini:
			dados = _parse_json(s.substr(ini2, fim - ini2 + 1))
	if typeof(dados) != TYPE_DICTIONARY or not dados.has("indice_uv"):
		return {}
	return _montar(dados.get("indice_uv"), dados.get("uv_mw_cm2"), dados.get("bateria"))


static func _parse_json(texto: String):
	var json := JSON.new()
	if json.parse(texto) != OK:
		return null
	return json.data


static func _numero(v) -> float:
	match typeof(v):
		TYPE_INT, TYPE_FLOAT:
			return float(v)
		TYPE_STRING:
			if (v as String).strip_edges().is_valid_float():
				return (v as String).strip_edges().to_float()
	return NAN


static func _montar(indice_bruto, mw_bruto, bateria_bruta) -> Dictionary:
	var indice := _numero(indice_bruto)
	if is_nan(indice) or is_inf(indice) or indice < 0.0 or indice > INDICE_MAX:
		return {}
	var mw := _numero(mw_bruto)
	if is_nan(mw) or is_inf(mw) or mw < 0.0:
		mw = -1.0
	var bat := _numero(bateria_bruta)
	var bateria := -1
	if not is_nan(bat) and not is_inf(bat) and bat >= 0.0 and bat <= 100.0:
		bateria = int(round(bat))
	return {"indice": indice, "mw": mw, "bateria": bateria}


static func _so_imprimiveis(s: String) -> String:
	var r := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 32 and c != 127 and c != 0xFFFD:
			r += String.chr(c)
	return r
