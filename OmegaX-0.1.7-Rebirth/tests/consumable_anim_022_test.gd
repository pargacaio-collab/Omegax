extends SceneTree
## 0.2.2: animações simples de escudo (beber) e kit médico (curativo) em 3ª pessoa
## e o som contínuo de cura enquanto o item é usado.
const Avatar=preload("res://scripts/skin_avatar.gd")
const Models=preload("res://scripts/item_models_011.gd")
const HealLoop=preload("res://scripts/heal_loop_022.gd")
const RemoteScene=preload("res://scenes/remote_player.tscn")
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failed+=1;print("FALHA: ",label)
func bone_pos(a:Node,name:String)->Vector3:
	return a._model_to_avatar*(a._last_poses[int(a._bone_ids[name])] as Transform3D).origin
func arm_lengths(a:Node,side:String)->Vector2:
	return Vector2(bone_pos(a,side+"UpperArm").distance_to(bone_pos(a,side+"LowerArm")),bone_pos(a,side+"LowerArm").distance_to(bone_pos(a,side+"Hand")))
func run()->void:
	var scene:=Node3D.new();root.add_child(scene)
	for skin in ["tuneco","mr_shadow","martin","kuro","vex"]:
		var a=Avatar.new();a.set_skin(skin);scene.add_child(a)
		a.set_process(false);a.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		a.set_weapon_held(false);a.set_motion(0,false,false,false)
		for f in 20:a.animation_player.advance(.016);a._process(.016)
		a._sync_skeleton()
		var rest_head:Basis=(a._last_poses[int(a._bone_ids["Head"])] as Transform3D).basis
		var rest_right:=bone_pos(a,"RightHand")
		var arms:=arm_lengths(a,"Right");var arms_left:=arm_lengths(a,"Left")
		for item in ["mini_shield","big_shield"]:
			a.play_action("large_shield" if item=="big_shield" else item,5.0)
			a.set_consumable_visual_progress(item,0.5);a._sync_skeleton()
			var head:=bone_pos(a,"Head");var hand:=bone_pos(a,"RightHand")
			var size:=0.72 if item=="mini_shield" else 1.0
			var cap:Vector3=a.get_action_item_transform(item)*Vector3(0,0.4225*size,0)
			check(cap.distance_to(a._mouth_point())<0.05 and hand.distance_to(rest_right)>0.2,skin+" "+item+": leva o gargalo até a boca")
			var bottle_axis:Vector3=a.get_action_item_transform(item).basis.y.normalized()
			check(bottle_axis.y<-0.2,skin+" "+item+": garrafa inclinada para beber (fundo para cima)")
			if item=="big_shield":
				var left_local:Vector3=a.get_action_item_transform(item).affine_inverse()*bone_pos(a,"LeftHand")
				check(left_local.y>0.0 and left_local.y<0.25 and Vector2(left_local.x,left_local.z).length()<0.2,skin+" big_shield: a mão esquerda apoia a garrafa grande")
			check(not (a._last_poses[int(a._bone_ids["Head"])] as Transform3D).basis.is_equal_approx(rest_head),skin+" "+item+": inclina a cabeça para beber")
			check(arm_lengths(a,"Right").distance_to(arms)<0.002,skin+" "+item+": braço não estica")
			var prop=Models.create_item(item);scene.add_child(prop)
			prop.global_transform=a.get_action_item_transform(item)
			check((prop.global_transform*a.get_action_item_grip(item)).distance_to(a.get_hand_transform("Right").origin)<0.001,skin+" "+item+": garrafa presa na mão")
			prop.free()
			a.set_consumable_visual_progress(item,0.99);a._sync_skeleton()
			check(bone_pos(a,"RightHand").distance_to(head)>bone_pos(a,"RightHand").distance_to(rest_right),skin+" "+item+": no fim abaixa o braço")
			a.play_action("",0)
		a.play_action("mini_shield",2.0)
		for k in 10:a._process(0.05)
		check(a._finger_curl>0.45,skin+": dedos fecham em volta da garrafa")
		a.play_action("",0)
		a.play_action("medkit",8.0)
		for k in 10:a._process(0.05)
		check(a._finger_curl<0.2,skin+": mão aberta por baixo do kit")
		var kit_up:Vector3=a.get_action_item_transform("medkit").basis.y.normalized()
		a.set_consumable_visual_progress("medkit",0.40);a._sync_skeleton()
		kit_up=a.get_action_item_transform("medkit").basis.y.normalized()
		var kit_at:Vector3=a.get_action_item_transform("medkit").origin
		check(kit_up.y>0.95,skin+" medkit: kit em pé sobre a palma")
		check(kit_at.y>bone_pos(a,"Hips").y+0.05 and kit_at.z<-0.2,skin+" medkit: kit na frente da barriga, não pendurado no quadril")
		var left_a:=bone_pos(a,"LeftHand");var right_a:=bone_pos(a,"RightHand")
		var head_down:Basis=(a._last_poses[int(a._bone_ids["Head"])] as Transform3D).basis
		a.set_consumable_visual_progress("medkit",0.43);a._sync_skeleton()
		var left_b:=bone_pos(a,"LeftHand");var right_b:=bone_pos(a,"RightHand")
		check(left_a.distance_to(left_b)>0.02,skin+" medkit: a mão esquerda trabalha (kit -> peito)")
		check(right_a.distance_to(right_b)<0.02,skin+" medkit: a direita segura o kit parado")
		check(not head_down.is_equal_approx(rest_head),skin+" medkit: olha para o kit")
		check(arm_lengths(a,"Left").distance_to(arms_left)<0.002 and arm_lengths(a,"Right").distance_to(arms)<0.002,skin+" medkit: braços não esticam")
		a.play_action("",0);a._sync_skeleton()
		check(bone_pos(a,"RightHand").distance_to(rest_right)<0.001,skin+": cancelar volta ao normal na hora")
		a.free()
	# Som de cura: laço contínuo para escudo e kit, local e de outros jogadores.
	for item in ["mini_shield","big_shield","medkit"]:
		var stream:=HealLoop.stream_for(item) as AudioStreamWAV
		check(stream!=null and stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_end>0,item+": laço de cura")
	check(HealLoop.stream_for("grenade")==null,"granada não tem som de cura")
	var holder:=Node3D.new();scene.add_child(holder)
	var local_voice:=HealLoop.attach_local(holder,"medkit")
	check(is_instance_valid(local_voice) and local_voice.stream==HealLoop.stream_for("medkit"),"som local do kit preso ao item")
	HealLoop.stop(holder);check(not local_voice.playing,"som para quando o uso termina")
	var remote=RemoteScene.instantiate();scene.add_child(remote)
	remote.set_snapshot(Vector3.ZERO,0,0,100,true,1)
	remote.play_action("mini_shield",2.0)
	await process_frame
	var voice:Node=remote._use_item.get_node_or_null(HealLoop.NODE_NAME) if is_instance_valid(remote._use_item) else null
	check(voice is AudioStreamPlayer3D,"outro jogador bebendo escudo tem som no espaço")
	remote.stop_action();await process_frame
	check(not is_instance_valid(voice),"som do outro jogador some ao terminar")
	scene.free()
	print("CONSUMABLE_ANIM_022 ",passed,"/",passed+failed)
	quit(1 if failed else 0)
