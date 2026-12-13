extends SceneTree
const Profile=preload("res://scripts/profile_009.gd")
const BR=preload("res://network/battle_royale_rules_012.gd")
const Rooms=preload("res://network/room_registry.gd")
const Stage=preload("res://scripts/stage_authority_011.gd")
var checks:=0
var failures:=0
var world:Node3D
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1
func run()->void:
	root.size=Vector2i(1280,720)
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	set_meta("view_distance",120.0)
	if not Profile.has_nick():Profile.create_nick("BotNavPatch2")
	root.get_node("Session").set_game_mode("battle_royale")
	world=load("res://scenes/main.tscn").instantiate()
	root.add_child(world);current_scene=world
	for _i in 5:await physics_frame
	world.battle.set_process(false)
	var rules:RefCounted=world.battle.rules
	var registry:RefCounted=world.battle.registry
	var bot:=100001
	var state:Dictionary=registry.get_state(bot)
	var actor:Dictionary=rules.actors[bot]
	var maximum_step:=0.0
	for index in world.settlements._buildings.size():
		var building:Dictionary=world.settlements._buildings[index]
		var size:Vector2=building.size
		var transform:Transform3D=building.transform
		var inside:Vector3=transform*Vector3(.475,0,size.y*.16+1.1)
		inside.y=world.settlements.get_walkable_height(inside.x,inside.z)+.05
		var outside:Vector3=transform*Vector3(0,0,-size.y*.5-7.0)
		outside.y=world.settlements.get_walkable_height(outside.x,outside.z)+.05
		for direction in 2:
			state.position=inside if direction==0 else outside
			var goal:=outside if direction==0 else inside
			actor.flight_state="ground";actor.nav_path=PackedVector3Array();actor.nav_goal=Vector3.INF;actor.nav_until=0.0;actor.stuck=0.0
			actor.path_progress_distance=INF
			var success:=false
			var crossed_wall:=false
			for step in 300:
				rules._now=float(index*1000+direction*400+step)*.1+100
				var before:Vector3=state.position
				rules._move_bot(bot,goal,.1)
				maximum_step=maxf(maximum_step,before.distance_to(state.position))
				if not rules._walking_clear(before,state.position):crossed_wall=true
				if (state.position as Vector3).distance_to(goal)<.5:success=true;break
			print("HOUSE_NAV ",index," direction=",direction," reached=",success," pos=",state.position," goal=",goal," path=",actor.nav_path)
			check(success and not crossed_wall,"Casa real %d %s pela porta sem atravessar paredes"%[index,"sair" if direction==0 else "entrar"])
	check(maximum_step<.78,"Passos físicos limitados, sem reposicionar bot/teleporte")
	# Separate real decision cadence from locomotion with an unobstructed world.
	var rooms:=Rooms.new();rooms.configure(func(_x,_z):return 0.0,func(a,b):return a.distance_to(b))
	var room:Dictionary=rooms.create_room(2,0)
	var stage:=Stage.new();stage.configure(137,"battle_royale",[Vector3(30,0,0)],func(_x,_z):return 0.0)
	var simple:=BR.new();simple.configure(rooms,stage,str(room.code),137,"normal",{"height":func(_x,_z):return 0.0,"blocked":func(a,b):return a.distance_to(b)})
	simple.start(0,[2],1)
	var simple_actor:Dictionary=simple.actors[bot]
	var simple_state:Dictionary=rooms.get_state(bot)
	simple_actor.flight_state="ground";simple_state.position=Vector3.ZERO
	simple_actor.next_think=100.0;simple_actor.move_intent=true;simple_actor.move_target=Vector3(30,.05,0)
	var moved_every_tick:=true
	for tick in 6:
		simple._now=float(tick)*.1
		var before:Vector3=simple_state.position
		simple._tick_bot(bot,.1,simple._now)
		moved_every_tick=moved_every_tick and before.distance_to(simple_state.position)>.3 and before.distance_to(simple_state.position)<.5
	check(moved_every_tick,"Bot caminha em cada tick de simulação entre decisões espaçadas")
	simple_state.position=Vector3(1,.05,0)
	simple_actor.nav_path=PackedVector3Array([Vector3(1,.4,0),Vector3(10,.05,0)])
	simple_actor.nav_goal=Vector3(10,.05,0)
	simple._move_bot(bot,Vector3(10,.05,0),.1)
	check(simple_state.position.x>1.3,"Waypoint elevado visualmente não prende bot sobre o mesmo XZ")
	simple.storm.state="WARNING";simple.storm.next_center=Vector2.ZERO;simple.storm.next_radius=50.0
	var no_outside_patrol:=true
	for _i in 10:
		var patrol:Vector3=simple._select_patrol_goal(bot)
		no_outside_patrol=no_outside_patrol and simple._patrol_in_safe_circle(patrol)
	check(no_outside_patrol,"Patrulha não escolhe destinos fora do próximo círculo e volta sem motivo")
	simple.cleanup();world.queue_free()
	for _i in 3:await process_frame
	print("Bot navigation Patch2: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
