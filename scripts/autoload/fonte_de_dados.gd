extends Node
## Toda a comunicação com o relógio fica aqui. As telas só escutam os sinais.
##  - Demonstração: leituras simuladas + valor manual (slider 0 a 12).
##  - USB: plugin Android "SunTimeUsb" (Build 2). Se não existir, fica desativado.
##  - HTTP: ponte do PC (tools/serial_bridge.py), opcional para desktop.

signal nova_leitura(indice: float, mw_cm2: float, bateria: int)
signal estado_mudou(estado: String)

const DEMO := "demonstracao"
const CONECTADO := "conectado"
const AGUARDANDO := "aguardando"
const DESCONECTADO := "desconectado"

const NOME_PLUGIN := "SunTimeUsb"
const TEMPO_SEM_DADOS := 5.0
const INTERVALO_RECONEXAO := 3.0
const IGNORAR_APOS_CONECTAR_MS := 2000
const INTERVALO_DEMO := 2.0
const INTERVALO_HTTP := 2.0

var estado: String = DEMO
var ultimo_indice: float = -1.0
var ultimo_mw: float = -1.0
var ultima_bateria: int = -1
var ultima_leitura_s: float = 0.0   # tempo (s) desde o início do app

## Demonstração
var demo_manual: bool = false
var demo_valor_manual: float = 7.0

const SerialParser := preload("res://scripts/dados/serial_parser.gd")

var _parser = SerialParser.new()
var _plugin: Object = null
var _usb_conectado := false
var _conectado_em_ms := 0
var _t := 0.0
var _t_demo := 0.0
var _t_reconexao := 0.0
var _t_http := 0.0
var _fase_demo := 0.0
var _bateria_demo := 92.0
var _http: HTTPRequest
var _http_ocupado := false
var _rng := RandomNumberGenerator.new()


func usb_disponivel() -> bool:
	return Engine.has_singleton(NOME_PLUGIN)


func fonte_atual() -> String:
	return Configuracoes.fonte


func _ready() -> void:
	_rng.randomize()
	_fase_demo = _rng.randf() * TAU
	if usb_disponivel():
		_plugin = Engine.get_singleton(NOME_PLUGIN)
		if _plugin.has_signal("linha_recebida"):
			_plugin.connect("linha_recebida", _on_linha_usb)
		if _plugin.has_signal("usb_desconectado"):
			_plugin.connect("usb_desconectado", _on_usb_desconectado)
	_http = HTTPRequest.new()
	_http.timeout = 1.5
	add_child(_http)
	_http.request_completed.connect(_on_http_resposta)
	Configuracoes.mudou.connect(_aplicar_config)
	_aplicar_config()


func _aplicar_config() -> void:
	_desconectar_usb()
	_parser.limpar()
	match Configuracoes.fonte:
		Configuracoes.FONTE_USB:
			if usb_disponivel():
				_mudar_estado(DESCONECTADO)
				_t_reconexao = INTERVALO_RECONEXAO  # tenta já
			else:
				_mudar_estado(DEMO)
		Configuracoes.FONTE_HTTP:
			_mudar_estado(DESCONECTADO)
			_t_http = INTERVALO_HTTP
		_:
			_mudar_estado(DEMO)
			_t_demo = INTERVALO_DEMO


## Valor do slider manual da Demonstração (0 a 12).
func definir_valor_manual(valor: float) -> void:
	demo_manual = true
	demo_valor_manual = clampf(valor, 0.0, 12.0)
	if estado == DEMO:
		_t_demo = INTERVALO_DEMO


func usar_simulacao_automatica() -> void:
	demo_manual = false
	_t_demo = INTERVALO_DEMO


func listar_dispositivos() -> Array:
	if _plugin and _plugin.has_method("listar_dispositivos"):
		return Array(_plugin.listar_dispositivos())
	return []


func _process(delta: float) -> void:
	_t += delta
	match estado:
		DEMO:
			_t_demo += delta
			if _t_demo >= INTERVALO_DEMO:
				_t_demo = 0.0
				_gerar_leitura_demo()
		_:
			if Configuracoes.fonte == Configuracoes.FONTE_USB:
				_process_usb(delta)
			elif Configuracoes.fonte == Configuracoes.FONTE_HTTP:
				_process_http(delta)


func _process_usb(delta: float) -> void:
	if _usb_conectado:
		if _plugin.has_method("esta_conectado") and not _plugin.esta_conectado():
			_on_usb_desconectado()
			return
		var desde := (_t - ultima_leitura_s) if ultima_leitura_s > 0.0 else 999.0
		var desde_conexao := (Time.get_ticks_msec() - _conectado_em_ms) / 1000.0
		if estado == CONECTADO and desde > TEMPO_SEM_DADOS:
			_mudar_estado(AGUARDANDO)
		elif estado == AGUARDANDO and desde_conexao < TEMPO_SEM_DADOS and desde > TEMPO_SEM_DADOS:
			pass
		return
	_t_reconexao += delta
	if _t_reconexao >= INTERVALO_RECONEXAO:
		_t_reconexao = 0.0
		_tentar_conectar_usb()


func _tentar_conectar_usb() -> void:
	if _plugin == null:
		return
	var ok = _plugin.conectar(Configuracoes.baud)
	if ok:
		_usb_conectado = true
		_conectado_em_ms = Time.get_ticks_msec()
		_parser.limpar()
		ultima_leitura_s = 0.0
		_mudar_estado(AGUARDANDO)
	else:
		_mudar_estado(DESCONECTADO)


func _desconectar_usb() -> void:
	if _usb_conectado and _plugin:
		_plugin.desconectar()
	_usb_conectado = false


func _on_usb_desconectado() -> void:
	_usb_conectado = false
	_t_reconexao = 0.0
	if Configuracoes.fonte == Configuracoes.FONTE_USB:
		_mudar_estado(DESCONECTADO)


func _on_linha_usb(texto: String) -> void:
	if not _usb_conectado:
		return
	# O ESP32 reinicia ao abrir a porta (DTR/RTS): ignora os primeiros 2 s.
	if Time.get_ticks_msec() - _conectado_em_ms < IGNORAR_APOS_CONECTAR_MS:
		return
	var pedaco := texto if texto.ends_with("\n") else texto + "\n"
	for leitura in _parser.alimentar(pedaco):
		_emitir(leitura)


func _process_http(delta: float) -> void:
	_t_http += delta
	if _t_http >= INTERVALO_HTTP and not _http_ocupado:
		_t_http = 0.0
		if _http.request(Configuracoes.http_url) == OK:
			_http_ocupado = true
		else:
			_mudar_estado(DESCONECTADO)
	if estado == CONECTADO and ultima_leitura_s > 0.0 and _t - ultima_leitura_s > TEMPO_SEM_DADOS:
		_mudar_estado(AGUARDANDO)


func _on_http_resposta(result: int, codigo: int, _h: PackedStringArray, corpo: PackedByteArray) -> void:
	_http_ocupado = false
	if Configuracoes.fonte != Configuracoes.FONTE_HTTP:
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_mudar_estado(DESCONECTADO)
		return
	if codigo != 200:
		if estado == DESCONECTADO:
			_mudar_estado(AGUARDANDO)
		return
	var leitura := SerialParser.interpretar_linha(corpo.get_string_from_utf8())
	if leitura.is_empty():
		if estado == DESCONECTADO:
			_mudar_estado(AGUARDANDO)
		return
	_emitir(leitura)


func _gerar_leitura_demo() -> void:
	var indice: float
	if demo_manual:
		indice = demo_valor_manual
	else:
		# Curva lenta de "dia" (ciclo de ~3 min) com pequeno ruído.
		_fase_demo += INTERVALO_DEMO / 180.0 * TAU
		indice = 6.0 + 6.5 * sin(_fase_demo) + _rng.randf_range(-0.4, 0.4)
		indice = clampf(indice, 0.0, 12.0)
	_bateria_demo = maxf(15.0, _bateria_demo - 0.02)
	_emitir({"indice": snappedf(indice, 0.1), "mw": -1.0, "bateria": int(_bateria_demo)})


func _emitir(leitura: Dictionary) -> void:
	ultimo_indice = leitura["indice"]
	ultimo_mw = leitura["mw"]
	ultima_bateria = leitura["bateria"]
	ultima_leitura_s = _t
	if estado != DEMO and estado != CONECTADO:
		_mudar_estado(CONECTADO)
	nova_leitura.emit(ultimo_indice, ultimo_mw, ultima_bateria)


func _mudar_estado(novo: String) -> void:
	if novo == estado:
		return
	estado = novo
	estado_mudou.emit(estado)


## Texto do selo de modo/conexão.
func texto_estado() -> String:
	match estado:
		DEMO:
			return "Demonstração"
		CONECTADO:
			return "Conectado (PC)" if Configuracoes.fonte == Configuracoes.FONTE_HTTP else "Conectado (USB)"
		AGUARDANDO:
			return "Aguardando dados"
		DESCONECTADO:
			return "Desconectado"
	return estado


func cor_estado() -> Color:
	match estado:
		DEMO:
			return Color("#8E7CC3")
		CONECTADO:
			return Color("#3E9B3E")
		AGUARDANDO:
			return Color("#FFD600")
	return Color("#E53935")
