extends SceneTree
## 0.2.2: dentro de casas e prédios os zumbis de fora não são ouvidos; só os que
## entram na mesma construção ou chegam perto da porta (um pouco abafados).
const Profile=preload("res://scripts/profile_009.gd")
const Indoor=preload("res://scripts/indoor_acoustics_022.gd")
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failed+=1;print("FALHA: ",label)
func frames(n:int)->void:
	for i in n:await process_frame
func run()->void:
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	if not Profile.has_nick():Profile.create_nick("Indoor022")
	root.get_node("Session").set_game_mode("battle_royale")
	var world:Node=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	await frames(40)
	var acoustics:=Indoor.new();acoustics.refresh(world)
	var houses:Array=world.settlements._buildings
	check(houses.size()>0 and acoustics.room_count()>houses.size(),"casas e prédios dos locais viram salas (%d)"%acoustics.room_count())
	var house_ok:=0
	for building in houses:
		var t:Transform3D=building.transform;var size:Vector2=building.size
		var inside:=t*Vector3(0.3,1.6,0.4)
		var other:=t*Vector3(-0.4,1.2,-0.3)
		var door:=t*Vector3(0,1.2,-size.y*0.5-1.6)
		var far:=t*Vector3(0,1.2,-size.y*0.5-14.0)
		var back:=t*Vector3(0,1.2,size.y*0.5+1.4)
		var ok:=acoustics.room_at(inside)>=0
		ok=ok and acoustics.gain_db(inside,other)==0.0
		ok=ok and acoustics.gain_db(inside,door)==Indoor.DOOR_MUFFLE_DB
		ok=ok and acoustics.gain_db(inside,far)==Indoor.MUTED
		ok=ok and acoustics.gain_db(inside,back)==Indoor.MUTED
		ok=ok and acoustics.gain_db(far,door)==0.0 and acoustics.gain_db(far,inside)==0.0
		if ok:house_ok+=1
		else:print("casa falhou em ",t.origin)
	check(house_ok==houses.size(),"todas as casas: dentro ouve dentro e porta, não ouve longe nem atrás da parede (%d/%d)"%[house_ok,houses.size()])
	var poi:Node=world.world_props.poi_sites
	var poi_ok:=0;var poi_total:=0
	for item in poi.get_floors():
		if item.has("y_end"):continue
		poi_total+=1
		var t:Transform3D=item.transform;var half:Vector2=item.half
		var inside:=Vector3(t.origin.x,float(item.y)+1.5,t.origin.z)
		var far:=t*Vector3(half.x+30.0,0,0);far.y=float(item.y)+1.2
		var room:=acoustics.room_at(inside)
		var ok:=room>=0 and acoustics.gain_db(inside,far)==Indoor.MUTED
		var doors:Array=acoustics._rooms[room].doors if room>=0 else []
		ok=ok and doors.size()>0
		for d in doors:
			var outside_door:Vector3=d+(d-inside).normalized()*1.5
			ok=ok and acoustics.gain_db(inside,outside_door)==Indoor.DOOR_MUFFLE_DB
		if ok:poi_ok+=1
		else:print("prédio falhou em ",t.origin," portas ",doors.size())
	check(poi_ok==poi_total and poi_total>0,"prédios dos locais: porta ouvida, longe não (%d/%d)"%[poi_ok,poi_total])
	# Integração com a voz dos zumbis.
	var za:Node=world.find_child("ZombieAudio",true,false)
	check(is_instance_valid(za),"voz dos zumbis existe no mundo")
	if is_instance_valid(za):
		var b:Dictionary=houses[0];var t2:Transform3D=b.transform
		var inside2:=t2*Vector3(0,1.6,0)
		var far2:=t2*Vector3(0,1.2,-float(b.size.y)*0.5-14.0)
		check(za.indoor_gain_db(inside2,far2)==Indoor.MUTED,"zumbi longe lá fora: mudo com o jogador dentro")
		check(za.indoor_gain_db(far2+Vector3(3,0,0),far2)==0.0,"ao ar livre o zumbi soa normal")
	print("ZOMBIE_INDOOR_022 ",passed,"/",passed+failed)
	quit(1 if failed else 0)
