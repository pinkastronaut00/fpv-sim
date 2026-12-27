extends RefCounted
## The menu and the native queues use the same units. No estimate of the
## computer, USB, display or flight controller response is subtracted.
const MODES=["Off","Use parts","Custom"]
const VIDEO=[0,10,15,20,25,35,40,55,80,120]
const INPUT=[0,2,4,8,12,16,20,40,80,120]

# Match hand-picked moments by launch pad. Other maps can reuse the same
# slot numbers for completely different lines.
const CATCHES={
	"cooling":12240,"apron":9170,"dispatch":13500,
	"Tideway/tide_cranes":8900,"Tideway/tide_ship":4810,
	"Mesa/wash":9400,"Mesa/chimney":14786,
	"Meridian/ribbon":5800,"Meridian/crown":10360,
	"Violet/prism":8900,"Violet/spire":10260,
	"Estuary/foundry":21553,"Estuary/loft":10900,"Estuary/beacon":50400,
	"Estuary/drydock":76500,"Estuary/airfield":157300,"Estuary/gardens":158400
}

static func title(demo,run):
	var index=demo.RUNS.find(run)
	return demo.NAMES[index] if index>=0 else run.title

static func examples(sim):
	# The original single-site map uses FlightDemo's built-in recordings.
	var routes=sim.map.get("routes")
	if routes==null:routes=sim.demo.RUNS
	var result=[]
	for i in routes.size():
		var run=routes[i]
		var at=CATCHES.get(run.PAD,roundi(run.DURATION_MS*.5))
		var cue={"index":i,"pad":run.PAD,"name":title(sim.demo,run),"tick":mini(at,run.DURATION_MS)}
		if run.PAD=="cooling":result.push_front(cue)
		else:result.append(cue)
	return result

static func inspect(sim,preview_ms=-1):
	if sim.inspection or (sim.page=="demo" and sim.demo.seek_goal>=0):return
	if sim.page=="flight":sim.pause_flight()
	if sim.page not in ["pause","demo"]:return
	if sim.page=="demo" and not sim.demo.paused and not sim.demo.frozen:sim.demo.play_pause()
	sim.inspection=preload("res://video/DelayView.gd").new()
	sim.add_child(sim.inspection)
	sim.inspection.open(sim,preview_ms)

static func selection(g,spec) -> Vector2i:
	if g.custom_delay:return Vector2i(g.video_ms,g.input_ms)
	return Vector2i(roundi(spec.video_latency_ms),roundi(spec.radio_latency_ms))

static func values(g,spec) -> Vector2i:
	return selection(g,spec) if g.latency else Vector2i.ZERO

static func configure(sim):
	var lag=values(sim.pilot,sim.spec)
	sim.spec.camera_lag=lag.x
	sim.spec.control_lag=lag.y
	sim.core.configure(sim.spec)

static func summary(sim):
	var g=sim.pilot
	var source="Custom" if g.custom_delay else "Parts estimate"
	var lag=selection(g,sim.spec)
	var prefix="Delay on   /   " if g.latency else "Delay off   /   "
	return "%s%s   /   %d ms video + %d ms input"%[prefix,source,lag.x,lag.y]

static func press(sim,id):
	if id=="inspect":
		inspect(sim)
		return
	if id=="open" and sim.page=="options":
		# A saved site can be active before the first visit to Maps. Only
		# the route names and tapes are needed here. Leave its three
		# off-screen cameras unallocated until the chart is actually shown.
		if sim.map.has_method("refresh_routes"):sim.map.refresh_routes()
		sim.navigate("delay")
		return
	if sim.page!="delay":return
	var g=sim.pilot
	if id.begins_with("watch/"):
		if not sim.fc.available:return
		var pad=id.trim_prefix("watch/")
		var cue=null
		for example in examples(sim):
			if example.pad==pad:
				cue=example
				break
		if cue==null:return
		var ms=values(g,sim.spec).x if g.latency else 35
		sim.demo.preview(cue.index,cue.tick,ms)
		return
	match id:
		"off":g.latency=false
		"parts","custom":
			g.latency=true
			g.custom_delay=id=="custom"
		_:
			if id.get_slice("/",0) not in ["video","input"]:return
			var field="video_ms" if id.begins_with("video/") else "input_ms"
			var value=id.get_slice("/",1)
			# Off only mutes the queues. Start from the remembered pair when
			# adjusting a custom channel, including a single step from Off.
			if g.latency and not g.custom_delay:
				var lag=selection(g,sim.spec)
				g.video_ms=lag.x
				g.input_ms=lag.y
			g.custom_delay=true
			g.latency=true
			if value in ["+","-"]:g[field]=clampi(g[field]+(1 if value=="+" else -1),0,120)
			else:g[field]=clampi(value.to_int(),0,120)
	# The next launch resets history. No need to reopen firmware per click.
	configure(sim)
	if not sim.saves.store():sim.notify(sim.saves.warning)

static func row(d,x,y,w,channel,heading,value,steps,help):
	d.label(heading,x,y,30,d.WHITE,d.BOLD)
	d.stepper(x+w-240,y-9,240,"delay/"+channel+"/","%d ms"%value)
	d.label(help,x,y+39,20,d.MUTED,d.BODY,0,w)
	var cell=(w+8)/steps.size()
	for i in steps.size():
		var ms=steps[i]
		d.button(x+i*cell,y+67,cell-8,51,"delay/"+channel+"/"+str(ms),str(ms),ms==value)

static func draw(d):
	var sim=d.sim
	var g=sim.pilot
	var lag=values(g,sim.spec)
	var edit=lag if g.latency else Vector2i(g.video_ms,g.input_ms)
	var mode=(2 if g.custom_delay else 1) if g.latency else 0
	var x=66.
	var wide=d.w*.5-30
	var right=x+wide+78
	var width=d.w-right-66
	d.title("SETTINGS    /    FREE FLIGHT","Latency lab")
	for i in MODES.size():
		d.button(x+i*(wide+12)/3,253,(wide-24)/3,57,"delay/"+["off","parts","custom"][i],MODES[i],mode==i)
	row(d,x,390,wide,"video","Video delay",edit.x,VIDEO,"See an earlier camera view while the quad keeps moving.")
	row(d,x,596,wide,"input","Stick delay",edit.y,INPUT,"Delay stick commands. Arm and disarm bypass this delay.")
	d.line(x,759,x+wide,759)
	d.label("Parts estimate   /   %d ms video + %d ms sticks"%[roundi(sim.spec.video_latency_ms),roundi(sim.spec.radio_latency_ms)],x,805,21,d.MUTED)
	d.line(right-39,257,right-39,823)
	d.marker(right,276,"SIMULATED DELAY")
	d.label("%d ms"%(lag.x+lag.y),right-2,368,80,d.WHITE,d.TITLE)
	d.label("Off   /   Custom values saved" if mode==0 and edit!=Vector2i.ZERO else "added in the simulator",right,405,24,d.MUTED,d.BODY,0,width)
	d.label("Your PC, display and radio add their own latency.",right,457,20,d.MUTED,d.BODY,0,width)
	d.label("The flight controller also needs time to respond.",right,486,20,d.MUTED,d.BODY,0,width)
	d.line(right,533,right+width,533)
	var lines=examples(sim)
	if not lines.is_empty():
		d.marker(right,581,"INSPECT A STOCK REPLAY    /    %d MS VIDEO"%(lag.x if g.latency else 35))
		d.label("Compare video delays without changing your flight settings." if sim.fc.available else "Replays need virtual Betaflight.",right,624,21,d.WHITE,d.BODY,0,width)
	var columns=3 if lines.size()>4 else (2 if lines.size()==4 else maxi(1,lines.size()))
	var cell=(width+12.)/columns
	for i in lines.size():
		d.button(right+(i%columns)*cell,660+floori(float(i)/columns)*63,cell-12,55,"delay/watch/"+lines[i].pad,lines[i].name,false,not sim.fc.available)
	d.label("Press L in flight or a replay to freeze any moment.",right,d.h-88,19,d.MUTED,d.BODY,0,width-182)
	d.button(right+width-154,d.h-124,154,60,"back","Done",true)
