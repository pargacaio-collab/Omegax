class_name BattlePresentation012
extends Node3D
## Réplicas visuais: a IA e todos os resultados pertencem à autoridade da partida.
const Remote = preload("res://scenes/remote_player.tscn")
const Models = preload("res://scripts/flight_models_012.gd")
var actors: Dictionary = {}
var _known: Dictionary = {}
var local_actor_id := 2
var _terrain: Node3D
var _clock := 0.0

func configure(terrain: Node3D, local_id: int) -> void:
	_terrain = terrain
	local_actor_id = local_id

func apply_snapshot(data: Dictionary) -> void:
	var present := {}
	for state in data.get("participants",[]):
		if not state is Dictionary: continue
		var id := int(state.get("id",0))
		# Other human avatars are already owned by OnlineWorld.
		if id == local_actor_id or not bool(state.get("bot",false)): continue
		present[id] = true
		if not actors.has(id):
			var actor: RemotePlayer = Remote.instantiate()
			actor.name = "BattleBot%d"%id
			actor.peer_id = id
			add_child(actor)
			actor.set_terrain(_terrain)
			actors[id] = actor
		var actor: RemotePlayer = actors[id]
		var point := _vector(state.get("position",[]))
		var alive := bool(state.get("alive",true))
		var flight := str(state.get("flight_state","ground"))
		var motion_velocity := _vector(state.get("velocity",[]))
		var speed := motion_velocity.length()
		var motion := 3 if flight in ["fall","glide"] else (2 if speed>0.5 else 0)
		# State is applied before lifecycle/snapshot: passengers never display a
		# spawn tween at the identical transport origin.
		actor.set_flight_state(flight, not str(state.get("weapon_id", "")).is_empty())
		actor.set_flight_motion(motion_velocity)
		var heading := float(state.get("yaw",0))
		if flight in ["fall", "glide"] and Vector2(motion_velocity.x, motion_velocity.z).length_squared() > 0.05:
			heading = atan2(-motion_velocity.x, -motion_velocity.z)
		actor.set_snapshot(point,heading,motion,int(state.get("health",100)),alive,0)
		var previous: Dictionary = _known.get(id, {})
		# Equipment is a movement sample; appearance is not. Do not revisit
		# meshes, wraps and emote ownership for all25 unchanged actors at10Hz.
		if previous.is_empty() or str(previous.get("skin", "mr_shadow")) != str(state.get("skin", "mr_shadow")) \
				or str(previous.get("glider_color", "violet")) != str(state.get("glider_color", "violet")) \
				or str(previous.get("emote", "")) != str(state.get("emote", "")) \
				or int(previous.get("emote_revision", 0)) != int(state.get("emote_revision", 0)):
			actor.set_cosmetics({"skin":str(state.get("skin","mr_shadow")),"wrap":"classic","melee":"classic","glider_color":str(state.get("glider_color", "violet")),"active_emote":str(state.get("emote","")),"emote_revision":int(state.get("emote_revision",0))})
		var weapon := str(state.get("weapon_id",""))
		if not weapon.is_empty(): actor.set_equipment(weapon,float(state.get("pitch",0)),bool(state.get("aiming",false)))
		if bool(state.get("ground_fall",false)):
			# A short drop from a porch/roof uses the existing airborne motion,
			# not the full skydiving pose or a gravitational glider.
			actor.mannequin.set_air_pose("")
			if actor.mannequin.has_method("set_ground_motion"):
				actor.mannequin.call("set_ground_motion",false,motion_velocity.y,-1.0)
		elif flight == "ground" and actor.mannequin.has_method("set_ground_motion"):
			actor.mannequin.call("set_ground_motion",true,0.0,-1.0)
		_known[id] = state
	for id in actors.keys():
		if not present.has(id):
			actors[id].queue_free()
			actors.erase(id)
			_known.erase(id)

func play_event(event: Dictionary) -> void:
	var shooter := int(event.get("shooter",event.get("actor",0)))
	if actors.has(shooter) and str(event.get("kind",event.get("type",""))) in ["shot","bot_shot"]:
		if bool(event.get("melee", false)):
			actors[shooter].play_melee(.13, int(event.get("seq", 0)) % 3)
		else:
			actors[shooter].play_shot()

func _process(delta: float) -> void:
	_clock += delta
	if _clock < 0.2: return
	_clock = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	for id in actors:
		var actor: Node3D = actors[id]
		var distance := camera.global_position.distance_to(actor.global_position)
		var near := distance < minf(camera.far,350.0)
		var in_view := str(_known.get(id, {}).get("flight_state", "ground")) != "ship" and near and camera.is_position_in_frustum(actor.global_position+Vector3.UP)
		actor.set_presentation_visible(in_view)

static func _vector(raw: Variant) -> Vector3:
	if raw is Vector3:return raw
	if raw is Array and raw.size()>=3:return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
	return Vector3.ZERO
