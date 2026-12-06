extends SceneTree
## godot --headless -s res://tests/test_uv_levels.gd

var falhas := 0
var total := 0


func checar(cond: bool, nome: String) -> void:
	total += 1
	if not cond:
		falhas += 1
		printerr("FALHOU: ", nome)


func _init() -> void:
	var uv = load("res://scripts/autoload/uv_levels.gd").new()
	var casos := {
		0.0: "Baixo", 2.0: "Baixo", 2.4: "Baixo", 2.5: "Moderado", 3.0: "Moderado", 5.0: "Moderado",
		5.4: "Moderado", 5.5: "Alto", 6.0: "Alto", 7.0: "Alto", 7.49: "Alto", 8.0: "Muito alto",
		10.0: "Muito alto", 10.5: "Extremo", 11.0: "Extremo", 12.0: "Extremo", 15.0: "Extremo",
	}
	for v in casos:
		checar(uv.nome(v) == casos[v], "índice %s -> %s (veio %s)" % [v, casos[v], uv.nome(v)])
	checar(uv.nivel(6.0)["alerta"] == "Exposição alta", "alerta Alto")
	checar(uv.nivel(9.0)["acao"] == "Evite o sol.", "ação Muito alto")
	checar(uv.nivel(0.0)["cor"] == Color("#3E9B3E"), "cor Baixo")
	checar(uv.nivel(11.0)["cor"] == Color("#7B1FA2"), "cor Extremo")
	checar(uv.indice_arredondado(2.5) == 3, "arredonda 2.5 para 3")
	checar(uv.indice_arredondado(0.49) == 0, "arredonda 0.49 para 0")
	# Inválidos
	for v in [-1.0, -0.6, NAN, INF, -INF]:
		checar(uv.nivel_idx(v) == -1, "inválido %s" % v)
		checar(uv.nivel(v).is_empty(), "nível vazio %s" % v)
		checar(uv.nome(v) == "--", "nome inválido %s" % v)
	checar(uv.mensagem_visor(7.0) == "Use proteção!", "visor Alto")
	checar(uv.mensagem_visor(1.0) == "Sem risco.", "visor Baixo")
	checar(uv.mensagem_visor(-1.0) == "Sem dados", "visor sem dados")
	uv.free()
	print("test_uv_levels: %d/%d ok" % [total - falhas, total])
	quit(1 if falhas > 0 else 0)
