extends RefCounted
## Exercise the production map and command handlers with isolated save data.
## Location builds return pilot metadata only. Replay requests stop before
## activation of the virtual controller.
const Flights=preload("res://FlightDemo.gd")
const REPLAY_PADS={"Northbank":[1,9,11],"Tideway":[1,3],"Mesa":[1,4],"Meridian":[1,2],"Violet":[1,2],"Estuary":[1,2,3,5,9,11],"House":[]}
const QUAY_PADS=[["Estuary/foundry","Foundry quay"],["Estuary/loft","Sail loft"],
	["Estuary/beacon","Beacon steps"],["Estuary/sluice","Sluice house"],
	["Estuary/drydock","Drydock"],["Estuary/seagate","Sea gate"],
	["Estuary/eventpier","Grandstand"],["Estuary/headland","Headland"],
	["Estuary/airfield","Airfield"],["Estuary/railyard","Terminus"],
	["Estuary/gardens","Gardens"],["Estuary/highland","Highland"]]
const VIOLET_PADS=[["Violet/prism","Prism Walk"],["Violet/spire","Spire roof"],
	["Violet/arcade","Night market"],["Violet/orbit","Orbit deck"]]

class Picker extends RefCounted:
	var picks=[]
	func begin(i):
		picks.append(i)

func tabs(suite):
	var sim=suite.sim
	var deck=suite.deck
	var edge=0.
	for index in sim.World.NAMES.size():
		var name=sim.World.NAMES[index]
		var tab=deck.rect_for("location/"+str(index))
		suite.expect(tab.has_area() and tab.position.x>edge and tab.end.x<=deck.size.x,"Separate tab "+name)
		suite.expect(deck.label_in(name,tab).has_area() and deck.label_in("%02d"%(index+1),tab).has_area(),"Full tab label "+name)
		edge=tab.end.x
	suite.expect(not deck.has_action("location/"+str(sim.World.NAMES.size())),"No extra map tab")

func conditions(suite):
	var deck=suite.deck
	for key in ["wind","wind_dir","wind_gust"]:
		for side in ["-","+"]:
			var id=key+side
			var rect=deck.rect_for(id)
			suite.expect(rect.size==Vector2(42,42) and rect.position.y>suite.sim.map.chart_rect.end.y and rect.end.y<deck.size.y-39,"Map stepper "+id)
			for target in deck.targets:
				if target[1]!=id:suite.expect(not rect.intersects(target[0]),id+" clears "+target[1])

func map_rows(suite,single=false):
	var sim=suite.sim
	var deck=suite.deck
	var pad=sim.site.meta.pads[sim.pad_index]
	var northbank=sim.location==0
	var count=sim.map.routes.size()
	var numbers=REPLAY_PADS[sim.World.KEYS[sim.location]]
	var expected=1 if single else numbers.size()
	suite.expect(count==expected,"Replay count "+pad[0])
	var coords="EAST  %+.1f m     NORTH  %+.1f m"%[pad[2],-pad[4]]
	if not northbank:
		coords="HEIGHT  %.1f m     HDG  %03d°     "%[pad[3],posmod(roundi(pad[5]),360)]+coords
		for cue in pad.slice(6,9):suite.expect(cue in deck.text,"Approach cue "+pad[0])
	var keys=""
	for label in deck.text:
		if label.begins_with("Tab "):keys=label
	var hint="  ".join(["1","2","3","4","5","6"].slice(0,expected))
	suite.expect("Tab" in keys and "↑" in keys and "↓" in keys and "Back" in keys,"Map navigation hints")
	suite.expect(("Watch a line" in keys)==(expected>0),"Guided shortcut visibility "+pad[0])
	if expected>0:suite.expect(hint+"    Watch a line" in keys,"Playable shortcuts "+pad[0])
	for i in range(expected,6):suite.expect(str(i+1) not in keys,"Absent shortcut "+str(i+1)+" on "+pad[0])
	var footer=Rect2(66,deck.size.y-39,deck.size.x-132,33)
	var tips=deck.label_in(keys,footer)
	var readout=deck.label_in(coords,footer)
	suite.expect(tips.has_area() and readout.has_area(),"Full map footer "+pad[0])
	var space=readout.position.x-tips.end.x
	suite.expect(space>=32.,"Footer clearance "+pad[0]+" "+str(space))
	for value in [keys,coords]:
		var width=deck.MONO.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		suite.expect(is_equal_approx(deck.label_in(value,footer).size.x,width),"Full size footer "+value)
	var launch=deck.rect_for("launch")
	suite.expect(launch.has_area() and (expected==0 or deck.rect_for("play/0").position.y-launch.end.y>=39.9),"Launch clears replay heading "+pad[0])
	suite.expect(sim.map.chart_rect.end.y<=footer.position.y and deck.rect_for("location/0").position.y>=96,"Map clears header and footer "+pad[0])
	var gap=INF
	for i in 6:
		var row=deck.rect_for("play/"+str(i))
		suite.expect(row.has_area()==(i<expected),"Replay row availability "+pad[0])
		if i>=count or i>=expected:continue
		var tape=sim.map.routes[i]
		var number=numbers[i]
		suite.expect(sim.site.meta.pads[number-1][0]==tape.PAD,"Demo pad for "+tape.PAD)
		if sim.World.KEYS[sim.location]=="Estuary":
			suite.expect(tape.title==["Quay circuit","Fan sprint","Beacon reach","Harbour run","North passage","South passage"][i],"Quay demo title "+str(i+1))
			suite.expect(tape.DURATION_MS==[90000,27600,109200,171500,169800,169400][i],"Quay demo duration "+str(i+1))
		if sim.World.KEYS[sim.location]=="Violet":
			suite.expect(tape.title==["Prism pass","Neon chute"][i],"Violet demo title "+str(i+1))
			suite.expect(tape.DURATION_MS>0 and (i!=0 or tape.DURATION_MS==15300),"Violet demo duration "+str(i+1))
		var badge=deck.label_in(str(i+1),Rect2(row.position+Vector2(12,(row.size.y-25.)*.5),Vector2(25,25)))
		var title=deck.label_in(Flights.NAMES[i] if northbank else tape.title,row)
		var meta=deck.label_in("PAD %02d  ·  %.1f s"%[number,tape.DURATION_MS*.001],row)
		suite.expect(badge.has_area() and title.has_area() and meta.has_area(),"Demo row "+str(i+1)+" at pad "+str(sim.pad_index+1))
		suite.expect(badge.end.x<title.position.x and title.end.x<meta.position.x,"Demo row order "+str(i+1))
		gap=minf(gap,meta.position.x-title.end.x)
	if northbank and sim.pad_index==0:
		print("Map %s demo row width %.1f minimum title gap %.1f"%[deck.size,deck.rect_for("play/0").size.x,gap])
	return space

func pad_controls(suite,i):
	var sim=suite.sim
	var deck=suite.deck
	var pads=sim.site.meta.pads
	var pad=pads[i]
	var current=sim.map.marker_pos(pad)
	var row=deck.rect_for("pin/"+str(i))
	var hits=[]
	for entry in deck.targets:
		if entry[0].has_point(current):hits.append(entry[1])
	suite.expect(hits==["pin/"+str(i)] and deck.label_in(pad[1],row).has_area(),"Selectable pin and row "+pad[0])
	suite.expect(sim.pad_index==i and sim.World.for_pad(pad[0])==sim.location,"Map pad "+pad[0])
	var width=sim.World.map_width(sim.location)
	suite.expect(sim.map.overview.size==width and deck.has_phrase("%d m"%roundi(width*.1)),"Map scale "+pad[0])
	if sim.World.KEYS[sim.location]=="Estuary":
		suite.expect(pad.slice(0,2)==QUAY_PADS[i],"Estuary pad ID and name "+str(i+1))
		var offset=Vector2(pad[2],pad[4])*sim.map.plan_size/width
		var anchor=sim.map.chart_rect.get_center()+offset
		var zone=sim.map.chart_rect.grow(-41.)
		suite.expect(sim.map.origin_for(pad).is_equal_approx(anchor),"Launch position "+pad[0])
		suite.expect(current.is_equal_approx(anchor.clamp(zone.position,zone.end)),"Quay pin position "+pad[0])
		suite.expect(sim.map.chart_rect.grow(-32.).has_point(current),"Pin, arrow and ring inside chart "+pad[0])
		suite.expect(row.size.y>=32.,"Selectable launch row height "+pad[0])
	if sim.World.KEYS[sim.location]=="Violet":
		suite.expect(pad.slice(0,2)==VIOLET_PADS[i],"Violet pad ID and name "+str(i+1))
		var pitch=pad[9] if pad.size()>9 else 8.
		suite.expect(absf(sim.map.preview.rotation_degrees.x-pitch)<.001,"Scout pitch "+pad[0])
	suite.expect(sim.map.preview.position.is_equal_approx(sim.site.point(pad,2)+Vector3.UP*1.66),"Scout position "+pad[0])
	var yaw=sim.map.preview.rotation_degrees.y
	suite.expect(absf(wrapf(yaw+pad[5],-180.,180.))<.001,"Compass and scout agree "+pad[0])
	suite.key(KEY_UP)
	suite.expect(sim.pad_index==posmod(i-1,pads.size()),"Previous pad "+pad[0])
	deck.activate(current)
	suite.expect(sim.pad_index==i and sim.pilot.pad==pad[0],"Click pin "+pad[0])
	suite.key(KEY_RIGHT)
	suite.expect(sim.pad_index==(i+1)%pads.size(),"Next pad via right arrow "+pad[0])
	deck.activate(row.get_center())
	suite.expect(sim.pad_index==i and sim.pilot.pad==pad[0],"Click row "+pad[0])
	suite.key(KEY_DOWN)
	suite.expect(sim.pad_index==(i+1)%pads.size(),"Next pad "+pad[0])

func shortcuts(suite):
	var sim=suite.sim
	var deck=suite.deck
	var replay=sim.demo
	# Exercise the production out-of-range guard. A valid key here would
	# produce an unavailable-controller notice before opening any replay.
	var was_available=sim.fc.available
	sim.fc.available=false
	for i in range(sim.map.routes.size(),6):
		suite.key(KEY_1+i)
		suite.expect(sim.page=="map" and replay.closed and sim.note=="","Absent replay key "+str(i+1))
	sim.fc.available=was_available
	sim.demo=Picker.new()
	var selected=sim.pad_index
	for i in sim.map.routes.size():
		var code=KEY_1+i
		suite.key(code,false,true)
		suite.key(code,false,false,true)
		suite.expect(sim.demo.picks.is_empty(),"Ignore modified and repeated demo keys")
		suite.key(code)
		suite.expect(sim.demo.picks==[i],"Demo key "+str(i+1))
		deck.activate(deck.rect_for("play/"+str(i)).get_center())
		suite.expect(sim.demo.picks==[i,i],"One key and one click select demo "+str(i+1))
		sim.demo.picks.clear()
		suite.expect(sim.pad_index==selected and not sim.launched,"Replay preserves free flight choice")
	sim.page="home"
	suite.key(KEY_1)
	suite.expect(sim.demo.picks.is_empty(),"Demo keys only on map")
	sim.page="map"
	sim.demo=replay

func limited_routes(suite):
	var sim=suite.sim
	var deck=suite.deck
	var first=sim.site.meta.pads[0]
	var routes=sim.map.routes
	# An approach alone should only advertise key 1.
	sim.map.routes=[routes[0]]
	await suite.draw_page("map")
	map_rows(suite,true)
	shortcuts(suite)
	# A mismatched site has no start for its recording. Never show a
	# PAD 00 badge, a clickable row or a shortcut for this recording.
	var id=first[0]
	first[0]="fixture/missing"
	await suite.draw_page("map")
	suite.expect(not deck.has_action("play/0") and not deck.has_phrase("PAD 00"),"Missing launch pad removes replay")
	suite.expect(not deck.has_phrase("Watch a line") and not deck.has_phrase("WATCH A LINE"),"Missing launch pad removes shortcut")
	suite.expect(deck.has_action("launch") and deck.has_phrase("Switch map"),"Free flight remains available")
	first[0]=id
	sim.map.routes=routes

func notice(suite,message):
	var deck=suite.deck
	await suite.draw_page("map")
	suite.expect(message!="" and deck.label_in(message,deck.notice).has_area(),"Map warning "+message)
	for target in deck.targets:
		suite.expect(not deck.notice.intersects(target[0]),"Map warning clears "+target[1])
	for i in deck.text.size():
		if deck.text[i]!=message:
			suite.expect(not deck.notice.intersects(deck.bounds[i]),"Map warning clears "+deck.text[i])

func save_retry(suite):
	var sim=suite.sim
	var working=sim.saves.file_path
	var saved=FileAccess.get_file_as_bytes(working)
	sim.saves.file_path="user://missing-parent/launch.json"
	suite.key(KEY_DOWN)
	await notice(suite,sim.saves.warning)
	suite.expect(sim.pad_index==1 and FileAccess.get_file_as_bytes(working)==saved,"Failed save keeps prior file and live pad")
	sim.saves.file_path=working
	suite.key(KEY_DOWN)
	var restored=sim.Profiles.new(working)
	suite.expect(restored.restore() and restored.global_settings.pad==sim.pilot.pad,"Pad retry persists")
	suite.expect(sim.pad_index==2 and sim.note=="","Pad retry clears warning")
	sim.notify("Unrelated notice")
	sim.map.here(0)
	suite.expect(sim.note=="Unrelated notice","A successful pad save preserves other notices")
	sim.note=""

func transition(suite,index):
	var sim=suite.sim
	var deck=suite.deck
	var next=(index+1)%sim.World.KEYS.size()
	var site=sim.site
	var name=sim.World.NAMES[next]
	var selected=sim.pilot.pad
	var camera=sim.map.preview.position
	suite.key(KEY_TAB,false,true)
	suite.key(KEY_TAB,false,false,true)
	suite.expect(sim.location==index,"Ignore modified and repeated map keys")
	sim.core.failed_location=next
	suite.key(KEY_TAB)
	suite.expect(sim.location==index and site==sim.site and sim.pilot.pad==selected,"Failed transition preserves map and pad")
	suite.expect(sim.map.preview.position==camera and name in sim.note,"Failed transition names destination and preserves scout")
	await notice(suite,sim.note)
	var tab=deck.rect_for("location/"+str(next))
	suite.expect(deck.label_in(name,tab).has_area(),"Location tab label "+name)
	sim.core.failed_location=-1
	deck.activate(tab.get_center())
	suite.expect(sim.location==next and sim.note=="" and deck.targets.is_empty(),"Retry by click clears warning and stale targets")
	# The next map can load even if its pad cannot be saved. Its warning
	# must survive the transition instead of being erased on entry.
	var working=sim.saves.file_path
	sim.saves.file_path="user://missing-parent/launch.json"
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==index and sim.pilot.pad==selected,"Shift+Tab restores pad in memory")
	await notice(suite,sim.saves.warning)
	sim.saves.file_path=working
	suite.key(KEY_TAB)
	suite.expect(sim.location==next and sim.note=="","Tab retires old save warning")
	sim.core.failed_location=index
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==next and sim.note!="","Failure before map exit")
	sim.core.failed_location=-1
	suite.key(KEY_ESCAPE)
	suite.expect(sim.page=="home" and sim.note=="","Back clears map warning")
	await suite.draw_page("home")
	suite.expect(sim.site.meta.pads[sim.pad_index][1] in deck.text and deck.has_action("map"),"Hangar pad "+name)
	suite.key(KEY_B)
	suite.expect(sim.page=="bench","Map to Workbench by keyboard")
	suite.key(KEY_ESCAPE)
	suite.key(KEY_M)
	suite.expect(sim.page=="map" and sim.location==next,"Return from editor to "+name)

func city_wrap(suite):
	var sim=suite.sim
	var deck=suite.deck
	# A failed reverse wrap must preserve the launch and active geometry.
	var house=sim.core.maps.House
	sim.core.maps.erase("House")
	var original_site=sim.site
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==0 and sim.site==original_site and "House" in sim.note,"Missing House on reverse wrap")
	sim.core.maps.House=house
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==6 and sim.note=="","Reverse wrap retries House")
	sim.map.here(3)
	var saved_house=sim.Profiles.new(sim.saves.file_path)
	suite.expect(saved_house.restore() and saved_house.global_settings.pad=="House/landing","House landing reloads by namespaced ID")
	sim.map.here(0)
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==5 and sim.note=="","Reverse transition reaches Estuary")
	sim.map.here(3)
	var saved_quay=sim.Profiles.new(sim.saves.file_path)
	suite.expect(saved_quay.restore() and saved_quay.global_settings.pad=="Estuary/sluice","Sluice house reloads by namespaced ID")
	sim.map.here(0)
	var city=sim.core.maps.Violet
	sim.core.maps.erase("Violet")
	var before=sim.site
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==5 and sim.site==before and "Violet City" in sim.note,"Missing city on reverse transition")
	sim.core.maps.Violet=city
	suite.key(KEY_TAB,true)
	suite.expect(sim.location==4 and sim.note=="","Reverse wrap retries the fifth site")
	sim.map.here(3)
	var saved=sim.Profiles.new(sim.saves.file_path)
	suite.expect(saved.restore() and saved.global_settings.pad=="Violet/orbit" and sim.World.for_pad(saved.global_settings.pad)==4,
		"Orbit deck reloads by namespaced ID")
	await suite.draw_page("map")
	var old_targets=[]
	for id in ["launch","play/0","play/1","pin/2","location/1"]:
		old_targets.append(deck.rect_for(id).get_center())
	var replay=sim.demo
	var picker=Picker.new()
	sim.demo=picker
	var original=FileAccess.get_file_as_bytes(sim.saves.file_path)
	var backup=FileAccess.get_file_as_bytes(sim.saves.file_path+".bak")
	var warning=sim.saves.warning
	sim.saves.warning="Hangar storage unavailable. Temporary Acro only."
	sim.saves.allow_write=false
	# Several keys and a click can arrive before the next draw. Ignore every
	# target from the previous layout, including the launch and demo buttons.
	for reverse in [false,true]:
		for step in sim.World.KEYS.size():
			var target=posmod(4+(-1 if reverse else 1)*(step+1),sim.World.KEYS.size())
			suite.key(KEY_TAB,reverse)
			for old in old_targets:deck.activate(old)
			suite.expect(sim.location==target and sim.site.location==target and deck.targets.is_empty(),"Rapid map change "+str(target))
			suite.expect(sim.pilot.pad==("Violet/orbit" if target==4 else sim.site.meta.pads[0][0]),"Restore pad on rapid map change")
			suite.expect(not sim.launched and picker.picks.is_empty() and sim.page=="map","Ignore stale map buttons")
	sim.demo=replay
	await notice(suite,sim.saves.warning)
	suite.key(KEY_UP)
	suite.expect(sim.pilot.pad=="Violet/arcade" and FileAccess.get_file_as_bytes(sim.saves.file_path)==original and
		FileAccess.get_file_as_bytes(sim.saves.file_path+".bak")==backup,"Read-only city keeps both saved generations")
	sim.saves.allow_write=true
	sim.saves.warning=warning
	sim.map.here(1)
	suite.expect(sim.note=="" and saved.restore() and saved.global_settings.pad=="Violet/spire","Spire roof retry saved")
	suite.key(KEY_TAB)
	suite.expect(sim.location==5 and sim.pad_index==0 and sim.camera.far==8000.,"Forward to Estuary")
	suite.key(KEY_TAB)
	suite.expect(sim.location==6 and sim.pad_index==0 and sim.camera.far==200.,"Forward to House")
	suite.key(KEY_TAB)
	suite.expect(sim.location==0 and sim.pad_index==0 and sim.pilot.pad=="apron" and sim.camera.far==sim.World.sight_range(0),"Forward wrap to Northbank")

func run(suite):
	var sim=suite.sim
	var deck=suite.deck
	var maps=JSON.parse_string(FileAccess.get_file_as_string("res://map-fixture.json"))
	maps.Northbank={"pads":[["apron","Turbine apron",0,.072,66,0],["boilers","Boiler row",-45.9,.072,72,0],
		["silos","Silo approach",26.85,.072,36,17],["inside","Turbine hall",0,.174,21,0],
		["field","Test field",0,.072,154,0],["roof","Roof deck",8.75,16.307,11.5,-75],
		["rail","West siding",-176,.072,81,0],["east","East mill",144,.072,40,0],
		["cooling","Cooling tower",-44,.072,-99,0],["switchyard","Switchyard",-124,.072,101.5,180],
		["dispatch","Dispatch hall",158,.072,178,0]]}
	sim.core.maps=maps
	sim.site.meta=maps.Northbank
	sim.location=0
	sim.pad_index=0
	sim.last_pad.clear()
	sim.navigate("map")
	suite.expect(sim.World.KEYS==REPLAY_PADS.keys() and sim.World.NAMES.slice(4)==["Violet City","Estuary Quays","House"],"Seven location order")
	var min_gap=INF
	for index in sim.World.KEYS.size():
		var pads=sim.site.meta.pads
		suite.expect(sim.location==index and pads.size()==(11 if index==0 else (12 if index==5 else 4)),"Launch count "+sim.World.NAMES[index])
		for i in pads.size():
			sim.aircraft.fov=[75,118,150][i%3]
			await suite.draw_page("map")
			if i==0:
				tabs(suite)
				conditions(suite)
				if deck.size==Vector2(1600,900):
					for dimensions in [Vector2(1280,720),Vector2(1920,1080)]:
						deck.size=dimensions
						await suite.draw_page("map")
						conditions(suite)
					deck.size=Vector2(1600,900)
					await suite.draw_page("map")
			suite.expect(deck.has_phrase("SCOUT VIEW  %02d"%(i+1)),"Scout view")
			suite.expect(deck.has_phrase("FPV  25° tilt / %d° FOV"%sim.aircraft.fov),"Actual FPV angles")
			min_gap=minf(min_gap,map_rows(suite))
			pad_controls(suite,i)
		shortcuts(suite)
		if index!=0 and sim.map.has_guides(sim.World.KEYS[index]):await limited_routes(suite)
		await save_retry(suite)
		await transition(suite,index)
	await city_wrap(suite)
	print("Map %s minimum footer gap %.1f"%[deck.size,min_gap])
	sim.aircraft.fov=118
	suite.key(KEY_M)
	suite.expect(sim.page=="home" and sim.location==0 and sim.pad_index==0,"M exits after map wrap")
	await suite.draw_page("home")
	suite.expect(deck.has_action("launch") and deck.has_action("map"),"Hangar entry points")
	suite.expect(deck.studio_rect.position.y>80 and deck.studio_rect.end.y<deck.size.y-158,"Hangar preview clears navigation and flight details")
	await suite.draw_page("pause")
	suite.expect(deck.has_action("resume") and deck.has_action("reset"),"Pause actions")

	await preload("res://AircraftMenuCheck.gd").new().run(suite)
