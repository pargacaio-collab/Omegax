extends SceneTree
## godot --headless -s res://tests/test_brain.gd

var falhas := 0
var total := 0


func checar(cond: bool, nome: String) -> void:
	total += 1
	if not cond:
		falhas += 1
		printerr("FALHOU: ", nome)


func _init() -> void:
	var B = load("res://scripts/autoload/sunny_brain.gd").new()
	checar(B.carregar(), "carrega a base")
	checar(B.entradas.size() >= 30, "base tem entradas")

	# Normalização
	checar(B.normalizar("Olá!!! Tudo BEM?") == "ola tudo bem", "acentos e pontuação")
	checar(B.normalizar("kkkkkk") == "k", "colapsa kkkk")
	checar(B.normalizar("oq é uv watch") == "oque e uvwatch", "oq e uv watch")
	checar(B.normalizar("Por que") == "porque", "por que")
	checar(B.normalizar("radiassão") == B.normalizar("radiação"), "radiassao ~ radiacao")
	checar(is_equal_approx(B.dice("abc", "abc"), 1.0), "dice igual")
	checar(B.levenshtein("protetor", "protetr") == 1, "levenshtein")

	# Frases que DEVEM ser reconhecidas: [frase, id esperado]
	var casos := [
		["oi", "saudacao"], ["Olá, Sunny!", "saudacao"], ["bom dia", "saudacao"], ["boa noite!!", "saudacao"],
		["eae tudo bem?", "saudacao"],
		["quem é você?", "quem_e_voce"], ["qual o seu nome", "quem_e_voce"],
		["o que é o UVWATCH?", "o_que_e_uvwatch"], ["oq é uvwatch", "o_que_e_uvwatch"], ["o que e uv watch", "o_que_e_uvwatch"],
		["me fala do relogio", "o_que_e_uvwatch"], ["uvwach", "o_que_e_uvwatch"],
		["o que é radiação uv?", "radiacao_uv"], ["oq é radiassao", "radiacao_uv"], ["radiacao ultravioleta", "radiacao_uv"],
		["por que monitorar o uv?", "por_que_monitorar"], ["dia nublado tem uv?", "por_que_monitorar"],
		["como funciona?", "como_funciona"], ["quais são as etapas", "como_funciona"],
		["quais os componentes", "componentes"], ["o que é o esp32", "componentes"], ["tem display oled?", "componentes"],
		["o relógio vibra?", "vibracao"],
		["quando o app me avisa?", "aplicativo_alerta"], ["manda notificação?", "aplicativo_alerta"],
		["como conecto o relógio no celular?", "conexao_usb"], ["precisa de cabo usb?", "conexao_usb"],
		["o que significa o índice uv", "indice_uv"], ["me mostra a tabela", "indice_uv"],
		["o que é nível muito alto?", "nivel_muito_alto"], ["nivel extremo", "nivel_extremo"], ["nível moderado", "nivel_moderado"],
		["como está o uv agora?", "nivel_atual"],
		["preciso de protetor solar?", "dica_protetor"], ["protetr solar", "dica_protetor"],
		["de quanto em quanto tempo reaplico?", "dica_reaplicar"],
		["óculos de sol ajuda?", "dica_oculos"], ["preciso beber água?", "dica_hidratar"],
		["que horas posso pegar sol?", "dica_horario"], ["chapéu ajuda?", "dica_chapeu"],
		["me dá uma dica", "dicas_gerais"], ["como me proteger do sol", "dicas_gerais"],
		["obrigado!", "agradecimento"], ["valeu sunny", "agradecimento"], ["brigadaaa", "agradecimento"],
		["tchau", "despedida"], ["até mais", "despedida"],
		["o que você sabe responder?", "o_que_sabe"],
		["qual o objetivo do projeto?", "objetivo"], ["quais foram os resultados", "resultados"],
		["o app mede a radiação?", "app_mede"], ["onde vejo o histórico?", "registro"],
		["o que é o sun time", "o_que_e_sun_time"], ["funciona com o app fechado?", "limitacoes"],
		["o sol faz mal pra pele?", "danos"],
	]
	for c in casos:
		var e: Dictionary = B.classificar(c[0])
		var id: String = e.get("id", "fallback")
		checar(id == c[1], "'%s' -> %s (veio %s)" % [c[0], c[1], id])

	# Fora do assunto: DEVEM cair no fallback
	var fora := ["qual a capital da frança?", "me conta uma piada", "quanto é 2 + 2?", "quem ganhou a copa do mundo?",
		"receita de bolo de chocolate", "como programar em python", "qual o melhor celular?", "previsão do tempo para amanhã",
		"você gosta de futebol?", "qual é o sentido da vida", "toca uma música", "asdfghjkl"]
	for f in fora:
		var r: Dictionary = B.responder(f)
		checar(r["fallback"], "fora do assunto '%s' cai no fallback (veio %s)" % [f, r["id"]])
		checar(r["sugestoes"].size() == 3, "fallback com 3 sugestões")
	checar(B.nao_sei_seguidos >= 2, "conta 'não sei' seguidos")

	# Nunca repetir a mesma frase duas vezes seguidas
	var anterior := ""
	var repetiu := false
	for i in 30:
		var r: Dictionary = B.responder("blablabla xyz")
		if r["texto"] == anterior:
			repetiu = true
		anterior = r["texto"]
	checar(not repetiu, "fallback não repete a mesma frase seguida")
	anterior = ""
	repetiu = false
	for i in 20:
		var r: Dictionary = B.responder("obrigado")
		if r["texto"] == anterior:
			repetiu = true
		anterior = r["texto"]
	checar(not repetiu, "resposta não repete seguida")

	# Saudação pelo relógio
	checar(B.saudacao_do_horario(8) == "Bom dia" and B.saudacao_do_horario(14) == "Boa tarde" and B.saudacao_do_horario(21) == "Boa noite", "saudação por horário")
	var r2: Dictionary = B.responder("oi")
	checar(not "{saudacao}" in r2["texto"], "placeholder preenchido")
	checar(B.responder("obrigado")["nao_sei_seguidos"] == 0, "zera 'não sei' ao acertar")
	B.free()
	print("test_brain: %d/%d ok" % [total - falhas, total])
	quit(1 if falhas > 0 else 0)
