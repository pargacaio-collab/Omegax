class_name StormRules012
extends RefCounted
## Relógio e dano da tempestade pertencem exclusivamente à autoridade da partida.
const Coast = preload("res://scripts/coastline_012.gd")
const COAST_MARGIN := 10.0
const RADII := [245.0,175.0,115.0,70.0,38.0,16.0,5.0,0.0]
const DAMAGE := [2,3,5,8,12,18,24,32]
const WARNINGS := [25.0,22.0,20.0,18.0,15.0,12.0,10.0,8.0]
const SHRINKS := [42.0,36.0,32.0,28.0,24.0,20.0,16.0,12.0]
const PAUSES := [12.0,10.0,9.0,8.0,7.0,6.0,4.0,0.0]
const DEFAULT_CONFIG := {"grace_seconds":65.0,"initial_radius":300.0,"radii":RADII,"damage":DAMAGE,"warnings":WARNINGS,"shrinks":SHRINKS,"pauses":PAUSES}
var config: Dictionary = DEFAULT_CONFIG.duplicate(true)
var state := "WAITING"
var phase := 0
var center := Vector2.ZERO
var current_radius := 300.0
var next_center := Vector2.ZERO
var next_radius := 300.0
var enabled := false
var started := false
var _height: Callable
var _safe: Callable
var _circle_seed := 0
var _until := 0.0
var _state_start := 0.0
var _from_center := Vector2.ZERO
var _from_radius := 300.0
var _damage_tick := 0.0
var _last_now := 0.0
var _revision := 0

func configure(seed_value: int,height_at: Callable=Callable(),safe_at: Callable=Callable(),mode: String="battle_royale",overrides: Dictionary={}) -> void:
	_circle_seed=seed_value & 0xffffffff
	_height=height_at
	_safe=safe_at
	enabled=mode=="battle_royale"
	config = DEFAULT_CONFIG.duplicate(true)
	config.merge(overrides,true)
	started=false
	state="WAITING" if enabled else "FINISHED"
	phase=0
	center=Vector2.ZERO
	current_radius=maxf(1,float(config.initial_radius))
	next_center=center
	next_radius=current_radius
	_damage_tick=0
	_revision=0

func start(now: float) -> void:
	if not enabled or not is_finite(now):return
	started=true
	_last_now=now
	_state_start=now
	_until=now+maxf(0,float(config.grace_seconds))

func stop(now: float=0.0) -> void:
	state="FINISHED"
	_until=now
	_damage_tick=0
	_revision+=1

func cleanup() -> void:
	stop(_last_now)
	_height=Callable()
	_safe=Callable()

func _duration(list: String,index: int) -> float:
	var values: Array=config.get(list,[])
	return maxf(.01,float(values[mini(index,values.size()-1)])) if not values.is_empty() else .01

func _valid(point: Vector2) -> bool:
	if absf(point.x)>250 or absf(point.y)>250:return false
	if _safe.is_valid() and not bool(_safe.call(point.x,point.y)):return false
	if not _height.is_valid():return true
	var height:=float(_height.call(point.x,point.y))
	if not is_finite(height) or height<0.0 or (not _safe.is_valid() and height<.4):return false
	for offset in [Vector2(4,0),Vector2(-4,0),Vector2(0,4),Vector2(0,-4)]:
		var at: Vector2=point+offset
		if _safe.is_valid() and not bool(_safe.call(at.x,at.y)):return false
		var adjacent := float(_height.call(at.x,at.y))
		if not is_finite(adjacent) or absf(adjacent-height)>3.6:return false
	return true

func _random_circle() -> float:
	# Shared uint32 generator makes server and local-authority zones identical.
	_circle_seed = (_circle_seed * 1664525 + 1013904223) & 0xffffffff
	return float(_circle_seed) / 4294967296.0

func _circle_valid(point: Vector2, radius: float) -> bool:
	if not _valid(point):return false
	# Validate the whole circumference, not merely its center. Extra clearance
	# covers the short arcs between samples on the irregular shoreline.
	var samples := maxi(32,ceili(TAU*radius/4.0))
	for index in samples:
		var at := point+Vector2.from_angle(TAU*float(index)/samples)*radius
		if not Coast.contains(at.x,at.y,COAST_MARGIN):return false
	# Endgame disks must also avoid inland water and steep terrain throughout.
	if radius<=38.0:
		for z in range(-ceili(radius),ceili(radius)+1,4):
			for x in range(-ceili(radius),ceili(radius)+1,4):
				var offset := Vector2(x,z)
				if offset.length()<=radius and not _valid(point+offset):return false
		for index in 32:
			if not _valid(point+Vector2.from_angle(TAU*float(index)/32.0)*radius):return false
	return true

func _pick_center(radius: float) -> Vector2:
	var allowance:=maxf(0,current_radius-radius)
	for index in 192:
		var angle := _random_circle()*TAU
		var distance := sqrt(_random_circle())*allowance*.90
		var candidate:=center+Vector2(cos(angle),sin(angle))*distance
		if _circle_valid(candidate,radius):return candidate
	if _circle_valid(center,radius):return center
	# Deterministic fallback still validates the disk and previous containment.
	for z in range(-240,241,4):
		for x in range(-240,241,4):
			var candidate:=Vector2(x,z)
			if candidate.distance_to(center)<=allowance+.001 and _circle_valid(candidate,radius):return candidate
	return Vector2.INF

func _warn(now: float) -> void:
	var values: Array=config.radii
	if phase>=values.size():
		state="FINAL_PHASE"
		_until=INF
		return
	next_radius=clampf(float(values[phase]),0,current_radius)
	next_center=_pick_center(next_radius)
	# An obstructed/custom terrain may not fit the scheduled disk. Keep nesting
	# and accessibility, reducing only its radius until a valid disk exists.
	while not next_center.is_finite() and next_radius>0:
		next_radius=maxf(0,next_radius-4.0)
		next_center=_pick_center(next_radius)
	if not next_center.is_finite():next_center=center
	phase+=1
	state="WARNING"
	_state_start=now
	_until=now+_duration("warnings",phase-1)
	_revision+=1

func step(delta: float,now: float,players: Dictionary={},flight_states: Dictionary={}) -> Array:
	if not enabled or not started or state=="FINISHED" or not is_finite(delta) or not is_finite(now) or delta<0:return []
	_last_now=now
	var events: Array=[]
	# Bounded transition loop also handles coarse server ticks without clock drift.
	for _transition in 32:
		if now<_until:break
		var boundary:=_until
		match state:
			"WAITING","PAUSED":_warn(boundary)
			"WARNING":
				_from_center=center
				_from_radius=current_radius
				state="SHRINKING"
				_state_start=boundary
				_until=boundary+_duration("shrinks",phase-1)
				_revision+=1
			"SHRINKING":
				center=next_center
				current_radius=next_radius
				state="FINAL_PHASE" if phase>=(config.radii as Array).size() else "PAUSED"
				_state_start=boundary
				_until=INF if state=="FINAL_PHASE" else boundary+_duration("pauses",phase-1)
				_revision+=1
			_:break
	if state=="SHRINKING":
		var blend:=clampf((now-_state_start)/maxf(.01,_until-_state_start),0,1)
		center=_from_center.lerp(next_center,blend)
		current_radius=lerpf(_from_radius,next_radius,blend)
	if state=="WAITING":return events
	_damage_tick+=minf(delta,.5)
	if _damage_tick>=1.0:
		var ticks:=floori(_damage_tick)
		_damage_tick-=ticks
		var amount:=damage_per_second()*ticks
		for id in players:
			var actor: Dictionary=players[id]
			if not bool(actor.get("alive",false)):continue
			var at: Variant=actor.get("position",Vector3.INF)
			if not at is Vector3 and (not at is Array or at.size()!=3):continue
			var position: Vector3=at if at is Vector3 else Vector3(float(at[0]),float(at[1]),float(at[2]))
			if not position.is_finite():continue
			var flight: Variant=flight_states.get(id,actor)
			var flight_state:=str(flight.get("flight_state","ground")) if flight is Dictionary else str(flight)
			if is_outside(position,0.0,flight_state):events.append({"kind":"storm_damage","target":int(id),"damage":amount,"reason":"storm","position":[position.x,position.y,position.z],"phase":phase})
	return events

func damage_per_second() -> int:
	var values: Array=config.damage
	return maxi(1,int(values[clampi(phase-1,0,values.size()-1)])) if not values.is_empty() else 1

static func has_formed_zone(storm: Dictionary,mode: String="battle_royale") -> bool:
	# The initial radius is only a clock placeholder until the first zone forms.
	# Missing visibility fields remain compatible with older authoritative packets.
	return mode=="battle_royale" and bool(storm.get("enabled",true)) and bool(storm.get("active",true)) and int(storm.get("phase",1))>0 and str(storm.get("state","WAITING")) in ["WARNING","SHRINKING","PAUSED","FINAL_PHASE"] and bool(storm.get("zone_formed",true)) and bool(storm.get("zone_visible",true))

static func is_storm_exposed(at: Vector3,storm: Dictionary,mode: String="battle_royale",flight_state: String="ground",margin: float=0.0) -> bool:
	if flight_state=="ship" or not at.is_finite() or not has_formed_zone(storm,mode) or not bool(storm.get("exposure_enabled",true)):return false
	var raw_center: Variant=storm.get("center",[0.0,0.0])
	var zone_center:=Vector2.ZERO
	if raw_center is Vector2:zone_center=raw_center
	elif raw_center is Array and raw_center.size()==2:zone_center=Vector2(float(raw_center[0]),float(raw_center[1]))
	else:return false
	var radius:=float(storm.get("current_radius",storm.get("radius",300.0)))
	if not zone_center.is_finite() or not is_finite(radius) or not is_finite(margin):return false
	return radius<=.01 or Vector2(at.x,at.z).distance_to(zone_center)>maxf(0,radius-margin)+.001

func is_outside(at: Vector3,margin: float=0.0,flight_state: String="ground") -> bool:
	return is_storm_exposed(at,snapshot(),"battle_royale",flight_state,margin)

func guidance(at: Vector3,now: float) -> Dictionary:
	if not enabled or state in ["WAITING","FINISHED"]:return {}
	var point:=Vector2(at.x,at.z)
	var destination:=next_center
	var radius:=next_radius
	var distance:=point.distance_to(destination)
	var outside:=is_outside(at)
	var urgent:=outside or ((state in ["WARNING","SHRINKING"]) and distance>radius-8 and now>=_until-maxf(20,(distance-radius)/3.0+12))
	if not urgent:return {}
	var target:=destination
	if distance>1.0 and radius>12.0:target=destination+(point-destination).normalized()*maxf(0,radius-12)
	# Uma borda matemática pode cair na água ou num penhasco. O centro foi
	# validado; avance pelo raio até encontrar chão que um ator possa alcançar.
	if not _valid(target):
		for blend in [.25,.5,.75,1.0]:
			var candidate := target.lerp(destination,float(blend))
			if _valid(candidate):target=candidate;break
	return {"urgent":true,"outside":outside,"target":Vector3(target.x,float(_height.call(target.x,target.y))+.05 if _height.is_valid() else .05,target.y)}

func snapshot(now: float=-1.0) -> Dictionary:
	var time:=_last_now if now<0 else now
	var formed:=enabled and started and phase>0 and state in ["WARNING","SHRINKING","PAUSED","FINAL_PHASE"]
	return {"enabled":enabled,"active":enabled and started and state!="FINISHED","zone_formed":formed,"exposure_enabled":formed,"zone_visible":formed,"reveal_progress":clampf((time-_state_start)/0.8,0.0,1.0) if phase==1 and state=="WARNING" else (0.0 if state in ["WAITING","FINISHED"] else 1.0),"state":state,"phase":phase,"center":[center.x,center.y],"current_radius":current_radius,"radius":current_radius,"next_center":[next_center.x,next_center.y],"next_radius":next_radius,"remaining":maxf(0,_until-time) if is_finite(_until) else 0.0,"deadline":_until if is_finite(_until) else 0.0,"damage_per_second":damage_per_second() if formed else 0,"server_time":time,"revision":_revision}
