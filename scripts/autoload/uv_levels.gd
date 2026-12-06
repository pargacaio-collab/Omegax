extends Node
## Fonte única da classificação do índice UV (tabela "Resultados do UVWATCH").
## Sempre usa o índice arredondado para o inteiro mais próximo.

const NIVEIS: Array[Dictionary] = [
	{"id": "baixo", "nome": "Baixo", "faixa": "0 - 2", "min": 0, "max": 2,
		"alerta": "Seguro", "acao": "Sem risco.", "cor": Color("#3E9B3E")},
	{"id": "moderado", "nome": "Moderado", "faixa": "3 - 5", "min": 3, "max": 5,
		"alerta": "Atenção", "acao": "Use protetor.", "cor": Color("#FFD600")},
	{"id": "alto", "nome": "Alto", "faixa": "6 - 7", "min": 6, "max": 7,
		"alerta": "Exposição alta", "acao": "Reforce a proteção.", "cor": Color("#F77F00")},
	{"id": "muito_alto", "nome": "Muito alto", "faixa": "8 - 10", "min": 8, "max": 10,
		"alerta": "Risco elevado", "acao": "Evite o sol.", "cor": Color("#E53935")},
	{"id": "extremo", "nome": "Extremo", "faixa": "11 ou mais", "min": 11, "max": 999,
		"alerta": "Risco extremo", "acao": "Evite a exposição.", "cor": Color("#7B1FA2")},
]

const COR_INVALIDA := Color("#5A4A3A")


## Índice arredondado (meio para cima). Retorna -1 para valores inválidos.
func indice_arredondado(indice: float) -> int:
	if is_nan(indice) or is_inf(indice) or indice < 0.0:
		return -1
	return int(floor(indice + 0.5))


## Posição do nível na tabela (0..4) ou -1 se o índice for inválido.
func nivel_idx(indice: float) -> int:
	var i := indice_arredondado(indice)
	if i < 0:
		return -1
	for n in NIVEIS.size():
		if i >= NIVEIS[n]["min"] and i <= NIVEIS[n]["max"]:
			return n
	return NIVEIS.size() - 1


## Dicionário do nível ({} se inválido).
func nivel(indice: float) -> Dictionary:
	var n := nivel_idx(indice)
	return {} if n < 0 else NIVEIS[n]


func nome(indice: float) -> String:
	var d := nivel(indice)
	return d.get("nome", "--")


func cor(indice: float) -> Color:
	var d := nivel(indice)
	return d.get("cor", COR_INVALIDA)


func cor_por_idx(idx: int) -> Color:
	return COR_INVALIDA if idx < 0 or idx >= NIVEIS.size() else NIVEIS[idx]["cor"]


## Cor de texto legível sobre a cor do nível (preto no amarelo).
func cor_texto_sobre(idx: int) -> Color:
	return Color("#1A1A1A") if idx == 1 else Color.WHITE


## Mensagem curta do visor do relógio: no nível Alto "Use proteção!", nos demais a ação.
func mensagem_visor(indice: float) -> String:
	var n := nivel_idx(indice)
	if n < 0:
		return "Sem dados"
	if n == 2:
		return "Use proteção!"
	return NIVEIS[n]["acao"]
