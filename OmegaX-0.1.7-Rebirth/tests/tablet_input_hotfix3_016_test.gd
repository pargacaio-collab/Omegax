extends SceneTree
func _initialize():call_deferred("run")
func run():
 var profile=preload("res://scripts/profile_009.gd")
 profile.create_nick("TabletCheck3")
 root.size=Vector2i(1600,1000)
 var launcher=load("res://scenes/launcher.tscn").instantiate()
 root.add_child(launcher)
 await process_frame
 launcher.open_online_lobby()
 await process_frame
 var normal:Button=launcher.find_child("OpenEmotes",true,false)
 var online:Button=launcher.find_child("OpenEmotesOnline",true,false)
 assert(normal.custom_minimum_size==online.custom_minimum_size)
 assert(normal.get_theme_font_size("font_size")==online.get_theme_font_size("font_size"))
 assert(normal.get_theme_stylebox("normal").bg_color==online.get_theme_stylebox("normal").bg_color)
 var center:=online.get_global_rect().get_center()
 var down:=InputEventScreenTouch.new();down.index=0;down.position=center-Vector2(24,0);down.pressed=true
 launcher._input(down)
 var up:=InputEventScreenTouch.new();up.index=0;up.position=center+Vector2(24,0);up.pressed=false
 launcher._input(up)
 assert(is_instance_valid(launcher._emote_selector) and launcher._emote_selector.visible)
 launcher.queue_free()
 await process_frame
 root.get_node("Session").leave_room()
 await create_timer(.25).timeout
 print("HOTFIX3_TABLET_BUTTON_TOUCH 4/4")
 quit()
