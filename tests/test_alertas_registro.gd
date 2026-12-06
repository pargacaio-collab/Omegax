extends SceneTree
## Regras de alerta e cálculo do tempo de exposição.
## godot --headless -s res://tests/test_alertas_registro.gd

var falhas := 0
var total := 0


func checar(cond: bool, nome: String) -> void:
	total += 1
	if not cond:
		falhas += 1
		printerr("FALHOU: ", nome)


func _initialize() -> void:
	# ---- Alertas (limiar 6) ----
	var A = load("res://scripts/autoload/alertas.gd").new()
	root.add_child(A)
	var disparos := []
	A.alerta_disparado.connect(func(i, n, _t, corpo): disparos.append([i, n, corpo]))
	var t := 1000.0
	checar(not A.avaliar(3.0, t, 6), "abaixo do limiar não alerta")
	checar(A.avaliar(6.0, t + 2, 6), "atingiu o limiar: alerta")
	checar(not A.avaliar(7.0, t + 4, 6), "mesmo nível (Alto) não repete")
	checar(A.avaliar(8.0, t + 6, 6), "subiu para Muito alto: alerta")
	checar(not A.avaliar(6.0, t + 8, 6), "desceu de nível: não alerta")
	checar(not A.avaliar(9.0, t + 10, 6), "subiu de novo em menos de 5 min: não alerta")
	checar(not A.avaliar(2.0, t + 12, 6), "voltou abaixo do limiar")
	checar(not A.avaliar(6.0, t + 100, 6), "voltou ao Alto antes de 5 min: não alerta")
	checar(not A.avaliar(2.0, t + 200, 6), "abaixo de novo")
	checar(A.avaliar(6.0, t + 2 + 301, 6), "Alto depois de 5 min: alerta")
	checar(A.avaliar(11.0, t + 400, 6), "Extremo: alerta")
	checar(disparos.size() == 4, "4 disparos (veio %d)" % disparos.size())
	checar(disparos[0][2] == "Nível de radiação alto! Índice UV: 6. Tome as devidas precauções.", "texto do alerta: " + str(disparos[0][2]))
	checar(A.corpo_alerta(9.0, 3) == "Nível de radiação muito alto! Índice UV: 9. Tome as devidas precauções.", "texto Muito alto")
	checar(not A.avaliar(-1.0, t + 500, 6), "índice inválido não alerta")
	A.queue_free()

	# ---- Registro / exposição ----
	var R = load("res://scripts/autoload/registro.gd").new()
	var base: float = R.agora()
	R.exposicao = {"data": R.data_local(base), "total": 0.0, "por_nivel": [0.0, 0.0, 0.0, 0.0, 0.0]}
	for k in 11:   # 11 leituras a cada 2 s com índice 4 (Moderado) = 20 s
		R.adicionar_leitura(4.0, -1.0, base + k * 2.0)
	checar(is_equal_approx(R.exposicao["total"], 20.0), "20 s de exposição (veio %s)" % R.exposicao["total"])
	checar(is_equal_approx(R.exposicao["por_nivel"][1], 20.0), "20 s no Moderado")
	R.adicionar_leitura(4.0, -1.0, base + 20.0 + 30.0)   # lacuna de 30 s: ignorada
	checar(is_equal_approx(R.exposicao["total"], 20.0), "lacuna > 10 s ignorada")
	R.adicionar_leitura(0.2, -1.0, base + 52.0)          # conta o intervalo anterior (índice 4)
	R.adicionar_leitura(0.3, -1.0, base + 54.0)          # índice 0: não conta
	checar(is_equal_approx(R.exposicao["total"], 22.0), "índice 0 não conta (veio %s)" % R.exposicao["total"])
	R.adicionar_leitura(8.0, 8.5, base + 56.0)
	R.adicionar_leitura(8.0, 8.5, base + 58.0)
	checar(is_equal_approx(R.exposicao["por_nivel"][3], 2.0), "2 s no Muito alto")
	# registro: muda de índice ou a cada 30 s
	var n_antes: int = R.leituras.size()
	R.adicionar_leitura(8.0, 8.5, base + 60.0)
	checar(R.leituras.size() == n_antes, "mesmo índice dentro de 30 s não registra")
	R.adicionar_leitura(8.0, 8.5, base + 90.0)
	checar(R.leituras.size() == n_antes + 1, "registra a cada 30 s")
	checar(R.leituras[-1].get("mw") == 8.5, "guarda mW/cm² quando vem")
	R.adicionar_leitura(-5.0, -1.0, base + 92.0)
	checar(R.leituras.size() == n_antes + 1, "leitura inválida ignorada")
	R.free()

	print("test_alertas_registro: %d/%d ok" % [total - falhas, total])
	quit(1 if falhas > 0 else 0)
