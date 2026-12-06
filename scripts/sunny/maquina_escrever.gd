extends RefCounted
## Tempos da "máquina de escrever" (~40 caracteres/s, pausa de 0.15 s em . , ! ?).
## O mesmo cálculo alimenta o texto e o avatar (beat no início de cada palavra).

const CPS := 40.0
const PAUSA := 0.15
const PONTUACAO := ".,!?"


## Retorna {"duracao": float, "inicios": Array[float] (início de cada palavra),
##          "tempos": PackedFloat32Array (instante em que cada caractere aparece)}
static func calcular(texto: String) -> Dictionary:
	var tempos := PackedFloat32Array()
	var inicios: Array[float] = []
	var t := 0.0
	var anterior_espaco := true
	for i in texto.length():
		var c := texto[i]
		var espaco := c == " " or c == "\n"
		if not espaco and anterior_espaco:
			inicios.append(t)
		anterior_espaco = espaco
		t += 1.0 / CPS
		tempos.append(t)
		if c in PONTUACAO and (i + 1 >= texto.length() or texto[i + 1] == " " or texto[i + 1] == "\n"):
			t += PAUSA
	return {"duracao": t, "inicios": inicios, "tempos": tempos}


## Quantos caracteres devem estar visíveis no instante t.
static func visiveis(tempos: PackedFloat32Array, t: float) -> int:
	var n := 0
	while n < tempos.size() and tempos[n] <= t:
		n += 1
	return n
