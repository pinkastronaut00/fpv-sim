extends RefCounted

# Evaluate actual menu, shortcut and HUD drawing paths using synthetic state.
# Demo routing stops before starting a replay or opening a virtual controller.
const Flights=preload("res://FlightDemo.gd")
const REPLAY_PADS=preload("res://MapCheck.gd").REPLAY_PADS

class Companion extends RefCounted:
	func stop():
		pass

class Playback extends RefCounted:
	func get_skips():
		return 7

# Only the firmware replies are simulated here. The aircraft transaction and
# resulting report use the production menu and hangar code.
class ImportCore extends "res://FixtureCore.gd":
	var settings={}
	func controller(action,path,value):
		if action=="preview":
			return {"ok":true,"report":"1 to apply\nL1 apply  set roll_srate = 76"}
		if action=="apply":
			fc.srate.x=76
			fc.report="1 applied\nL1 applied  set roll_srate = 76"
			return fc
		var result=super.controller(action,path,value)
		if action=="open" and result.ok:result.merge(settings)
		return result

func require_notice(suite,message):
	var deck=suite.deck
	suite.expect(deck.label_in(suite.sim.note,deck.notice).has_area() and deck.has_phrase(message),"Guard notice "+message)
	suite.expect(deck.has_action("t/launch"),"Check notice with App shortcut present")
	for target in deck.targets:
		suite.expect(not deck.notice.intersects(target[0]),"Guard notice clears "+target[1])
	for i in deck.bounds.size():
		if deck.text[i]!=suite.sim.note:
			suite.expect(not deck.notice.intersects(deck.bounds[i]),"Guard notice clears "+deck.text[i])

# Start with the unsaved voltage placement from the OSD grid test.
func controller(suite):
	var sim=suite.sim
	var deck=suite.deck
	var t=sim.tuning
	var position=t.draft_xy
	t.app=Companion.new()
	suite.key(KEY_ESCAPE)
	sim.action("t/import")
	suite.expect(sim.page=="fc" and t.tab=="osd" and t.dirty and t.draft_xy==position,"OSD draft survives Esc and tab change")
	await suite.draw_page("fc")
	require_notice(suite,"Save settings or Revert")
	sim.action("t/undo")
	sim.action("t/import")
	suite.expect(t.tab=="import" and not t.dirty,"Revert allows navigation")
	await suite.draw_page("fc")
	suite.expect(deck.has_action("t/file") and deck.has_action("t/sample"),"New import choices")
	suite.expect(deck.has_phrase("IMPORT    /    VIRTUAL SETTINGS ONLY"),"Import before preview")
	t.allowed=true
	t.filename="fixture.txt"
	t.text_copy="synthetic"
	t.show_report("1 to apply\nL1 apply  roll_srate")
	sim.action("home")
	sim.action("t/app")
	suite.expect(sim.page=="fc" and t.tab=="import" and t.allowed and t.text_copy=="synthetic","Import preview survives Home and tab change")
	await suite.draw_page("fc")
	require_notice(suite,"Apply to copy or discard")
	suite.expect(deck.has_phrase("PREVIEW    /    VIRTUAL SETTINGS ONLY"),"Pending copy marked as preview")
	suite.expect(deck.has_action("t/discard") and deck.has_action("t/importcopy") and not deck.has_action("t/file"),"Pending import choices")
	sim.action("t/discard")
	sim.action("t/app")
	suite.expect(t.tab=="app" and not t.allowed and t.text_copy.is_empty(),"Discard allows navigation")
	# Draw all App states. Neither launch nor link actions are invoked.
	for status in ["Link closed","Listening","Connected"]:
		sim.fc.port=0 if status=="Link closed" else 5761
		sim.fc.clients=1 if status=="Connected" else 0
		await suite.draw_page("fc")
		suite.expect(status in deck.text and deck.has_phrase("Leave real flight controllers unplugged"),"App panel "+status)
		var link="Close link" if sim.fc.port else "Start link only"
		suite.expect(deck.label_in(link,deck.rect_for("t/plug")).has_area(),"App link label "+status)
		suite.expect(deck.has_action("t/launch")==(sim.fc.clients==0),"App launch availability "+status)
		suite.expect(deck.has_action("t/clean")==(sim.fc.port==0),"App reset availability "+status)
	t.app=null
	sim.fc.port=0
	sim.fc.clients=0
	sim.action("t/rates")

func import_report(suite):
	var sim=suite.sim
	var deck=suite.deck
	var original_core=sim.core
	var original_saves=sim.saves
	sim.core=ImportCore.new()
	sim.core.settings=sim.fc.duplicate(true)
	sim.saves=sim.Profiles.new("user://import-report.json")
	sim.saves.active().id="import_source"
	sim.pilot=sim.saves.global_settings
	sim.pilot.active=sim.saves.active().id
	sim.rebuild()
	sim.page="fc"
	sim.tuning.enter()
	sim.action("t/import")
	sim.tuning.preview("set roll_srate = 76","example.txt")
	sim.action("t/importcopy")
	var saved=sim.Profiles.new(sim.saves.file_path)
	suite.expect(saved.restore() and saved.airframes.size()==2 and saved.active().id==sim.aircraft.id and sim.aircraft.id!="import_source","Import commits a separate aircraft")
	suite.expect(not sim.tuning.allowed and sim.tuning.summary=="1 applied" and sim.tuning.edit[0][1]==76,"Committed import has a receipt")
	for dimensions in suite.SIZES:
		deck.size=dimensions
		await suite.draw_page("fc")
		suite.expect(deck.has_phrase("IMPORT REPORT") and not deck.has_phrase("PREVIEW"),"Applied import leaves preview")
		suite.expect("1 applied" in deck.text and "example.txt" in deck.text and "View only" in deck.text,"Receipt identifies applied file")
		suite.expect(not deck.has_action("t/importcopy") and deck.has_action("t/file"),"Cannot apply the same receipt again")
	sim.tuning.leave()
	sim.note=""
	sim.page="home"
	sim.core=original_core
	sim.saves=original_saves
	sim.pilot=original_saves.global_settings
	sim.rebuild()

# Compare three controller states without opening or saving a controller.
func controller_labels(suite):
	var sim=suite.sim
	var deck=suite.deck
	var selected=sim.aircraft.controller
	var active=sim.fc.active
	for mode in ["Betaflight","Kiln Acro","Offline"]:
		sim.fc.active=mode=="Betaflight"
		sim.aircraft.controller="acro" if mode=="Kiln Acro" else "firmware"
		sim.tuning.snapshot()
		await suite.draw_page("home")
		suite.expect(mode in deck.text,"Hangar identifies "+mode)
		suite.expect(("Actual Rates" in deck.text)==(mode=="Kiln Acro"),"Hangar rate subtitle "+mode)
		await suite.draw_page("fc")
		suite.expect(mode in deck.text,"Controller identifies "+mode)
		if mode=="Kiln Acro":
			suite.expect(deck.has_phrase("Actual Rates · Separate from Betaflight"),"Independent rates labelled")
			suite.expect(deck.has_phrase("ACTUAL RATES    /    KILN ACRO") and not deck.has_action("t/app"),"Independent rates only")
		elif mode=="Offline":
			suite.expect(deck.has_phrase("Unable to open") and not deck.has_action("t/app"),"Controller recovery")
		else:
			suite.expect(deck.has_phrase("ACTUAL RATES    /    PROFILE 01") and deck.has_action("t/app"),"Firmware profile")
	sim.aircraft.controller=selected
	sim.fc.active=active
	sim.tuning.snapshot()

func audio(suite):
	# Only the counter path runs. There is no audio player in the fixture.
	var sim=suite.sim
	var previous=sim.retired_skips
	sim.playback=Playback.new()
	suite.expect(sim.audio_skips()==previous+7,"Live skip count")
	sim._stop_sound()
	suite.expect(sim.playback==null and sim.audio_skips()==previous+7,"Retire skip count once")
	sim._stop_sound()
	suite.expect(sim.audio_skips()==previous+7,"Repeated stop preserves count")
	sim.retired_skips=previous

# Factory current and timer occupy the penultimate row in bf_flight.cpp. Project the
# bottom two rows through the same safe area as the OSD editor. This models
# the firmware surface independently of the in-game stick placement.
func check_sticks(suite,hd):
	var deck=suite.deck
	var format=Vector2(16,9) if hd else Vector2(4,3)
	var pixels=format*minf(deck.size.x/format.x,deck.size.y/format.y)
	var offset=Vector2(.03,.035) if hd else Vector2(9./720.,0.)
	var origin=(deck.size-pixels)*.5+pixels*offset
	var cells=Vector2(53,20) if hd else Vector2(30,16)
	var cell=pixels*(Vector2(.94,.93) if hd else Vector2.ONE)/cells
	var mode=("HD " if hd else "SD ")+str(deck.size)
	suite.expect(suite.sim.fc.active and suite.sim.pilot.osd and deck.stick_tiles.size()==2,"Factory HUD and sticks "+mode)
	for column in [1,cells.x-7]:
		var start=origin+cell*Vector2(column,cells.y-2)
		var reserved=Rect2(start,cell*Vector2(7,2))
		for panel in deck.stick_tiles:
			suite.expect(not panel.intersects(reserved),"Sticks clear "+("current " if column==1 else "timer ")+mode)

func prompts(suite):
	var sim=suite.sim
	var deck=suite.deck
	var saved_state=sim.state
	var saved_sample=sim.sampled
	var saved_fps=sim.pilot.fps
	sim.pilot.fps=true
	sim.state={"armed":false,"impact":0.,"p":Vector3.ZERO,"v":Vector3.ZERO,"volts":25.2,"status":"Waiting"}
	sim.sampled={"armed":false,"ready":false,"bound":false,"status":"Center sticks","sticks":Vector4.ZERO}
	for hd in [false,true]:
		sim.spec.hd=hd
		sim.sampled.sticks.w=0.
		sim.sampled.ready=false
		await suite.draw_page("flight")
		suite.expect(deck.has_phrase("Release the flight keys") and not deck.has_phrase("Space"),"Neutral check before arming")
		sim.sampled.sticks.w=.4
		await suite.draw_page("flight")
		suite.expect(deck.has_phrase("Release Space to lower throttle"),"Held throttle recovery")
		sim.sampled.sticks.w=0.
		sim.sampled.ready=true
		await suite.draw_page("flight")
		check_sticks(suite,hd)
		suite.expect(deck.has_phrase("Press F to arm") and not deck.has_phrase("lift off") and deck.has_phrase("Hold Space + Q + W for tuning"),"Disarmed tuning and arm before takeoff")
	sim.sampled.ready=false
	sim.sampled.armed=true
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Arming   /   Waiting") and not deck.has_phrase("lift off"),"Wait for controller")
	sim.state.soc=0.
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Battery empty") and deck.has_phrase("R resets") and not deck.has_phrase("Arming"),"Spent pack recovery")
	sim.state.soc=1.
	sim.state.armed=true
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Tap Space to lift off"),"Takeoff after arming")
	sim.lifting=true
	await suite.draw_page("flight")
	suite.expect(not deck.has_phrase("lift off"),"Takeoff cue retires")
	sim.fc.active=false
	await suite.draw_page("flight")
	suite.expect(deck.label_in("ACRO",deck.acro_tile).has_area(),"Independent mode fits its panel")
	suite.expect(deck.fps_tile.has_area() and not deck.acro_tile.intersects(deck.fps_tile),"ACRO clears FPS background")
	sim.pilot.fps=false
	await suite.draw_page("flight")
	suite.expect(deck.label_in("ACRO",deck.acro_tile).has_area() and not deck.fps_tile.has_area(),"Independent HUD without FPS")
	sim.pilot.fps=true
	sim.fc.active=true
	sim.lifting=false
	sim.radio_active=true
	sim.pending_hold=true
	sim.sampled.armed=false
	sim.sampled.bound=true
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Resume   /   Center sticks") and not deck.has_phrase("Space"),"Radio hold prompt")
	sim.sampled.ready=true
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Resume   /   Switch arm ON") and not deck.has_phrase("Press F"),"Bound radio resume")
	sim.pending_hold=false
	sim.radio_active=false
	await replay_hud(suite)
	sim.state=saved_state
	sim.sampled=saved_sample
	sim.pilot.fps=saved_fps
	for firmware in [false,true]:
		await resume_prompts(suite,firmware,"Northbank",0)
		await resume_prompts(suite,firmware,"Violet",1)

# Keep the real pause, resume and navigation paths. The simulator host stays
# outside the tree. Explicit samples replace all hardware and keyboard polling.
class ResumeCore extends RefCounted:
	var ticks=0
	var connected=true
	var request=false
	var fc={}
	var pose={"armed":false,"impact":0.,"p":Vector3(0,.07,66),"v":Vector3.ZERO,"volts":25.2,"status":"Waiting"}

	func firmware_state():
		return fc

	func interrupt():
		request=false

	# This menu fixture supplies pose and arming signals only. The full host
	# exercises the actual cold controller and journal in PracticeTest.gd.
	func reset_practice(point,yaw):
		reset_pad(point,yaw)
		return true

	func reset_pad(point,_yaw):
		pose.p=point
		pose.tick=0
		pose.q=Quaternion(Vector3.UP,_yaw)
		pose.armed=false
		pose.hover=.21
		request=false

	func receiver(_action,_arg,_value):
		return {"connected":connected,"calibrated":true,"calibrating":false}

	func sample(_dt,radio,_values,edge):
		if edge and not radio:request=true
		return {"ok":connected or not radio,"armed":request,"ready":not request,
			"bound":radio,"status":"Waiting","sticks":Vector4.ZERO}

	func tick(_dt,_values,_armed,_idle):
		ticks+=1
		pose.tick+=roundi(_dt*1000.)

	func telemetry():
		return pose.duplicate()

class ResumeHost extends "res://Main.gd":
	func _keyboard(_dt):
		return Vector4.ZERO

	func _start_sound():
		player.playing=true

	func _stop_sound():
		player.playing=false

	func render_flight(_dt,_begin,_end):
		pass

	func pilot_view():
		pass

	func preview_view():
		pass

func resume_prompts(suite,firmware,key,pad_index):
	var original=suite.sim
	var deck=suite.deck
	var g=ResumeHost.new()
	g.saves=g.Profiles.new("user://resume-prompts.json")
	g.pilot=g.saves.global_settings
	g.pilot.input="keys"
	g.pilot.fps=true # Even a clear firmware flight has a measurable label.
	g.aircraft=g.saves.active()
	g.aircraft.controller="firmware" if firmware else "acro"
	g.spec=g.Parts.spec(g.aircraft.parts)
	g.fc={"active":firmware,"available":true,"port":0}
	g.glyphs={"visible":false}
	g.player={"playing":false}
	g.core=ResumeCore.new()
	g.core.fc=g.fc
	g.studio=original.studio
	g.shade=original.shade
	g.site=g.World.new()
	g.location=g.World.KEYS.find(key)
	g.site.location=g.location
	g.site.meta=original.core.maps[key]
	g.pad_index=pad_index
	var pad=g.site.meta.pads[pad_index]
	g.pilot.pad=pad[0]
	var launch_point=g.site.point(pad,2)+Vector3.UP*maxf(0,g.spec.cg.y)
	g.feed=preload("res://video/LiveFeed.gd").new()
	g.deck=deck
	deck.sim=g
	suite.sim=g
	g.page="map"
	suite.key(KEY_ENTER)
	suite.expect(g.page=="flight" and g.pilot.launches==1 and not g.state.armed,"Enter starts disarmed "+pad[0])
	suite.expect(g.state.p.is_equal_approx(launch_point) and g.fc.active==firmware,"Start position and controller "+pad[0])
	suite.expect(g.practice.live!=null and g.practice.live.pad_id==pad[0] and g.practice.live.end_tick==0,"Recording starts at requested pad "+pad[0])
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Press F to arm"),"Fresh keyboard launch")
	suite.key(KEY_F)
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Arming   /   Waiting") and not deck.has_phrase("Space"),"Wait for controller confirmation")
	g.core.pose.armed=true
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Tap Space to lift off"),"First ground takeoff")

	# Simulate keyboard lift, focus loss and a quick return before the notice expires.
	g.lifting=true
	g.core.pose.p=launch_point+Vector3.UP*10.
	g.flight(.016)
	var held=g.core.ticks
	g._notification(g.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g._notification(g.NOTIFICATION_APPLICATION_FOCUS_IN)
	suite.expect(g.page=="pause" and g.pending_hold and not g.player.playing,"Airborne focus loss holds flight")
	await suite.draw_page("pause")
	suite.expect(deck.has_phrase("Focus lost. Flight frozen."),"Pause explains the interruption")
	suite.expect(deck.has_phrase("FREE FLIGHT     /     "+pad[1].to_upper()),"Pause names the current pad "+pad[0])
	suite.expect(deck.has_action("delay/inspect"),"Pause offers delay inspection "+pad[0])
	suite.key(KEY_ESCAPE)
	suite.expect(g.page=="flight","Esc returns to rearm")
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(g.pending_hold and g.core.ticks==held and deck.has_phrase("Resume   /   Press F to arm"),"Keyboard waits for rearm")
	suite.expect(not deck.has_phrase("Flight frozen."),"Resume retires pause message")
	suite.key(KEY_F)
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(g.core.ticks==held+1 and not g.pending_hold and g.player.playing,"Rearm resumes the held pose")
	suite.expect(g.state.p.is_equal_approx(launch_point+Vector3.UP*10.) and g.pilot.pad==pad[0],"Resume keeps elevated pose "+pad[0])
	suite.expect(not deck.has_phrase("Flight frozen."),"Active flight clears stale pause notice")
	suite.expect(deck.has_phrase("Tap Space for throttle") and not deck.has_phrase("lift off"),"Airborne throttle reminder")

	# A real reset must also clear the reminder for the previous sortie.
	g.pause_flight()
	suite.key(KEY_R)
	suite.expect(g.page=="flight" and not g.pending_hold and not g.state.armed,"Reset releases the previous hold")
	suite.expect(g.state.p.is_equal_approx(launch_point) and g.pad_index==pad_index,"Reset returns to "+pad[0])
	suite.expect(g.practice.recent!=null and g.practice.recent.count>1 and g.practice.live!=null and g.practice.live.count==1,"Reset preserves the last recording")
	suite.key(KEY_F)
	g.core.pose.armed=true
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(deck.has_phrase("Tap Space to lift off"),"Ground prompt restored after reset")

	# A failed radio resume must keep its warning. A restored, switch-bound
	# radio waits for an explicit arm request and never offers keyboard lift.
	g.pilot.input="radio"
	g.radio_active=true
	g.pause_flight()
	held=g.core.ticks
	g.core.connected=false
	g.resume()
	suite.expect(g.page=="pause" and g.pending_hold and not g.player.playing,"Blocked resume preserves pause")
	suite.expect(g.pilot.pad==pad[0] and g.location==g.World.for_pad(pad[0]),"Blocked resume preserves "+pad[0])
	await suite.draw_page("pause")
	suite.expect(deck.has_phrase("Reconnect and rescan") and g.core.ticks==held,"Blocked resume explains the hold")
	g.core.connected=true
	g.radio_active=true
	g.resume()
	suite.expect(g.page=="flight","Restored radio can resume")
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(g.core.ticks==held and deck.has_phrase("Resume   /   Switch arm ON"),"Reconnected radio awaits switch")
	suite.expect(not deck.has_phrase("Reconnect") and not deck.has_phrase("Space"),"Fresh radio instructions")
	g.core.request=true
	g.flight(.016)
	await suite.draw_page("flight")
	suite.expect(g.core.ticks==held+1 and not deck.has_phrase("Space"),"Radio uses direct throttle")

	g.pause_flight()
	g.action("radio")
	g.action("keys")
	g.action("back")
	suite.expect(g.page=="home" and g.pilot.input=="keys","Radio to keyboard handoff")
	await suite.draw_page("home")
	suite.expect("Keyboard" in deck.text and not deck.has_phrase("Keyboard selected."),"Selection notice retires on Back")
	suite.expect(pad[1] in deck.text,"Hangar still shows "+pad[0])
	g.notify("Open Controller to create a clean copy or select Kiln Acro.")
	await suite.draw_page("home")
	suite.expect(deck.notice.has_area(),"Recovery notice still visible")
	for i in deck.text.size():
		if deck.text[i]!=g.note:
			suite.expect(not deck.notice.intersects(deck.bounds[i]),"Home notice clears "+deck.text[i])
	for target in deck.targets:
		suite.expect(not deck.notice.intersects(target[0]),"Home notice clears target "+target[1])
	suite.sim=original
	deck.sim=original
	g.site.free()
	g.feed.free()
	g.free()

func delay_routes(suite,key):
	var sim=suite.sim
	var deck=suite.deck
	var available=sim.fc.available
	var routes=sim.map.routes
	# The pilot may open the lab directly after a restart. A fresh map object
	# initially offers Northbank even if the hangar restored a different site.
	sim.map.routes=Flights.RUNS
	sim.page="options"
	suite.key(KEY_L)
	suite.expect(sim.page=="delay" and sim.map.routes.size()==routes.size(),"Delay lab restores "+key)
	for enabled in [true,false]:
		sim.fc.available=enabled
		await suite.draw_page("delay")
		var buttons=0
		for hit in deck.targets:
			if hit[1].begins_with("delay/watch/"):buttons+=1
		suite.expect(buttons==(routes.size() if enabled else 0),"Available delay examples "+key)
		for i in routes.size():
			var name=Flights.NAMES[i] if key=="Northbank" else routes[i].title
			var button=deck.rect_for("delay/watch/"+routes[i].PAD)
			suite.expect(name in deck.text and button.has_area()==enabled,"Delay example "+name)
			if enabled:suite.expect(deck.label_in(name,button).has_area(),"Full delay button label "+name)
		var stale="Violet/prism" if key=="Northbank" else "dispatch"
		sim.action("delay/watch/"+(stale if enabled else routes[0].PAD))
		suite.expect(sim.page=="delay" and sim.inspection==null and sim.note=="","Reject stale or disabled delay example "+key)
	sim.fc.available=available
	suite.key(KEY_ESCAPE)
	suite.expect(sim.page=="options" and deck.targets.is_empty(),"Leaving delay lab clears replay buttons")

func replay_hud(suite):
	var sim=suite.sim
	var deck=suite.deck
	var demo=Flights.new()
	demo.attach(sim)
	var original=sim.demo
	var previous=sim.location
	sim.demo=demo
	demo.closed=false
	for index in sim.World.KEYS.size():
		var key=sim.World.KEYS[index]
		if not sim.map.has_guides(key):continue
		sim.location=index
		sim.site.location=index
		sim.site.meta=sim.core.maps[key]
		sim.map.open()
		await delay_routes(suite,key)
		for i in sim.map.routes.size():
			demo.index=i
			demo.run=sim.map.routes[i]
			demo.pad_id=REPLAY_PADS[key][i]-1
			demo.frozen=false
			var cues=Flights.CALLOUTS[i] if index==0 else demo.run.cues
			var title=Flights.NAMES[i] if index==0 else demo.run.title
			suite.expect(not cues.is_empty() and cues[0][0]==0,"Opening cue "+title)
			var last=-1
			for cue in cues:
				suite.expect(cue[0]>last and cue[0]<demo.run.DURATION_MS,"Ordered cue "+title)
				last=cue[0]
				demo.tick=last
				await suite.draw_page("demo")
				suite.expect(deck.has_phrase(title.to_upper()) and cue[1] in deck.text,"Active replay cue "+cue[1])
				suite.expect(deck.has_phrase("1× REPLAY") and deck.has_phrase("Space  Pause") and deck.has_phrase("L  Delay"),"Playback controls "+title)
				suite.expect(deck.has_phrase("B  Clear feed" if sim.pilot.video_fx else "B  Signal FX"),"Replay signal control "+title)
			suite.key(KEY_TAB)
			await suite.draw_page("demo")
			suite.expect(demo.slow and deck.has_phrase("½ SPEED") and sim.location==index,"Replay Tab stays on "+key)
			sim._notification(sim.NOTIFICATION_APPLICATION_FOCUS_OUT)
			sim._notification(sim.NOTIFICATION_APPLICATION_FOCUS_IN)
			await suite.draw_page("demo")
			suite.expect(demo.paused and deck.has_phrase("PAUSED") and deck.has_phrase("Space  Resume"),"Replay paused on focus loss")
			suite.key(KEY_SPACE)
			suite.key(KEY_TAB)
			await suite.draw_page("demo")
			suite.expect(not demo.paused and not demo.slow and demo.tick==last and deck.has_phrase("1× REPLAY"),"Resume at the same cue "+title)
			demo.frozen=true
			demo.tick=demo.run.DURATION_MS
			await suite.draw_page("demo")
			suite.expect(deck.has_phrase("ENDED") and deck.has_phrase("Space  Replay"),"Ended replay")
			suite.expect(deck.has_phrase("Enter to start at pad %02d with your build"%(demo.pad_id+1)),"Fly from replay pad")
	sim.demo=original
	sim.location=previous
	sim.site.location=previous
	sim.site.meta=sim.core.maps[sim.World.KEYS[previous]]
	sim.map.open()
