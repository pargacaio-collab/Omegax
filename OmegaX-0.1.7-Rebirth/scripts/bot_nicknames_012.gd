class_name BotNicknames012
extends RefCounted
const FIRST := ["Shadow","Kuro","Dark","Luan","Ghost","Vini","Raptor","Purple","N1ght","Zero","Tropa","Caio","Lua","Nexus","Biel","Fox","Rafa","NoScope","Zin","Wolf","Kira","Dudu","Lipe","Ninja","Storm","Akira","Mika","Icaro","Loki","Brabo","Rush","Dante"]
const LAST := ["X","BR","FPS","Rush","Zin","Storm","Nexus","Wolf","Plays","K7","GG","Prime","Void","Bolt","Ace","7"]
static func generate(rng: RandomNumberGenerator,used: Dictionary) -> String:
	for attempt in 256:
		var nick:=str(FIRST[rng.randi_range(0,FIRST.size()-1)])+str(LAST[rng.randi_range(0,LAST.size()-1)])
		if rng.randf()<.65:nick+=str(rng.randi_range(1,999))
		if not used.has(nick.to_lower()):used[nick.to_lower()]=true;return nick
	var serial:=used.size()+1
	var nick: String="OmegaRush"+str(serial)
	while used.has(nick.to_lower()):serial+=1;nick="OmegaRush"+str(serial)
	used[nick.to_lower()]=true
	return nick
