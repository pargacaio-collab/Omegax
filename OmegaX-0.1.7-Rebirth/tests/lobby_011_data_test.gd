extends SceneTree
## Migração e áudio reais, sem substituir o perfil por dados fictícios no produto.
const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Rarities = preload("res://scripts/rarity_catalog_011.gd")
const Audio = preload("res://scripts/lobby_audio.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	var saved := ConfigFile.new()
	for pair in [["profile_id", "local_migration011"], ["nick", "Migracao_011"], ["xp",1700], ["skin","tuneco"], ["emote","orbit_step"]]:
		saved.set_value("profile",pair[0],pair[1])
	saved.set_value("profile","inventory",{"skin":["mr_shadow","tuneco","martin"],"emote":["wave","orbit_step","shuffle_x"]})
	saved.set_value("profile","emote_wheel",["wave","orbit_step","shuffle_x"])
	check(saved.save(Profile.PATH)==OK,"A fixture salva um perfil legado real.")
	Profile.reload()
	check(Profile.get_nick()=="Migracao_011" and Profile.get_user_id()=="local_migration011" and Profile.get_level()==4,"A migração conserva identidade, XP e nível.")
	check(Profile.get_selected("skin")=="tuneco","A skin antiga equipada é preservada.")
	var skins:=Profile.get_owned("skin")
	# 0.1.7 acrescentou quatro personagens gratuitos (void, zero, raven, vex):
	# todo o catálogo é concedido, inclusive as duas skins da 0.1.1.
	check(skins.size()==Cosmetics.SKINS.size() and skins.has("kuro") and skins.has("maino") and skins.has("mr_shadow") and skins.has("martin"),"As duas skins gratuitas são acrescentadas às três antigas.")
	check(Cosmetics.SKINS.size()==9,"Há exatamente nove personagens no catálogo.")
	for id in ["mr_shadow","tuneco","martin","kuro","maino"]:
		check(Cosmetics.get_skin(id).rarity=="legendary","Raridade original/solicitada de "+id)
	check(Profile.get_selected("emote")=="fusion_011","A seleção de emote é migrada para a nova coleção.")
	var emotes:=Profile.get_owned("emote")
	check(emotes.size()==8 and Cosmetics.EMOTES.size()==8,"A nova coleção possui oito danças.")
	for id in ["wave","victory_wave","orbit_step","shuffle_x"]:
		check(not emotes.has(id),"O emote antigo não permanece selecionável: "+id)
	var wheel:=Profile.get_emote_wheel()
	check(wheel.size()==8 and wheel[0]=="sync_011" and wheel[1]=="fusion_011" and wheel[2]=="shuffle_011","A roda migra posições antigas sem duplicações.")
	var first:String=wheel[0]
	wheel[0]=wheel[7]
	wheel[7]=first
	check(Profile.set_emote_wheel(wheel)==OK,"A ordem da roda pode ser personalizada.")
	check(Profile.get_selected("music")=="original","A Clássica é a música padrão sem preferência salva.")
	check(Profile.set_selected("skin","maino")==OK and Profile.set_selected("music","remix")==OK,"Novos itens podem ser equipados explicitamente.")
	Profile.reload()
	check(Profile.get_selected("skin")=="maino" and Profile.get_selected("music")=="remix" and Profile.get_emote_wheel()==wheel,"Seleção e roda persistem após recarregar o perfil.")
	check(Profile.set_selected("skin","inventada")==ERR_INVALID_PARAMETER,"Um sexto personagem não pode ser equipado.")
	Profile.set_selected("music","original")
	var config:=ConfigFile.new()
	config.set_value("settings","camera_sensitivity",1.6)
	config.set_value("settings","aim_sensitivity",0.8)
	config.save(Settings.PATH)
	var legacy_controls:=ConfigFile.new()
	legacy_controls.set_value("controls","aim_toggle",true)
	legacy_controls.save("user://omega_x_inventory.cfg")
	Settings._cache.clear()
	check(is_equal_approx(float(Settings.get_value("camera_sensitivity_x")),1.6) and is_equal_approx(float(Settings.get_value("camera_sensitivity_y")),1.6),"A sensibilidade antiga migra para os dois eixos.")
	check(Settings.get_value("aim_mode")=="toggle","A preferência de tocar para mirar migra do arquivo antigo de controles.")
	Settings.set_value("aim_mode","hold")
	Settings._cache.clear()
	check(Settings.get_value("aim_mode")=="hold","Uma escolha explícita nova não é substituída pelo arquivo antigo.")
	Settings.set_value("aim_sensitivity_y",0.4)
	check(is_equal_approx(float(Settings.get_value("aim_sensitivity_x")),0.8) and is_equal_approx(float(Settings.get_value("aim_sensitivity_y")),0.4),"Os eixos de mira são independentes.")
	Settings.set_value("aim_mode","toggle")
	Settings._cache.clear()
	check(Settings.get_value("aim_mode")=="toggle","O modo de mira é persistente.")
	Settings.set_value("camera_sensitivity",1.2)
	check(is_equal_approx(float(Settings.get_value("camera_sensitivity_x")),1.2) and is_equal_approx(float(Settings.get_value("camera_sensitivity_y")),1.2),"O controle legado continua atualizando a câmera.")
	for pair in [["common","FFFFFF"],["uncommon","4ADE45"],["rare","2997FF"],["epic","A335EE"],["legendary","FFAA22"],["mythic","FFD700"]]:
		check(Rarities.color(pair[0])==Color(pair[1]),"Cor universal "+pair[0])
	check(Rarities.canonical("Lendária")=="legendary" and Rarities.is_valid("Mítica"),"Aliases localizados usam a mesma tabela.")
	var sound:=Audio.new()
	root.add_child(sound)
	await process_frame
	check(sound.get_music_id()=="original" and sound._music.playing and sound._music.stream is AudioStreamOggVorbis,"O lobby inicia o áudio Clássico existente.")
	sound.preview_music("remix")
	await create_timer(0.55,true).timeout
	check(sound.get_music_id()=="remix" and sound.is_previewing() and sound._music.playing and sound._music.stream is AudioStreamMP3 and sound._music.stream.loop,"A prévia reproduz o MP3 fornecido em loop.")
	check(Profile.get_selected("music")=="original","A prévia não equipa o Remix automaticamente.")
	# 0.1.5+: a música vive no MusicDirector, um serviço único entre cenas.
	var music_players:=sound._director.find_children("*","AudioStreamPlayer",true,false).filter(func(p):return p.bus==&"Music")
	check(music_players.size()==1 and music_players[0]==sound._music and sound._music.max_polyphony==1,"Existe um único leitor de música.")
	sound.play_selected_music()
	await create_timer(0.55,true).timeout
	check(sound.get_music_id()=="original" and not sound.is_previewing(),"Sair da prévia restaura a faixa equipada.")
	Profile.set_selected("music","remix")
	sound.play_selected_music()
	await create_timer(0.55,true).timeout
	check(sound.get_music_id()=="remix" and not sound.is_previewing(),"Equipar manualmente ativa o Remix.")
	Settings.set_value("music_volume",0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")),"A trilha respeita o volume salvo.")
	sound.preview_music("original")
	sound.stop_all()
	await create_timer(0.55,true).timeout
	check(not sound._music.playing and sound._music.stream==null,"Entrar na partida cancela fades sem reiniciar áudio.")
	sound.queue_free()
	await process_frame
	await create_timer(0.3,true).timeout
	print("Lobby/perfil/áudio 0.1.1: ",checks-failures,"/",checks," verificações aprovadas.")
	quit(1 if failures else 0)
