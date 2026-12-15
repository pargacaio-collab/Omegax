extends SceneTree
const Layout = preload("res://scripts/hud_layout.gd")
const HUD = preload("res://scripts/game_hud.gd")
const Controls = preload("res://scripts/mobile_controls.gd")
const Map = preload("res://scripts/minimap_009.gd")
const Marker = preload("res://scripts/world_marker_009.gd")
const MatchUI = preload("res://scripts/match_ui_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
var checks := 0
var failures := 0

class Terrain extends Node3D:
	func get_height(_x: float, _z: float) -> float: return 3.0
	func get_normal(_x: float, _z: float) -> Vector3: return Vector3.UP
	func get_map_half_extent() -> float: return 288.0
	func is_water(_x: float, _z: float) -> bool: return false
class Player extends Node3D:
	var controls: Node
	var mannequin: Node3D
class World extends Node:
	var points: Array = []
	func get_zombie_positions() -> Array: return points
class Stage extends Node:
	signal inventory_changed(slots: Array)
	signal vitals_changed(health: int, shield: int)
	signal action_changed(info: Dictionary)
	signal interaction_changed(info: Dictionary)
	var selected := 1
	var used := -1
	var thrown := 0
	var interacted := 0
	var dropped := 0
	var replaced := -1
	var slots := [{"id":"melee","count":1,"rarity":"common"},{"id":"rifle","count":1,"rarity":"uncommon","magazine":30},{"id":"mini_shield","count":3,"rarity":"rare"},{"id":"grenade","count":2,"rarity":"uncommon"},{},{"id":"medkit","count":1,"rarity":"rare"}]
	func get_slots() -> Array: return slots.duplicate(true)
	func get_selected_slot() -> int: return selected
	func select_slot(index: int) -> void:
		selected = index
		inventory_changed.emit(get_slots())
	func use_slot(index: int) -> void: used = index
	func throw_grenade() -> void: thrown += 1
	func interact_nearest() -> void: interacted += 1
	func replace_with_nearest(slot: int) -> void: replaced = slot
	func cancel_action() -> void: action_changed.emit({})
	func drop_slot(index: int) -> void:
		dropped += 1
		slots[index] = {}
		inventory_changed.emit(get_slots())
	func move_slot(from: int, to: int) -> void:
		var swap: Variant = slots[from]
		slots[from] = slots[to]
		slots[to] = swap
		if selected == from: selected = to
		elif selected == to: selected = from
		inventory_changed.emit(get_slots())

func _initialize() -> void:
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func run() -> void:
	_layouts()
	_migration()
	await _runtime()
	print("HUD/Mapa/Marcador 0.1.1: ", checks-failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
func _layouts() -> void:
	var ids := ["health","shield","joystick","auto_run","sprint","minimap","map_toggle","match_stats","room","compass","fire","aim","jump","crouch","reload","melee","interact","consume","grenade","emote_button","inventory","ammo","hud_settings","aim_mode","camera","leave","fps","zombies","chat_toggle","squad_button","chat","feed"]
	for index in 6: ids.append("slot_%d" % index)
	for screen in [Vector2(960,540),Vector2(1280,720),Vector2(1560,720),Vector2(960,720)]:
		for notch in [false,true]:
			Layout.safe_area_override = Rect2(54,0,screen.x-90,screen.y-8) if notch else Rect2()
			var safe := Layout.safe_rect(screen)
			var valid := true
			var clear := true
			for index in ids.size():
				var rectangle: Rect2 = Layout.default_rect(ids[index], screen)
				valid = valid and safe.grow(0.1).encloses(rectangle)
				var reticle := Rect2(screen*0.5-Vector2(20,20),Vector2(40,40))
				clear = clear and not rectangle.intersects(reticle)
				for other in range(index+1,ids.size()):
					check(not rectangle.grow(-0.5).intersects(Layout.default_rect(ids[other],screen).grow(-0.5)), "%s e %s não se sobrepõem (%s notch=%s)." % [ids[index],ids[other],screen,notch])
			check(valid,"Todos os controles permanecem na área segura.")
			check(clear,"O retículo central permanece livre.")
			check(Layout.default_rect("minimap",screen).position.x>screen.x*0.68 and Layout.default_rect("minimap",screen).position.y<screen.y*0.1,"Minimapa permanece no canto superior direito.")
			check(Layout.default_rect("health",screen).position.y>screen.y*0.78,"Vida fica no canto inferior esquerdo.")
			check(Layout.default_rect("shield",screen).position.y>Layout.default_rect("health",screen).end.y,"Escudo fica abaixo da vida.")
	Layout.safe_area_override = Rect2()
func _migration() -> void:
	var config := ConfigFile.new()
	config.set_value("health","center",Vector2(129.0/1280.0,42.0/720.0))
	config.set_value("health","scale",1.0)
	config.set_value("fire","center",Vector2(0.75,0.70))
	config.set_value("fire","scale",1.4)
	config.set_value("fire","opacity",0.7)
	config.save(Layout.PATH)
	var layout := Layout.new()
	layout.register("health","Vida",Rect2(20,18,218,48),Vector2(1280,720))
	layout.register("fire","Atirar",Rect2(100,100,100,100),Vector2(1280,720))
	check(layout.get_rect("health",Vector2(1280,720)).position.y>600,"O padrão antigo de vida migra para baixo.")
	check(layout.get_state("fire").center.is_equal_approx(Vector2(0.75,0.70)) and is_equal_approx(layout.get_opacity("fire"),0.7),"A posição e opacidade personalizadas permanecem salvas.")
	layout.save()
	config.load(Layout.PATH)
	# A revisão 2 (0.1.7) reposiciona o HUD minimalista; basta registrar >= 1.
	check(int(config.get_value("meta","layout_revision",0))>=1,"A migração registra a revisão do layout.")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Layout.PATH))
func _runtime() -> void:
	root.size=Vector2i(1280,720)
	root.content_scale_size=root.size
	var canvas := Control.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(canvas)
	var controls := Controls.new()
	canvas.add_child(controls)
	var hud := HUD.new()
	canvas.add_child(hud)
	await process_frame
	var stage := Stage.new()
	root.add_child(stage)
	hud.bind_stage_one(stage)
	hud.set_vitals(71,48)
	for index in 60: hud._process(1.0/60.0)
	check(hud._health_label.text.contains("71 / 100") and hud._shield_label.text.contains("48 / 100"),"Os valores reais de vida e escudo são legíveis.")
	check(absf(hud._health_bar.value-71)<0.1 and absf(hud._shield_bar.value-48)<0.1,"As barras animadas convergem para os valores reais.")
	check(hud._shield_bar.get_theme_stylebox("fill").bg_color==Color("A335EE"),"A energia do escudo permanece roxa.")
	hud.set_hit_feedback("shield")
	check(hud._hit_marker.get_theme_color("font_color")==Color("A335EE"),"O acerto em escudo usa feedback roxo.")
	hud.set_hostile_target(true)
	check(controls._hostile_under_aim,"O retículo hostil chega ao controle que desenha a mira.")
	Settings.set_value("aim_mode","toggle")
	check(hud.is_aim_toggle_enabled(),"A preferência atual de mira é preservada.")
	var session := root.get_node("Session")
	session.room_code="HUD011"
	session.game_mode="pvp"
	hud._set_inventory_open(true)
	check(not paused and controls.input_blocked,"Inventário online bloqueia controles sem pausar a simulação.")
	var source: Vector2=hud._slot_rects[2].get_center()
	var destination: Vector2=hud._slot_rects[4].get_center()
	hud._begin_hud_pointer(17,source)
	hud._drag_started-=0.4
	hud._update_drag(17,destination)
	hud._end_hud_pointer(17,destination,false)
	check(stage.slots[4].get("id","")=="mini_shield" and stage.slots[2].is_empty(),"Arrastar e soltar troca os slots reais do controlador.")
	var before: Array=stage.get_slots()
	hud._begin_hud_pointer(18,hud._slot_rects[4].get_center())
	hud._drag_started-=0.4
	hud._update_drag(18,Vector2(10,10))
	hud._end_hud_pointer(18,Vector2(10,10),false)
	check(stage.get_slots()==before and stage.dropped==0,"Soltar fora não perde nem descarta itens.")
	hud._activate_action("slot:4")
	hud._set_inventory_open(false)
	hud._activate_action("stage:consume")
	check(stage.used==4,"USAR solicita somente o consumível selecionado.")
	hud._activate_action("stage:grenade")
	check(stage.thrown==1,"O botão de granada chama o arremesso real.")
	stage.interaction_changed.emit({"kind":"chest","id":1,"label":"Abrir","distance":1.5})
	hud._activate_action("stage:interact")
	check(stage.interacted==1 and hud._stage_action_visible("interact"),"Interagir usa o alvo real detectado.")
	hud._activate_action("discard")
	check(stage.dropped==0,"Descartar requer confirmação explícita.")
	hud._activate_action("discard")
	check(stage.dropped==1,"A confirmação descarta somente uma vez.")
	stage.slots[2]=Catalog.make_stack("smg")
	stage.slots[4]=Catalog.make_stack("mini_shield",3)
	stage.select_slot(4)
	stage.interaction_changed.emit({"kind":"drop","id":33,"label":"Escopeta","distance":1.0})
	hud._activate_action("replace")
	check(stage.replaced==-1,"Trocar um inventário cheio requer confirmação antes de substituir o item.")
	stage.select_slot(3)
	hud._activate_action("replace")
	check(stage.replaced==-1,"Trocar a seleção invalida uma confirmação para outro slot.")
	hud._activate_action("replace")
	check(stage.replaced==3,"A confirmação envia o slot escolhido ao sistema real de loot.")
	session.room_code=""
	session.game_mode="explore"
	var terrain:=Terrain.new(); root.add_child(terrain)
	var player:=Player.new(); root.add_child(player); player.controls=controls;player.position=Vector3(90,3,-30)
	var world:=World.new();root.add_child(world)
	world.points=[player.position+Vector3(10,0,0),player.position+Vector3(90,0,0)]
	var map:=Map.new(); canvas.add_child(map)
	map.set_collapsed_rect(Layout.default_rect("minimap",Vector2(1280,720)))
	map.configure(player,terrain,world,session)
	map._refresh_zombies()
	check(map._zombie_positions.size()==1,"Somente zumbis dentro do raio de detecção aparecem.")
	check(map.world_to_map(player.position).is_equal_approx(map._map_rect().get_center()),"O jogador fica no centro do minimapa norte fixo.")
	var target:=player.position+Vector3(20,0,-20)
	check(map.map_to_world(map.world_to_map(target)).distance_to(target)<0.01,"Minimapa converte o mesmo ponto real sem deslocamento.")
	map.set_expanded(true)
	check(map.map_to_world(map.world_to_map(target)).distance_to(target)<0.01,"Mapa completo usa a mesma escala e coordenadas.")
	map.set_marker({"peer_id":7,"position":target,"nick":"Aliado"})
	map.set_marker({"peer_id":7,"position":target+Vector3(5,0,0),"nick":"Aliado"})
	check(map.get_markers().size()==1,"Atualizar um marcador não cria duplicatas.")
	map.set_marker({"peer_id":7,"cancelled":true})
	check(map.get_markers().is_empty(),"O cancelamento remove a marcação do mapa.")
	world.points=[];map._refresh_zombies()
	check(map._zombie_positions.is_empty(),"Zumbis eliminados saem dos pontos vermelhos.")
	var ui := MatchUI.new(); canvas.add_child(ui)
	ui.configure(player,terrain,world,session,hud.hud_layout)
	await process_frame
	check(is_instance_valid(ui.compass) and ui.compass.position.y<50,"A bússola é um controle real no topo.")
	ui.minimap.set_marker({"peer_id":7,"position":target,"nick":"Aliado"})
	ui.compass._process(0.1)
	check(ui.compass._points.size()==1,"O mesmo ponto do mapa aparece na bússola.")
	check(ui._emote_column.find_children("*","Button",true,false).size()>=10,"A aba mostra as oito novas danças e os controles de parar/fechar.")
	var cancellations := [0]
	ui.marker_cancel_requested.connect(func(): cancellations[0]+=1)
	ui.minimap.set_expanded(true)
	var click := InputEventScreenTouch.new()
	click.index=25;click.position=ui.minimap.global_position+ui.minimap.get_cancel_rect().get_center();click.pressed=true
	ui.minimap._input(click)
	click.pressed=false;ui.minimap._input(click)
	check(cancellations[0]==1,"O botão LIMPAR do mapa completo solicita cancelamento real da marcação.")
	ui.minimap.set_expanded(false)
	session.room_code="HUD011";session.game_mode="pvp"
	hud.configure_room("HUD011",3)
	ui._place()
	await process_frame
	await process_frame
	var actual := {}
	for key in ["health","shield","room","ammo","leave"]:
		var node: Control = hud._widgets[key][0]
		actual[key] = Rect2(node.global_position,node.size*node.scale)
	for key in ui._widgets:
		if ui._widgets[key].visible:
			actual[key] = ui._widgets[key].get_global_rect()
	var actual_ids := actual.keys()
	for index in actual_ids.size():
		for other in range(index+1,actual_ids.size()):
			check(not Rect2(actual[actual_ids[index]]).grow(-0.5).intersects(Rect2(actual[actual_ids[other]]).grow(-0.5)),"Os controles reais %s/%s não se sobrepõem após o layout dos Containers." % [actual_ids[index],actual_ids[other]])
	hud._set_inventory_open(true)
	ui.refresh_input_block()
	check(controls.input_blocked and not ui.minimap.is_processing_input() and not paused,"A atualização da UI preserva o bloqueio do inventário online.")
	hud._set_inventory_open(false)
	controls.set_input_blocked(true)
	var tap := InputEventScreenTouch.new();tap.index=31;tap.position=hud._edit_rect.get_center();tap.pressed=true
	hud._input(tap);tap.pressed=false;hud._input(tap)
	check(not hud._inventory_editing,"Toques não atravessam a sobreposição para abrir inventário atrás dela.")
	controls.set_input_blocked(false)
	session.last_states={1:{"alive":true},2:{"alive":false},3:{"alive":true}}
	ui._update_stats_text()
	# Desde 0.1.2 o rótulo de vivos é separado do contador de eliminações.
	check(ui._living_label.text.contains("2 VIVOS"),"O contador usa vivos autoritativos, não o total conectado.")
	session.last_states={};session.room_code="";session.game_mode="explore"
	ui.queue_free()
	var marker:=Marker.new();root.add_child(marker)
	marker.configure({"peer_id":7,"position":Vector3(20,7,-10),"nick":"Aliado"},terrain,player)
	var amount:=marker.get_child_count()
	marker.configure({"peer_id":7,"position":Vector3(22,7,-11),"nick":"Aliado"},terrain,player)
	check(marker.column_height>=25 and marker.column_width>=1.0,"A coluna azul é mais alta e grossa que a anterior.")
	check(marker.global_position.distance_to(Vector3(22,7.05,-11))<0.01,"A base respeita a superfície válida selecionada.")
	check(marker.get_child_count()==amount,"Atualizar a coluna reutiliza a geometria existente.")
	check(marker._outer.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"O marcador não acrescenta passadas de sombras.")
	marker.queue_free();map.queue_free();terrain.queue_free();player.queue_free();world.queue_free();stage.queue_free();canvas.queue_free()
	await process_frame
	await create_timer(0.3,true).timeout
