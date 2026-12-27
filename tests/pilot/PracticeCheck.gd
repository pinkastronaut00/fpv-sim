extends RefCounted
## Exercise the real practice overlay with the pilot suite's four canvas
## sizes, production fonts and generated names. No files or host calls.
const Tape = preload("res://practice/Recording.gd")
const Practice = preload("res://practice/Practice.gd")

func _hitboxes(suite, tag: String):
	var deck=suite.deck
	var bounds=Rect2(Vector2.ZERO,deck.size)
	for i in deck.targets.size():
		var r: Rect2 = deck.targets[i][0]
		var id: String = deck.targets[i][1]
		suite.expect(bounds.encloses(r) and r.size.y>=40,tag+" control "+id)
		for k in i:
			var other=deck.targets[k]
			if other[0].intersects(r) or other[1]==id:
				suite.expect(false,tag+" targets "+id+" / "+other[1])

func _clip(location, pad):
	var tape=Tape.new()
	var state={"tick":0,"armed":false,"q":Quaternion.IDENTITY,"p":Vector3.ZERO,"volts":25.2,"soc":1.}
	if not tape.begin(location,state,Vector4.ZERO,pad):return null
	for step in 4:
		state.tick+=50
		state.armed=true
		state.p+=Vector3(.2,.2,-1.2)
		state.v=Vector3(4,4,-24)
		if not tape.capture(state,Vector4(1.,-1.,.5,1.)):return null
	return tape

func _pad_titles(suite,p):
	var sim=suite.sim
	var seen=0
	for location in sim.World.KEYS.size():
		sim.location=location
		sim.site.meta=sim.core.maps[sim.World.KEYS[location]]
		for pad in sim.site.meta.pads:
			sim.pad_index=sim.site.meta.pads.find(pad)
			seen+=1
			p.tape=_clip(location,pad[0])
			p.live=p.tape
			if not p.tape:
				suite.expect(false,"Unknown practice pad "+pad[0])
				continue
			p.frame=p.tape.seek(100.)
			p.panel="view"
			await suite.draw_page("pause")
			var d=suite.deck
			suite.expect(d.has_phrase(pad[1]) and d.has_phrase("100%") and d.has_phrase("00:00.100"),"Recording "+pad[1])
			suite.expect(d.has_action("dvr/ghost") and d.has_action("dvr/save") and d.has_action("dvr/spot"),"Live actions "+pad[1])
			_hitboxes(suite,"DVR")
			p.panel=""
			await suite.draw_page("pause")
			suite.expect(d.has_phrase(pad[1].to_upper()) and d.has_action("practice"),"Pause "+pad[1])
			_hitboxes(suite,"Pause")
	suite.expect(seen==43,"Practice titles for all starts")

func _library(suite,p):
	var d=suite.deck
	for k in 24:
		p.rows.append({"slot":k+1,"available":k%6!=3,"status":"protected" if k%6==3 else "saved",
			"deletable":k%6!=3,"recovered":k%6==2,"p":Vector3(-1999.9,182.1,1999.9),
			"yaw":-1.,"location":5 if k%6!=4 else 4,"pad_id":"Estuary/seagate" if k%6!=4 else "Violet/prism",
			"view":{"hd":k%2==0,"tilt":60},"duration_ms":120000})
	p.recent=p.live
	for tab in ["library","spots"]:
		p.panel=tab
		for k in 4:
			p.page=k
			p.confirm=k*6+1 if k%2==0 else 0
			p.switch_slot=k*6+5 if k%2==1 else 0
			await suite.draw_page("pause")
			_hitboxes(suite,tab)
			suite.expect(d.has_phrase("%d / 4"%(k+1)) and d.has_phrase("24  /  24"),"Full "+tab)
			suite.expect(d.has_action("dvr/prev")== (k>0) and d.has_action("dvr/next")== (k<3),"Page ends")
			suite.expect(d.has_action("dvr/previous") and d.has_action("dvr/latest"),"Two recent flights")
			suite.expect(d.has_action("dvr/keep") and d.has_phrase("Recovered") and d.has_phrase("Protected folder"),"Status rows")
			suite.expect(not d.has_action("dvr/delete/"+str(k*6+4)) and not d.has_action("dvr/open/"+str(k*6+4)),"Unusable slot")
			if p.confirm:
				suite.expect(d.rect_for("dvr/keep").get_center().x>d.rect_for("dvr/erase/"+str(p.confirm)).end.x,"Keep under previous pointer")
			else:
				suite.expect(d.has_action("dvr/switch/"+str(p.switch_slot)) and d.has_phrase("Leave this flight?"),"Confirm travel")
	p.rows.clear()
	p.confirm=0
	p.switch_slot=0
	p.page=0
	p.live=null
	p.recent=null
	for tab in ["library","spots"]:
		p.panel=tab
		await suite.draw_page("home")
		_hitboxes(suite,"Empty "+tab)
		suite.expect(d.has_action("dvr/fly") and d.has_phrase("No saved"),"Empty "+tab)

func run(suite):
	var sim=suite.sim
	var prior=[sim.practice,sim.location,sim.site.meta,sim.pad_index,sim.note,sim.page]
	var p=Practice.new()
	p.attach(sim)
	sim.practice=p
	sim.note=""
	p.strip.resize(240)
	p.strip.fill(.5)
	await _pad_titles(suite,p)
	for pair in [[120,"playback"],[240,"reverse"],[355,"Save this recording"],[490,"level launch"],[670,"Chase this flight"],[856,"Reset to record"],[suite.deck.w-400.,"recordings"]]:
		suite.deck.pointer=Vector2(75+pair[0],suite.deck.h-76)
		p.panel="view"
		await suite.draw_page("pause")
		suite.expect(suite.deck.has_phrase(pair[1]),"Explain transport "+pair[1])
	suite.deck.pointer=Vector2(-1,-1)
	p.saved_slot=24
	p.panel="view"
	p.message="Choose this ghost from the hangar to fly from its original pad."
	for index in p.SPEEDS.size():
		p.speed=index
		p.playing=index%2==0
		await suite.draw_page("pause")
		suite.expect(suite.deck.has_phrase(p.speed_label()) and not suite.deck.has_action("dvr/save"),"Saved transport "+p.speed_label())
		_hitboxes(suite,"Transport")
	p.message=""
	p.panel="retry"
	p.journal.target_tick=299999
	p.journal.progress=.915
	await suite.draw_page("pause")
	suite.expect(suite.deck.targets.size()==1 and suite.deck.has_action("dvr/cancel") and suite.deck.has_phrase("04:59.999"),"Retry card")
	p.panel=""
	p.spot_slot=24
	p.failed=true
	await suite.draw_page("pause")
	suite.expect(suite.deck.has_phrase("SPOT 24") and not suite.deck.has_action("resume") and suite.deck.has_action("reset"),"Recovery")
	await _library(suite,p)
	print("Practice pages ",suite.deck.size," 43 pads, 24 slots, 5 playback speeds")
	sim.practice=prior[0]
	sim.location=prior[1]
	sim.site.meta=prior[2]
	sim.pad_index=prior[3]
	sim.note=prior[4]
	sim.page=prior[5]
