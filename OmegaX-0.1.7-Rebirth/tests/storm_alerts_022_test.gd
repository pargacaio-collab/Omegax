extends SceneTree
## 0.2.2: alertas sonoros da tempestade: zona se formando, começando a fechar e
## tique nos 5 últimos segundos; arquivos novos válidos e efeito novo na tela.
const Profile=preload("res://scripts/profile_009.gd")
const Catalog=preload("res://scripts/audio_catalog_014.gd")
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failed+=1;print("FALHA: ",label)
func frames(n:int)->void:
	for i in n:await process_frame
func storm(state:String,phase:int,remaining:float,reveal:=1.0)->Dictionary:
	return {"enabled":true,"active":true,"zone_formed":state!="WAITING","zone_visible":state!="WAITING","exposure_enabled":state!="WAITING",
		"state":state,"phase":phase,"center":[0,0],"current_radius":300.0,"radius":300.0,"remaining":remaining,"reveal_progress":reveal}
func run()->void:
	for key in [&"storm_warning",&"storm_shrink",&"storm_tick",&"storm_hit",&"shield_use_loop",&"medkit_use_loop"]:
		check(Catalog.stream(key)!=null,"som existe: "+String(key))
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	if not Profile.has_nick():Profile.create_nick("Storm022")
	root.get_node("Session").set_game_mode("battle_royale")
	var world:Node=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	await frames(30)
	var ui:Node=world.get_node("HUD/MatchUI009")
	ui.storm_alerts_played.clear()
	ui.set_storm_state(storm("WAITING",0,30))
	check(ui.storm_alerts_played.is_empty(),"esperando: sem alerta")
	ui.set_storm_state(storm("WARNING",1,60,0.0))
	check(ui.storm_alerts_played==[&"storm_warning"],"zona nova se formando toca o alerta de formação")
	ui.set_storm_state(storm("WARNING",1,59.5))
	check(ui.storm_alerts_played.size()==1,"o alerta não se repete a cada pacote")
	for left in [6.0,5.0,4.6,4.0,3.0,2.0,1.0]:
		ui.set_storm_state(storm("WARNING",1,left))
	check(ui.storm_alerts_played.count(&"storm_tick")==5,"tique uma vez por segundo nos 5 últimos segundos")
	ui.set_storm_state(storm("SHRINKING",1,40))
	check(ui.storm_alerts_played.back()==&"storm_shrink","começou a fechar: alerta de fechamento")
	ui.set_storm_state(storm("PAUSED",1,30))
	check(ui.storm_alerts_played.back()==&"storm_shrink","pausa não toca alerta")
	ui.set_storm_state(storm("WARNING",2,60))
	check(ui.storm_alerts_played.back()==&"storm_warning","próxima zona: alerta de formação de novo")
	var shader:Shader=load("res://shaders/storm_rain_013.gdshader")
	check(shader.code.contains("exposure") and shader.code.contains("swirl") and not shader.code.contains("rain_streak"),"efeito novo dentro da tempestade (sem a chuva antiga)")
	print("STORM_ALERTS_022 ",passed,"/",passed+failed)
	quit(1 if failed else 0)
