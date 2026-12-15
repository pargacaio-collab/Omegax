class_name StormPresentation012
extends Node3D
## Presentation only. The authority supplies center/radius/timing and applies damage.
const StormRules = preload("res://network/storm_rules_012.gd")
const StormRain = preload("res://scripts/storm_rain_013.gd")
const WALL_SHADER:Shader=preload("res://shaders/storm_wall_012.gdshader")
const STORM_AUDIO:AudioStreamWAV=preload("res://audio/match_012/storm_energy.wav")
var _world:Node3D
var _player:Node3D
var _wall:MeshInstance3D
var _material:ShaderMaterial
var _audio:AudioStreamPlayer
var _state:Dictionary={}
var _audio_clock:=0.0
var _render_center:=Vector2.ZERO
var _render_radius:=0.0
var _from_center:=Vector2.ZERO
var _from_radius:=0.0
var _target_center:=Vector2.ZERO
var _target_radius:=0.0
var _blend_elapsed:=0.0
const SNAPSHOT_BLEND_SECONDS:=0.1
var _has_render_state:=false
var _reveal:=0.0

func configure(world:Node3D)->void:
	_world=world
	_player=world.get("player")
	if is_instance_valid(_wall):return
	var cylinder:=CylinderMesh.new()
	cylinder.top_radius=1.0
	cylinder.bottom_radius=1.0
	cylinder.height=500.0
	cylinder.radial_segments=96
	cylinder.rings=1
	cylinder.cap_top=false
	cylinder.cap_bottom=false
	_material=ShaderMaterial.new()
	_material.shader=WALL_SHADER
	_wall=MeshInstance3D.new()
	_wall.name="StormEnergyWall012"
	_wall.mesh=cylinder
	_wall.material_override=_material
	_wall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.position.y=230.0
	add_child(_wall)
	_audio=AudioStreamPlayer.new()
	_audio.bus=&"SFX"
	var loop:=STORM_AUDIO.duplicate() as AudioStreamWAV
	loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
	loop.loop_end=roundi(loop.get_length()*loop.mix_rate)
	_audio.stream=loop
	_audio.volume_db=-80
	add_child(_audio)
	hide()
	set_process(false)

func apply_snapshot(snapshot:Dictionary)->void:
	_state=snapshot.duplicate(true)
	var session:=get_node_or_null("/root/Session")
	var mode:=str(session.get("game_mode")) if is_instance_valid(session) else str(get_tree().get_meta("game_mode","explore"))
	var phase:=str(snapshot.get("state",snapshot.get("phase","FINISHED"))).to_upper()
	visible=StormRules.has_formed_zone(snapshot,mode) and bool(snapshot.get("exposure_enabled",true)) and StormRain.actor_flight_state(_player,snapshot)!="ship"
	set_process(visible)
	if not visible:
		if is_instance_valid(_audio):_audio.stop()
		_has_render_state=false
		_reveal=0.0
		return
	if not is_instance_valid(_wall):return
	var center:=_center(snapshot.get("center",[0,0]))
	var radius:=maxf(0.0,float(snapshot.get("current_radius",snapshot.get("radius",420))))
	# Authority/damage retain the snapshot geometry. Only the wall display
	# bridges network samples; never restart its transform at every packet.
	_from_center=_render_center
	_from_radius=_render_radius
	_target_center=center
	_target_radius=radius
	_blend_elapsed=0.0
	if not _has_render_state:
		_reveal=clampf(float(snapshot.get("reveal_progress",0.0)),0.0,1.0)
	if not _has_render_state or radius<=0.0:
		_render_center=center
		_render_radius=radius
		_from_center=center
		_from_radius=radius
		_has_render_state=true
	_apply_wall_transform()
	_material.set_shader_parameter("reveal",smoothstep(0.0,1.0,_reveal))
	# A closed final zone has no safe area; never invent a visible half-metre ring.
	_wall.visible=radius>0.0
	_material.set_shader_parameter("closing",1.0 if phase in ["SHRINKING","FINAL_PHASE"] else 0.0)
	if not _audio.playing:_audio.play()
	_audio_clock=0.2

func _apply_wall_transform()->void:
	_wall.position=Vector3(_render_center.x,230,_render_center.y)
	_wall.scale=Vector3(_render_radius,1,_render_radius)
	_material.set_shader_parameter("radius",_render_radius)

func _process(delta:float)->void:
	_reveal=minf(1.0,_reveal+delta/0.8)
	_material.set_shader_parameter("reveal",smoothstep(0.0,1.0,_reveal))
	_blend_elapsed=minf(_blend_elapsed+delta,SNAPSHOT_BLEND_SECONDS)
	var blend:=_blend_elapsed/SNAPSHOT_BLEND_SECONDS
	_render_center=_from_center.lerp(_target_center,blend)
	_render_radius=lerpf(_from_radius,_target_radius,blend)
	if is_instance_valid(_wall):_apply_wall_transform()
	_audio_clock+=delta
	if _audio_clock<0.2 or not is_instance_valid(_player):return
	_audio_clock=0
	var center:=_center(_state.get("center",[0,0]))
	var distance:=Vector2(_player.global_position.x,_player.global_position.z).distance_to(center)
	var radius:=float(_state.get("current_radius",_state.get("radius",420)))
	var proximity:=1.0-clampf(absf(distance-radius)/55.0,0,1)
	# 0.2.2: dentro da tempestade o som novo envolve o jogador (volume cheio);
	# perto da parede, do lado seguro, ele cresce aos poucos.
	if distance>radius:proximity=1.0
	_audio.volume_db=-80.0 if proximity<0.005 else linear_to_db(proximity)-(17.0 if distance>radius else 22.0)

static func _center(value:Variant)->Vector2:
	if value is Vector2:return value
	if value is Array and value.size()>=2:return Vector2(float(value[0]),float(value[1]))
	return Vector2.ZERO

func _exit_tree()->void:
	if is_instance_valid(_audio):_audio.stop()


func set_observer_target(target: Node3D) -> void:
	if is_instance_valid(target):
		_player = target
		if not _state.is_empty(): apply_snapshot(_state)
