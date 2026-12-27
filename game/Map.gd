extends RefCounted
const Approach=preload("res://lines/Approach.gd")
const Circuit=preload("res://lines/EstuaryCircuit.gd")
const Reach=preload("res://lines/EstuaryReach.gd")
const Harbour=preload("res://lines/HarbourRun.gd")
const North=preload("res://lines/SoundNorth.gd")
const South=preload("res://lines/SoundSouth.gd")
const Flights=preload("res://FlightDemo.gd")
const SECOND_ROUTES={
	"Tideway":preload("res://lines/DockRun.gd"),
	"Mesa":preload("res://lines/MesaRun.gd"),
	"Meridian":preload("res://lines/CrownDive.gd"),
	"Violet":preload("res://lines/VioletDive.gd"),
	"Estuary":preload("res://lines/EstuarySprint.gd")
}

static func has_guides(key:String) -> bool:
	return key=="Northbank" or SECOND_ROUTES.has(key)
## The overview and preview render the same scene the pilot flies. Both
## cameras draw once on demand and stay inactive during regular flight.
const PADS={
	"apron":["OPEN APPROACH","Stay low under the hook and pipe rack.","Pull up after the rack for a loop."],
	"boilers":["PIPE RACKS","Skim under two rows of pipes, then","edge right between hoppers 3 and 2."],
	"silos":["VERTICAL DIVE","Dive silo 06. Take the low south exit","and ease left between tanks 01 and 02."],
	"inside":["INDOOR","Fly over a turbine and through a","broken window or a missing roof panel."],
	"field":["OPEN SPACE","Use the straight to check hover, roll","reversal and a low throttle catch."],
	"roof":["ROOFTOP","Aim west at the nearest roof opening.","Drop through its centre past the crane."],
	"rail":["FREIGHT YARD","Follow the tracks past the freight cars.","Hook back around the crane bridge."],
	"east":["EAST MILL","Line up a bay in the rolling mill.","Trace the steelwork high into the roof."],
	"cooling":["VERTICAL DIVE","Go above the striped rim, drop inside","and exit between the concrete piers."],
	"switchyard":["TECHNICAL","Slip through the yellow striped gate.","Loop a gantry or dive the lattice tower."],
	"dispatch":["LOADING BAYS","Cut under the sawtooth roof. Look for","a way out through the collapsed corner."]
}
var sim
var chart:SubViewport
var overview:Camera3D
var view:SubViewport
var preview:Camera3D
var landscape:Camera3D
var routes=Flights.RUNS
var hot=-1
var plan_size=0.
var chart_rect:Rect2

func attach(host):
	sim=host

func camera_for(size):
	var viewport=SubViewport.new()
	viewport.size=size
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.msaa_3d=Viewport.MSAA_2X
	sim.add_child(viewport)
	var cam=Camera3D.new()
	viewport.add_child(cam)
	cam.current=true
	return cam

func refresh_routes():
	var key=sim.World.KEYS[sim.location]
	if key=="Northbank":
		routes=Flights.RUNS
	elif not has_guides(key):
		routes=[]
	else:
		routes=[Circuit.new() if key=="Estuary" else Approach.new(key),SECOND_ROUTES[key].new()]
		if key=="Estuary":routes.append_array([Reach.new(),Harbour.new(),North.new(),South.new()])

func open():
	refresh_routes()
	if not chart:
		var top=camera_for(Vector2i(1440,1440))
		overview=top
		chart=top.get_parent()
		top.projection=Camera3D.PROJECTION_ORTHOGONAL
		top.position=Vector3(0,251,0)
		top.rotation_degrees=Vector3(-90,0,0)
		top.near=5.
		top.far=262.
		var env=Environment.new()
		env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color=Color("b4c4ce")
		env.ambient_light_energy=.81
		env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure=1.18
		top.environment=env
		preview=camera_for(Vector2i(960,540))
		view=preview.get_parent()
		preview.fov=57
		preview.far=1600.
		preview.near=.035
	overview.size=sim.World.map_width(sim.location)
	overview.position.y=26. if sim.World.KEYS[sim.location]==sim.World.HOUSE else 251.
	preview.far=sim.World.sight_range(sim.location)
	if sim.location!=0:
		if not landscape:
			landscape=camera_for(Vector2i(960,540))
		landscape.far=sim.World.sight_range(sim.location)
		var view_data=sim.site.meta.views[0]
		landscape.position=sim.site.point(view_data,1)
		landscape.look_at(sim.site.point(view_data,4))
		landscape.fov=view_data[7]
		landscape.get_parent().render_target_update_mode=SubViewport.UPDATE_ONCE
	chart.render_target_update_mode=SubViewport.UPDATE_ONCE
	aim()

func aim():
	if not preview:return
	var pad=sim.site.meta.pads[sim.pad_index]
	preview.position=sim.site.point(pad,2)+Vector3.UP*1.66
	# Flight headings increase clockwise from north. Godot rotates positive
	# yaw toward the west when looking down the local negative Z axis.
	preview.rotation_degrees=Vector3(pad[9] if pad.size()>9 else 8.,-pad[5],0)
	if pad[0]=="roof":preview.rotation_degrees.x=-12
	if pad[0]=="cooling":preview.rotation_degrees.x=23
	view.render_target_update_mode=SubViewport.UPDATE_ONCE

func here(index):
	if index<0 or index>=sim.site.meta.pads.size():return
	sim.change_pad(index-sim.pad_index)

func marker_pos(pad):
	# The two pads in the turbine building are only 13 metres apart.
	var offset=Vector2.ZERO
	if pad[0]=="inside":offset=Vector2(-20,7)
	if pad[0]=="roof":offset=Vector2(16,-19)
	var anchor=origin_for(pad)
	if sim.World.KEYS[sim.location]=="Estuary":
		# Outer pads are 100 m inside the boundary. Keep the full click
		# target within the chart and point its leader at the true centre.
		var box=chart_rect.grow(-41.)
		return anchor.clamp(box.position,box.end)
	return anchor+offset

func origin_for(pad):
	return chart_rect.get_center()+Vector2(pad[2],pad[4])*plan_size/sim.World.map_width(sim.location)

func location_tabs(d,y,usable):
	var span=(usable+10.)/sim.World.NAMES.size()
	for index in sim.World.NAMES.size():
		var x=66.+index*span
		var selected=index==sim.location
		var id="location/"+str(index)
		var over=d.hit(x,y,span-10,45,id)
		var glow=d.glass.feedback(id,over)
		d.surface(Rect2(x,y,span-10,45),d.LIME if selected else Color("ffffff10").lerp(Color("ffffff39"),glow),13)
		var tight=span<244.
		var inset=35. if tight else 52.
		d.label("%02d"%(index+1),x+(9 if tight else 17),y+29,15 if tight else 16,d.INK if selected else d.MUTED,d.MONO)
		d.label(sim.World.NAMES[index],x+inset,y+30,20 if tight else 22,d.INK if selected else d.WHITE,d.BOLD,0,span-inset-(19 if tight else 26))

func conditions(d,y,width):
	var g=sim.pilot
	var rows=[
		["Wind","wind",sim.WindConfig.preset_label(g.wind)],
		["Wind heading","wind_dir",sim.WindConfig.dir_label(g.get("wind_dir",0),sim.location)],
		["Turbulence","wind_gust",sim.WindConfig.gust_label(g.get("wind_gust",0),g.wind)]]
	var span=(width+24.)/3.
	for i in rows.size():
		var x=66.+i*span
		d.label(rows[i][0],x+(span-24.)*.5,y+17,17,d.LIME,d.BOLD,1)
		d.stepper(x,y+47,span-24.,rows[i][1],rows[i][2])

func draw(d):
	var entries=sim.site.meta.pads
	var chosen=sim.pad_index
	var pad=entries[chosen]
	var info=PADS.get(pad[0],["FREE FLIGHT","Take off and find a line.",""])
	if pad.size()>=9:info=pad.slice(6,9)
	var northbank=sim.location==0
	var usable=d.w-132.
	# The chart and pad list share a bottom strip. The scout and guides
	# keep the entire column height, including on six-route maps.
	var column_height=minf(d.h-248.,usable*.462+80.)
	plan_size=column_height-80.
	var left=floorf((usable-plan_size-74.)*.44)
	var x=66.+left+37.
	var y=(d.h-column_height)*.5+54.
	location_tabs(d,y-68.,usable)
	var right=x+plan_size+37.
	var width=d.w-right-66.
	chart_rect=Rect2(x,y,plan_size,plan_size)
	conditions(d,y+plan_size+10.,x+plan_size-66.)
	var short_list=plan_size<510. and entries.size()>8
	var heading=65. if short_list else 111.
	var gap=minf(51. if northbank else 65.,(plan_size-heading-2.)/entries.size())
	# Give the long pad list the full column on narrower canvases. The
	# selected pad's preview remains visible next to the chart.
	var panorama=not northbank and (entries.size()<=8 or plan_size>=718.)
	if panorama and (entries.size()>4 or plan_size<500.):
		gap=minf(54.,(plan_size-minf(284.,plan_size*.52))/entries.size())
	var first=y+heading
	var pointer=d.pointer
	hot=-1
	for i in entries.size():
		if Rect2(66,first+i*gap,left,gap-2).has_point(pointer) or marker_pos(entries[i]).distance_to(pointer)<19.:
			hot=i
			break
	d.marker(66,y+14,"FREE FLIGHT     /     %02d PADS"%entries.size())
	d.label("Launch map",63,y+(44 if short_list else 78),28 if short_list else 63,d.WHITE,d.TITLE,0,left)
	d.line(66,first-12,66+left,first-12)
	for i in entries.size():
		var top=first+i*gap
		var center=top+gap*.5
		var is_current=i==chosen
		var over=d.hit(66,top,left,gap-2,"pin/"+str(i)) or i==hot
		if is_current or over:
			d.tile(66,top,left,gap-2,d.LIME if is_current else Color("ffffff25"))
		d.label("%02d"%(i+1),80,center+5,16,d.INK if is_current else d.MUTED,d.MONO)
		d.label(entries[i][1],126,center+6,22,d.INK if is_current else d.WHITE,d.BOLD,0,left-100)
		if is_current:d.chevron(66+left-24,center,1,d.INK,6.)
	if panorama:
		var height=minf(left*.5625,plan_size-entries.size()*gap-157.)
		var photo=Rect2(66,y+plan_size-height,left,height)
		var crop=maxf(0.,540.-960.*height/left)
		d.draw_texture_rect_region(landscape.get_parent().get_texture(),photo,Rect2(0,crop*.5,960,540.-crop))
		d.marker(66,photo.position.y-14,"AREA VIEW")
	preview_map(d,entries,chosen)
	var slots=routes.size()
	var tight=slots>4 and column_height<570.
	var compact=column_height<540. or (slots>4 and column_height<752.)
	var row_step=34. if tight else (42. if compact else 52.)
	var replay_top=y+column_height+5.-row_step*slots
	var controls=145. if tight else (192. if compact else 245.)
	# Reserve the complete launch panel plus a heading above the guides.
	var area=Rect2(right,y,width,minf(width*.5625,replay_top-y-controls-40.))
	# Cover the frame even with a wide monitor. Never stretch the view.
	var crop=540.-minf(540.,960.*area.size.y/area.size.x)
	d.draw_texture_rect_region(view.get_texture(),area,Rect2(0,crop*.5,960,540.-crop))
	d.tile(right,y,width,32,Color("201914db"))
	d.label("SCOUT VIEW  %02d"%(chosen+1),right+12,y+21,15,d.LIME,d.MONO)
	d.label("FPV  %d° tilt / %d° FOV"%[sim.aircraft.tilt,sim.aircraft.fov],right+width-12,y+21,15,d.WHITE,d.MONO,2,width-158)
	if tight:
		# Share one heading line so all six guides still leave a usable preview.
		d.label(pad[1],right,area.end.y+31,30,d.WHITE,d.TITLE,0,width-156.)
		d.label(info[0],right+width,area.end.y+29,15,d.LIME,d.MONO,2,146.)
		d.label(info[1],right,area.end.y+58,18,d.MUTED,d.BODY,0,width)
		d.label(info[2],right,area.end.y+80,18,d.MUTED,d.BODY,0,width)
	else:
		var sy=area.end.y+(25 if compact else 35)
		d.marker(right,sy,info[0])
		d.label(str(pad[1]),right-1,sy+(43 if compact else 57),42 if compact else 55,d.WHITE,d.TITLE,0,width)
		d.label(info[1],right,sy+(72 if compact else 94),20,d.MUTED,d.BODY,0,width)
		d.label(info[2],right,sy+(96 if compact else 121),20,d.MUTED,d.BODY,0,width)
	var launch_height=45 if tight else (52 if compact else 59)
	d.button(right,area.end.y+controls-launch_height,width,launch_height,"launch","Fly here     /     Enter",true)
	var coords="EAST  %+.1f m     NORTH  %+.1f m"%[pad[2],-pad[4]]
	if not northbank:
		coords="HEIGHT  %.1f m     HDG  %03d°     "%[pad[3],posmod(roundi(pad[5]),360)]+coords
	# Reserve the full instrument readout, including three-digit heights
	# and signed coordinates, before fitting the keyboard hints.
	var narrow=d.w<1450.
	var readout=d.label(coords,d.w-66,d.h-22,13 if narrow else 15,d.MUTED,d.MONO,2)
	var keys="Tab  Switch map  /  ↑ ↓  Pad  /  Click pin"
	if slots>4 or narrow:keys="Tab  Map  /  ↑ ↓  Pad  /  Click pin"
	var shortcuts=PackedStringArray()
	for i in slots:
		var start_pad=0
		for j in entries.size():
			if entries[j][0]==routes[i].PAD:
				start_pad=j+1
				break
		if start_pad==0:continue
		var top=replay_top+row_step*i
		if shortcuts.is_empty():d.marker(right,top-18,"WATCH A LINE     /     STOCK K5")
		shortcuts.append(str(i+1))
		var on=d.hit(right,top,width,row_step-5,"play/"+str(i))
		d.tile(right,top,width,row_step-5,Color("ffffff38") if on else Color("ffffff17"))
		top-=(52.-row_step)*.5
		d.surface(Rect2(right+12,top+11,25,25),d.LIME,6)
		d.label(str(i+1),right+24,top+29,16,d.INK,d.MONO,1)
		d.label(Flights.NAMES[i] if northbank else routes[i].title,right+49,top+31,21,d.WHITE,d.BOLD,0,width-218)
		d.label("PAD %02d  ·  %.1f s"%[start_pad,routes[i].DURATION_MS*.001],right+width-15,top+30,15,d.MUTED,d.MONO,2)
	if not shortcuts.is_empty():keys+="   /   "+"  ".join(shortcuts)+"    Watch a line"
	keys+="   /   M  Back"
	if narrow:keys=" ".join(keys.split(" ",false))
	d.label(keys,66,d.h-22,15,d.MUTED,d.MONO,0,usable-readout-32.)

func preview_map(d,entries,chosen):
	var x=chart_rect.position.x
	var y=chart_rect.position.y
	var size=plan_size
	d.draw_texture_rect(chart.get_texture(),chart_rect,false,Color(.74,.88,.84))
	d.tile(x,y,size,size,Color("061c244d"))
	for cell in range(1,10):
		var t=size*cell/10.
		var color=Color("ebf4fb43") if cell==5 else Color("ebf4fb1b")
		d.line(x+t,y,x+t,y+size,color)
		d.line(x,y+t,x+size,y+t,color)
	d.draw_rect(chart_rect,Color("a6c0bd66"),false,1.)
	# Draw the horizontal camera angle behind the markers. A displaced pin
	# still points from the real launch position, even on the turbine roof.
	var origin_point=origin_for(entries[chosen])
	var heading=deg_to_rad(entries[chosen][5])-PI*.5
	var half_angle=deg_to_rad(sim.aircraft.fov)*.5
	var inset=origin_point-chart_rect.position
	var radius=minf(size*.14,minf(minf(inset.x,inset.y),size-maxf(inset.x,inset.y))-2.)
	# All twelve quay headings point toward the centre of the chart.
	# Their view cones can use the full inward distance at an edge.
	if sim.World.KEYS[sim.location]=="Estuary":radius=size*.14
	var cone=PackedVector2Array([origin_point])
	for i in 25:
		var angle=heading+lerpf(-half_angle,half_angle,i/24.)
		cone.append(origin_point+Vector2.from_angle(angle)*radius)
	d.draw_colored_polygon(cone,Color("ffbf7835"))
	for edge in [cone[1],cone[-1]]:
		d.draw_line(origin_point,edge,Color("121917b0"),3.,true)
		d.draw_line(origin_point,edge,Color("ffbf78d0"),1.4,true)
	d.draw_arc(origin_point,radius,heading-half_angle,heading+half_angle,25,Color("ffbf7880"),1.2,true)
	for i in entries.size():
		var p=marker_pos(entries[i])
		var origin=origin_for(entries[i])
		var current=i==chosen
		var color=d.LIME if current else (d.WHITE if hot==i else Color("e6eeec"))
		d.hit(p.x-17,p.y-17,34,34,"pin/"+str(i))
		if p!=origin:
			d.draw_line(origin,p,color,1.9,true)
			d.draw_circle(origin,2.8,color)
		if current:
			var dir=Vector2.from_angle(heading)
			var side=Vector2(-dir.y,dir.x)
			d.draw_colored_polygon(PackedVector2Array([p+dir*31,p+dir*18-side*6,p+dir*18+side*6]),color)
		if hot==i or current:d.draw_arc(p,20,0,TAU,40,color,1.5,true)
		d.draw_circle(p,16,d.INK,true,-1,true)
		d.draw_circle(p,14,color,true,-1,true)
		d.label("%02d"%(i+1),p.x,p.y+5,14,d.INK,d.MONO,1)
	d.tile(x+15,y+15,47,58,d.DARK)
	d.label("N",x+38,y+36,16,d.WHITE,d.MONO,1)
	d.draw_colored_polygon(PackedVector2Array([Vector2(x+38,y+42),Vector2(x+29,y+62),Vector2(x+38,y+58),Vector2(x+47,y+62)]),d.LIME)
	var bar=size*.1
	d.tile(x+14,y+size-61,bar+25,48,d.DARK)
	d.line(x+26,y+size-25,x+26+bar,y+size-25,d.WHITE,2.)
	for a in [x+26,x+26+bar]:d.line(a,y+size-31,a,y+size-22,d.WHITE,2.)
	d.label("%d m"%roundi(sim.World.map_width(sim.location)/10.),x+26,y+size-36,15,d.WHITE,d.MONO)
