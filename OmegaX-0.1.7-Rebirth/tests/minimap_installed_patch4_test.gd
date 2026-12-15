extends SceneTree
const Profile = preload("res://scripts/profile_009.gd")
const Map = preload("res://scripts/minimap_009.gd")
const Layout = preload("res://scripts/hud_layout.gd")
var checks := 0
var failures := 0
var world: Node3D
func _initialize() -> void:call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func frames(n: int = 2) -> void:
	for _index in n:await process_frame
func touch(point: Vector2,down: bool,id: int=27) -> void:
	var event:=InputEventScreenTouch.new();event.position=point;event.index=id;event.pressed=down
	root.push_input(event,true)
func tap(point: Vector2) -> void:
	touch(point,true);touch(point,false);await frames()
func run() -> void:
	root.size=Vector2i(1280,720);root.content_scale_size=root.size
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	if not Profile.has_nick():Profile.create_nick("InstalledMap")
	root.get_node("Session").set_game_mode("explore")
	world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	var map: Control=world.match_ui.minimap
	check(map.is_map_ready(),"Textura instalada pronta durante ready, antes do primeiro quadro")
	check(map._map_source=="installed" and map._build_cursor==0 and map._static_bakes==0,"Ilha original não rasteriza pixels, casas ou árvores em runtime")
	check(map._image==null and map._texture.get_width()==512,"Asset512px substitui o gerador temporário")
	var metadata: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Map.INSTALLED_METADATA))
	check(map._layout_signature==metadata.layout_signature,"Assinatura de todo o layout coincide com a textura distribuída")
	var pixels: Image=map._texture.get_image();pixels.clear_mipmaps();pixels.convert(Image.FORMAT_RGB8)
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(pixels.get_data())
	check(digest.finish().hex_encode()==metadata.pixel_sha256,"Pixels instalados coincidem com o bake offline validado")
	await frames()
	for screen in [Vector2(640,360),Vector2(1280,720),Vector2(2400,1080)]:
		var rectangle:=Layout.default_rect("minimap",screen)
		check(rectangle.position.x>screen.x*.68 and rectangle.position.y<screen.y*.1,"Mapa compacto permanece no canto superior direito "+str(screen))
		check(rectangle.size.x<=184.01*screen.y/720.0,"Minimapa ocupa a base compacta aprovada "+str(screen))
		check(not rectangle.intersects(Layout.default_rect("fire",screen)) and not rectangle.intersects(Layout.default_rect("ammo",screen)),"Mapa não cobre tiro/munição "+str(screen))
	check(map.get_cancel_rect().size==Vector2.ZERO,"Minimapa compacto não possui botão LIMPAR invisível sobre o título")
	await tap(map.global_position+map._map_rect().get_center())
	check(map.expanded and world.controls.input_blocked,"Toque no mapa abre a visão completa sem disparo por baixo")
	var wanted:=Vector3(55,world.terrain.get_height(55,-60),-60)
	await tap(map.global_position+map.world_to_map(wanted))
	var markers:Dictionary=map.get_markers()
	check(not markers.is_empty(),"Marcação por toque real funciona no mapa completo")
	var marked:Vector3=markers.values()[0].position
	check(marked.distance_to(wanted)<.02,"Marcação usa a posição real e o terreno correto")
	await tap(map.global_position+map.get_cancel_rect().get_center())
	check(map.get_markers().is_empty(),"LIMPAR acessível no mapa completo remove marcador real")
	await tap(map.global_position+map.get_close_rect().get_center())
	check(not map.visible and not world.controls.input_blocked,"X fecha e devolve controle do jogador")
	await tap(world.match_ui._map_toggle.get_global_rect().get_center())
	check(map.visible and not map.expanded,"Botão discreto reabre minimapa")
	var next:=Map.new();world.get_node("HUD").add_child(next);next.hide()
	next.configure(world.player,world.terrain,world.online_world,root.get_node("Session"))
	check(next.is_map_ready() and next._map_source=="installed" and next._build_cursor==0,"Uma nova interface usa o asset sem aguardar qualquer carregamento")
	# Um cenário editado não deve mostrar um mapa obsoleto.
	var props:Node=world.world_props
	var original:Vector3=props._records[0].position
	props._records[0].position=original+Vector3(1.75,0,0.6)
	var custom:=Map.new();world.get_node("HUD").add_child(custom);custom.hide()
	custom.configure(world.player,world.terrain,world.online_world,root.get_node("Session"))
	check(not custom.is_map_ready() and custom._image!=null,"Layout modificado recusa asset antigo e conserva gerador sem fingir mapa válido")
	check(custom._layout_signature!=map._layout_signature,"Uma mudança estática é detectada na assinatura")
	props._records[0].position=original
	print("MINIMAP_INSTALLED_SIGNATURE ",map._layout_signature)
	world.queue_free();await frames(3)
	print("MinimapPatch4: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
