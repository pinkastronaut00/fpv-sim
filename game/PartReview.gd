extends RefCounted
## Workbench previews are pure aircraft edits. Only Apply may touch the
## active craft, controller, save generations or simulated flight model.
const Parts=preload("res://catalog/Catalog.gd")
const BuildEdit=preload("res://aircraft/BuildEdit.gd")
const Match=preload("res://aircraft/Match.gd")
const CLEAR_NAMES={"grams":"mass","charge":"charge","milliohm":"pack resistance"}
var sim
var source={}
var from_page="bench"
var slot=""
var options=[]
var index=0
var plan={}
var fitted={}
var proposed={}
var current_view=false

func open(host,key,id,origin="bench"):
	if host.page!=origin or origin not in ["bench","options"] or key not in Parts.slots():return
	sim=host
	from_page=origin
	source=sim.aircraft.duplicate(true)
	fitted=Match.spec(source)
	sim.navigate("parts")
	select_slot(key,id)

func select_slot(key,id):
	slot=key
	options=Parts.options(slot,fitted.get("whoop",false))
	for n in options.size():
		if options[n].id==id:
			select(n)
			return
	cancel()

func select(n):
	index=posmod(n,options.size())
	plan=BuildEdit.preview(source,slot,options[index].id)
	proposed=Match.spec(plan.aircraft)
	current_view=false
	refresh()

func refresh():
	var spec=(fitted if current_view else proposed).duplicate()
	var frame=source if current_view else plan.aircraft
	spec.tilt=frame.tilt
	sim.studio.refresh(spec,frame.accent)
	sim.deck.targets.clear()
	sim.deck.queue_redraw()

func leave():
	sim.studio.refresh(sim.spec.duplicate(),sim.aircraft.accent)
	source={}
	plan={}
	sim.workshop.orbiting=false

func cancel():
	sim.navigate(from_page)

func allowed():
	return plan.valid and not plan.changed.is_empty() and plan.compatible and sim.saves.allow_write and not sim.fc.port and not sim.saves.copying()

func apply(copy):
	if not allowed() or (copy and not sim.workshop.can_copy()):return
	if sim.aircraft!=source or sim.saves.active()!=source:
		cancel()
		sim.notify("The aircraft changed. Open the preview again.")
		return
	var chosen=options[index].id
	var key=slot
	if from_page=="bench":sim.slot=Parts.slots().find(key)
	var page=from_page
	if not sim.apply_part(key,chosen,copy):
		# Return to the actual selected aircraft after a failed transaction.
		cancel()
		sim.notify(sim.copy_error)
		return
	cancel()
	if copy:sim.notify("Fitted to "+sim.aircraft.name+". Original preserved.")
	elif page=="options":sim.notify("Video kit changed. "+str(sim.aircraft.tilt)+"° tilt   /   "+str(sim.aircraft.fov)+"° FOV")
	else:sim.notify("Fitted "+Parts.part(key,chosen).label+".")

func press(id):
	match id:
		"back","pr/cancel":cancel()
		"pr/apply":apply(false)
		"pr/copy":apply(true)
		"pr/fitted":
			if plan.changed.is_empty():return
			current_view=not current_view
			refresh()
		"pr/slot-","pr/slot+":
			if from_page!="bench":return
			var keys=Parts.slots()
			var which=keys[posmod(keys.find(slot)+(1 if id.ends_with("+") else -1),keys.size())]
			sim.slot=keys.find(which)
			select_slot(which,source.parts[which])
		_:
			if id.begins_with("pr/item/"):
				var part_id=id.get_slice("/",2)
				for i in options.size():
					if options[i].id==part_id:select(i)

func key(event):
	if event.alt_pressed or event.meta_pressed:return
	var code=event.keycode
	if event.ctrl_pressed:
		if code==KEY_D:press("pr/copy")
		return
	if event.shift_pressed:
		if code in [KEY_LEFT,KEY_RIGHT]:sim.workshop.orbit(Vector2(.16 if code==KEY_RIGHT else -.16,0.))
		elif code in [KEY_UP,KEY_DOWN]:sim.workshop.orbit(Vector2(0.,.12 if code==KEY_DOWN else -.12))
		return
	match code:
		KEY_DOWN,KEY_RIGHT:select(index+1)
		KEY_UP,KEY_LEFT:select(index-1)
		KEY_PAGEUP:press("pr/slot-")
		KEY_PAGEDOWN:press("pr/slot+")
		KEY_ESCAPE,KEY_P:cancel()
		KEY_TAB:press("pr/fitted")
		KEY_ENTER,KEY_KP_ENTER:press("pr/apply")

func measures(s):
	var mass=["Flight mass","%.1f g"%s.grams]
	var pack=["Power pack","%dS   %d mAh"%[s.cells,s.capacity_mah]]
	var energy=["Nominal energy","%.1f Wh"%(s.cells*3.7*s.capacity_mah*.001)]
	var load_draw=["Avionics","%.1f W"%s.avionics_watts]
	var cg=["CG behind center","%+.1f mm"%(s.cg.z*1000.)]
	match slot:
		"frame","prop":
			var fit=Parts.clearance(s.selection)
			return [mass,["Wheelbase","%.0f mm"%(s.wheelbase_m*1000.)],["Prop gap","%.1f mm"%fit.disc_gap_mm]]
		"motor","esc","fc":
			return [mass,pack,["Motor speed","%d KV"%s.kv] if slot=="motor" else (["ESC rating","%d A"%s.esc_amps] if slot=="esc" else load_draw)]
		"battery":return [mass,pack,energy]
		"camera","vtx","goggles":
			return [mass,["Video kit","HD" if s.hd else "Analog"],["Parts delay","%.1f ms"%s.video_latency_ms]]
		"radio":return [mass,["Input delay","%.1f ms"%s.radio_latency_ms],load_draw]
	return [mass,cg,load_draw]

func record(item):
	if slot in Parts.OFFBOARD:return "Offboard    /    %.1f ms estimated delay"%item.latency_ms
	if item.grams==0:return "No component installed"
	var mass=("%.1f g"%item.grams) if item.quantity==1 else ("%d × %.1f g"%[item.quantity,item.grams])
	var fields=[mass]
	var box=item.size_mm
	if box!=Vector3.ZERO:
		fields.append("Model box   %s × %s × %s mm"%[String.num(box.x,2),String.num(box.y,2),String.num(box.z,2)])
	if item.watts>0:fields.append("%.2f W"%item.watts)
	if item.has("latency_ms"):fields.append("%.1f ms"%item.latency_ms)
	return "    /    ".join(fields)

func draw_metrics(d,x,y,width,stacked):
	var old=measures(proposed if current_view else fitted)
	var values=measures(fitted if current_view else proposed)
	if not stacked:d.line(x,y,x+width,y)
	var span=width if stacked else width/3.
	for i in 3:
		var xx=x if stacked else x+i*span
		var yy=y+i*110. if stacked else y
		var value=values[i]
		d.label(value[0],xx,yy+28,18,d.MUTED)
		d.label(value[1],xx,yy+65,33,d.WHITE,d.BOLD,0,span-12.)
		if old[i][1]!=value[1]:
			d.label(("Preview   " if current_view else "Fitted   ")+old[i][1],xx,yy+91,18,d.AMBER,d.BODY,0,span-8.)

func draw(d):
	var x=65.
	var left=minf(570.,d.w*.34)
	var rx=x+left+60.
	var width=d.w-rx-65.
	var active=source.parts[slot]
	var item=Parts.part(slot,active) if current_view else options[index]
	var changed=not plan.changed.is_empty()
	var low=proposed.cells==4 and plan.aircraft.get("motor_limit",100)<=60 and plan.aircraft.controller=="firmware"
	d.marker(x,132,"WORKBENCH    /    PARTS    /    %02d OF %02d"%[index+1,options.size()])
	if from_page=="bench":d.stepper(x,183,left,"pr/slot",Parts.label(slot))
	else:d.label("Choose a camera",x,194,34,d.WHITE,d.BOLD)
	var row=226.
	var spacing=minf(75.,(d.h-row-158.)/options.size())
	for i in options.size():
		var part=options[i]
		var old=part.id==active
		var yy=row+i*spacing
		var area=Rect2(x,yy,left,spacing-5)
		var hot=d.hit(area.position.x,yy,left,area.size.y,"pr/item/"+part.id)
		if i==index:d.glass.focus_row(d,area)
		elif hot:d.tile(x,yy,left,area.size.y,Color("ffffff1e"))
		else:d.line(x,yy+spacing-3,x+left,yy+spacing-3)
		var text=d.INK if i==index else d.WHITE
		d.label(part.label,x+18,yy+area.size.y*.5+7,22,text,d.BOLD,0,left-146.)
		var detail="FITTED" if old else ("OFFBOARD" if slot in Parts.OFFBOARD else "%.1f g"%(part.grams*part.quantity))
		d.label(detail,x+left-18,yy+area.size.y*.5+6,16,text,d.MONO,2,106)
	var base=d.h-399.
	var stacked=base<630.
	var height=base-247.+(107. if stacked else 0.)
	var slot_w=width-240. if stacked else width
	var model_w=minf(slot_w,height*1360./880.)
	d.preview(rx+(slot_w-model_w)*.5,246.+(height-model_w*880./1360.)*.5,model_w)
	d.marker(rx,132,("FITTED" if current_view or not changed else "PREVIEW")+"    /    "+item.source.to_upper())
	d.label(item.label,rx,183,40,d.WHITE,d.TITLE,0,width-250.)
	d.label(item.details,rx,211,19,d.MUTED,d.BODY,0,width)
	d.label(record(item),rx,240,17,d.WHITE,d.MONO,0,width)
	d.button(rx+width-225,143,225,48,"pr/fitted","Show preview   /   Tab" if current_view else "Show fitted   /   Tab",false,not changed)
	if stacked:
		draw_metrics(d,rx+slot_w+12.,246.+(height-330.)*.5,228.,true)
	else:draw_metrics(d,rx,base,width,false)
	d.line(rx,base+110,rx+width,base+110)
	var y=base+140.
	if plan.linked.is_empty():
		d.marker(rx,y,"NO LINKED CHANGES")
	else:
		d.marker(rx,y,"ALSO CHANGES")
		for i in plan.linked.size():
			var linked=plan.linked[i]
			var a=Parts.part(linked,source.parts[linked]).label
			var b=Parts.part(linked,plan.after[linked]).label
			d.label(Parts.label(linked),rx,y+30.+27.*i,18,d.MUTED,d.BODY,0,width*.2)
			d.label(a+"   →   "+b,rx+width*.22,y+30.+27.*i,19,d.WHITE,d.BOLD,0,width*.78)
	var reason=""
	if not plan.cleared.is_empty():
		var names=[]
		for field in plan.cleared:names.append(CLEAR_NAMES[field])
		reason="Clears Match inputs for "+", ".join(names)+"."
	if reason!="":d.label(reason,rx,d.h-142,19,d.AMBER,d.BOLD,0,width)
	if not sim.saves.allow_write:d.label("Read only. Preview changes without saving.",rx,d.h-114,19,d.AMBER)
	elif not plan.compatible:d.label(plan.warnings[0],rx,d.h-114,19,d.AMBER,d.BOLD,0,width)
	elif low:d.label("This motor limit can prevent 4S liftoff. Check Controller → Motors.",rx,d.h-114,19,d.AMBER,d.BOLD,0,width)
	elif not plan.warnings.is_empty():d.label(plan.warnings[0],rx,d.h-114,19,d.MUTED,d.BODY,0,width)
	d.label("↑ ↓   Choose part    /    Drag to orbit",x,d.h-117,18,d.MUTED,d.MONO,0,left)
	d.button(x,d.h-92,left,56,"pr/cancel","Cancel    /    Esc")
	d.button(rx,d.h-92,width*.5-8,56,"pr/copy","Apply preview to copy    /    Ctrl+D" if current_view else "Apply to copy    /    Ctrl+D",false,not allowed() or not sim.workshop.can_copy())
	d.button(rx+width*.5+8,d.h-92,width*.5-8,56,"pr/apply","Apply preview    /    Enter" if current_view else "Apply    /    Enter",true,not allowed())
