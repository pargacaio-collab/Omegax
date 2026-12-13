extends Control
## Original vector banner: shallow cut ribbon, oversized X and bounded line sparks.
var victory := true
var intro := 1.0
var clock := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _shape(points: Array, color: Color) -> void:
	var polygon := PackedVector2Array()
	for point: Vector2 in points: polygon.append(point * size)
	draw_colored_polygon(polygon, color)

func _line(points: Array, color: Color, width: float = 1.0) -> void:
	var line := PackedVector2Array()
	for point: Vector2 in points: line.append(point * size)
	draw_polyline(line, color, width, true)

func _draw() -> void:
	if not victory: return
	var pulse := 0.93 + sin(clock * 1.45) * 0.07
	# The large split X is visible above and below the word's silhouette.
	_shape([Vector2(.355,-.14),Vector2(.433,-.14),Vector2(.650,1.14),Vector2(.571,1.14)],Color(.32,.065,.55,.74))
	_shape([Vector2(.602,-.14),Vector2(.683,-.14),Vector2(.444,1.14),Vector2(.363,1.14)],Color(.39,.09,.66,.62))
	_line([Vector2(.371,0),Vector2(.542,1)],Color(.73,.30,1,.42),1.2)
	_line([Vector2(.659,0),Vector2(.473,1)],Color(.65,.23,.93,.36),1.2)
	# Asymmetrical dart ends and an inclined main ribbon, with deliberate inset facets.
	_shape([Vector2(.0,.31),Vector2(.087,.292),Vector2(.063,.79),Vector2(.0,.84),Vector2(.026,.56)],Color(.21,.035,.39,.90))
	_shape([Vector2(.914,.22),Vector2(1,.20),Vector2(.974,.49),Vector2(1,.74),Vector2(.895,.76)],Color(.25,.045,.46,.94))
	_shape([Vector2(.042,.325),Vector2(.945,.225),Vector2(.981,.307),Vector2(.950,.736),Vector2(.061,.842),Vector2(.029,.758)],Color(.30,.055,.52,.94))
	_shape([Vector2(.054,.345),Vector2(.934,.246),Vector2(.963,.316),Vector2(.934,.719),Vector2(.071,.819),Vector2(.047,.75)],Color(.17,.025,.34,.99))
	_shape([Vector2(.057,.346),Vector2(.934,.248),Vector2(.963,.316),Vector2(.954,.431),Vector2(.051,.533)],Color(.25,.045,.46,.66))
	_line([Vector2(.046,.328),Vector2(.945,.227),Vector2(.976,.302)],Color(.75,.34,1,.82*pulse),1.6)
	_line([Vector2(.064,.839),Vector2(.95,.735),Vector2(.968,.53)],Color(.51,.15,.94,.88*pulse),1.6)
	# Fine broken speed traces never cover the captions or invade the controls.
	for side: float in [-1.0,1.0]:
		var origin := .5 + side * .36
		for index in 3:
			var y := .19 + float(index) * .31
			var offset := float(index % 2) * .018
			_line([Vector2(origin+side*.02,y),Vector2(origin+side*(.08+offset),y-.018)],Color(.73,.30,1,.45-float(index)*.06),1.1)
	for index in 10:
		var phase := fmod(float(index)*.127+clock*.013,1.0)
		var at := Vector2(.07+phase*.86,.10 if index%2==0 else .92)
		var alpha := (.18+.26*pow(sin(float(index)+clock*.7),2))*pulse
		draw_circle(at*size,1.0 if size.y<180 else 1.5,Color(.87,.59,1,alpha))
	var impact := pow(1.0-clampf(intro,0,1),3)
	if impact > .01:
		_line([Vector2(.03,.84),Vector2(.97,.23)],Color(.95,.76,1,impact*.78),2.5)
