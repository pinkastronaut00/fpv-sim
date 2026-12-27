extends "res://SetupTest.gd"

# Refuse a reused hangar before Main restores or seeds any aircraft.
func fresh(sim):
	if not isolated(sim):return false
	for suffix in ["",".bak",".new",".bak.new"]:
		if FileAccess.file_exists(Profiles.FILE+suffix):return false
	return not DirAccess.dir_exists_absolute("user://aircraft")

func hit(sim,id):
	for target in sim.deck.targets:
		if target[1]==id:
			click(sim,target[0].get_center())
			return
	expect(false,"missing control "+id)

func frame(sim):
	sim.deck.queue_redraw()
	await sim.get_tree().process_frame
	if sim.headless:RenderingServer.force_draw(false)
	else:await RenderingServer.frame_post_draw

func shot(sim,tag):
	await frame(sim)
	if not sim.headless:await Inspect.grab(sim,sim.out_dir,tag)

func flight_state(s):
	return [s.p,s.q,s.v,s.rates,s.rpm,s.motor,s.volts,s.mah,s.armed,s.contacts,s.drops]

# Record the entire dive up to the catch one tick at a time. The reference
# does not call past_pose or assume constant velocity. Check every frame.
func timing(sim):
	sim.navigate("map")
	sim.demo.begin(1)
	var demo=sim.demo
	var core=sim.core
	var stop=12240
	var ref=[]
	for t in range(stop+1):
		if t>0 and not demo.run.advance(core,t-1,t):
			expect(false,"reference stopped at %d"%t)
			demo.leave()
			return
		ref.append(flight_state(core.telemetry()))
	var frames=0
	var irregular=[3,7,17,5,33,13,15,41,11,54,4,9]
	for ms in [0,15,25,35,55,120]:
		var spec=sim.spec.duplicate()
		spec.camera_lag=ms
		core.configure(spec)
		for hz in [30,60,120,144,0]:
			demo.restart()
			sim._stop_sound()
			var first=0
			var frame=0
			var tag="%d ms / %d Hz"%[ms,hz] if hz else "%d ms / irregular"%ms
			while first<stop:
				var last=roundi((frame+1)*1000./hz) if hz else first+irregular[frame%irregular.size()]
				last=mini(stop,last)
				if not demo.run.advance(core,first,last):break
				var s=core.telemetry()
				var past=ref[maxi(0,last-ms)]
				expect(s.tick==last and flight_state(s)==ref[last],"flight %d / "%last+tag)
				expect(s.camera_p==past[0] and s.camera_q==past[1],"camera %d / "%last+tag)
				if not failures.is_empty():break
				first=last
				frame+=1
			frames+=frame
			expect(first==stop and sim.core.telemetry().drops==0,"continuous "+tag)
			if not failures.is_empty():
				demo.leave()
				return
			for n in 121:
				var pose=core.past_pose(n)
				var sample=ref[stop-n]
				expect(pose.origin==sample[0] and pose.basis.is_equal_approx(Basis(sample[1])),"history %d / "%n+tag)
	print("DELAY_MATRIX 6 delays x 5 simulated schedules, ",frames," frames, 121 final poses per run")
	demo.leave()

# Shifting the stick events by hand must produce the same response as the
# input queue. Arm/disarm times stay fixed in both versions.
func sticks(sim):
	var core=sim.core
	for ms in [0,1,4,35,120]:
		var baseline=[]
		for queued in [false,true]:
			var spec=sim.spec.duplicate()
			spec.control_lag=ms if queued else 0
			core.configure(spec)
			core.reset(Vector3(0,45,0),0.)
			for t in 980:
				# Disarm discards queued samples, even if the delayed pulse
				# would still be high. Disarmed channels are live for the FC.
				var at=t if queued or t<300 or t>=800 else t-ms
				var keys=Vector4(.45,0,0,.42) if at>=480 and at<730 else Vector4.ZERO
				core.tick(.001,keys,t>=300 and t<800,false)
				var s=core.telemetry()
				# A reboot after an unrelated maneuver can leave subnormal
				# float32 setpoints. Compare every normal value exactly.
				var target=s.target
				for axis in 3:
					if absf(target[axis])<1.17549435e-38:target[axis]=0.
				var point=[s.p,s.q,s.rpm,s.motor,target,s.armed]
				if queued:expect(point==baseline[t],"shifted input %d at %d"%[ms,t])
				else:baseline.append(point)
				if t==799:expect(s.armed and s.rpm.length()>0,"armed before cut")
				if t==800:expect(not s.armed,"disarm bypass")
	sim.rebuild()

# The ordinary frame loop is disabled in this fixture. Drive exactly its
# seek path, with a finite bound even on a machine that yields every chunk.
func arrive(sim):
	var goal=sim.demo.seek_goal
	expect(sim.page=="demo" and not sim.inspection and sim.demo.paused and goal>0,"preview starts asynchronously")
	var count=0
	while sim.demo.seek_goal>=0 and count<700:
		sim.demo.process(.016)
		count+=1
	expect(count>0 and count<700 and sim.demo.seek_goal<0 and sim.demo.lab_age<0,"bounded preview")
	if goal>=150000:
		expect(count>1,"long replay yields control")
		print("DELAY_PREVIEW ",goal," ms across ",count," updates")

func interrupt(sim):
	var before=sim.pilot.duplicate(true)
	var pad=sim.pad_index
	var slot=sim.location
	var path=sim.saves.directory().path_join("controller.eeprom")
	var digest=FileAccess.get_sha256(path)
	var id="delay/watch/cooling"
	for key in [KEY_ESCAPE,KEY_M,KEY_R]:
		sim.action(id)
		for ignored in [KEY_L,KEY_SPACE,KEY_RIGHT,KEY_LEFT,KEY_TAB,KEY_ENTER,KEY_V]:
			Driver.press(ignored)
		expect(not sim.inspection and sim.demo.seek_goal==12240 and sim.demo.lab_age==35,"loading owns input")
		Driver.press(key)
		sim._process(.01)
		expect(sim.page=="delay" and sim.demo.closed and sim.demo.lab_age<0 and sim.demo.seek_goal<0 and not sim.inspection,"preview cancelled")
		expect(sim.pilot==before and sim.location==slot and sim.pad_index==pad and not sim.player.playing,"cancel restores pilot, pad and silence")
	# One unexpected native tick invalidates the next stick batch. Exercise
	# the production failure path both before and after the viewer opens.
	sim.action(id)
	expect(sim.demo.run.advance(sim.core,0,1),"inject stale preview cursor")
	sim.demo.process(.01)
	expect(sim.page=="delay" and sim.demo.closed and not sim.inspection and sim.note.contains("Flight interrupted"),"failed preview returns to lab with reason")
	expect(sim.pilot==before and sim.location==slot and sim.pad_index==pad and not sim.player.playing,"interrupted preview restores launch")
	sim.action(id)
	arrive(sim)
	if sim.inspection:
		var tick=sim.demo.tick
		expect(sim.demo.run.advance(sim.core,tick,tick+1),"inject stale viewer cursor")
		Driver.press(KEY_SPACE)
		expect(sim.demo.frozen and sim.state.tick==tick+1 and sim.demo.tick==tick+1 and sim.inspection.step_text()=="Flight interrupted","distinguish interrupted step from finish")
		Driver.press(KEY_SPACE)
		expect(sim.core.telemetry().tick==tick+1,"interrupted step remains stopped")
		Driver.press(KEY_ESCAPE)
	else:expect(false,"missing viewer for failed step")
	expect(sim.page=="delay" and sim.pilot==before and sim.location==slot and sim.pad_index==pad,"closed interrupted step")
	expect(not digest.is_empty() and FileAccess.get_sha256(path)==digest,"preview interruption preserves controller")

func replay(sim):
	sim.action("map")
	sim.demo.begin(2)
	sim.demo.advance_to(4590)
	Driver.press(KEY_L)
	sim._process(.05)
	expect(sim.inspection and sim.demo.tick==4590 and sim.demo.paused,"frozen in viewer")
	await shot(sim,"dispatch")
	var view=sim.inspection
	expect(view.age==35 and view.samples.size()==121,"full history")
	var current=sim.core.past_pose(0)
	var past=sim.core.past_pose(view.age)
	var rotation=current.basis.get_rotation_quaternion().angle_to(past.basis.get_rotation_quaternion())
	expect(is_equal_approx(view.distance(view.age),current.origin.distance_to(past.origin)),"separation")
	expect(absf(view.angle(view.age)-rad_to_deg(rotation))<.001,"rotation")
	Driver.press(KEY_V)
	Driver.press(KEY_TAB)
	expect(view.mode==2 and sim.camera.position.is_equal_approx(current*sim.spec.camera_position),"swap camera")
	Driver.press(KEY_ESCAPE)
	expect(sim.page=="demo" and sim.demo.paused and sim.feed.visible,"back to replay")
	sim.demo.play_pause()
	sim.demo.advance_to(sim.demo.run.DURATION_MS-10)
	Driver.press(KEY_L)
	Driver.press(KEY_SPACE)
	expect(sim.demo.frozen and sim.state.tick==sim.demo.run.DURATION_MS,"step stops at last tick")
	Driver.press(KEY_SPACE)
	expect(sim.demo.frozen and sim.inspection.step_text()=="End of replay","no restart while inspecting")
	Driver.press(KEY_L)
	Driver.press(KEY_ESCAPE)

func free_flight(sim):
	var delay=sim.spec.camera_lag
	sim.launch()
	expect(sim.state.camera_lag==delay and sim.state.control_lag==sim.spec.control_lag,"delays applied")
	Driver.press(KEY_L)
	expect(sim.inspection.age==0 and sim.inspection.samples.size()==1,"no pre-launch samples")
	await shot(sim,"at-reset")
	Driver.press(KEY_ESCAPE)
	await shot(sim,"pause")
	hit(sim,"delay/inspect")
	expect(sim.page=="pause" and sim.inspection!=null,"pause button")
	Driver.press(KEY_EQUAL)
	expect(sim.inspection.age==0,"cannot look before launch")
	Driver.press(KEY_L)
	sim.resume()
	for i in 45:sim.flight(.01)
	Driver.press(KEY_F)
	for i in 16:sim.flight(.01)
	Driver.key(KEY_SPACE,true)
	for i in 70:sim.flight(.01)
	Driver.key(KEY_SPACE,false)
	expect(sim.state.armed and sim.state.p.y>sim.state.camera_p.y,"delayed flight")
	var held=sim.state.tick
	Driver.press(KEY_L)
	sim._process(.05)
	expect(sim.page=="pause" and sim.pending_hold and sim.inspection.age==delay,"frozen in flight")
	await shot(sim,"free")
	sim._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	sim._process(.05)
	sim._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	expect(sim.inspection!=null and sim.state.tick==held and sim.pending_hold,"focus cannot restart flight")
	Driver.press(KEY_SPACE)
	Driver.press(KEY_ESCAPE)
	expect(sim.page=="pause" and sim.state.tick==held and sim.pending_hold,"free flight cannot step")
	sim.pilot.input="radio"
	sim.radio_active=false
	sim.resume()
	expect(sim.page=="pause" and sim.state.tick==held,"missing radio blocks resume")
	sim.pilot.input="keys"
	sim.resume()
	for i in 40:sim.flight(.01)
	expect(sim.pending_hold and sim.state.tick==held and sim.sampled.ready,"manual rearm required")
	Driver.press(KEY_F)
	for i in 20:sim.flight(.01)
	expect(not sim.pending_hold and sim.state.armed and sim.state.tick>held,"rearmed")
	Driver.press(KEY_R)
	expect(sim.state.tick==0 and not sim.state.armed and sim.state.p==sim.core.past_pose(120).origin,"reset history")
	sim._stop_sound()

func other_locations(sim):
	if not sim.has_method("select_location"):return
	for index in range(1,sim.World.KEYS.size()):
		var key=sim.World.KEYS[index]
		if not sim.map.has_guides(key):continue
		sim.navigate("map")
		sim.select_location(index)
		expect(sim.location==index,key+" selected")
		if sim.location!=index:return
		var routes=sim.map.routes.duplicate()
		var before=sim.pilot.duplicate(true)
		sim.navigate("options")
		# Restoring a pilot can leave the map unopened with its initial routes.
		sim.map.routes=sim.demo.RUNS
		Driver.press(KEY_L)
		await shot(sim,"lab-"+key)
		var buttons=[]
		for target in sim.deck.targets:
			if target[1].begins_with("delay/watch/"):buttons.append(target[1])
		expect(buttons.size()==routes.size() and not routes.is_empty(),key+" exact button count")
		sim.action("delay/watch/dispatch")
		expect(sim.page=="delay" and not sim.inspection,key+" stale button ignored")
		for route in routes:
			var id="delay/watch/"+route.PAD
			expect(id in buttons,key+" button "+route.title)
			hit(sim,id)
			if route.PAD=="Estuary/gardens":
				sim.demo.process(.016)
				expect(sim.demo.seek_cursor>0 and sim.demo.seek_cursor<sim.demo.seek_goal,"partial southern turnaround")
				await shot(sim,"loading-South")
				Driver.press(KEY_ESCAPE)
				expect(sim.page=="delay" and not sim.inspection and sim.demo.closed and sim.location==index and sim.pilot==before,"cancel a partial turnaround")
				await frame(sim)
				hit(sim,id)
			arrive(sim)
			if not sim.inspection:
				expect(false,key+" preview "+route.title)
				return
			var tick=sim.state.tick
			expect(sim.demo.run.PAD==route.PAD and sim.Delay.title(sim.demo,sim.demo.run)==route.title,key+" correct line")
			expect(tick==sim.Delay.CATCHES.get(route.PAD,-1),key+" authored replay moment")
			if route.PAD=="Estuary/foundry":
				expect(tick==21553 and sim.inspection.distance(35)>.48,"Quay circuit first turn")
			if route.PAD=="Estuary/loft":
				expect(tick==10900 and sim.inspection.angle(35)>10. and sim.inspection.distance(35)>.9,"Fan sprint reversal")
			if route.PAD=="Estuary/beacon":
				expect(tick==50400 and sim.state.p.z>430. and absf(sim.inspection.angle(35)-10.845)<.02 and absf(sim.inspection.distance(35)-.54437)<.002,"Beacon reach south turn")
			if route.PAD=="Estuary/drydock":
				expect(tick==76500 and sim.state.p.z< -900. and absf(sim.inspection.angle(35)-10.802)<.02 and absf(sim.inspection.distance(35)-.536)<.002,"Harbour run pier turn")
			if route.PAD=="Estuary/airfield":
				expect(tick==157300 and sim.state.p.z< -1900. and absf(sim.inspection.angle(35)-10.466)<.02 and absf(sim.inspection.distance(35)-.41963)<.002,"North passage turnaround")
			if route.PAD=="Estuary/gardens":
				expect(tick==158400 and sim.state.p.z>1900. and absf(sim.inspection.angle(35)-7.594)<.02 and absf(sim.inspection.distance(35)-.290)<.002,"South passage turnaround")
			if route.PAD=="Violet/prism":
				expect(tick==8900,"Prism pass at the avenue crossing")
			if route.PAD=="Violet/spire":
				expect(tick==10260 and sim.inspection.angle(35)>10. and sim.inspection.distance(35)>.9,"Violet catch in motion")
				print("DELAY_NEON ",tick," ms 35 ms ",sim.inspection.distance(35)," m ",sim.inspection.angle(35)," deg")
				var observer=sim.camera.global_transform
				for sample in [[15,.42,5.0],[55,1.57,17.9]]:
					var ms=sample[0]
					sim.inspection.press("age/"+str(ms))
					var count=0
					for part in sim.inspection.models[1].get_children():
						if part is MultiMeshInstance3D:
							count+=1
							expect(part.multimesh.mesh!=null and part.multimesh.instance_count==8 and part.material_override!=null,"valid pose outline")
					expect(count==7,"outline all seven populated meshes on the stock quad")
					expect(sim.inspection.age==ms and sim.state.tick==tick and sim.camera.global_transform.is_equal_approx(observer),"same Neon chute observer at %d ms"%ms)
					expect(absf(sim.inspection.distance(ms)-sample[1])<.006 and absf(sim.inspection.angle(ms)-sample[2])<.06,"Neon chute measurements at %d ms"%ms)
					await shot(sim,"Violet-catch-"+str(ms))
				sim.inspection.press("age/35")
			expect(sim.demo.paused and tick>120 and tick<route.DURATION_MS and sim.state.contacts==0 and sim.state.drops==0,key+" stopped in flight")
			expect(sim.inspection.age==35 and sim.state.camera_lag==0 and sim.state.control_lag==0,key+" undelayed recording")
			await shot(sim,key+"-"+str(sim.demo.index))
			Driver.press(KEY_V)
			var past=sim.core.past_pose(35)
			expect(sim.camera.position.is_equal_approx(past*sim.spec.camera_position),key+" delayed camera")
			Driver.press(KEY_TAB)
			expect(sim.camera.position.is_equal_approx(sim.core.past_pose(0)*sim.spec.camera_position),key+" live camera")
			Driver.press(KEY_SPACE)
			expect(sim.state.tick==tick+35 and sim.demo.paused,key+" step")
			Driver.press(KEY_ESCAPE)
			expect(sim.page=="delay" and sim.demo.closed and not sim.inspection and sim.pilot==before and sim.location==index,key+" preserved pilot and site")
			expect(sim.spec.camera_lag==35 and sim.spec.control_lag==4,key+" restored delays")
			print("DELAY_ROUTE ",key," ",route.title," ",tick)
			await frame(sim)
	sim.navigate("map")
	sim.select_location(0)
	sim.navigate("delay")

func finish(sim):
	sim.set_process(false)
	sim.set_process_input(false)
	# Returning from inspection may already have cleared sim.playback.
	# The stream stays alive until the mixer also retires older voices.
	var stream_id=sim.player.stream.get_instance_id() if sim.player.stream else 0
	sim._stop_sound()
	sim.player.stream=null
	if stream_id:
		var deadline=Time.get_ticks_msec()+500
		while is_instance_id_valid(stream_id) and Time.get_ticks_msec()<deadline:
			await sim.get_tree().process_frame
		expect(not is_instance_id_valid(stream_id),"released latency mixer queue")
	print("KILN_DELAY ",checks," checks ",("PASS" if failures.is_empty() else "FAIL"))
	end(sim)

func run(sim):
	if not sim.fc.active or sim.saves.airframes.size()!=1:
		expect(false,"new isolated firmware profile required")
		await finish(sim)
		return
	sim.set_process(false)
	expect(not sim.pilot.latency and sim.spec.camera_lag==0 and sim.spec.control_lag==0,"opt in")
	var old=Profiles.new()
	old._load({"options":{"latency":true},"airframes":old.airframes})
	expect(sim.Delay.values(old.global_settings,sim.spec)==Vector2i(28,0),"old delay means parts")
	old=Profiles.new()
	old._load({"options":{"latency":true,"custom_delay":true,"input_ms":999,"video_ms":-2},"airframes":old.airframes})
	expect(sim.Delay.values(old.global_settings,sim.spec)==Vector2i(0,120),"saved limits")
	timing(sim)
	sticks(sim)
	sim.action("options")
	await shot(sim,"options")
	hit(sim,"delay/open")
	expect(sim.page=="delay","open delay")
	await shot(sim,"off")
	hit(sim,"delay/watch/cooling")
	arrive(sim)
	expect(sim.inspection and sim.inspection.age==35,"example while off")
	Driver.press(KEY_ESCAPE)
	expect(sim.page=="delay" and not sim.pilot.latency and sim.spec.camera_lag==0,"preview leaves delay off")
	sim.action("delay/input/4")
	expect(sim.spec.camera_lag==0 and sim.spec.control_lag==4,"first input edit adds no video delay")
	sim.action("delay/input/0")
	sim.action("delay/off")
	await frame(sim)
	hit(sim,"delay/video/120")
	sim.action("delay/video/+")
	expect(sim.spec.camera_lag==120 and sim.spec.control_lag==0,"manual video limit")
	sim.action("delay/input/120")
	sim.action("delay/input/+")
	expect(sim.spec.control_lag==120 and sim.spec.camera_lag==120,"manual input limit")
	sim.action("delay/off")
	hit(sim,"delay/parts")
	expect(sim.spec.camera_lag==28,"HD parts")
	Driver.press(KEY_ESCAPE)
	expect(sim.page=="options" and sim.deck.targets.is_empty(),"back clears lab buttons")
	sim.action("format")
	expect(sim.spec.camera_lag==8,"analog parts")
	sim.select_part("radio","generic")
	expect(sim.spec.control_lag==4,"buffered input profile")
	sim.select_part("radio","usb")
	sim.action("format")
	Driver.press(KEY_L)
	expect(sim.page=="delay","lab shortcut")
	await shot(sim,"parts")
	hit(sim,"delay/video/35")
	await shot(sim,"custom")
	hit(sim,"delay/input/4")
	sim.action("delay/input/+")
	expect(sim.spec.control_lag==5 and sim.spec.camera_lag==35,"one ms input step")
	sim.action("delay/input/-")
	sim.action("delay/off")
	expect(sim.spec.control_lag==0 and sim.spec.camera_lag==0,"off")
	sim.action("delay/video/55")
	expect(sim.spec.camera_lag==55 and sim.spec.control_lag==4,"video edit from Off keeps input")
	sim.action("delay/off")
	sim.action("delay/input/+")
	expect(sim.spec.camera_lag==55 and sim.spec.control_lag==5,"input step from Off uses remembered pair")
	sim.action("delay/off")
	sim.action("delay/input/4")
	expect(sim.spec.camera_lag==55 and sim.spec.control_lag==4,"input edit from Off keeps video")
	sim.action("delay/off")
	sim.action("delay/video/-")
	expect(sim.spec.camera_lag==54 and sim.spec.control_lag==4,"video step from Off uses remembered pair")
	sim.action("delay/parts")
	sim.action("delay/off")
	var muted=Profiles.new()
	expect(muted.restore() and not muted.global_settings.latency and muted.global_settings.video_ms==54 and muted.global_settings.input_ms==4,"Off preserves saved pair after Parts")
	sim.action("delay/video/35")
	expect(sim.spec.camera_lag==35 and sim.spec.control_lag==4,"editing from Off after Parts keeps custom input")
	sim.action("delay/off")
	sim.action("delay/custom")
	Driver.press(KEY_ESCAPE)
	sim.action("latency")
	expect(not sim.pilot.latency and sim.spec.camera_lag==0 and sim.spec.control_lag==0,"settings toggle off")
	sim.action("latency")
	expect(sim.spec.camera_lag==35 and sim.spec.control_lag==4,"settings toggle restores custom")
	Driver.press(KEY_L)
	var loaded=Profiles.new()
	expect(loaded.restore() and sim.Delay.values(loaded.global_settings,sim.spec)==Vector2i(35,4),"saved delays")
	await shot(sim,"split")
	interrupt(sim)
	await frame(sim)
	var before=sim.pilot.duplicate(true)
	var path=sim.saves.directory().path_join("controller.eeprom")
	var digest=FileAccess.get_sha256(path)
	var stock=[["cooling",12240],["apron",9170],["dispatch",13500]]
	for i in stock.size():
		if i>0:await frame(sim)
		var cue=stock[i]
		hit(sim,"delay/watch/"+cue[0])
		arrive(sim)
		if not sim.inspection:
			expect(false,"stock preview opened")
			await finish(sim)
			return
		var view=sim.inspection
		var tick=sim.state.tick
		expect(sim.demo.run.PAD==cue[0] and tick==cue[1] and sim.demo.paused,"cue")
		expect(view.age==35 and sim.state.control_lag==0 and sim.state.camera_lag==0,"unmodified tape")
		expect(view.distance(0)==0. and view.angle(0)<.001,"zero reference")
		expect(view.models[1].get_child_count()>0 and view.models[1].get_child(0).mesh==view.models[0].get_child(0).mesh,"shared geometry")
		await shot(sim,"cue-"+str(i))
		print("DELAY_CUE ",tick," ",sim.state.v.length()*3.6," km/h, 35 ms ",view.distance(35)," m ",view.angle(35)," deg")
		if i==0:
			var observer=sim.camera.global_transform
			Driver.press(KEY_TAB)
			expect(view.span()==120 and view.models.size()>=4,"extended trail")
			await shot(sim,"tower-wide")
			Driver.press(KEY_TAB)
			await frame(sim)
			hit(sim,"age/15")
			await shot(sim,"tower-15")
			Driver.press(KEY_RIGHT)
			expect(view.age==25 and sim.camera.global_transform.is_equal_approx(observer),"same observer")
			await shot(sim,"tower-25")
			hit(sim,"age/55")
			await shot(sim,"tower-55")
			hit(sim,"view/1")
			await shot(sim,"delayed")
			var pose=sim.core.past_pose(55)
			expect(sim.camera.position.is_equal_approx(pose*sim.spec.camera_position),"delayed lens")
			Driver.press(KEY_V)
			await shot(sim,"current")
			var now=sim.camera.global_transform
			expect(now.origin.is_equal_approx(sim.core.past_pose(0)*sim.spec.camera_position),"current lens")
			Driver.press(KEY_TAB)
			expect(view.mode==1 and sim.camera.position.is_equal_approx(pose*sim.spec.camera_position),"compare with delay")
			Driver.press(KEY_TAB)
			expect(view.mode==2 and sim.camera.global_transform.is_equal_approx(now),"compare with now")
			expect(sim.state.tick==tick and not sim.player.playing,"inspection held still")
			var prior=sim.core.past_pose(0)
			Driver.press(KEY_SPACE)
			expect(sim.demo.paused and sim.state.tick==tick+55 and sim.core.past_pose(55)==prior,"one interval")
			Driver.press(KEY_MINUS)
			expect(view.age==54,"one millisecond earlier")
			Driver.press(KEY_EQUAL)
			expect(view.age==55,"one millisecond later")
		Driver.press(KEY_ESCAPE)
		expect(sim.page=="delay" and not sim.inspection and sim.pilot==before,"back to lab")
		expect(not digest.is_empty() and FileAccess.get_sha256(path)==digest,"controller intact")
	await other_locations(sim)
	await replay(sim)
	await free_flight(sim)
	await finish(sim)
