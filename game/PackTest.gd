extends RefCounted
## Synthetic keyboard check, called only after the isolated --drive profile gate.
const Driver=preload("res://PilotTest.gd")
const Inspect=preload("res://Inspection.gd")

static func exercise(g):
	var bad=[]
	g.action("keys")
	Driver.press(KEY_B)
	for key in g.Fleet.WHOOP_ORDER:
		Driver.press(KEY_B)
		if key==g.Fleet.WHOOP_ORDER[0]:
			await Inspect.grab(g,g.out_dir,"aircraft-list")
		g.action("fleet/"+key)
		if not g.spec.get("whoop",false) or g.aircraft.class_id!=key:
			bad.append(key)
	Driver.press(KEY_ESCAPE)
	Driver.press(KEY_M)
	g.select_location(g.World.KEYS.find("House"))
	await g.get_tree().process_frame
	if g.World.KEYS[g.location]!="House" or not g.site.failures.is_empty():
		bad.append("House")
	await Inspect.grab(g,g.out_dir,"house-map")
	Driver.press(KEY_ENTER)
	await Driver.wait_sim(g,550)
	if g.page!="flight" or not g.sampled.ready:
		bad.append("launch")
	Driver.press(KEY_T)
	Driver.press(KEY_RIGHT)
	Driver.press(KEY_UP)
	Driver.press(KEY_F)
	await Driver.wait_sim(g,120)
	if not g.state.armed:bad.append("arm")
	var floor_y=g.state.p.y
	Driver.press(KEY_C)
	Driver.key(KEY_SPACE,true)
	await Driver.wait_sim(g,380)
	Driver.key(KEY_SPACE,false)
	Driver.press(KEY_C)
	var count=g.trail_clip.poses.size()
	if g.state.p.y<=floor_y+.04:bad.append("lift")
	if g.trail_clip.ms!=[6,13] or count<375 or g.trail_clip.status!="finished":
		bad.append("capture")
	Driver.press(KEY_T)
	Driver.press(KEY_V)
	if g.trail_world.mode!=1 or g.trail_clip.size_index!=2:bad.append("pairs")
	Driver.press(KEY_LEFT)
	if g.trail_world.intervals!=[5,13] or g.trail_clip.poses.size()!=count:
		bad.append("re-spacing")
	print("PACK ",g.aircraft.name," poses ",count," altitude ",g.state.p.y," cap ",Engine.max_fps)
	await Inspect.grab(g,g.out_dir,"house-flight")
	Driver.press(KEY_R)
	if g.trail_clip.poses.size()!=count:bad.append("reset")
	print("KILN_DRIVE ","PASS" if bad.is_empty() else str(bad))
	g.get_tree().quit(0 if bad.is_empty() else 4)
