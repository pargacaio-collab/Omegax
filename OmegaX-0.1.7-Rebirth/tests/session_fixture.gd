extends RefCounted
## Adapta snapshots do domínio offline ao protocolo JSON do serviço.

static func states(packet: PackedInt32Array) -> Array:
	var result: Array = []
	for first in range(0, packet.size(), RoomRegistry.STRIDE):
		result.append({"id": packet[first], "position": [packet[first + 1] / 100.0, packet[first + 2] / 100.0, packet[first + 3] / 100.0],
			"yaw": packet[first + 4] / 1000.0, "motion": packet[first + 5], "health": packet[first + 6],
			"alive": packet[first + 7] == 1, "generation": packet[first + 8], "respawn_remaining": packet[first + 9] / 1000.0})
	return result

static func weapon(ammo: int, reloading: bool, remaining: float, generation: int = 0, sequence: int = -1) -> Dictionary:
	return {"ammo": ammo, "reloading": reloading, "remaining": remaining, "generation": generation,
		"sequence": sequence, "weapon_id": "rifle", "equip_revision": 0}
