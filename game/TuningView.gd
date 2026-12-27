extends RefCounted

const AXIS=["Roll","Pitch","Yaw"]
const TINT=[Color("fff0cf"),Color("dbbaff"),Color("ff995c")]

static func draw(d):
	var sim=d.sim
	var t=sim.tuning
	var fc=sim.fc
	var y=265
	var x=514.
	var wide=d.w-67-x
	var pad=d.h-88
	d.title("VIRTUAL AIRCRAFT    /    "+sim.aircraft.name.to_upper(),"FLIGHT CONTROLLER")
	if fc.active and t.app and t.tab!="app":
		d.button(d.w-365,143,300,56,"t/launch","Open Betaflight App  ↗",true)
	d.label("ACTIVE CONTROLLER",66,y+2,15,d.MUTED,d.MONO)
	d.label("Betaflight" if fc.active else ("Offline" if sim.aircraft.controller=="firmware" else "Kiln Acro"),65,y+46,42,d.WHITE,d.TITLE)
	d.label("2025.12   /   SimITL" if fc.active else ("Check this aircraft’s save." if sim.aircraft.controller=="firmware" else "Actual Rates · Separate from Betaflight"),67,y+82,19,d.MUTED)
	d.button(66,y+109,372,47,"controller","Switch to Kiln Acro" if sim.aircraft.controller=="firmware" else "Switch to Betaflight",false,fc.port!=0 or not fc.available or sim.spec.get("whoop",false))
	d.line(66,y+181,438,y+181)
	var labels=["Setup","Receiver","Rates","PID gains","Modes","Motors & ESC","OSD","Battery","Presets & CLI","App link"]
	for i in t.TABS.size():
		var item=t.TABS[i]
		var disabled=item!="rates" and not fc.active
		var top=y+200+floori(i/2.)*53
		var left=66.+(i%2)*191.
		var selected=t.tab==item
		var hover=not disabled and d.hit(left,top,181,47,"t/"+item)
		if selected:d.glass.focus_row(d,Rect2(left,top,181,47))
		else:d.tile(left,top,181,47,Color("ffffff1e") if hover else Color("ffffff08"))
		d.label(labels[i],left+13,top+31,20,Color("7c8b8b") if disabled else (d.INK if selected else d.WHITE),d.BOLD,0,157)
	d.line(473,247,473,d.h-68)
	if fc.active:
		var choose=t.tab in ["rates","pid"] and fc.port==0
		if choose:
			d.label("PID PROFILE",67,pad-52,14,d.MUTED,d.MONO)
			d.label("RATE PROFILE",258,pad-52,14,d.MUTED,d.MONO)
			d.stepper(66,pad-17,181,"t/profile/pid","%02d"%(fc.pid_profile+1))
			d.stepper(257,pad-17,181,"t/profile/rates","%02d"%(fc.rate_profile+1))
		else:
			d.label("PID  %02d     /     RATES  %02d     /     %s"%[fc.pid_profile+1,fc.rate_profile+1,"HD" if sim.spec.hd else "SD"],66,pad-41,16,d.MUTED,d.MONO)
			d.label("Props out" if fc.props_out else "Props in",66,pad,19,d.WHITE,d.BOLD)
	if sim.aircraft.controller=="firmware" and not fc.active:
		d.label("Unable to open this virtual controller.",x,y+24,33,d.WHITE,d.TITLE)
		d.label("Keep your existing files and try a copy with a fresh tune.",x,y+74,21,d.MUTED)
		var full=sim.saves.airframes.size()>=32
		d.button(x,y+120,314,54,"t/clean","Create a clean copy",true,full or not sim.saves.allow_write)
		var reason="Hangar full. Your 32 aircraft are still here." if full else t.last_error
		if reason!="":d.label(reason,x,y+217,20,d.AMBER,d.BOLD,0,wide)
		return
	match t.tab:
		"rates":rates(d,t,x,y,wide)
		"setup":t.setup_view.draw(d,x,y,wide)
		"receiver":preload("res://aircraft/ReceiverView.gd").draw(d,x,y,wide)
		"pid":t.gains.draw(d,x,y,wide)
		"modes":t.modes.draw(d,x,y,wide)
		"motors":t.motors.draw(d,x,y,wide)
		"battery":t.power.draw(d,x,y,wide)
		"osd":t.layout.draw(d,x,y,wide)
		"import":imports(d,t,x,y,wide)
		"app":link(d,t,x,y,wide)
	if t.last_error!="":d.label(t.last_error,x,d.h-27,18,d.AMBER,d.BOLD,0,wide)
	if t.tab in ["rates","osd","pid","modes","motors","battery"]:
		d.label("Unsaved changes   /   Save before leaving." if t.dirty else "Settings belong to this aircraft.",x,pad+4,19,d.AMBER if t.dirty else d.MUTED,d.BODY,0,wide-404)
		d.button(d.w-448,pad-30,150,53,"t/undo","Revert",false,not t.dirty)
		d.button(d.w-285,pad-30,218,53,"t/save","Save settings",true,not t.dirty)

static func rate(t,i,u):
	var v=t.edit[i]
	var expo=v[2]*.01
	var value=0.
	if t.family==3:
		value=10.*u*(v[0]+maxf(0.,v[1]-v[0])*u*(1.+expo*(pow(u,4.)-1.)))
	else:
		var base=v[0]*.01
		value=200.*u*(base+14.54*maxf(0.,base-2.))*(1.+expo*(u*u*u-1.))/maxf(.01,1.-v[1]*.01*u)
	return minf(value,t.sim.fc.limit[i] if t.sim.fc.active else 1998.)

static func rates(d,t,x,y,wide):
	var fc=t.sim.fc
	d.marker(x,y+2,t.mode_label.to_upper()+" RATES    /    "+("PROFILE %02d"%(fc.rate_profile+1) if fc.active else "KILN ACRO"))
	if t.family not in [0,3]:
		d.label("Edit this family in the Betaflight App.",x,y+90,31,d.WHITE,d.TITLE)
		return
	var span=(wide-142)/3.
	for j in 3:
		d.label((["Center Sens. °/s","Max Rate °/s","Expo"] if t.family==3 else ["RC rate","Super rate","Expo"])[j],x+131+span*(j+.5),y+53,18,d.MUTED,d.BOLD,1)
	for i in 3:
		var row=y+100+i*65
		d.line(x,row+32,x+wide,row+32)
		d.tile(x,row-5,9,9,TINT[i])
		d.label(AXIS[i],x+22,row+8,22,d.WHITE,d.BOLD)
		for j in 3:
			var raw=t.edit[i][j]
			var shown=("%d %%"%raw) if j==2 else (str(raw*10) if t.family==3 else "%.2f"%(raw*.01))
			d.stepper(x+139+span*j,row,span-15,"t/rate_%d%d"%[i,j],shown)
	d.label("STICK RESPONSE    /    ° PER SECOND",x,y+303,15,d.MUTED,d.MONO)
	var chart_width=wide*.56
	var cy=y+464
	var top=200.
	for i in 3:top=maxf(top,ceilf(rate(t,i,1.)/100.)*100.)
	d.tile(x,cy-135,chart_width,135,Color("00000032"))
	for i in 5:
		var ax=x+chart_width*i*.25
		d.line(ax,cy-135,ax,cy)
		d.line(x,cy-135*i*.25,x+chart_width,cy-135*i*.25)
		d.label(str(i*25)+"%",ax,cy+23,14,d.MUTED,d.MONO,1)
	# Identical responses share one trace and one legend entry. Group the
	# plotted samples, since per-axis firmware limits can split a pair.
	var curves=[]
	var names=[]
	var axes=[]
	for i in 3:
		var points=PackedVector2Array()
		for k in 73:
			var u=k/72.
			points.append(Vector2(x+u*chart_width,cy-rate(t,i,u)*135./top))
		var same=curves.find(points)
		if same>=0:
			names[same]+=" + "+AXIS[i]
		else:
			curves.append(points)
			names.append(AXIS[i])
			axes.append(i)
	for j in range(curves.size()-1,-1,-1):
		d.draw_polyline(curves[j],TINT[axes[j]],2.6,true)
	var xx=x+chart_width+40
	d.label("MID STICK     /     FULL STICK",xx,y+341,15,d.MUTED,d.MONO)
	for j in curves.size():
		var i=axes[j]
		var yy=y+380+36*j
		d.label(names[j],xx,yy,20,TINT[i],d.BOLD,0,x+wide-xx-208)
		d.label("%d     /     %d °/s"%[roundi(rate(t,i,.5)),roundi(rate(t,i,1.))],x+wide,yy,19,d.WHITE,d.MONO,2)

static func imports(d,t,x,y,wide):
	var phase="PREVIEW" if t.allowed else ("IMPORT REPORT" if t.summary!="" else "IMPORT")
	d.marker(x,y+2,phase+"    /    VIRTUAL SETTINGS ONLY")
	if t.allowed:
		d.button(x,y+27,222,49,"t/discard","Discard preview")
		d.label("Review the changes below. Apply creates a separate aircraft.",x+250,y+58,18,d.MUTED,d.BODY,0,wide-250)
	else:
		d.button(x,y+27,208,49,"t/file","Choose a file",true)
		d.button(x+222,y+27,212,49,"t/sample","Try example")
		d.label("Or drop one CLI or diff text file   /   256 KiB max",x+462,y+58,18,d.MUTED,d.BODY,0,wide-462)
	if t.summary=="":
		t.Presets.draw(d,x,y,wide)
		return
	d.label(t.filename,x,y+119,19,d.WHITE,d.BOLD,0,wide*.4)
	d.label(t.summary,x+wide,y+119,16,d.LIME,d.MONO,2,wide*.59)
	d.tile(x,y+140,wide,350,Color("08111382"))
	for j in t.PER_PAGE:
		var i=t.report_index*t.PER_PAGE+j
		if i>=t.report.size():break
		var s=t.report[i]
		var color=d.AMBER if " skipped " in s or " hardware " in s else (d.LIME if " translate" in s else d.WHITE)
		d.label(s,x+18,y+168+j*28,16,color,d.MONO,0,wide-32)
	var pages=maxi(1,ceili(float(t.report.size())/t.PER_PAGE))
	d.button(x,d.h-114,115,49,"t/prev","Previous",false,t.report_index==0)
	d.label("%d / %d"%[t.report_index+1,pages],x+180,d.h-83,18,d.MUTED,d.MONO,1)
	d.button(x+241,d.h-114,110,49,"t/next","Next",false,t.report_index+1>=pages)
	d.button(x+wide-256,d.h-114,256,49,"t/importcopy","Apply to copy" if t.allowed else "View only",true,not t.allowed)

static func link(d,t,x,y,wide):
	var fc=t.sim.fc
	var online=fc.port>0
	d.marker(x,y+2,"LOCAL CONFIGURATOR    /    VIRTUAL MSP")
	d.label(("Connected" if fc.clients else "Listening") if online else "Link closed",x,y+87,63,d.LIME if online else d.WHITE,d.TITLE)
	d.label("ws://127.0.0.1:5761",x,y+136,25,d.WHITE,d.MONO)
	d.button(x+344,y+173,226,57,"t/plug","Close link" if online else "Start link only")
	d.button(x,y+173,326,57,"t/launch","App connected" if fc.clients else "Open Betaflight App  ↗",true,not t.app or fc.clients>0)
	d.line(x,y+270,x+wide,y+270)
	var rows=["Open the App to start the virtual link in a separate browser window.","Use the prefilled address above. Leave real flight controllers unplugged.","Save in the App, disconnect, then use Close link here in Kiln.","The link stays open if you close only the browser. Leaving this page closes it."]
	for i in 4:
		d.label("0"+str(i+1),x,y+320+44*i,18,d.LIME,d.MONO)
		d.label(rows[i],x+51,y+320+44*i,21,d.WHITE if i<3 else d.MUTED,d.BODY,0,wide-56)
	d.label("Make a fresh controller on a separate copy if a tune won’t arm.",x,d.h-83,19,d.MUTED,d.BODY,0,wide-268)
	d.button(x+wide-240,d.h-115,240,51,"t/clean","New clean copy",false,online)
