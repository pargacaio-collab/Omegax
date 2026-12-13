class_name PoseCodec
extends RefCounted
## Omega X 0.1.7 Rebirth — codificação binária compacta das poses dos jogadores.
##
## Antes, cada snapshot levava um Dictionary de ~450 bytes por jogador. Com três
## ou mais jogadores o pacote passava de 1100 bytes e era enviado pelo canal
## confiável fragmentado: qualquer perda travava a fila inteira (head-of-line),
## gerando picos de lag e teletransportes. A pose agora ocupa 26 bytes por
## jogador e sempre cabe num único datagrama não confiável, mesmo com 32 jogadores.
##
## Layout (little endian):
##   u32 sequência · f64 relógio do servidor (s) · u8 quantidade
##   por jogador: u32 id · f32 x · f32 y · f32 z · u16 yaw · i16 pitch ·
##                u8 motion · u8 flags · u16 geração · u16 último input
const FLAG_ALIVE := 1
const FLAG_AIMING := 2
const FLAG_DOWNED := 4
const ENTRY_BYTES := 26
const HEADER_BYTES := 13
const MAX_ENTRIES := 32


static func encode(sequence: int, server_time: float, poses: Array) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = false
	buffer.put_u32(sequence & 0xFFFFFFFF)
	buffer.put_double(server_time)
	var count := mini(poses.size(), MAX_ENTRIES)
	buffer.put_u8(count)
	for index in count:
		var pose: Dictionary = poses[index]
		var at: Vector3 = pose.get("position", Vector3.ZERO)
		buffer.put_u32(int(pose.get("id", 0)) & 0xFFFFFFFF)
		buffer.put_float(at.x)
		buffer.put_float(at.y)
		buffer.put_float(at.z)
		buffer.put_u16(int(round(wrapf(float(pose.get("yaw", 0.0)), 0.0, TAU) / TAU * 65535.0)) & 0xFFFF)
		buffer.put_16(clampi(int(round(float(pose.get("pitch", 0.0)) * 20000.0)), -32767, 32767))
		buffer.put_u8(clampi(int(pose.get("motion", 0)), 0, 255))
		var flags := 0
		if bool(pose.get("alive", true)): flags |= FLAG_ALIVE
		if bool(pose.get("aiming", false)): flags |= FLAG_AIMING
		if bool(pose.get("downed", false)): flags |= FLAG_DOWNED
		buffer.put_u8(flags)
		buffer.put_u16(int(pose.get("generation", 0)) & 0xFFFF)
		buffer.put_u16(int(pose.get("input_seq", 0)) & 0xFFFF)
	return buffer.data_array


## Retorna {} se o pacote estiver malformado; nunca propaga NaN/INF.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER_BYTES:
		return {}
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = false
	buffer.data_array = bytes
	var sequence := buffer.get_u32()
	var server_time := buffer.get_double()
	var count := buffer.get_u8()
	if count > MAX_ENTRIES or bytes.size() != HEADER_BYTES + count * ENTRY_BYTES or not is_finite(server_time):
		return {}
	var poses: Dictionary = {}
	for _index in count:
		var id := buffer.get_u32()
		var at := Vector3(buffer.get_float(), buffer.get_float(), buffer.get_float())
		var yaw := wrapf(float(buffer.get_u16()) / 65535.0 * TAU, -PI, PI)
		var pitch := float(buffer.get_16()) / 20000.0
		var motion := buffer.get_u8()
		var flags := buffer.get_u8()
		var generation := buffer.get_u16()
		var input_seq := buffer.get_u16()
		if id == 0 or not at.is_finite() or poses.has(id):
			return {}
		poses[id] = {"position": at, "yaw": yaw, "pitch": pitch, "motion": clampi(motion, 0, 7),
				"alive": flags & FLAG_ALIVE != 0, "aiming": flags & FLAG_AIMING != 0,
				"downed": flags & FLAG_DOWNED != 0, "generation": generation, "input_seq": input_seq}
	return {"sequence": sequence, "server_time": server_time, "poses": poses}


## Comparação de sequências u32 com retorno circular.
static func is_newer(sequence: int, last: int) -> bool:
	if last < 0:
		return true
	var difference := (sequence - last) & 0xFFFFFFFF
	return difference != 0 and difference < 0x80000000


# --- Movimento do Battle Royale (participantes humanos e bots) ---
## Cabeçalho: u32 seq · f64 relógio · u32 hash da partida · f32 raio da
## tempestade · f32 tempo restante da fase · u8 quantidade.
## Participante (32 bytes): u32 id · f32 x,y,z · i16 vx,vy,vz (cm/s ÷ 2) ·
## u16 yaw · i16 pitch · u8 motion · u8 voo · u8 flags · u8 vida · u8 escudo · u8 reservado
const FLIGHT_STATES := ["ground", "ship", "fall", "glide", "eliminated"]
const BATTLE_HEADER_BYTES := 25
const BATTLE_ENTRY_BYTES := 32
const BFLAG_ALIVE := 1
const BFLAG_BOT := 2
const BFLAG_GROUND_FALL := 4


static func match_token(match_id: String) -> int:
	return hash(match_id) & 0xFFFFFFFF


static func encode_battle(sequence: int, server_time: float, match_id: String, storm: Dictionary, participants: Array) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = false
	buffer.put_u32(sequence & 0xFFFFFFFF)
	buffer.put_double(server_time)
	buffer.put_u32(match_token(match_id))
	buffer.put_float(float(storm.get("current_radius", 0.0)))
	buffer.put_float(float(storm.get("remaining", 0.0)))
	var count := mini(participants.size(), MAX_ENTRIES)
	buffer.put_u8(count)
	for index in count:
		var entry: Dictionary = participants[index]
		var at := _vec(entry.get("position", []))
		var velocity := _vec(entry.get("velocity", []))
		buffer.put_u32(int(entry.get("id", 0)) & 0xFFFFFFFF)
		buffer.put_float(at.x)
		buffer.put_float(at.y)
		buffer.put_float(at.z)
		for axis in [velocity.x, velocity.y, velocity.z]:
			buffer.put_16(clampi(int(round(axis * 50.0)), -32767, 32767))
		buffer.put_u16(int(round(wrapf(float(entry.get("yaw", 0.0)), 0.0, TAU) / TAU * 65535.0)) & 0xFFFF)
		buffer.put_16(clampi(int(round(float(entry.get("pitch", 0.0)) * 20000.0)), -32767, 32767))
		buffer.put_u8(clampi(int(entry.get("motion", 0)), 0, 255))
		buffer.put_u8(maxi(0, FLIGHT_STATES.find(str(entry.get("flight_state", "ground")))))
		var flags := 0
		if bool(entry.get("alive", false)): flags |= BFLAG_ALIVE
		if bool(entry.get("bot", false)): flags |= BFLAG_BOT
		if bool(entry.get("ground_fall", false)): flags |= BFLAG_GROUND_FALL
		buffer.put_u8(flags)
		buffer.put_u8(clampi(int(entry.get("health", 0)), 0, 255))
		buffer.put_u8(clampi(int(entry.get("shield", 0)), 0, 255))
		buffer.put_u8(0)
	return buffer.data_array


static func decode_battle(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < BATTLE_HEADER_BYTES:
		return {}
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = false
	buffer.data_array = bytes
	var sequence := buffer.get_u32()
	var server_time := buffer.get_double()
	var token := buffer.get_u32()
	var radius := buffer.get_float()
	var remaining := buffer.get_float()
	var count := buffer.get_u8()
	if count > MAX_ENTRIES or bytes.size() != BATTLE_HEADER_BYTES + count * BATTLE_ENTRY_BYTES or not is_finite(server_time) or not is_finite(radius) or not is_finite(remaining):
		return {}
	var entries: Dictionary = {}
	for _index in count:
		var id := buffer.get_u32()
		var at := Vector3(buffer.get_float(), buffer.get_float(), buffer.get_float())
		var velocity := Vector3(buffer.get_16(), buffer.get_16(), buffer.get_16()) / 50.0
		var yaw := wrapf(float(buffer.get_u16()) / 65535.0 * TAU, -PI, PI)
		var pitch := float(buffer.get_16()) / 20000.0
		var motion := buffer.get_u8()
		var flight := buffer.get_u8()
		var flags := buffer.get_u8()
		var health := buffer.get_u8()
		var shield := buffer.get_u8()
		buffer.get_u8()
		if not at.is_finite() or flight >= FLIGHT_STATES.size():
			return {}
		entries[id] = {"position": [at.x, at.y, at.z], "velocity": [velocity.x, velocity.y, velocity.z], "yaw": yaw, "pitch": pitch,
				"motion": motion, "flight_state": FLIGHT_STATES[flight], "alive": flags & BFLAG_ALIVE != 0,
				"ground_fall": flags & BFLAG_GROUND_FALL != 0, "health": health, "shield": shield}
	return {"sequence": sequence, "server_time": server_time, "token": token, "storm_radius": radius, "storm_remaining": remaining, "entries": entries}


static func _vec(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() >= 3:
		var result := Vector3(float(value[0]), float(value[1]), float(value[2]))
		return result if result.is_finite() else Vector3.ZERO
	return Vector3.ZERO


## Assinatura do estado lento do BR: ignora campos de movimento e relógios,
## que seguem no pacote binário.
static func battle_signature(data: Dictionary) -> int:
	var copy: Dictionary = data.duplicate(true)
	copy.erase("server_time")
	for participant in copy.get("participants", []):
		if participant is Dictionary:
			for key in ["position", "velocity", "yaw", "pitch", "motion", "health", "shield", "flight_state", "ground_fall"]:
				participant.erase(key)
	if copy.get("storm") is Dictionary:
		for key in ["current_radius", "radius", "remaining", "server_time", "reveal_progress"]:
			copy.storm.erase(key)
	if copy.get("route") is Dictionary:
		for key in ["position", "progress", "countdown", "distance"]:
			copy.route.erase(key)
	if copy.get("result") is Dictionary:
		copy.result.erase("survival_seconds")
	if copy.get("spectator_inventory") is Dictionary:
		copy.spectator_inventory.erase("server_time")
	return hash(var_to_str(copy))
