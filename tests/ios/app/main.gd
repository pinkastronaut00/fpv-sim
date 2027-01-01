extends Node3D

var sticks = preload("res://sticks.gd").new()
var camera := Camera3D.new()
var hud := Control.new()
var rx = preload("res://transmitter.gd").new()
var menu = preload("res://radio_menu.gd").new()
var use_radio := false
var radio_clock := -1
var pilot
var status := "Starting"
var credit := 0
var last := 0
var flights := 0
var demo := false
var elapsed := 0
var peak := 0.0
var worst := 0
var captured := false
var initialized := false
var pose := Vector3.ZERO

func _ready():
	add_child(camera)
	camera.near = .025
	camera.fov = 92
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("78bbdc")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	sky.ambient_light_energy = .72
	camera.environment = sky
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-30,0)
	add_child(sun)
	for x in range(-3,4):
		for z in range(-4,3):
			box(Vector3(24*x,-.25,24*z),Vector3(24,.5,24),"426458" if (x+z)%2 else "47685a")
	for i in range(1,18):
		box(Vector3(0,.008,-i*4),Vector3(.16,.01,1.5),"e4c575")
	for i in range(-12,13):
		box(Vector3(i*5,.002,0),Vector3(.036,.004,140),"94aa87")
		box(Vector3(0,.002,i*5),Vector3(140,.004,.036),"94aa87")
	for i in 8:
		var z := -8.0 - i*9
		var x := sin(i*.9)*4
		for side in [-1,1]:
			box(Vector3(x+side*2,2,z),Vector3(.24,4,.4),"ff693d")
			box(Vector3(side*(13+i%3),3,z),Vector3(4,6,5),"385268")
		box(Vector3(x,4,z),Vector3(4.25,.28,.42),"ffdf87")
	add_child(hud)
	hud.draw.connect(draw_hud)
	get_viewport().size_changed.connect(layout)
	layout()
	var config := ConfigFile.new()
	if config.load("user://practice.cfg") == OK:
		flights = config.get_value("practice","starts",0)
	flights += 1
	config.set_value("practice","starts",flights)
	if config.save("user://practice.cfg") != OK:
		status = "Save failed"
		return
	var file := FileAccess.open("user://pilot.gdextension",FileAccess.WRITE)
	file.store_string('[configuration]\nentry_symbol="kiln_init"\ncompatibility_minimum="4.8"\n[libraries]\nios.arm64="res://Pilot.dylib"\n')
	file.close()
	if GDExtensionManager.load_extension("user://pilot.gdextension") != OK:
		status = "Native controller unavailable"
		return
	pilot = ClassDB.instantiate("KilnPilot")
	rx.setup()
	hud.add_child(menu)
	menu.setup(self)
	menu.arrange(sticks.bounds)
	menu.hide()
	initialized = true
	restart()
	demo = OS.get_environment("KILN_DEMO") == "1"
	if demo:
		sticks.paused = false
	record("start")
	if initialized and OS.get_environment("KILN_CHECK") == "1":
		if preload("res://check.gd").new().run(self):
			record("gestures")
			if preload("res://radio_check.gd").new().run(self):
				record("radio")
				snapshot("setup")
	elif not demo:
		open_radio()

func open_radio():
	use_radio = true
	sticks.paused = true
	restart()
	menu.show()

func begin_radio():
	use_radio = true
	menu.hide()
	sticks.paused = false
	restart()

func _exit_tree():
	if rx.gate != null:
		rx.disconnect_radio()
	pilot = null

func box(p: Vector3, size: Vector3, tint: String):
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	shape.material = mat
	node.mesh = shape
	node.position = p
	add_child(node)

func layout():
	var rect := get_viewport().get_visible_rect()
	hud.size = rect.size
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var screen := Vector2(DisplayServer.screen_get_size())
	if safe.has_area() and screen.x >= screen.y:
		safe = Rect2(safe.position*rect.size/screen,safe.size*rect.size/screen)
		rect = rect.intersection(safe)
	sticks.layout(rect.grow(-8))
	if initialized:
		menu.arrange(sticks.bounds)
		restart()

func restart():
	rx.interrupt()
	sticks.stop()
	credit = 0
	elapsed = 0
	peak = 0.0
	last = Time.get_ticks_usec()
	initialized = pilot.restart()
	captured = false
	status = "DISARMED" if initialized else "Controller reset failed"
	camera.position = Vector3(0,.16,0)
	camera.rotation_degrees = Vector3(12,0,0)
	hud.queue_redraw()

func _notification(what):
	if initialized and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		demo = false
		rx.disconnect_radio()
		if use_radio:
			menu.show()
		sticks.paused = true
		restart()
		record("suspended")
	if initialized and what == NOTIFICATION_APPLICATION_RESUMED:
		sticks.paused = true
		restart()
		record("resumed")

func _input(event):
	if not initialized:
		return
	if menu.visible:
		return
	if use_radio:
		if event is InputEventScreenTouch and event.pressed:
			if sticks.buttons[2].has_point(event.position):
				open_radio()
			elif sticks.buttons[1].has_point(event.position) or sticks.buttons[0].has_point(event.position):
				restart()
		return
	if event is InputEventScreenTouch:
		if sticks.paused and event.pressed and sticks.buttons[1].has_point(event.position):
			open_radio()
			return
		demo = false
		var action = sticks.touch(event.index,event.position,event.pressed,event.canceled)
		if action != "":
			restart()
			if action == "cancel" and initialized:
				status = "Touch interrupted   •   Tap FLY to restart"
		hud.queue_redraw()
	elif event is InputEventScreenDrag:
		sticks.drag(event.index,event.position)

func _process(_delta):
	var now := Time.get_ticks_usec()
	var span := now-last
	last = now
	# A late radio poll can clear the arm state on the same stalled frame.
	var overrun: bool = initialized and not sticks.paused and span > 100000 and sticks.armed and not demo
	if initialized and use_radio:
		var stamp := radio_clock if radio_clock >= 0 else Time.get_ticks_msec()
		rx.sample_radio(stamp,not sticks.paused,sticks.ready)
		if menu.visible:
			menu.refresh()
		if sticks.armed and not rx.radio_armed and not overrun:
			restart()
			return
		sticks.armed = rx.radio_armed
		sticks.axes = rx.sticks if rx.radio_armed else Vector4.ZERO
	if not initialized or sticks.paused:
		hud.queue_redraw()
		return
	if overrun:
		sticks.paused = true
		restart()
		if use_radio:
			menu.show()
		record("overrun")
		return
	credit += span if demo else mini(span,100000)
	var ticks := mini(100, int(credit / 1000))
	if demo:
		# Split batches at synthetic input edges, regardless of frame duration.
		for boundary in [400,600,900,1600]:
			if elapsed < boundary:
				ticks = mini(ticks,boundary-elapsed)
				break
	credit -= ticks * 1000
	if ticks < 1:
		return
	if demo:
		if elapsed >= 400 and sticks.ready:
			sticks.armed = true
		if elapsed >= 600:
			sticks.axes.w = .45 if elapsed < 900 else .27
	var result: Array = pilot.advance(ticks,sticks.axes,sticks.armed)
	worst = maxi(worst,Time.get_ticks_usec()-now)
	if result.is_empty():
		sticks.paused = true
		restart()
		if use_radio:
			menu.show()
		status = "Flight interrupted"
		return
	elapsed += ticks
	pose = result[0]
	peak = maxf(peak,pose.y)
	camera.position = pose + Vector3.UP*.095
	camera.quaternion = result[1] * Quaternion(Vector3.RIGHT,deg_to_rad(12))
	sticks.ready = result[5]
	status = "%s   %.1f V   %.1f m   %d ms" % ["ARMED" if result[2] else "SAFE",result[3],pose.y,result[4]]
	if demo and elapsed >= 1600 and result[2] and peak > 1 and not captured:
		captured = true
		record("flight")
		snapshot("range")
		sticks.paused = true
		demo = false
		sticks.stop()
		initialized = pilot.restart()
		status = "K5   /   DEMO COMPLETE   /   %.1f m   /   %d ms" % [peak,elapsed]
	hud.queue_redraw()

func snapshot(label: String):
	if OS.get_name() != "iOS":
		return
	# The first frame on cold launch can still be the splash screen.
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image != null:
		if image.save_png("user://"+label+".png") == OK:
			record(label+"_rendered")

func record(event: String):
	var f := FileAccess.open("user://"+event+".json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"event":event,"launch":flights,"ticks":elapsed,"peak":peak,"max_batch_us":worst,"armed":sticks.armed,"paused":sticks.paused,"ok":initialized}))
	f.close()

func draw_hud():
	var font := ThemeDB.fallback_font
	var r: float = sticks.radius
	var fs := maxi(13,int(r*.19))
	var c: Vector2 = sticks.bounds.get_center()
	if menu.visible:
		hud.draw_rect(sticks.bounds,Color("112537eb"))
		hud.draw_string(font,Vector2(0,c.y-r*1.4),"KILN   /   K5     /     WI-FI RADIO",HORIZONTAL_ALIGNMENT_CENTER,hud.size.x,fs*2)
		return
	if use_radio:
		hud.draw_string(font,Vector2(0,sticks.bounds.end.y-fs*2.6),rx.summary(),HORIZONTAL_ALIGNMENT_CENTER,hud.size.x,fs)
	for i in range(0 if use_radio else 2):
		var p: Vector2 = sticks.centers[i]
		hud.draw_circle(p,r,Color(0,0,0,.23))
		hud.draw_arc(p,r,0,TAU,64,Color.WHITE,2,true)
		var axis := Vector2(sticks.axes.z,1-2*sticks.axes.w) if i==0 else Vector2(sticks.axes.x,-sticks.axes.y)
		hud.draw_circle(p+axis*r,r*.14,Color("ffcd67"))
	for i in 3:
		var b: Rect2 = sticks.buttons[i]
		hud.draw_rect(b.grow(-3),Color("122735dd"))
		var arm_title := "WAIT"
		if sticks.armed:
			arm_title = "DISARM"
		elif sticks.ready and not sticks.paused:
			arm_title = "ARM" if sticks.axes.length() < .03 else "CENTER"
		var title = [arm_title,"RESET","FLY" if sticks.paused else "PAUSE"][i]
		if use_radio:
			title = ["STOP","RESET","MENU"][i]
		elif sticks.paused and i == 1:
			title = "RADIO"
		hud.draw_string(font,Vector2(b.position.x,b.get_center().y+fs*.32),title,HORIZONTAL_ALIGNMENT_CENTER,b.size.x,fs)
	hud.draw_string(font,Vector2(0,sticks.bounds.end.y-fs),status,HORIZONTAL_ALIGNMENT_CENTER,hud.size.x,fs)
	hud.draw_line(c-Vector2(12,0),c+Vector2(12,0),Color.WHITE,2)
	if sticks.paused and not captured:
		hud.draw_string(font,Vector2(0,c.y-r*.48),"KILN   /   K5     •     ACRO",HORIZONTAL_ALIGNMENT_CENTER,hud.size.x,int(fs*1.45))
