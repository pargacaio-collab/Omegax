extends Node
## Dispara o "Alerta de Radiação" quando o índice atinge o limiar (padrão 6)
## e quando sobe de nível depois disso, com intervalo mínimo de 5 min por nível.
## Em primeiro plano: banner na cor do nível + vibração imitando o relógio.

signal alerta_disparado(indice: float, nivel_idx: int, titulo: String, corpo: String)

const TITULO := "Alerta de Radiação"
const INTERVALO_MESMO_NIVEL := 300.0
## Vibração por nível: [pulsos, duração ms]
const VIBRACAO := {0: [1, 200], 1: [1, 250], 2: [1, 500], 3: [2, 650], 4: [3, 850]}

var _ultimo_nivel_alertado := -1
var _ultimo_por_nivel := {}


func _ready() -> void:
	var fonte := get_node_or_null("/root/FonteDeDados")
	if fonte:
		fonte.nova_leitura.connect(func(indice, _mw, _b): avaliar(indice, Time.get_unix_time_from_system()))


## Avalia uma leitura no instante "agora" (s). Retorna true se disparou.
func avaliar(indice: float, agora: float, limiar: int = -1) -> bool:
	if limiar < 0:
		limiar = Configuracoes.limiar
	var n := UvLevels.nivel_idx(indice)
	if n < 0:
		return false
	if UvLevels.indice_arredondado(indice) < limiar:
		_ultimo_nivel_alertado = -1
		return false
	var disparar := false
	if n > _ultimo_nivel_alertado:
		var ultimo: float = _ultimo_por_nivel.get(n, -INF)
		disparar = agora - ultimo >= INTERVALO_MESMO_NIVEL
	_ultimo_nivel_alertado = n
	if disparar:
		_ultimo_por_nivel[n] = agora
		_disparar(indice, n, true)
	return disparar


static func corpo_alerta(indice: float, n: int) -> String:
	return "Nível de radiação %s! Índice UV: %d. Tome as devidas precauções." % [
		UvLevels.NIVEIS[n]["nome"].to_lower(), UvLevels.indice_arredondado(indice)]


func _disparar(indice: float, n: int, registrar: bool) -> void:
	var corpo := corpo_alerta(indice, n)
	if registrar:
		var reg := get_node_or_null("/root/Registro")
		if reg:
			reg.registrar_alerta(indice)
	vibrar(n)
	NotificationService.enviar(TITULO, corpo)
	alerta_disparado.emit(indice, n, TITULO, corpo)


## Alerta de teste (configurações): não entra no registro.
func testar() -> void:
	var indice: float = FonteDeDados.ultimo_indice if FonteDeDados.ultimo_indice >= 0.0 else 7.0
	var n := UvLevels.nivel_idx(indice)
	_disparar(indice, n, false)


func vibrar(n: int) -> void:
	var p: Array = VIBRACAO.get(n, [1, 300])
	if not is_inside_tree():
		return
	for k in p[0]:
		if k == 0:
			Input.vibrate_handheld(p[1])
		else:
			get_tree().create_timer((p[1] + 300) * k / 1000.0).timeout.connect(func(): Input.vibrate_handheld(p[1]))
