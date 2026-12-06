extends Node
## Cérebro da Sunny: respostas pré-salvas (data/knowledge_base.json), offline, sem LLM.
## Pontuação por entrada:
##   frase de exemplo parecida (Dice por bigramas >= 0.8): +3
##   palavra-chave exata: +2 x peso
##   palavra-chave aproximada (Levenshtein <= 1, palavras de 5+ letras): +1 x peso
## Vence a maior; empate vai para a mais específica; abaixo do limiar: fallback.

const CAMINHO_KB := "res://data/knowledge_base.json"
const CAMINHO_HISTORICO := "user://chat_history.json"
const MAX_HISTORICO := 50

const ACENTOS := {"á": "a", "à": "a", "â": "a", "ã": "a", "ä": "a", "é": "e", "è": "e", "ê": "e", "ë": "e",
	"í": "i", "ì": "i", "î": "i", "ï": "i", "ó": "o", "ò": "o", "ô": "o", "õ": "o", "ö": "o",
	"ú": "u", "ù": "u", "û": "u", "ü": "u", "ç": "s", "ñ": "n"}
## Junções e abreviações (aplicadas sobre palavras já normalizadas)
const JUNCOES := [["uv watch", "uvwatch"], ["uv wach", "uvwatch"], ["o que", "oque"], ["por que", "porque"],
	["sun time", "suntime"], ["smart watch", "smartwatch"]]
const ABREVIACOES := {"oq": "oque", "pq": "porque", "vc": "voce", "vcs": "voces", "q": "que", "tb": "tambem",
	"tbm": "tambem", "td": "tudo", "blz": "beleza", "msm": "mesmo", "hj": "hoje", "eh": "e", "ta": "esta", "to": "estou"}

var limiar: float = 2.0
var entradas: Array = []
var fallback: Dictionary = {}
var reacoes_nivel: Array = []
var historico: Array = []   # [{de: "voce"|"sunny", texto, t}]
var nao_sei_seguidos := 0

var _por_id := {}
var _ultima_resposta := {}  # id -> índice da última variação usada
var _ultimo_texto := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	carregar()
	carregar_historico()


func carregar(caminho: String = CAMINHO_KB) -> bool:
	_rng.randomize()
	var texto := FileAccess.get_file_as_string(caminho)
	var json := JSON.new()
	if texto.is_empty() or json.parse(texto) != OK or typeof(json.data) != TYPE_DICTIONARY:
		push_error("Sunny: não consegui ler " + caminho)
		return false
	var kb: Dictionary = json.data
	limiar = float(kb.get("limiar", 2))
	fallback = kb.get("fallback", {})
	reacoes_nivel = kb.get("reacoes_nivel", [])
	entradas.clear()
	_por_id.clear()
	for e in kb.get("entradas", []):
		var chaves: Array = []
		for k in e.get("palavras_chave", []):
			var termo: String
			var peso := 1.0
			if typeof(k) == TYPE_ARRAY:
				termo = str(k[0])
				peso = float(k[1])
			else:
				termo = str(k)
			chaves.append({"termo": normalizar(termo), "peso": peso})
		var exemplos: Array = []
		for f in e.get("frases_exemplo", []):
			exemplos.append(normalizar(f))
		var item: Dictionary = e.duplicate()
		item["_chaves"] = chaves
		item["_exemplos"] = exemplos
		entradas.append(item)
		_por_id[e["id"]] = item
	return true


# ------------------------------------------------------------ normalização

static func normalizar(texto: String) -> String:
	var t := texto.to_lower()
	var r := ""
	for i in t.length():
		var c := t[i]
		c = ACENTOS.get(c, c)
		var cod := c.unicode_at(0)
		if (cod >= 97 and cod <= 122) or (cod >= 48 and cod <= 57):
			r += c
		else:
			r += " "
	# colapsa repetições (kkkk -> k, oiii -> oi) e "ss" -> "s"
	var s := ""
	var i := 0
	while i < r.length():
		var c := r[i]
		var j := i
		while j < r.length() and r[j] == c:
			j += 1
		var n := j - i
		if c == " ":
			s += " "
		elif n >= 3 or (c == "s" and n == 2):
			s += c
		else:
			s += c.repeat(n)
		i = j
	var palavras: PackedStringArray = []
	for p in s.split(" ", false):
		palavras.append(ABREVIACOES.get(p, p))
	var frase := " ".join(palavras)
	for j2 in JUNCOES:
		frase = (" " + frase + " ").replace(" " + j2[0] + " ", " " + j2[1] + " ").strip_edges()
	return frase


static func bigramas(s: String) -> Dictionary:
	var b := {}
	var t := s.replace(" ", "")
	for i in t.length() - 1:
		var g := t.substr(i, 2)
		b[g] = b.get(g, 0) + 1
	return b


## Coeficiente de Dice por bigramas de caracteres (0..1).
static func dice(a: String, b: String) -> float:
	var ba := bigramas(a)
	var bb := bigramas(b)
	var na := 0
	var nb := 0
	for v in ba.values():
		na += v
	for v in bb.values():
		nb += v
	if na + nb == 0:
		return 1.0 if a == b else 0.0
	var inter := 0
	for g in ba:
		if bb.has(g):
			inter += mini(ba[g], bb[g])
	return 2.0 * inter / float(na + nb)


static func levenshtein(a: String, b: String) -> int:
	if a == b:
		return 0
	if a.is_empty():
		return b.length()
	if b.is_empty():
		return a.length()
	var ant := []
	for j in b.length() + 1:
		ant.append(j)
	for i in range(1, a.length() + 1):
		var atual := [i]
		for j in range(1, b.length() + 1):
			var custo := 0 if a[i - 1] == b[j - 1] else 1
			atual.append(mini(mini(atual[j - 1] + 1, ant[j] + 1), ant[j - 1] + custo))
		ant = atual
	return ant[b.length()]


# ------------------------------------------------------------ pontuação

## Pontua uma entrada para o texto normalizado. Retorna {pontos, acertos}.
func pontuar(entrada: Dictionary, norm: String) -> Dictionary:
	var pontos := 0.0
	var acertos := 0
	var palavras := norm.split(" ", false)
	var com_espacos := " " + norm + " "
	for ex in entrada["_exemplos"]:
		if dice(norm, ex) >= 0.8:
			pontos += 3.0
			acertos += 1
			break
	for k in entrada["_chaves"]:
		var termo: String = k["termo"]
		if termo.is_empty():
			continue
		if com_espacos.contains(" " + termo + " "):
			pontos += 2.0 * k["peso"]
			acertos += 1
		elif not " " in termo and termo.length() >= 5:
			for p in palavras:
				if p.length() >= 4 and absi(p.length() - termo.length()) <= 1 and levenshtein(p, termo) <= 1:
					pontos += 1.0 * k["peso"]
					acertos += 1
					break
	return {"pontos": pontos, "acertos": acertos}


## Escolhe a entrada vencedora (ou {} se ficar abaixo do limiar).
func classificar(texto: String) -> Dictionary:
	var norm := normalizar(texto)
	if norm.is_empty():
		return {}
	var melhor: Dictionary = {}
	var melhor_p := -1.0
	var melhor_a := 0
	for e in entradas:
		var r := pontuar(e, norm)
		var p: float = r["pontos"]
		if p <= 0.0:
			continue
		var melhor_que := p > melhor_p
		if p == melhor_p:
			# empate: mais termos casados; depois a entrada mais específica (menos palavras-chave)
			if r["acertos"] > melhor_a:
				melhor_que = true
			elif r["acertos"] == melhor_a and e["_chaves"].size() < melhor["_chaves"].size():
				melhor_que = true
		if melhor_que:
			melhor = e
			melhor_p = p
			melhor_a = r["acertos"]
	if melhor_p < limiar:
		return {}
	return melhor


## Resposta completa para o chat.
## {id, texto, pose, sugestoes: [{id, pergunta}], fallback: bool, nao_sei_seguidos: int}
func responder(texto: String) -> Dictionary:
	var e := classificar(texto)
	var r := {}
	if e.is_empty():
		nao_sei_seguidos += 1
		r = {"id": "fallback", "texto": _variacao("fallback", fallback.get("respostas", ["Hmm, essa eu ainda não sei!"])),
			"pose": fallback.get("pose", "sunny_pensando"), "fallback": true,
			"sugestoes": _sugestoes(_sortear(fallback.get("sugestoes", []), 3))}
	else:
		nao_sei_seguidos = 0
		r = {"id": e["id"], "texto": _preencher(_variacao(e["id"], e["respostas"])), "pose": e.get("pose", "sunny_falando"),
			"fallback": false, "sugestoes": _sugestoes(e.get("sugestoes", []))}
	r["nao_sei_seguidos"] = nao_sei_seguidos
	_ultimo_texto = r["texto"]
	return r


func _variacao(id: String, lista: Array) -> String:
	if lista.is_empty():
		return ""
	var i := _rng.randi_range(0, lista.size() - 1)
	if lista.size() > 1:
		var tentativas := 0
		while (i == _ultima_resposta.get(id, -1) or _preencher(lista[i]) == _ultimo_texto) and tentativas < 20:
			i = _rng.randi_range(0, lista.size() - 1)
			tentativas += 1
	_ultima_resposta[id] = i
	return lista[i]


func _sortear(lista: Array, n: int) -> Array:
	var copia := lista.duplicate()
	var saida := []
	while not copia.is_empty() and saida.size() < n:
		saida.append(copia.pop_at(_rng.randi_range(0, copia.size() - 1)))
	return saida


func _sugestoes(ids: Array) -> Array:
	var r := []
	for id in ids:
		if _por_id.has(id):
			r.append({"id": id, "pergunta": _por_id[id]["pergunta"]})
	return r


func sugestoes_iniciais() -> Array:
	return _sugestoes(["o_que_e_uvwatch", "radiacao_uv", "dicas_gerais"])


func pergunta_de(id: String) -> String:
	return _por_id[id]["pergunta"] if _por_id.has(id) else id


static func saudacao_do_horario(hora: int) -> String:
	if hora >= 5 and hora < 12:
		return "Bom dia"
	if hora >= 12 and hora < 18:
		return "Boa tarde"
	return "Boa noite"


func _preencher(t: String) -> String:
	if "{saudacao}" in t:
		t = t.replace("{saudacao}", saudacao_do_horario(Time.get_time_dict_from_system()["hour"]))
	if "{nivel_atual}" in t:
		t = t.replace("{nivel_atual}", _texto_nivel_atual())
	if "{exposicao}" in t:
		t = t.replace("{exposicao}", _texto_exposicao())
	return t


func _no(nome: String) -> Node:
	var arvore := Engine.get_main_loop() as SceneTree
	return arvore.root.get_node_or_null(nome) if arvore else null


func _texto_nivel_atual() -> String:
	var fonte := _no("FonteDeDados")
	var uv := _no("UvLevels")
	if fonte == null or uv == null or fonte.ultimo_indice < 0.0:
		return "Ainda não recebi nenhuma leitura. Conecte o relógio ou use a demonstração!"
	var n: Dictionary = uv.nivel(fonte.ultimo_indice)
	var extra := " (modo demonstração)" if fonte.estado == "demonstracao" else ""
	return "Agora o índice UV está em %d, nível %s%s. %s" % [uv.indice_arredondado(fonte.ultimo_indice), n["nome"], extra, n["acao"]]


func _texto_exposicao() -> String:
	var reg := _no("Registro")
	if reg == null:
		return ""
	var s := int(reg.exposicao["total"])
	var txt := "%d min" % (s / 60) if s >= 60 else "%d s" % s
	return "Hoje: " + txt + "."


## Reação da Sunny ao nível UV (índice do nível 0..4).
func reacao_nivel(idx: int) -> Dictionary:
	if idx < 0 or idx >= reacoes_nivel.size():
		return {"pose": "sunny_falando", "texto": "Aguardando leituras do relógio..."}
	return reacoes_nivel[idx]


# ------------------------------------------------------------ histórico do chat

func adicionar_historico(de: String, texto: String) -> void:
	historico.append({"de": de, "texto": texto, "t": int(Time.get_unix_time_from_system())})
	while historico.size() > MAX_HISTORICO:
		historico.pop_front()
	var f := FileAccess.open(CAMINHO_HISTORICO, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(historico))


func carregar_historico() -> void:
	if not FileAccess.file_exists(CAMINHO_HISTORICO):
		return
	var t := FileAccess.get_file_as_string(CAMINHO_HISTORICO)
	var json := JSON.new()
	if not t.is_empty() and json.parse(t) == OK and typeof(json.data) == TYPE_ARRAY:
		historico = json.data.slice(-MAX_HISTORICO)


func limpar_historico() -> void:
	historico.clear()
	nao_sei_seguidos = 0
	var f := FileAccess.open(CAMINHO_HISTORICO, FileAccess.WRITE)
	if f:
		f.store_string("[]")
