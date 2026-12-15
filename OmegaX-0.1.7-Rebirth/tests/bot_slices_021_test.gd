extends SceneTree
## 0.2.1: os bots são atualizados em fatias (um grupo por quadro) para evitar picos.
## Cada bot vivo no chão anda exatamente uma vez por passo, e o resto do mundo
## (tempestade, rota) continua no passo normal. A partida segue até o fim.
const Profile=preload("res://scripts/profile_009.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1;push_error(label);print("FAIL ",label)
func _initialize()->void:call_deferred("run")
func run()->void:
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	if not Profile.has_nick():Profile.create_nick("Slices021")
	root.get_node("Session").set_game_mode("battle_royale")
	var world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	for i in 90:await physics_frame
	var battle=world.battle
	var rules=battle.rules
	battle.set_physics_process(false)
	rules.phase="active"
	for id in rules.actors:
		rules.actors[id].flight_state="ground"
		if bool(rules.actors[id].bot): battle.registry.get_state(int(id)).position=rules._landing_point(int(id))
	battle.registry.get_state(2).protected_until=1.0e9
	var bots:Array=[]
	for id in rules.actors:
		if bool(rules.actors[id].bot): bots.append(int(id))
	check(bots.size()>=20,"Partida com bots (%d)"%bots.size())
	# Fatias cobrem todos os bots uma única vez.
	var seen:={}
	var index:=0
	for id in bots:
		var slice:int=index%int(battle.BOT_SLICES)
		index+=1
		seen[id]=seen.get(id,0)+1
		check(slice>=0 and slice<battle.BOT_SLICES,"Bot %d numa fatia válida"%id)
	check(seen.size()==bots.size(),"Todo bot entra em uma fatia")
	# Passo do mundo sem bots: nenhum bot anda.
	var before:={}
	for id in bots: before[id]=battle.registry.get_state(id).position
	var think_before:={}
	for id in bots: think_before[id]=float(rules.actors[id].next_think)
	var t:float=battle.elapsed+0.1
	rules.step(0.1,t,false)
	var moved:=0
	for id in bots:
		if battle.registry.get_state(id).position.distance_to(before[id])>0.0001: moved+=1
	check(moved==0,"Passo do mundo não mexe nos bots (%d mexeram)"%moved)
	# Cada fatia só pensa pelos seus bots.
	var thought:={}
	for slice in battle.BOT_SLICES:
		var mark:={}
		for id in bots: mark[id]=float(rules.actors[id].next_think)
		rules.step_bots(slice,battle.BOT_SLICES,0.1,t)
		for id in bots:
			if float(rules.actors[id].next_think)!=mark[id]: thought[id]=thought.get(id,[])+[slice]
	var wrong:=0
	var pos:=0
	for id in bots:
		pos=bots.find(id)
		var list:Array=thought.get(id,[])
		if list.size()>1 or (list.size()==1 and int(list[0])!=pos%battle.BOT_SLICES): wrong+=1
	check(thought.size()>0,"Bots pensaram nas fatias (%d)"%thought.size())
	check(wrong==0,"Nenhum bot pensa em fatia errada ou duas vezes (%d)"%wrong)
	# Loop real de quadros: em 60 quadros (1 s) todo bot vivo andou ou pensou e a tela foi atualizada.
	var published:=[0]
	battle.snapshot_changed.connect(func(_d): published[0]+=1)
	for id in bots: before[id]=battle.registry.get_state(id).position
	for id in bots: think_before[id]=float(rules.actors[id].next_think)
	var start_elapsed:float=battle.elapsed
	for frame in 60:
		battle._advance_authority(1.0/60.0)
		await process_frame
	check(absf(battle.elapsed-start_elapsed-1.0)<0.11,"O tempo da partida anda em passos de 0,1 s (%.2f)"%(battle.elapsed-start_elapsed))
	check(published[0]>=9 and published[0]<=11,"A tela recebe uma atualização por passo (%d em 1 s)"%published[0])
	var active:=0
	var alive:=0
	for id in bots:
		if not bool(battle.registry.get_state(id).alive): continue
		alive+=1
		if float(rules.actors[id].next_think)!=think_before[id] or battle.registry.get_state(id).position.distance_to(before[id])>0.01: active+=1
	check(alive>0 and active==alive,"Todos os bots vivos pensaram/andaram em 1 s (%d de %d)"%[active,alive])
	# Quadro atrasado (celular travou): termina as fatias pendentes antes do próximo passo.
	battle._advance_authority(0.25)
	check(battle._bot_pending.size()<=battle.BOT_SLICES+2,"Atraso não acumula fatias (%d)"%battle._bot_pending.size())
	# 10 s seguidos de partida com fatias, sem erro e com bots ainda vivos/ativos.
	for frame in 600:
		battle._advance_authority(1.0/60.0)
		if frame%60==0: await process_frame
	check(rules.phase in ["active","finished"],"Partida segue com as fatias (%s)"%rules.phase)
	print("BOT_SLICES_021 %d/%d"%[checks-failures,checks])
	quit(1 if failures>0 else 0)
