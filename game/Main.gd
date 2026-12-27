extends Node3D

const Parts=preload("res://catalog/Catalog.gd")
const Fleet=preload("res://catalog/Fleet.gd")
const Profiles=preload("res://Profiles.gd")
const World=preload("res://site/World.gd")
const Boundary=preload("res://site/Boundary.gd")
const Inspect=preload("res://Inspection.gd")
const Studio=preload("res://Studio.gd")
const Delay=preload("res://video/Delay.gd")
const Deck=preload("res://Deck.gd")
const BUILD="1.6.0"
const BuildEdit=preload("res://aircraft/BuildEdit.gd")
const Kit=preload("res://catalog/Kit.gd")
var part_review=preload("res://PartReview.gd").new()
const Day=preload("res://site/Day.gd")
const WindConfig=preload("res://world/WindConfig.gd")
const UdpJoystick=preload("res://input/UdpJoystick.gd")
const RemoteFleet=preload("res://mp/RemoteFleet.gd")
const Match=preload("res://aircraft/Match.gd")
const Modes=preload("res://aircraft/ModesView.gd")
const StickMenu=preload("res://aircraft/StickMenu.gd")
var match_view=preload("res://MatchView.gd").new()
var stick_menu=StickMenu.new()
var aux_position=1000
const VOLUMES=[0,15,30,45,60,75,90,100]
const CAPS=[60,90,120,144,165,240,0]
const LOW_LATENCY_CAP=240
const LOW_LATENCY_SCALE=.85
const WINDS=[0.,2.,5.,9.]
var saves=Profiles.new()
var copy_error=""
var tune_apply_failed=false
# Optional Issue #4 live flight tracer (Nathan / pinkastronaut00). Loaded only
# when both trail scripts ship; otherwise every path below is a no-op.
const TRAIL_CAPTURE_PATH="res://video/TrailCapture.gd"
const TRAIL_WORLD_PATH="res://video/TrailWorld.gd"
var trail_clip=null
var trail_world=null
var trail_status=""
var trail_dimensions=Vector2.ZERO
var tuning=preload("res://Tuning.gd").new()
var workshop=preload("res://Workshop.gd").new()
var map=preload("res://Map.gd").new()
var demo=preload("res://FlightDemo.gd").new()
var practice=preload("res://practice/Practice.gd").new()
var race=preload("res://race/RaceController.gd").new()
var inspection
var core=KilnCore.new()
var site
var camera
var studio
var remote_fleet
var deck
var shade
var feed
var glyphs
var player
var playback
var retired_skips=0
var audio_frames=0
var audio_peak=0.
var rejected_buffers=0
var page="boot"
var pilot:Dictionary
var aircraft:Dictionary
var spec:Dictionary
var state:Dictionary
var rx={}
var fc={}
var sampled={"armed":false,"ready":false,"bound":false,"status":"Center sticks","sticks":Vector4.ZERO}
var location=0
var review_light=-1
var last_pad={}
var pad_save_warning=""
var pad_index=0
var preview_clock=0.
var arm_edge=false
var turtle_key:=false
var arm_repeated=false
var armed_once=false
var lifting=false
var resume_throttle_hint=false
var pending_hold=false
var last_msec=0
var last_us=0
var keys=Vector4.ZERO
var osd_clock=0.
var osd_first_tick=0
var note=""
var note_until=0
var headless=false
var low_latency=false
var normal_render_scale=1.
var auto_mode=false
var scripted_keys={}
var active_window=true
var args=OS.get_cmdline_user_args()
var out_dir=OS.get_environment("KILN_SHOTS")
var trace=[]
var radio_active=false
var udp:UdpJoystick=UdpJoystick.new()
var udp_active:bool=false
var _udp_stamp:int=-1
var _udp_ready_for_key:bool=false
var _udp_key_pending:bool=false
var profile={"core_us":0,"sound_us":0,"osd_us":0,"frames":0}
var slot=0
var origin_page="home"
var hovering=0.
var last_state_fresh=false
var flight_clock=0.

func _ready():
	headless=DisplayServer.get_name()=="headless"
	low_latency=not headless and OS.get_name()=="Windows" and "--low-latency" in args
	if low_latency:normal_render_scale=get_viewport().scaling_3d_scale
	var practice_test=preload("res://practice/PracticeTest.gd").new() if "--test-practice" in args else null
	if practice_test and not practice_test.approved(self):
		set_process(false)
		print("KILN_QA_PROFILE_REQUIRED Use a new isolated practice test directory.")
		get_tree().quit(8)
		return
	var parts_test=preload("res://PartsTest.gd").new() if "--test-parts" in args else null
	if parts_test and not parts_test.approved(self):
		set_process(false)
		print("KILN_QA_PROFILE_REQUIRED Use a new isolated parts test directory.")
		get_tree().quit(8)
		return
	var light_test=preload("res://LightTest.gd").new() if "--test-light" in args else null
	if light_test and not light_test.approved(self):
		set_process(false)
		print("KILN_QA_PROFILE_REQUIRED Use a new isolated lighting test directory.")
		get_tree().quit(8)
		return
	var controller_test=preload("res://ControllerTest.gd").new() if "--test-controller" in args else null
	if controller_test and not controller_test.approved(self):
		set_process(false)
		print("KILN_QA_PROFILE_REQUIRED Use a new isolated controller test directory.")
		get_tree().quit(8)
		return
	var delay_test=preload("res://video/DelayTest.gd").new() if "--test-delay" in args else null
	if delay_test and not delay_test.fresh(self):
		set_process(false)
		print("KILN_DELAY Use tools/run.py with a fresh isolated profile.")
		get_tree().quit(8)
		return
	if delay_test:
		for option in args:
			if option.begins_with("--location="):
				set_process(false)
				print("KILN_INVALID_LOCATION The delay check starts in Northbank and covers all maps. Omit --location.")
				get_tree().quit(2)
				return
	auto_mode=out_dir!="" or headless
	if auto_mode and not headless:
		get_window().set_flag(Window.FLAG_NO_FOCUS,true)
		get_window().set_flag(Window.FLAG_MOUSE_PASSTHROUGH,true)
	set_process(false)
	# Test switches must never drive the pilot's normal hangar. In particular,
	# the UI tour changes controller modes and the keyboard test changes input.
	for option in ["--test-maps","--tour","--drive","--app-session","--app-check","--settings-write","--settings-read","--app-read","--test-lines","--benchmark","--film","--video","--shots","--models"]:
		if option in args and not preload("res://SetupTest.gd").new().isolated(self):
			print("KILN_QA_PROFILE_REQUIRED Use tools/run.py with an isolated local test directory.")
			get_tree().quit(8)
			return
	var block=core.lock_profile(OS.get_user_data_dir())
	if block!="":
		saves.allow_write=false
		print("KILN_PROFILE_BLOCKED ",block)
		if not headless:
			var guard=preload("res://HangarNotice.gd").new()
			add_child(guard)
			guard.present(block)
			if auto_mode:
				await Inspect.grab(self,out_dir,"blocked")
		if auto_mode:get_tree().quit(9)
		return
	if "--checks" in args:
		get_tree().quit(preload("res://Checks.gd").run(core))
		return
	if "--app-check" in args and not out_dir.is_empty():
		await preload("res://AppTest.gd").serve(self)
		return
	if "--settings-read" in args or "--app-read" in args:
		preload("res://SetupTest.gd").new().read_back(self)
		return
	# An isolated map rehearsal can build the real scene graph with the
	# headless display driver. Ordinary geometry checks never open a pilot.
	var map_review="--test-maps" in args
	var scene_view=not headless or map_review or delay_test!=null or controller_test!=null or light_test!=null or parts_test!=null or practice_test!=null
	if scene_view and "--shots" not in args and "--models" not in args:
		saves.restore()
		pilot=saves.global_settings
		location=World.for_pad(pilot.pad)
	if auto_mode and (headless or "--shots" in args or "--film" in args or "--benchmark" in args or "--video" in args):
		var selected=false
		for arg in args:
			if not arg.begins_with("--location="):continue
			location=World.KEYS.find(arg.trim_prefix("--location="))
			if selected or location<0:
				print("KILN_INVALID_LOCATION Use one of ",World.KEYS)
				get_tree().quit(2)
				return
			selected=true
	var site_notice=""
	# The optional render override belongs only to this isolated process.
	# It must not become a pilot preference when saving a pad or a tune.
	for option in args:
		if not option.begins_with("--sky="):continue
		var index=Day.CODES.find(option.trim_prefix("--sky="))
		if index<0 or review_light>=0 or not auto_mode or not preload("res://SetupTest.gd").new().isolated(self):
			print("KILN_INVALID_SKY Use tools/run.py and one of ",Day.CODES)
			get_tree().quit(2)
			return
		review_light=index
	site=World.new()
	site.initial_light=light_setting()
	var loaded=site.build(core,scene_view,location)
	if not loaded and not auto_mode and location!=0:
		# Keep other locations available even if a saved location cannot
		# load. Never substitute a different site in an automated check.
		site_notice=World.NAMES[location]+" unavailable. Opened Northbank Works."
		site.free()
		site=World.new()
		site.initial_light=light_setting()
		location=0
		loaded=site.build(core,true,location)
		if loaded:pilot.pad=site.meta.pads[0][0]
	if not loaded:
		site.free()
		print("KILN_SITE_FAILED ",World.KEYS[location])
		if auto_mode:
			get_tree().quit(2)
		else:
			var guard=preload("res://HangarNotice.gd").new()
			add_child(guard)
			guard.present("Could not load the flight area. Keep Kiln.exe, Kiln.pck and both DLLs together in the original build folder.","MAPS")
		return
	add_child(site)
	if not scene_view:
		get_tree().quit(0 if site.failures.is_empty() else 3)
		return
	camera=Camera3D.new()
	camera.near=.012
	camera.far=World.sight_range(location)
	add_child(camera)
	camera.current=true
	if "--models" in args and auto_mode:
		await Inspect.models(self,site,camera)
		get_tree().quit(0)
		return
	if "--shots" in args:
		await Inspect.capture(self,site,camera)
		get_tree().quit(0 if site.failures.is_empty() else 3)
		return
	for i in site.meta.pads.size():
		if site.meta.pads[i][0]==pilot.pad:
			pad_index=i
			break
	if pilot.pad!=site.meta.pads[pad_index][0]:
		pilot.pad=site.meta.pads[pad_index][0]
		site_notice="Saved pad unavailable. Selected "+site.meta.pads[pad_index][1]+"."
	studio=Studio.new()
	add_child(studio)
	remote_fleet=RemoteFleet.new()
	remote_fleet.name="RemoteFleet"
	add_child(remote_fleet)
	var hud=CanvasLayer.new()
	add_child(hud)
	feed=preload("res://video/LiveFeed.gd").new()
	hud.add_child(feed)
	glyphs=TextureRect.new()
	glyphs.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	glyphs.stretch_mode=TextureRect.STRETCH_SCALE
	glyphs.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(glyphs)
	glyphs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyphs.visible=false
	shade=ColorRect.new()
	shade.material=ShaderMaterial.new()
	shade.material.shader=preload("res://Interface.gdshader")
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deck=Deck.new()
	deck.sim=self
	hud.add_child(deck)
	deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tuning.attach(self)
	workshop.attach(self)
	map.attach(self)
	demo.attach(self)
	practice.attach(self)
	race.attach(self)
	_setup_audio()
	if auto_mode:AudioServer.set_bus_mute(0,true)
	apply_display()
	refresh_radio()
	rebuild()
	studio.pose(preview_clock,false)
	navigate("home")
	# A root Window close must follow the same save checks as the Quit button.
	# Keep Godot's default behaviour on startup and profile-blocked screens.
	get_tree().auto_accept_quit=false
	if site_notice!="":notify(site_notice)
	if saves.warning!="":notify(saves.warning)
	if not auto_mode and pilot.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	set_process(true)
	print("KILN_READY ",BUILD," | ",saves.active().name," | ",spec.grams," g | ",fc.version," | ",OS.get_user_data_dir())
	if practice_test:
		await practice_test.run(self)
	elif parts_test:
		await parts_test.run(self)
	elif light_test:
		await light_test.run(self)
	elif controller_test:
		await controller_test.run(self)
	elif "--test-maps" in args and auto_mode:
		await preload("res://LocationReview.gd").new().test(self)
	elif "--tour" in args:
		await tour()
	elif "--drive" in args and "--flight-pack" in args:
		await preload("res://PackTest.gd").exercise(self)
	elif "--drive" in args:
		await preload("res://PilotTest.gd").exercise(self)
	elif "--app-session" in args and auto_mode:
		await preload("res://AppTest.gd").session(self)
	elif "--settings-write" in args and auto_mode:
		await preload("res://SetupTest.gd").new().write(self)
	elif "--video" in args and auto_mode:
		await preload("res://SetupTest.gd").new().video(self)
	elif delay_test:
		await delay_test.run(self)
	elif "--test-lines" in args and auto_mode:
		await preload("res://FlightReview.gd").new().test(self)
	elif "--benchmark" in args and auto_mode:
		await preload("res://FlightReview.gd").new().benchmark(self)
	elif "--film" in args and auto_mode:
		await preload("res://Film.gd").new().capture(self)

func configure_udp():
	if not udp.set_bindings(pilot.get("udp_arm",1),pilot.get("udp_flight_mode",1),pilot.get("udp_turtle",0)):
		udp.stop()
		udp_active=false
		if pilot.input=="udp":radio_active=false
		return
	if not out_dir.is_empty():
		udp.stop()
		udp_active=false
		return
	var mode:String=UdpJoystick.normalize_mode(pilot.get("udp_mode","off"))
	var port:int=UdpJoystick.normalize_port(pilot.get("udp_port",UdpJoystick.DEFAULT_PORT))
	udp.configure(mode,port)
	if pilot.input=="udp":
		udp.poll()
		udp_active=udp_ready()
		radio_active=udp_active
	else:
		udp_active=false

func refresh_radio():
	# Export checks and footage use isolated keyboard or scripted sticks.
	# Keep USB enumeration out of these runs even if a radio is plugged in.
	if not out_dir.is_empty():
		rx=core.receiver("snapshot","",0)
		udp.stop()
		udp_active=false
		radio_active=false
		return
	configure_udp()
	if pilot.input=="udp":
		rx=core.receiver("snapshot","",0)
		if not udp.is_listening() and not udp.bind_error.is_empty():notify(udp.bind_error)
		return
	var handle=DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	rx=core.receiver("scan","",handle)
	if pilot.radio!="":rx=core.receiver("load",pilot.radio,0)
	radio_active=pilot.input=="radio" and rx.calibrated
	if pilot.input=="radio" and not radio_active:notify("Radio unavailable. Reconnect or select keyboard.")

func update_radio(command:String) -> bool:
	rx=core.receiver(command,"",1)
	var committed=rx.ok and rx.calibrated and command in ["hold","capture","bind","unbind"]
	if committed:
		pilot.radio=rx.preset
		pilot.input="radio"
		notify(rx.status)
	radio_active=pilot.input=="radio" and rx.calibrated
	return committed

func usb_mode_action(command:String):
	if page!="radio" or pilot.input=="udp" or not saves.allow_write:return
	if not (active_window or auto_mode) or not rx.get("calibrated",false) or rx.calibrating:return
	if rx.get("checking",false) or rx.get("checked",false) or rx.get("center_hint","")!="":return
	var previous:String=rx.preset
	var saved:String=pilot.radio
	var source:String=pilot.input
	rx=core.receiver(command,"",1)
	if not rx.ok or not rx.calibrated or command in ["mode_low","turtle_low"]:
		radio_active=pilot.input=="radio" and rx.connected and rx.calibrated
		notify(rx.status)
		return
	pilot.radio=rx.preset
	pilot.input="radio"
	if saves.store():
		notify(rx.status)
	else:
		pilot.radio=saved
		pilot.input=source
		rx=core.receiver("load",previous,0)
		notify(saves.warning)
	radio_active=pilot.input=="radio" and rx.connected and rx.calibrated

func mode_switch_assigned() -> bool:
	if pilot.input=="udp":return udp.mode_required()
	return pilot.input=="radio" and rx.get("mode_bound",false)

func turtle_switch_assigned() -> bool:
	if pilot.input=="udp":return udp.turtle_required()
	return pilot.input=="radio" and rx.get("turtle_bound",false)

func rebuild():
	aircraft=saves.active()
	spec=Match.spec(aircraft)
	spec.motor_limit=aircraft.get("motor_limit",100)
	spec.tilt=aircraft.tilt
	spec.fov=aircraft.fov
	studio.refresh(spec.duplicate(),aircraft.accent)
	WindConfig.apply(pilot,location,spec)
	spec.max_dps=triple(aircraft.rates)*10
	spec.center_dps=triple(aircraft.center)*10
	spec.expo=triple(aircraft.expo)/100.
	Delay.configure(self)
	var path=saves.directory()
	if not saves.allow_write or spec.get("whoop",false):aircraft.controller="acro"
	fc=core.controller("close","",0)
	if aircraft.controller=="firmware" and fc.available:
		# Opening an empty directory seeds a new virtual controller. That is
		# appropriate only on the very first start of this aircraft.
		if aircraft.get("firmware_seen",false) and not FileAccess.file_exists(path.path_join("controller.eeprom")):
			notify("Missing tune. Open Controller to start a clean copy.")
		elif not DirAccess.dir_exists_absolute(path) and DirAccess.make_dir_recursive_absolute(path)!=OK:
			notify("Could not open this aircraft’s storage.")
		else:
			var had_eeprom=FileAccess.file_exists(path.path_join("controller.eeprom"))
			fc=core.controller("open",path,int(spec.hd))
			tune_apply_failed=false
			if fc.ok and fc.active:
				if not had_eeprom:
					var tune=Fleet.cli_script(aircraft.get("class_id","freestyle5"))
					if not tune.is_empty():
						var applied=core.controller("apply",tune,0)
						if applied.ok and applied.active:fc=applied
						else:tune_apply_failed=true
				# A failed class tune leaves factory settings; do not record it as installed.
				if not tune_apply_failed:aircraft.firmware_seen=true
			else:notify("Controller unavailable. Open Controller for recovery.")
	reset_craft()
	preview_view()
	_trail_prepare()

# A controller must open and any requested changes must take effect before
# its aircraft is allowed into either generation of the hangar. These calls
# are synchronous so an unfinished copy is never offered to the pilot.
func begin_copy(fresh=false) -> bool:
	copy_error=""
	if fc.port or saves.copying() or not saves.allow_write:
		copy_error="Cannot duplicate while the hangar is busy or read only."
		return false
	core.controller("close","",0)
	if not saves.begin_copy(fresh):
		rebuild()
		copy_error="Could not duplicate aircraft. Original preserved."
		return false
	if fresh and not spec.get("whoop",false):
		saves.active().controller="firmware"
		saves.active().firmware_seen=false
	rebuild()
	if aircraft.controller=="firmware" and not fc.active:
		abort_copy()
		copy_error="Could not open the copied tune. Original preserved."
		return false
	return true

func abort_copy():
	if not saves.copying():return
	core.controller("close","",0)
	saves.abort_copy()
	rebuild()

func select_saved(index:int):
	if index==saves.index or index<0 or index>=saves.airframes.size():return
	saves.index=index
	rebuild()
	if not saves.store():notify(saves.warning)

func select_fleet(class_id:String):
	var key=Fleet.normalize_class(class_id)
	var existing=saves.find_class(key)
	if existing>=0:
		select_saved(existing)
		return
	if fc.port or saves.copying() or not saves.allow_write:
		notify("Cannot add a fleet class while the hangar is busy or read only.")
		return
	core.controller("close","",0)
	if not saves.begin_class(key):
		rebuild()
		notify("Could not add "+Fleet.info(key).name+".")
		return
	rebuild()
	if aircraft.controller=="firmware" and (not fc.active or tune_apply_failed):
		abort_copy()
		notify("Could not initialize Betaflight profile for "+Fleet.info(key).name+".")
		return
	if not commit_copy():
		notify(copy_error)
		return
	notify("Added "+aircraft.name+(" with Kiln Acro." if Fleet.is_whoop(key) else " with class-matched Betaflight profile."))

func commit_copy() -> bool:
	if not saves.copying():
		copy_error="No aircraft ready to save."
		return false
	if saves.commit_copy():return true
	# The hangar already restored its previous selection on a failed save.
	core.controller("close","",0)
	rebuild()
	copy_error="Could not save the copy. Original preserved." if saves.allow_write else saves.warning
	return false

func triple(t):
	return Vector3(t[0],t[1],t[2])

func launch_position(authored: Vector3) -> Vector3:
	# Site and practice coordinates place the stock rotor plane 72 mm above
	# the surface. Use the active collision envelope without editing the site.
	if spec.get("whoop",false):
		return authored+Vector3.UP*(float(core.telemetry().pad_offset)-.072)
	return authored+Vector3.UP*maxf(0.,spec.cg.y)

func reset_craft():
	turtle_key=false
	if trail_clip!=null and trail_clip.recording:_trail_clear()
	stick_menu.cancel()
	aux_position=1000
	clear_udp_key()
	# Do not play old motor RPM while the flight controller settles.
	var restart_audio=player!=null and player.playing
	_stop_sound()
	var pad=site.meta.pads[pad_index]
	# Latch at launch, before practice records the spec for deterministic retry.
	# Starting a race from flight can reset without rebuilding the aircraft.
	var hold_charge:bool=practice.starting and race.mode=="off" and pilot.get("infinite_battery",false)
	if hold_charge!=spec.get("infinite_battery",false):
		if hold_charge:spec.infinite_battery=true
		else:spec.erase("infinite_battery")
		core.configure(spec)
	if practice.starting:
		practice.begin(pad)
	else:
		practice.end_live()
		core.reset_pad(launch_position(site.point(pad,2)),deg_to_rad(pad[5]))
	if modes_enabled():core.select_mode(0)
	state=core.telemetry()
	feed.reset(self)
	hovering=state.hover
	if fc.active:hovering=clampf(.055+.945*hovering-.003,.08,.7)
	arm_edge=false
	arm_repeated=false
	armed_once=false
	resume_throttle_hint=false
	pending_hold=false
	lifting=false
	keys=Vector4.ZERO
	trace.clear()
	flight_clock=0.
	last_us=Time.get_ticks_usec()
	glyphs.texture=null
	osd_clock=1.
	# The virtual controller calibrates with a full 6S supply. Allow a
	# fresh voltage reading and canvas update before showing its glyphs.
	osd_first_tick=125
	if pilot.input=="udp":
		sampled=sample_udp(0.,false)
	else:
		sampled=core.sample(0.,pilot.input=="radio" and radio_active,Vector4.ZERO,false)
	if radio_active and not sampled.ok:radio_active=false
	if page=="flight":pilot_view()
	if restart_audio and not practice.failed:_start_sound()

func preview_view():
	feed.visible=false
	shade.material.set_shader_parameter("location_view",location!=0)
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.fov=48
	if location!=0:
		var view=site.meta.views[0]
		camera.fov=view[7]
		camera.position=site.point(view,1)+Vector3.UP*sin(preview_clock*.17)*.38
		camera.look_at(site.point(view,4))
		return
	var p=Vector3(45.+sin(preview_clock*.13)*3.1,12.4+cos(preview_clock*.24)*.66,69.)
	camera.position=p
	camera.look_at(Vector3(1.,9.4,7.))

func pilot_view():
	feed.project(self)
	var q=Basis(state.camera_q)
	camera.global_transform=Transform3D(q.rotated(q.x,deg_to_rad(aircraft.tilt)),state.camera_p+q*spec.camera_position)

func light_setting() -> int:
	return review_light if review_light>=0 else pilot.get("daylight",0)

func apply_display():
	Day.set_light(site,light_setting())
	apply_render_settings()
	player.volume_db=linear_to_db(maxf(.0001,pilot.volume*.01))

func apply_render_settings():
	var fast_flight:bool=low_latency and page=="flight"
	var quality:int=0 if fast_flight else pilot.quality
	Engine.max_fps=LOW_LATENCY_CAP if fast_flight else pilot.limit
	# A review may share a desktop with other GPU work. Static tests and
	# fixed-time capture can run slowly without altering the pilot settings.
	if auto_mode and "--quiet-capture" in args and "--benchmark" not in args and "--drive" not in args:
		Engine.max_fps=24 if "--app-session" in args else 10
	site.sun.directional_shadow_max_distance=[92.,156.,230.][quality]
	site.env.ssao_enabled=quality>0
	site.env.ssr_enabled=quality>0 and World.KEYS[location] in ["Tideway","Estuary"]
	get_viewport().msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
	if low_latency:
		get_viewport().scaling_3d_scale=minf(normal_render_scale,LOW_LATENCY_SCALE) if fast_flight else normal_render_scale

func _setup_audio():
	player=AudioStreamPlayer.new()
	var stream=AudioStreamGenerator.new()
	stream.mix_rate=48000
	stream.buffer_length=.036
	player.stream=stream
	add_child(player)

func audio_skips() -> int:
	return retired_skips+(playback.get_skips() if playback else 0)

func _stop_sound():
	if player:player.stop()
	if playback:
		retired_skips+=playback.get_skips()
		playback=null

func _start_sound():
	if auto_mode and "--film" in args:return
	if playback:_stop_sound()
	player.play()
	playback=player.get_stream_playback()
	_sound()

func _sound():
	if not player.playing or not playback:return
	var n=playback.get_frames_available()
	if n>0:
		var pcm=core.audio(n,48000,pilot.volume>0)
		if playback.push_buffer(pcm):
			audio_frames+=pcm.size()
			if auto_mode and not pcm.is_empty():
				for j in range(0,pcm.size(),29):audio_peak=maxf(audio_peak,pcm[j].length())
		else:rejected_buffers+=1

func notify(message:String):
	note=message
	note_until=Time.get_ticks_msec()+4300

func edit_match(id):
	if page!="match":return
	if id=="cancel":
		match_view.snapshot(aircraft)
		navigate("bench")
	elif id=="save":
		if not match_view.dirty:return
		if not saves.allow_write:
			notify("Hangar is read only.")
			return
		var old=aircraft.match_data
		aircraft.match_data=match_view.match_data.duplicate()
		if not saves.store():
			aircraft.match_data=old
			notify(saves.warning)
			return
		match_view.snapshot(aircraft)
		rebuild()
		navigate("bench")
		notify("Flight inputs saved to "+aircraft.name+".")
	else:match_view.press(id)

func navigate(next):
	var was=page
	if was==next and next=="fc":return
	if was=="fc" and not tuning.can_leave():return
	if was=="match" and next!="match" and match_view.dirty:
		notify("Save match or Cancel before leaving.")
		return
	if was=="flight" and next!=was:stick_menu.cancel()
	if race.mode!="off" and was in ["flight","pause"] and next not in ["flight","pause"]:
		race.end_session()
	# Input can arrive twice between draws. Old hit regions must not
	# activate options on another page, especially a virtual listener.
	deck.targets.clear()
	if was!=next and (was=="map" or (was in ["compare","match","parts","rename","options","delay","bench","home","fc","pause","radio"] and next!="radio")):note=""
	if was=="parts" and next!="parts":part_review.leave()
	if was=="fc":tuning.leave()
	if was=="rename":workshop.exit_name()
	if was=="radio" and next!="radio":
		udp.cancel_capture()
		if rx.get("mode_pending",false):update_radio("mode_cancel")
		if rx.get("turtle_pending",false):update_radio("turtle_cancel")
		if rx.calibrating or rx.get("checking",false) or rx.get("checked",false) or rx.get("center_hint","")!="":update_radio("cancel")
	page=next
	if low_latency and (was=="flight")!=(next=="flight"):apply_render_settings()
	if next=="fc":tuning.enter()
	if next=="map":map.open()
	if next in ["home","bench"] and was in ["flight","pause","options"]:
		studio.refresh(spec.duplicate(),aircraft.accent)
	var flying=next in ["flight","demo"]
	Input.mouse_mode=Input.MOUSE_MODE_HIDDEN if flying else Input.MOUSE_MODE_VISIBLE
	shade.visible=not flying
	shade.material.set_shader_parameter("mode",0 if next=="home" else (2 if next=="pause" else 1))
	glyphs.visible=flying and fc.active and pilot.osd
	studio.render_target_update_mode=SubViewport.UPDATE_ALWAYS if next in ["home","bench","parts"] else SubViewport.UPDATE_DISABLED
	if not flying:
		arm_edge=false
		arm_repeated=false
		practice.hide_ghost()
		practice.journal.interrupt()
		interrupt_input()
		_stop_sound()
		if next!="pause":preview_view()
	else:
		if not pending_hold:_start_sound()
		pilot_view()
		last_us=Time.get_ticks_usec()
	deck.pointer=Vector2(-1,-1)
	deck.queue_redraw()

func udp_ready() -> bool:
	return udp.is_active() and not udp.calibrating() and (not udp.arm_required() or udp.has_aux_arm()) and (not udp.mode_required() or udp.has_aux_mode()) and (not udp.turtle_required() or udp.has_aux_turtle())

func clear_udp_key():
	_udp_stamp=-1
	_udp_ready_for_key=false
	_udp_key_pending=false

func interrupt_input():
	turtle_key=false
	clear_udp_key()
	core.interrupt()

func sample_udp(dt:float,edge:bool) -> Dictionary:
	# A shorter frame followed by a complete one in the same poll still
	# interrupts the gate. Missing channels never select keyboard arming.
	var prior_loss:int=udp.loss_count
	udp.poll()
	udp_active=udp_ready() and udp.loss_count==prior_loss
	radio_active=udp_active
	var stamp:int=udp.last_packet_ms if udp_active else -1
	# F may land between receiver packets. Only a ready, unbound gate
	# can defer an arm. Disarm and switch vetoes always act immediately.
	var bound:=udp.has_aux_arm()
	if not udp_active or bound or arm_repeated or not _udp_ready_for_key:
		_udp_key_pending=false
	elif _udp_key_pending:
		_udp_key_pending=not edge
		edge=false
	elif edge and stamp==_udp_stamp:
		_udp_key_pending=true
		edge=false
	if _udp_key_pending and stamp!=_udp_stamp:
		edge=true
		_udp_key_pending=false
	if udp.turtle_required():
		core.turtle_switch(udp.turtle_switch_on,udp.turtle_switch_safe)
	else:
		core.turtle_switch(turtle_key,not turtle_key)
	var result:Dictionary=core.sample_udp(dt,udp.sticks,edge,bound,udp.arm_switch_on,udp.arm_switch_safe,stamp)
	_udp_ready_for_key=result.ready and not bound
	_udp_stamp=stamp
	return result

func flight_input_ready() -> bool:
	if pilot.input=="udp":
		configure_udp()
		return udp_active
	if pilot.input!="radio":return true
	# Pause and menu pages deliberately do not poll the active sticks. Check
	# the device before changing the held pose, selected pad or audio state.
	# A previous loss still needs an explicit rescan.
	if not radio_active:return false
	rx=core.receiver("","",0)
	radio_active=rx.connected and rx.calibrated
	if radio_active:
		sampled=core.sample(0.,true,Vector4.ZERO,false)
		radio_active=sampled.ok
	return radio_active

func launch():
	note=""
	if not spec.compatible:
		notify("Check the selected parts in the workbench.")
		return
	if not flight_input_ready():
		open_menu("radio")
		notify("Reconnect the saved radio or choose keyboard.")
		return
	if aircraft.controller=="firmware" and fc.get("supplied",fc.available) and not fc.active:
		notify("Open Controller to create a clean copy or select Kiln Acro.")
		return
	fc=core.firmware_state()
	if fc.port!=0:
		fc=core.controller("connect","",0)
		if not fc.ok or fc.port:
			notify("Disconnect the App in Controller before flying.")
			return
	practice.attach(self)
	if not practice.reset_live(practice.wants_spot):return
	if pilot.input=="radio" and not radio_active:
		open_menu("radio")
		notify("Radio disconnected. Reconnect and rescan.")
		return
	pilot.launches+=1
	var saved=saves.store()
	navigate("flight")
	if not saved:notify(saves.warning)

func pause_flight(message=""):
	if page!="flight":return
	pending_hold=state.armed or pending_hold
	# Retain only the keyboard reminder. Throttle still resets below.
	if pending_hold and lifting and not radio_active:resume_throttle_hint=true
	keys=Vector4.ZERO
	lifting=false
	navigate("pause")
	if message!="":notify(message)

func resume():
	if page!="pause" or practice.panel!="":return
	if practice.failed:
		notify("Press R for a fresh launch or return to the hangar.")
		return
	if not flight_input_ready():
		notify("Reconnect and rescan your radio before flying.")
		return
	if not radio_active:sampled=core.sample(0.,false,Vector4.ZERO,false)
	navigate("flight")

func open_menu(where):
	origin_page=page
	if page=="pause":
		reset_craft()
		origin_page="home"
	navigate(where)

func select_location(index:int):
	if page!="map" or index==location or index<0 or index>=World.KEYS.size():return
	# Build against a pending collision tree while the current map stays
	# usable. World only commits a tree that passed its pad and line tests.
	var next=World.new()
	next.initial_light=light_setting()
	if not next.build(core,true,index):
		next.free()
		notify("Could not open "+World.NAMES[index]+". Check the game files.")
		return
	note=""
	last_pad[location]=pad_index
	deck.targets.clear()
	practice.clear_ghost()
	_trail_clear()
	if remote_fleet:remote_fleet.clear_all()
	site.free()
	site=next
	add_child(site)
	location=index
	race.location_changed()
	camera.far=World.sight_range(location)
	WindConfig.apply(pilot,location,spec)
	pad_index=last_pad.get(index,0)
	change_pad(0)
	apply_display()
	reset_craft()
	preview_view()
	map.open()

func change_pad(delta):
	pad_index=posmod(pad_index+delta,site.meta.pads.size())
	pilot.pad=site.meta.pads[pad_index][0]
	if page=="map":map.aim()
	if not saves.store():
		pad_save_warning=saves.warning if saves.warning!="" else "Could not save this launch point."
		notify(pad_save_warning)
	else:
		if note==pad_save_warning:note=""
		pad_save_warning=""

func key_down(code):
	if auto_mode:return scripted_keys.has(code)
	return Input.is_key_pressed(code)

func _keyboard(dt):
	var v=Vector4.ZERO
	var fine=key_down(KEY_SHIFT)
	var rate=.19 if fine else .39
	v.x=(float(key_down(KEY_D))-float(key_down(KEY_A)))*rate
	v.y=(float(key_down(KEY_W))-float(key_down(KEY_S)))*rate
	v.z=(float(key_down(KEY_E))-float(key_down(KEY_Q)))*(.29 if fine else .51)
	var power=key_down(KEY_SPACE)
	if sampled.armed and power:lifting=true
	if not sampled.armed:lifting=false
	if power or lifting:
		v.w=hovering
		if power:v.w+=.051 if fine else .144
		if key_down(KEY_CTRL):v.w=max(0.,v.w-(.046 if fine else .127))
		if key_down(KEY_X):v.w=0.
	keys=keys.lerp(v,1.-exp(-36.*dt))
	keys.w=v.w
	return keys

func modes_enabled():
	if not fc.get("active",false) or not fc.get("modes_available",false):return false
	var ranges=aircraft.get("mode_ranges",{})
	return ranges.get("angle",0)!=0 or ranges.get("horizon",0)!=0

func set_aux(position:int):
	if page=="fc" and tuning.tab=="modes":
		tuning.press("mode/preview/"+str(position))
		return
	if page!="flight" or stick_menu.active or not modes_enabled():return
	var mode=Modes.mode(aircraft.mode_ranges,position)
	var number=["acro","angle","horizon"].find(mode)
	if core.select_mode(number):
		aux_position=position
		notify("AUX 2    /    "+mode.capitalize()+" requested")
	else:notify("Mode selection unavailable.")

func stick_input(dt,arm_requested,wants_radio):
	var enabled=fc.get("active",false) and fc.get("port",0)==0 and (active_window or auto_mode)
	enabled=enabled and not pending_hold and state.get("soc",1.)>0 and (saves.allow_write or stick_menu.releasing)
	if not stick_menu.step(dt,sampled.sticks,fc,enabled,arm_requested,wants_radio):return false
	# The menu owns the sticks until a continuous centered release. Start a
	# fresh arming hold afterwards and never forward the gesture to the CLI.
	practice.journal.interrupt()
	interrupt_input()
	sampled.armed=false
	sampled.ready=false
	if stick_menu.pending!="":
		practice.journal.invalidate("Tune changed. Reset to start a new retry.")
		var result=core.controller("apply",stick_menu.pending,0)
		fc=result
		var ok=result.ok and stick_menu.matches(result)
		stick_menu.complete(ok,"" if ok else "Check Controller before flying.")
		glyphs.texture=null
		osd_first_tick=state.get("tick",0)+125
	return true

func flight(dt):
	var wants_udp:bool=pilot.input=="udp"
	var wants_radio:bool=pilot.input=="radio"
	if wants_radio and not radio_active:
		pause_flight("Radio disconnected. Reconnect and rescan.")
		return
	var values:Vector4=Vector4.ZERO if wants_udp or wants_radio else _keyboard(dt)
	# Two presses can arrive between frames. A queued disarm wins over
	# an arm, including when a bound switch rises in the same sample.
	var use_edge:bool=arm_edge and (not arm_repeated or sampled.armed or sampled.get("bound",false))
	var requested:bool=arm_edge or key_down(KEY_F)
	if not wants_udp:core.turtle_switch(turtle_key,not turtle_key)
	sampled=sample_udp(dt,use_edge) if wants_udp else core.sample(dt,wants_radio,values,use_edge)
	arm_edge=false
	arm_repeated=false
	if not sampled.ok:
		radio_active=false
		udp_active=false
		var reason:String=udp.last_loss if udp.last_loss!="" else "Signal or assigned channel lost"
		pause_flight("Wi-Fi UDP · "+reason+". Flight frozen." if wants_udp else "Radio disconnected. Flight frozen.")
		return
	if (wants_radio or wants_udp) and modes_enabled() and not stick_menu.active:
		var position:int=sampled.get("mode_us",0) if wants_radio else (udp.aux_mode_us() if udp.has_aux_mode() else 0)
		if position>0 and position!=aux_position:set_aux(position)
	requested=requested or sampled.armed or state.armed or not sampled.get("safe",true)
	var recovering:bool=sampled.get("turtle",false)
	if (stick_menu.active or (fc.get("active",false) and not recovering)) and stick_input(dt,requested,wants_radio or wants_udp):
		last_us=Time.get_ticks_usec()
		return
	if pending_hold and not sampled.armed:return
	var resume_sound=pending_hold
	pending_hold=false
	if sampled.armed and not recovering:armed_once=true
	var bench=Time.get_ticks_usec()
	# While disarmed, keep firmware stick commands neutral. The displayed
	# sticks still show the pilot input, including the simulator menu chord.
	var channels=sampled.sticks
	if recovering and sampled.armed:
		if not state.get("turtle_armed",false):
			practice.journal.invalidate("Turtle Mode used. Reset for a fresh retry.")
		# Recovery needs full deflection and immediate release on the keyboard.
		if not wants_udp and not wants_radio:
			channels=Vector4(float(key_down(KEY_D))-float(key_down(KEY_A)),float(key_down(KEY_W))-float(key_down(KEY_S)),0,0)
	elif fc.get("active",false) and not sampled.armed:channels=Vector4.ZERO
	core.tick(dt,channels,sampled.armed,false)
	state=core.telemetry()
	_trail_advance()
	if not Boundary.outside(state.p,World.limit(location)):
		practice.capture(channels)
		race.tick_flight(dt)
	if resume_sound and not player.playing:_start_sound()
	render_flight(dt,bench,Time.get_ticks_usec())

func render_flight(dt,bench,bench2):
	flight_clock+=dt
	if page=="flight" and Boundary.outside(state.p,World.limit(location)):
		if not practice.reset_live(true):return
		notify("Outside "+World.NAMES[location]+". Returned to launch.")
	pilot_view()
	if page=="flight":
		practice.project_ghost()
		if remote_fleet and remote_fleet.peer_count()>0:remote_fleet.step(float(state.get("tick",0)),dt)
	feed.update_link(self,dt)
	# Disarmed Betaflight shows post-flight stats across the camera.
	# Keep the ground visible while the pilot chooses a recovery direction.
	if page=="flight":glyphs.visible=fc.active and pilot.osd and not state.get("turtle",false)
	osd_clock+=dt
	if fc.active and pilot.osd and osd_clock>=.0333 and (page=="demo" or state.get("tick",0)>=osd_first_tick):
		osd_clock=fmod(osd_clock,.0333)
		var w=1280 if spec.hd else 960
		var pixels=core.osd_delta(w,720,glyphs.texture==null)
		if not pixels.is_empty():
			var img=Image.create_from_data(w,720,false,Image.FORMAT_RGBA8,pixels)
			if not glyphs.texture:glyphs.texture=ImageTexture.create_from_image(img)
			else:glyphs.texture.update(img)
	var bench3=Time.get_ticks_usec()
	_sound()
	if auto_mode:
		profile.core_us+=bench2-bench
		profile.osd_us+=bench3-bench2
		profile.sound_us+=Time.get_ticks_usec()-bench3
		profile.frames+=1

func _process(delta):
	var now=Time.get_ticks_usec()
	var dt=float(now-last_us)*.000001
	last_us=now
	preview_clock+=minf(delta,.05)
	if Time.get_ticks_msec()>note_until:note=""
	if deck.shutdown.closing:return
	# Drain the listener while out of flight, including pause and replay.
	# Never feed these frames to the arming gate.
	if page!="flight" and udp.is_listening():
		udp.poll()
		if pilot.input=="udp":
			udp_active=udp_ready()
			radio_active=udp_active
	if deck.shutdown.opened:
		deck.queue_redraw()
		return
	if practice.panel!="":
		practice.process(dt)
		deck.queue_redraw()
		return
	if race.panel!="":
		deck.queue_redraw()
		return
	match page:
		"demo":demo.process(dt)
		"flight":
			if dt>.25 and not auto_mode:pause_flight("Frame interruption. Flight frozen.")
			else:flight(dt)
		"home","bench","parts":
			preview_view()
			studio.pose(preview_clock,page!="home")
		"radio":
			if active_window and pilot.input!="udp":
				var committed=update_radio("hold" if rx.calibrating else ("center_tick" if rx.get("checking",false) else ""))
				if committed and not saves.store():notify(saves.warning)
		"fc":
			tuning.poll(dt)
	deck.queue_redraw()

func _exit_tree():
	udp.stop()
	if DisplayServer.get_name()=="headless":return
	# Godot 4.8 can strand sleeping workers during shutdown when low-priority
	# work is still queued (godotengine/godot#126038). Submit pending render
	# commands first, then wait for a marker in the same FIFO before the
	# engine changes runlevel. It orders dispatch, not all task completions.
	var before=Time.get_ticks_usec()
	RenderingServer.force_sync()
	var synced=Time.get_ticks_usec()
	var ticket=WorkerThreadPool.add_task(Time.get_ticks_usec,false,"Kiln shutdown")
	var result=WorkerThreadPool.wait_for_task_completion(ticket)
	if result!=OK:push_error("Exit task failed: "+error_string(result))
	if auto_mode:print("KILN_EXIT sync_us=",synced-before," queue_us=",Time.get_ticks_usec()-synced," result=",result)

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and page!="boot" and deck:
		deck.shutdown.request(self)
	if what==NOTIFICATION_APPLICATION_FOCUS_IN:active_window=true
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		active_window=false
		practice.focus_lost()
		if page=="fc":tuning.layout.release()
		stick_menu.cancel()
		if page=="flight" and not auto_mode:pause_flight("Focus lost. Flight frozen.")
		if page=="demo" and not auto_mode and not demo.frozen and not demo.paused:demo.play_pause()
		if page=="radio" and (rx.get("checking",false) or rx.get("checked",false)):
			update_radio("center_cancel")
			notify("Focus lost. Center check canceled.")
		if page=="radio" and rx.calibrating:
			update_radio("cancel")
			notify("Focus lost. Calibration canceled.")
		if page=="radio" and rx.get("mode_pending",false):
			update_radio("mode_cancel")
			notify("Focus lost. Flight mode setup canceled.")
		if page=="radio" and rx.get("turtle_pending",false):
			update_radio("turtle_cancel")
			notify("Focus lost. Turtle setup canceled.")

func _trail_prepare():
	if studio==null:return
	var dimensions=Vector2(spec.wheelbase_m,spec.prop_inches)
	if trail_world!=null:
		if dimensions==trail_dimensions:return
		trail_world.discard()
		trail_world.queue_free()
		trail_world=null
		trail_clip=null
	trail_dimensions=dimensions
	if not ResourceLoader.exists(TRAIL_CAPTURE_PATH) or not ResourceLoader.exists(TRAIL_WORLD_PATH):return
	var capture_script=load(TRAIL_CAPTURE_PATH)
	var world_script=load(TRAIL_WORLD_PATH)
	if capture_script==null or world_script==null:return
	trail_clip=capture_script.new()
	trail_world=world_script.new()
	add_child(trail_world)
	trail_world.prepare(self,trail_clip)
	_trail_refresh_status()

func _trail_toggle():
	if trail_clip==null:return
	if trail_clip.recording:
		trail_clip.finish(core,state.tick)
		trail_world.place()
	else:
		trail_world.discard()
		trail_clip.begin(core,state.tick,trail_clip.ms[0],trail_clip.ms[1])
	_trail_refresh_status()

func _trail_advance():
	if trail_clip==null or not trail_clip.recording:return
	if trail_clip.advance(core,state.tick):trail_world.place()
	_trail_refresh_status()

func _trail_set_spacing(a,b):
	# Ready for the L live inspector interval controls.
	if trail_clip==null:return
	trail_clip.spacing(a,b)
	trail_world.sync()
	_trail_refresh_status()
	if trail_clip.poses.is_empty():notify("Cyan %d ms    /    Amber %d ms"%trail_clip.ms)

func _trail_clear():
	if trail_clip==null:return
	trail_clip.clear()
	trail_world.discard()
	_trail_refresh_status()

func _trail_refresh_status():
	if trail_clip==null:
		trail_status=""
		return
	match str(trail_clip.status):
		"recording":trail_status="Recording flight tracer    /    C to finish"
		"finished":trail_status="Flight tracer captured    /    T to cycle"
		"full":trail_status="3 min captured · recording stopped"
		"gap":trail_status="Flight tracer stopped at the last valid pose"
		_:trail_status=""
	if not trail_clip.recording and not trail_clip.poses.is_empty():
		var view=["Both","Pairs","Cyan","Amber","Hidden"][trail_world.mode]
		var prefix={"gap":"Gap","full":"3 min"}.get(trail_clip.status,view)
		trail_status="%s   %d / %d ms   T view   V size"%[prefix,trail_clip.ms[0],trail_clip.ms[1]]

func _input(event):
	if not deck or (not active_window and not auto_mode):return
	# A QA capture can run while the pilot is using another application.
	# Only fixture-generated events can drive these isolated flights.
	if auto_mode:
		if not event.has_meta("kiln_fixture"):return
		if event is InputEventKey:
			if event.pressed:scripted_keys[event.keycode]=true
			else:scripted_keys.erase(event.keycode)
	if deck.shutdown.closing:return
	if deck.shutdown.opened:
		deck.shutdown.input(self,event)
		return
	if tuning.dialog and tuning.dialog.visible:return
	if practice.panel!="":
		practice.input(event)
		return
	if race.panel!="":
		race.input(event)
		return
	if page=="flight" and stick_menu.active and event is InputEventKey:
		if event.keycode==KEY_F and event.pressed:
			stick_menu.cancel("Arm off to continue")
			practice.journal.interrupt()
			interrupt_input()
		if event.keycode!=KEY_ESCAPE:return
	if inspection:
		inspection.input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_L and page in ["flight","pause","demo","options"]:
		if page=="options":action("delay/open")
		elif page!="demo" or demo.seek_goal<0:Delay.inspect(self)
		return
	if page=="demo":
		demo.input(event)
		return
	if page=="rename" and event is InputEventKey:
		# Holding Esc while dismissing the exit prompt must not discard the name.
		if event.echo and event.keycode in [KEY_ESCAPE,KEY_TAB]:
			get_viewport().set_input_as_handled()
			return
		if event.pressed and event.keycode==KEY_ESCAPE:action("back")
		elif event.pressed and event.keycode==KEY_TAB:
			workshop.name_box.grab_focus()
			deck.get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		workshop.orbiting=false
		if page=="fc" and not event.pressed:tuning.layout.release()
		if page in ["bench","parts"] and event.pressed:workshop.begin_orbit(event.position)
	if event is InputEventMouseMotion:
		deck.pointer=event.position
		if page=="fc" and tuning.layout.dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:tuning.move_voltage(deck.pointer)
		if page in ["bench","parts"] and workshop.orbiting and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			workshop.orbit(event.relative*Vector2(.009,.008))
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT:
			deck.pointer=event.position
			deck.activate(event.position)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and page=="bench":
			slot=posmod(slot+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),Parts.slots().size())
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and page=="parts":
			part_review.select(part_review.index+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1))
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and page=="fc" and tuning.tab=="import":
			tuning.press("next" if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else "prev")
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER,KEY_KP_ENTER] and deck.get_viewport().gui_get_focus_owner() is LineEdit:return
		if page=="fc" and event.ctrl_pressed and event.keycode==KEY_S and tuning.dirty:
			action("t/save")
			return
		if page=="match":
			if event.keycode==KEY_ESCAPE:edit_match("cancel")
			elif event.keycode in [KEY_ENTER,KEY_KP_ENTER]:edit_match("save")
			else:match_view.key(event)
			return
		if page=="parts":
			part_review.key(event)
			return
		if page in ["bench","compare"] and workshop.handle_key(event):return
		if page=="flight" and trail_clip!=null and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN] and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			var step=5 if event.shift_pressed else 1
			if event.keycode in [KEY_LEFT,KEY_DOWN]:step=-step
			var pair=trail_clip.ms.duplicate()
			pair[0 if event.keycode in [KEY_LEFT,KEY_RIGHT] else 1]+=step
			_trail_set_spacing(pair[0],pair[1])
			return
		match event.keycode:
			KEY_ESCAPE:
				if page=="flight":pause_flight()
				elif page=="pause":resume()
				elif page!="home":action("back")
			KEY_ENTER,KEY_KP_ENTER:
				if page in ["home","map"]:launch()
				elif page=="pause":resume()
				elif page=="radio" and pilot.input!="udp" and not (rx.get("checking",false) or rx.get("checked",false) or rx.get("center_hint","")!=""):
					action("capture")
			KEY_F:
				if page=="flight":
					arm_repeated=arm_edge
					arm_edge=true
			KEY_U:
				if page=="flight" and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
					if turtle_switch_assigned():notify("Use the assigned Turtle switch.")
					elif pending_hold or sampled.armed or state.armed or stick_menu.active:notify("Disarm before changing Turtle Mode.")
					else:turtle_key=not turtle_key
			KEY_R:
				if page=="flight" or page=="pause":action("reset")
				elif page=="home":open_menu("radio")
			KEY_B:
				if page=="home":open_menu("bench")
				elif page=="bench" and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):action("aircraft")
			KEY_PAGEUP,KEY_PAGEDOWN:
				if page=="aircraft":action("bike+" if event.keycode==KEY_PAGEDOWN else "bike-")
			KEY_M:
				if page=="home":open_menu("map")
				elif page=="map":navigate("home")
			KEY_TAB:
				if page=="map" and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
					select_location(posmod(location+(-1 if event.shift_pressed else 1),World.KEYS.size()))
			KEY_7,KEY_8,KEY_9:
				if not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
					if page=="flight" and mode_switch_assigned():
						notify("Use the flight mode switch or change its assignment in Radio.")
					else:set_aux(1000+500*(event.keycode-KEY_7))
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
				if not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
					var index=event.keycode-KEY_1
					if page=="map":demo.begin(index)
					elif page=="aircraft" and index<Fleet.ORDER.size():action("fleet/"+Fleet.ORDER[index])
			KEY_G:
				if page=="home" and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
					action("watch")
			KEY_J:
				if page in ["home","pause","flight"]:action("practice")
			KEY_K:
				if page in ["home","pause","flight"]:action("race")
			KEY_T:
				if page=="flight" and race.builder.recording_active:race.drop_gate_live()
				elif trail_world!=null and page=="flight" and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
					trail_world.cycle()
					_trail_refresh_status()
			KEY_V:
				if trail_world!=null and page=="flight" and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
					trail_clip.size_index=(trail_clip.size_index+1)%4
					trail_world.update_size()
					notify("Tracer size    /    "+["Small","Standard","Large","Scale"][trail_clip.size_index])
			KEY_C:
				if trail_clip!=null and page=="flight" and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
					_trail_toggle()
			KEY_I:
				if page=="flight":action("sticks")
			KEY_H:
				if page=="flight":action("osd")
			KEY_F11:action("fullscreen")
			KEY_BRACKETLEFT,KEY_BRACKETRIGHT,KEY_MINUS,KEY_EQUAL:
				if page in ["flight","options"]:
					action({KEY_BRACKETLEFT:"tilt-",KEY_BRACKETRIGHT:"tilt+",KEY_MINUS:"fov-",KEY_EQUAL:"fov+"}[event.keycode])
			KEY_LEFT,KEY_RIGHT:
				var dir=1 if event.keycode==KEY_RIGHT else -1
				if page in ["home","map"]:change_pad(dir)
			KEY_UP,KEY_DOWN:
				if page=="map":change_pad(1 if event.keycode==KEY_DOWN else -1)

func cycle_part(dir):
	var id=Parts.slots()[slot]
	var options=Parts.options(id,spec.get("whoop",false))
	var i=0
	for j in options.size():
		if options[j].id==aircraft.parts[id]:i=j
	var item=options[posmod(i+dir,options.size())]
	var change=BuildEdit.preview(aircraft,id,item.id)
	if not change.linked.is_empty() or not change.cleared.is_empty() or not saves.allow_write or not change.compatible:
		part_review.open(self,id,item.id)
		return
	select_part(id,item.id)

func select_part(id,part_id):
	var prior=aircraft.get("match_data",{}).size()
	if not apply_part(id,part_id,false):
		notify(copy_error)
		return false
	if aircraft.get("match_data",{}).size()<prior:notify("Parts changed. Check the updated flight inputs in Match.")
	return true

# A part change and its linked edits share a single hangar write. If the
# controller or storage refuses it, restore the original selected build.
func apply_part(id,part_id,copy):
	copy_error=""
	if not saves.allow_write or saves.copying() or fc.port:
		copy_error="The hangar is busy or read only."
		return false
	var edit=BuildEdit.preview(aircraft,id,part_id)
	if not edit.valid:
		copy_error="Part unavailable."
		return false
	if edit.changed.is_empty():return true
	if not edit.compatible and spec.compatible:
		copy_error=edit.warnings[0]
		return false
	var had_controller=fc.active
	if copy:
		if not begin_copy():return false
		edit=BuildEdit.preview(aircraft,id,part_id)
	var old=saves.active()
	saves.airframes[saves.index]=edit.aircraft
	rebuild()
	if had_controller and not fc.active:
		if copy:abort_copy()
		else:
			saves.airframes[saves.index]=old
			rebuild()
		copy_error="Could not reopen the tune. Original aircraft preserved."
		return false
	if copy:return commit_copy()
	if saves.store():return true
	var warning=saves.warning
	saves.airframes[saves.index]=old
	rebuild()
	copy_error=warning if warning!="" else "Could not save this change."
	return false

func action(id:String):
	if deck and deck.shutdown.closing:return
	if deck and deck.shutdown.opened:
		deck.shutdown.press(self,id)
		return
	if practice.panel!="":
		practice.press(id)
		return
	if race.panel!="":
		race.press(id)
		return
	if inspection:
		inspection.press(id)
		return
	if page=="parts" and id not in ["home","bench","options","fc","radio","help","fullscreen"]:
		part_review.press(id)
		return
	if id.begins_with("pr/"):return
	if id=="browse":
		if page=="bench":
			var key=Parts.slots()[slot]
			part_review.open(self,key,aircraft.parts[key])
		return
	if page=="match":
		if id.begins_with("match/"):
			edit_match(id.trim_prefix("match/"))
			return
		if id=="back":
			edit_match("cancel")
			return
		if match_view.dirty:
			notify("Save match or Cancel before leaving.")
			return
	if id.begins_with("delay/"):
		Delay.press(self,id.trim_prefix("delay/"))
		return
	var dir=-1 if id.ends_with("-") else 1
	if id.begins_with("location/"):
		select_location(id.substr(9).to_int())
		return
	if id.begins_with("pin/"):
		if page=="map":map.here(id.substr(4).to_int())
		return
	if id.begins_with("play/"):
		demo.begin(id.substr(5).to_int())
		return
	if id.begins_with("t/"):
		if page!="fc":return
		tuning.press(id.substr(2))
		return
	if page=="fc" and id not in ["fullscreen","fc"] and not tuning.can_leave():return
	if id.begins_with("tango/"):
		if page!="radio" or pilot.input!="udp":return
		udp.poll()
		if udp.capture_tango(id.trim_prefix("tango/"),Time.get_ticks_msec()):
			interrupt_input()
			deck.targets.clear()
		return
	if page=="radio" and rx.get("mode_pending",false) and id not in ["mode_low","mode_high","mode_clear"]:
		update_radio("mode_cancel")
	if page=="radio" and rx.get("turtle_pending",false) and id not in ["turtle_low","turtle_high","turtle_clear"]:
		update_radio("turtle_cancel")
	if id.begins_with("saved/"):
		if page!="aircraft":return
		navigate("bench")
		select_saved(id.trim_prefix("saved/").to_int())
		return
	if id.begins_with("fleet/"):
		var cid=id.trim_prefix("fleet/")
		if page=="aircraft":
			if not saves.allow_write and saves.find_class(cid)<0:return
			navigate("bench")
		select_fleet(cid)
		return
	if id.begins_with("slot"):
		slot=id.substr(4).to_int()
		return
	match id:
		"watch":
			if page=="home" and map.has_guides(World.KEYS[location]):demo.from_hangar()
			return
		"quit":deck.shutdown.request(self)
		"home","back":
			if page=="pause":reset_craft()
			if id=="back" and page=="delay":navigate("options")
			else:navigate("bench" if id=="back" and page in ["rename","compare","aircraft"] else "home")
			if not saves.store():notify(saves.warning)
		"launch":launch()
		"practice":
			practice.attach(self)
			practice.show()
		"race":
			race.attach(self)
			if race.builder.recording_active and page=="flight":
				pause_flight()
				race.finish_fly_to_build()
			else:
				race.show()
		"resume":resume()
		"reset":
			if not flight_input_ready():
				if page=="flight":pause_flight()
				notify("Reconnect and rescan the radio or select keyboard.")
				return
			practice.attach(self)
			if not practice.reset_live(true):return
			race.on_reset()
			if pilot.input=="radio" and not radio_active:
				if page=="flight":pause_flight()
				notify("Radio disconnected. Reconnect and rescan.")
				return
			if page=="pause":navigate("flight")
		"radio","bench","options","fc","help","map":open_menu(id)
		"pad-","pad+":change_pad(dir)
		"part-","part+":
			if page=="bench":cycle_part(dir)
			return
		"rename":workshop.rename()
		"save-name":workshop.submit()
		"match":
			if page=="bench" and not spec.get("whoop",false):
				match_view.snapshot(aircraft)
				navigate("match")
			return
		"compare":workshop.compare()
		"reference-","reference+":workshop.cycle(dir)
		"summary","details":workshop.show_parts=id=="details"
		"accent":
			aircraft.accent=posmod(aircraft.accent+1,Studio.COLORS.size())
			studio.refresh(spec.duplicate(),aircraft.accent)
		"copy":
			if not workshop.can_copy():return
			workshop.copy_after=Time.get_ticks_msec()+400
			var copied=begin_copy() and commit_copy()
			notify("Saved a separate copy." if copied else copy_error)
			return
		"aircraft":
			if page=="bench":navigate("aircraft")
			return
		"bike-","bike+":
			if page=="aircraft":navigate("bench")
			saves.index=posmod(saves.index+dir,saves.airframes.size())
			rebuild()
		"tilt-","tilt+":
			aircraft.tilt=clampi(aircraft.tilt+dir,0,60)
			spec.tilt=aircraft.tilt
			if page=="flight":practice.camera_changed()
			if page!="flight":studio.refresh(spec.duplicate(),aircraft.accent)
			if page=="flight":notify("Camera tilt   %d°"%aircraft.tilt)
		"fov-","fov+":
			aircraft.fov=clampi(aircraft.fov+dir*2,75,150)
			spec.fov=aircraft.fov
			if page=="flight":practice.camera_changed()
			if page=="flight":notify("Horizontal FOV   %d°"%aircraft.fov)
		"fullscreen":
			pilot.fullscreen=not pilot.fullscreen
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if pilot.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		"sticks":pilot.sticks=not pilot.sticks
		"osd":
			pilot.osd=not pilot.osd
			glyphs.visible=pilot.osd and page=="flight" and fc.active
		"fps":pilot.fps=not pilot.fps
		"format":
			if spec.get("whoop",false):return
			var camera_id=Kit.other_camera(aircraft)
			if page=="options" and aircraft.get("match_data",{}).has("grams"):
				part_review.open(self,"camera",camera_id,"options")
			elif select_part("camera",camera_id):
				notify("%s camera, VTX and goggles   /   %d° tilt   /   %d° FOV"%["HD" if spec.hd else "Analog",aircraft.tilt,aircraft.fov])
			return
		"infinite_battery":pilot.infinite_battery=not pilot.infinite_battery
		"lens":pilot.lens=not pilot.lens
		"video_fx":pilot.video_fx=not pilot.video_fx
		"latency":
			pilot.latency=not pilot.latency
			rebuild()
		"wind-","wind+":
			pilot.wind=posmod(pilot.wind+dir,WindConfig.PRESET_COUNT)
			rebuild()
		"wind_dir-","wind_dir+":
			pilot.wind_dir=posmod(int(pilot.get("wind_dir",0))+dir,WindConfig.DIR_COUNT)
			rebuild()
		"wind_gust-","wind_gust+":
			pilot.wind_gust=posmod(int(pilot.get("wind_gust",0))+dir,WindConfig.GUST_COUNT)
			rebuild()
		"volume-","volume+":
			pilot.volume=clampi(pilot.volume+dir*5,0,100)
			apply_display()
		"quality-","quality+":
			pilot.quality=posmod(pilot.quality+dir,3)
			apply_display()
		"daylight-","daylight+":
			pilot.daylight=posmod(pilot.daylight+dir,Day.LABELS.size())
			apply_display()
			if World.KEYS[location]=="Violet":notify("Daylight applies to other maps. Violet City stays at night.")
		"cap-","cap+":
			pilot.limit=CAPS[posmod(CAPS.find(pilot.limit)+dir,CAPS.size())]
			apply_display()
		"controller":
			if page!="fc" or fc.port or spec.get("whoop",false):return
			if not saves.allow_write:
				notify(saves.warning)
				return
			aircraft.controller="acro" if aircraft.controller=="firmware" else "firmware"
			rebuild()
			tuning.enter()
		"keys":
			udp.cancel_capture()
			if rx.calibrating or rx.get("checking",false) or rx.get("checked",false):update_radio("cancel")
			radio_active=false
			udp_active=false
			pilot.input="keys"
			notify("Keyboard selected.")
		"use":
			if rx.calibrated:
				pilot.radio=rx.preset
				pilot.input="radio"
				udp_active=false
				radio_active=true
				notify("USB radio saved and selected.")
			else:notify("Complete calibration first.")
		"use_udp":
			if rx.calibrating or rx.get("checking",false) or rx.get("checked",false):update_radio("cancel")
			if UdpJoystick.normalize_mode(pilot.get("udp_mode","off"))=="off":
				pilot["udp_mode"]="auto"
			pilot.input="udp"
			configure_udp()
			notify(udp.bind_error if not udp.bind_error.is_empty() else "Wi-Fi UDP joystick selected.")
		"udp_turtle-","udp_turtle+":
			if page!="radio" or pilot.input!="udp" or not saves.allow_write:return
			var binding:=udp.next_turtle_binding(dir)
			if binding==0:pilot.erase("udp_turtle")
			else:pilot.udp_turtle=binding
			configure_udp()
		"udp_arm-","udp_arm+","udp_flight_mode-","udp_flight_mode+":
			if page!="radio" or pilot.input!="udp" or not saves.allow_write:return
			var is_arm:=id.begins_with("udp_arm")
			var key:="udp_arm" if is_arm else "udp_flight_mode"
			var binding:=udp.cycle_binding(is_arm,dir)
			if binding==1:pilot.erase(key)
			else:pilot[key]=binding
			configure_udp()
		"udp_mode-","udp_mode+":
			var next_mode:String=UdpJoystick.cycle_mode(str(pilot.get("udp_mode","off")),dir)
			if next_mode=="off":
				pilot.erase("udp_mode")
				if pilot.input=="udp":
					pilot.input="keys"
					udp_active=false
					radio_active=false
			else:
				pilot["udp_mode"]=next_mode
			configure_udp()
			if not udp.bind_error.is_empty():notify(udp.bind_error)
		"udp_port-","udp_port+":
			var next_port:int=UdpJoystick.cycle_port(UdpJoystick.normalize_port(pilot.get("udp_port",UdpJoystick.DEFAULT_PORT)),dir)
			if next_port==UdpJoystick.DEFAULT_PORT:pilot.erase("udp_port")
			else:pilot["udp_port"]=next_port
			configure_udp()
			if not udp.bind_error.is_empty():notify(udp.bind_error)
		"center","center_cancel":
			if page=="radio" and not rx.calibrating and (active_window or auto_mode):
				update_radio(id)
			return
		"center_apply":
			if page!="radio" or not rx.get("checked",false) or not rx.calibrated or not rx.connected:return
			var old=pilot.radio
			var previous=rx.deadband
			rx=core.receiver("deadband","",roundi(rx.suggestion*1000))
			if not rx.ok or not rx.calibrated:return
			pilot.radio=rx.preset
			if saves.store():notify("Saved %.1f%% deadband."%(rx.deadband*100))
			else:
				pilot.radio=old
				rx=core.receiver("deadband","",roundi(previous*1000))
				notify(saves.warning)
			return
		"scan":refresh_radio()
		"mode_low","mode_high","mode_clear","turtle_low","turtle_high","turtle_clear":
			usb_mode_action(id)
			return
		"scan_usb":
			if page!="radio" or pilot.input!="udp":return
			pilot.input="keys"
			refresh_radio()
			if rx.calibrated:
				pilot.input="radio"
				radio_active=true
				notify("Saved USB radio selected.")
			else:notify("Keyboard selected. Connect and calibrate a USB radio.")
		"cycle","calibrate","capture","cancel","off","bind","unbind":
			update_radio(id)
		"dead-","dead+":
			rx=core.receiver("deadband","",clampi(roundi(rx.deadband*1000)+dir*5,0,200))
			if rx.calibrated:pilot.radio=rx.preset
	if not saves.store():notify(saves.warning)

func tour():
	for target in ["home","map","bench","radio","options","help","fc","home","flight","pause"]:
		if target=="flight":
			launch()
			for i in 30:
				await get_tree().process_frame
		elif target=="pause":pause_flight()
		else:navigate(target)
		await Inspect.grab(self,out_dir,target)
		if target=="bench":
			action("rename")
			await Inspect.grab(self,out_dir,"rename")
			action("back")
			action("compare")
			await Inspect.grab(self,out_dir,"compare")
			action("details")
			await Inspect.grab(self,out_dir,"compare-parts")
			action("back")
		if target=="fc" and fc.active:
			for tab in ["osd","app","import"]:
				action("t/"+tab)
				if tab=="import":action("t/sample")
				await Inspect.grab(self,out_dir,"fc-"+tab)
				if tab=="import":action("t/discard")
			action("controller")
			if fc.active or aircraft.controller!="acro":
				get_tree().quit(4)
				return
			await Inspect.grab(self,out_dir,"fc-acro")
			action("home")
			await Inspect.grab(self,out_dir,"home-acro")
			var original_fps=pilot.fps
			pilot.fps=true
			launch()
			await Inspect.grab(self,out_dir,"flight-acro")
			pause_flight()
			action("home")
			pilot.fps=original_fps
			action("fc")
			action("controller")
			if not fc.active or aircraft.controller!="firmware":
				get_tree().quit(4)
				return
	print("KILN_TOUR COMPLETE")
	get_tree().quit(0 if site.failures.is_empty() else 3)
