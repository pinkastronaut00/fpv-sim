extends RefCounted

const Inspect=preload("res://Inspection.gd")

static func key(k,pressed):
	var e=InputEventKey.new()
	e.set_meta("kiln_fixture",true)
	e.keycode=k
	e.physical_keycode=k
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

static func press(k):
	key(k,true)
	key(k,false)

static func wait_sim(g,amount):
	var start=g.state.tick
	var end=Time.get_ticks_msec()+2000
	while g.state.tick<start+amount and Time.get_ticks_msec()<end:
		await g.get_tree().process_frame

static func pause_and_save(g,tag:String,bad:Array):
	# Read the last live frame, exercise the actual pause key, then compress.
	# Blocking the game thread on PNG output can starve the 36 ms stream.
	var frame:Image
	var before=g.audio_skips()
	if not g.headless:
		await RenderingServer.frame_post_draw
		frame=g.get_viewport().get_texture().get_image()
	press(KEY_ESCAPE)
	if g.page!="pause" or g.player.playing or g.playback!=null:
		bad.append(tag+" capture pause")
		return
	print("DRIVE readback ",tag," skips ",g.audio_skips()-before)
	if frame:
		var code=frame.save_png(g.out_dir.path_join(tag+".png"))
		print("SHOT ",tag," ",frame.get_size()," ",code)
		if code!=OK:bad.append(tag+" image")

static func check_display(g,stage:String,cap:int,quality:int,scale:float,bad:Array):
	var fast:bool=g.page=="flight" and OS.get_name()=="Windows" and not g.headless and "--low-latency" in g.args
	var expected_quality:int=0 if fast else quality
	var expected_msaa:int=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][expected_quality]
	var view:Viewport=g.get_viewport()
	if Engine.max_fps!=(240 if fast else cap) or not is_equal_approx(view.scaling_3d_scale,minf(scale,.85) if fast else scale):
		bad.append(stage+" cap and scale")
	if view.msaa_3d!=expected_msaa or g.site.env.ssao_enabled!=(expected_quality>0):
		bad.append(stage+" render quality")
	print("DRIVE display ",stage," cap=",Engine.max_fps," scale=",view.scaling_3d_scale)

static func exercise(g):
	var bad=[]
	var cap:int=g.pilot.limit
	var quality:int=g.pilot.quality
	var scale:float=g.get_viewport().scaling_3d_scale
	check_display(g,"hangar",cap,quality,scale,bad)
	await Inspect.grab(g,g.out_dir,"hangar")
	if g.page!="home":bad.append("home")
	g.action("keys")
	press(KEY_ENTER)
	await g.get_tree().process_frame
	if g.page!="flight":bad.append("launch")
	check_display(g,"launch",cap,quality,scale,bad)
	await wait_sim(g,550)
	if not g.sampled.ready:bad.append("ready")
	press(KEY_F)
	await wait_sim(g,120)
	if not g.state.armed:bad.append("arm")
	var lift_start_skips=g.playback.get_skips()
	var at=Time.get_ticks_usec()
	var frames=Engine.get_process_frames()
	key(KEY_SPACE,true)
	await wait_sim(g,640)
	key(KEY_SPACE,false)
	print("DRIVE lift ",g.state.p," ",g.state.v," ",g.state.rpm," ",g.state.status)
	if g.state.p.y<.40:bad.append("lift")
	key(KEY_W,true)
	await wait_sim(g,130)
	key(KEY_W,false)
	await wait_sim(g,220)
	print("DRIVE pitch ",g.state.q," ",g.state.v," ",g.state.rates)
	if g.state.v.z>-.1 or g.state.q.x>-.03:bad.append("pitch")
	print("Steady audio skipped ",g.playback.get_skips()-lift_start_skips," buffers at ",g.player.stream.mix_rate," Hz")
	print("Timing ",Engine.get_process_frames()-frames," frames in ",Time.get_ticks_usec()-at," us. ",g.state.drops," drops ",g.profile)
	await pause_and_save(g,"airborne",bad)
	check_display(g,"pause",cap,quality,scale,bad)
	await g.get_tree().process_frame
	var held=g.state.tick
	await g.get_tree().create_timer(.1).timeout
	if g.page!="pause" or g.state.tick!=held:bad.append("pause")
	press(KEY_ENTER)
	await g.get_tree().create_timer(.38).timeout
	if g.page!="flight" or g.state.tick!=held or not g.sampled.ready:bad.append("resume interlock")
	check_display(g,"resume",cap,quality,scale,bad)
	if g.player.playing:bad.append("audio during hold")
	press(KEY_F)
	await wait_sim(g,100)
	if g.state.tick==held or not g.state.armed:bad.append("re-arm")
	if not g.player.playing:bad.append("audio missing after hold")
	press(KEY_F)
	await wait_sim(g,60)
	if g.state.armed:bad.append("disarm")
	var old_playback=g.playback
	var old_skips=g.audio_skips()
	var start=Time.get_ticks_usec()
	press(KEY_R)
	var reset_us=Time.get_ticks_usec()-start
	if not g.player.playing or not g.playback or g.playback==old_playback or g.audio_skips()<old_skips:bad.append("reset audio lifecycle")
	if g.state.armed or g.state.tick or g.state.elapsed or g.state.v.length()>.00001 or g.state.rpm!=Vector4.ZERO or reset_us>1000000:bad.append("reset")
	print("DRIVE reset ",reset_us," us, ",g.state.p)
	await wait_sim(g,340)
	print("Steady audio available ",g.playback.get_frames_available(),", skips ",g.playback.get_skips())
	print("DRIVE audio ",AudioServer.get_driver_name()," ",g.player.playing," skip ",g.playback.get_skips()," sent ",g.audio_frames," peak ",g.audio_peak," space ",g.playback.get_frames_available()," rejected ",g.rejected_buffers)
	if not g.player.playing or g.audio_frames<24000 or g.audio_peak<.01 or g.rejected_buffers>0:bad.append("audio")
	await pause_and_save(g,"reset",bad)
	g.pilot.input="radio"
	g.radio_active=false
	press(KEY_R)
	if g.page!="pause":bad.append("USB reset bypass")
	g.pilot.input="keys"
	g.action("back")
	if g.page!="home":bad.append("menu")
	if g.site.failures.size():bad.append("map")
	check_display(g,"return",cap,quality,scale,bad)
	var saved=preload("res://Profiles.gd").new()
	if not saved.restore() or saved.global_settings.limit!=cap or saved.global_settings.quality!=quality:
		bad.append("persisted display settings")
	print("KILN_DRIVE ","PASS" if bad.is_empty() else str(bad))
	g.get_tree().quit(0 if bad.is_empty() else 4)
