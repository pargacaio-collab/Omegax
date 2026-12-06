extends Node
## Registro das leituras (user://registro_uv.json, 7 dias) e tempo de exposição do dia.
## - Salva uma leitura a cada mudança de índice (arredondado) ou a cada 30 s.
## - Exposição = soma dos intervalos entre leituras válidas (lacunas > 10 s são ignoradas)
##   com índice >= 1, total e por nível. Zera à meia-noite.

signal atualizado

const CAMINHO := "user://registro_uv.json"
const PASTA_EXPORT := "user://exports"
const DIAS_GUARDADOS := 7
const INTERVALO_REGISTRO := 30.0
const LACUNA_MAX := 10.0
const INTERVALO_SALVAR := 20.0

var leituras: Array = []     # {t, i, mw, n}
var alertas: Array = []      # {t, i, n}
var exposicao: Dictionary = {"data": "", "total": 0.0, "por_nivel": [0.0, 0.0, 0.0, 0.0, 0.0]}

var _ultima_t: float = -1.0
var _ultimo_indice: float = -1.0
var _ultimo_registrado_t: float = -1.0
var _ultimo_registrado_i: int = -1
var _sujo := false
var _t_salvar := 0.0


func _ready() -> void:
	carregar()
	var fonte := get_node_or_null("/root/FonteDeDados")
	if fonte:
		fonte.nova_leitura.connect(_on_nova_leitura)


func _process(delta: float) -> void:
	_t_salvar += delta
	if _sujo and _t_salvar >= INTERVALO_SALVAR:
		salvar()
	_verificar_dia()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_PREDELETE:
		if _sujo:
			salvar()


# ---------- tempo local ----------

static func agora() -> float:
	return Time.get_unix_time_from_system()


static func para_local(t: float) -> float:
	return t + Time.get_time_zone_from_system().get("bias", 0) * 60.0


static func data_local(t: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(para_local(t)))
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


static func hora_local(t: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(para_local(t)))
	return "%02d:%02d" % [d.hour, d.minute]


## Horas desde a meia-noite local (0.0 a 24.0)
static func hora_decimal(t: float) -> float:
	var d := Time.get_datetime_dict_from_unix_time(int(para_local(t)))
	return d.hour + d.minute / 60.0 + d.second / 3600.0


# ---------- leituras ----------

func _on_nova_leitura(indice: float, mw: float, _bateria: int) -> void:
	adicionar_leitura(indice, mw, agora())


## Público para os testes: registra uma leitura no instante t.
func adicionar_leitura(indice: float, mw: float, t: float) -> void:
	var idx_nivel := UvLevels.nivel_idx(indice)
	if idx_nivel < 0:
		return
	_verificar_dia(t)
	# Exposição
	if _ultima_t > 0.0:
		var dt := t - _ultima_t
		if dt > 0.0 and dt <= LACUNA_MAX and UvLevels.indice_arredondado(_ultimo_indice) >= 1:
			exposicao["total"] += dt
			exposicao["por_nivel"][UvLevels.nivel_idx(_ultimo_indice)] += dt
	_ultima_t = t
	_ultimo_indice = indice
	# Registro
	var i_red := UvLevels.indice_arredondado(indice)
	if i_red != _ultimo_registrado_i or _ultimo_registrado_t < 0.0 or t - _ultimo_registrado_t >= INTERVALO_REGISTRO:
		var item := {"t": t, "i": snappedf(indice, 0.1), "n": UvLevels.NIVEIS[idx_nivel]["nome"]}
		if mw >= 0.0:
			item["mw"] = snappedf(mw, 0.01)
		leituras.append(item)
		_ultimo_registrado_i = i_red
		_ultimo_registrado_t = t
		_sujo = true
	atualizado.emit()


func registrar_alerta(indice: float) -> void:
	alertas.append({"t": agora(), "i": snappedf(indice, 0.1), "n": UvLevels.nome(indice)})
	salvar()
	atualizado.emit()


func leituras_de_hoje() -> Array:
	var hoje := data_local(agora())
	var r: Array = []
	for l in leituras:
		if data_local(l["t"]) == hoje:
			r.append(l)
	return r


func alertas_recentes() -> Array:
	var r := alertas.duplicate()
	r.reverse()
	return r


func _verificar_dia(t: float = -1.0) -> void:
	if t < 0.0:
		t = agora()
	var hoje := data_local(t)
	if exposicao["data"] != hoje:
		exposicao = {"data": hoje, "total": 0.0, "por_nivel": [0.0, 0.0, 0.0, 0.0, 0.0]}
		_ultima_t = -1.0
		_podar()
		_sujo = true
		atualizado.emit()


func _podar() -> void:
	var limite := agora() - DIAS_GUARDADOS * 86400.0
	leituras = leituras.filter(func(l): return l["t"] >= limite)
	alertas = alertas.filter(func(a): return a["t"] >= limite)


# ---------- arquivo ----------

func carregar() -> void:
	if not FileAccess.file_exists(CAMINHO):
		_verificar_dia()
		return
	var f := FileAccess.open(CAMINHO, FileAccess.READ)
	if f == null:
		return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and typeof(json.data) == TYPE_DICTIONARY:
		var d: Dictionary = json.data
		leituras = d.get("leituras", [])
		alertas = d.get("alertas", [])
		var e = d.get("exposicao", {})
		if typeof(e) == TYPE_DICTIONARY and e.has("data") and e.has("por_nivel") and e["por_nivel"].size() == 5:
			exposicao = e
	_podar()
	_verificar_dia()


func salvar() -> void:
	_t_salvar = 0.0
	_sujo = false
	var f := FileAccess.open(CAMINHO, FileAccess.WRITE)
	if f == null:
		push_warning("Não foi possível salvar o registro")
		return
	f.store_string(JSON.stringify({"versao": 1, "leituras": leituras, "alertas": alertas, "exposicao": exposicao}))


func limpar() -> void:
	leituras.clear()
	alertas.clear()
	exposicao = {"data": data_local(agora()), "total": 0.0, "por_nivel": [0.0, 0.0, 0.0, 0.0, 0.0]}
	_ultima_t = -1.0
	_ultimo_registrado_i = -1
	_ultimo_registrado_t = -1.0
	salvar()
	atualizado.emit()


## Exporta as leituras dos últimos 7 dias em CSV. Retorna o caminho absoluto ("" se falhar).
func exportar_csv() -> String:
	DirAccess.make_dir_recursive_absolute(PASTA_EXPORT)
	var d := Time.get_datetime_dict_from_unix_time(int(para_local(agora())))
	var nome := "registro_uv_%04d%02d%02d_%02d%02d%02d.csv" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
	var caminho := PASTA_EXPORT.path_join(nome)
	var f := FileAccess.open(caminho, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_line("data;hora;indice_uv;nivel;uv_mw_cm2")
	for l in leituras:
		var mw := str(l["mw"]).replace(".", ",") if l.has("mw") else ""
		f.store_line("%s;%s;%s;%s;%s" % [data_local(l["t"]), hora_local(l["t"]), str(l["i"]).replace(".", ","), l["n"], mw])
	f.close()
	return ProjectSettings.globalize_path(caminho)
