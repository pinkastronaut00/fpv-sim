extends Control
# The deck is drawn in logical pixels, leaving the flight render at native resolution.
const HEAD=preload("res://fonts/Barlow-SemiBold.ttf")
const TITLE=preload("res://fonts/Barlow-SemiBold.ttf")
const BODY=preload("res://fonts/Barlow-Medium.ttf")
const BOLD=preload("res://fonts/Barlow-SemiBold.ttf")
const MONO=preload("res://fonts/IBMPlexMono-Medium.ttf")
const Parts=preload("res://catalog/Catalog.gd")
const Fleet=preload("res://catalog/Fleet.gd")
const WHITE=Color("fffaf6")
const MUTED=Color("e4dbd6")
const LIME=Color("fff1dd")
const INK=Color("241911")
const DARK=Color("251c19c9")
const LINE=Color("fff5ec38")
const AMBER=Color("ffb567")
var sim
var glass=preload("res://Afterglow.gd").new()
var spring=1.
var pointer=Vector2(-1,-1)
var targets=[]
var w:float
var h:float
var studio_rect:Rect2
var shutdown=preload("res://CloseGuard.gd").new()

func label(value,x,y,px=21,color=WHITE,font=BODY,align=0,limit=0.):
	var s=str(value)
	var scale=px
	if limit>0:
		while scale>13 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,scale).x>limit:scale-=1
	var width=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,scale).x
	var start=x-width*align*.5
	draw_string(font,Vector2(round(start),round(y)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,scale,color)
	return width

func line(x,y,ex,ey,c=LINE,width=1.):
	draw_line(Vector2(x,y),Vector2(ex,ey),c,width,true)

func surface(rect,c,radius):
	var style=StyleBoxFlat.new()
	style.bg_color=c
	style.set_corner_radius_all(int(radius))
	style.set_border_width_all(1)
	style.border_color=Color("ffffff42")
	style.border_blend=false
	draw_style_box(style,rect)

func tile(x,y,wi,he,c=DARK):
	var rect=Rect2(x,y,wi,he)
	if minf(wi,he)>=28 and he<=115 and sim.page not in ["flight","demo"]:
		surface(rect,c,minf(16.,he*.42))
	else:draw_rect(rect,c)

func hit(x,y,wi,he,id):
	var rect=Rect2(x,y,wi,he)
	targets.append([rect,id])
	return rect.has_point(pointer)

func activate(p):
	for i in range(targets.size()-1,-1,-1):
		if targets[i][0].has_point(p):
			sim.action(targets[i][1])
			return

func chevron(x,y,dir,c,span=7.):
	var pts=PackedVector2Array([Vector2(x-dir*span*.45,y-span),Vector2(x+dir*span*.55,y),Vector2(x-dir*span*.45,y+span)])
	draw_polyline(pts,c,2.4,true)

func arrow(x,y,c=INK):
	line(x-16,y,x+10,y,c,2.8)
	chevron(x+4,y,1,c,10.)

func button(x,y,wi,he,id,text,em=false,disabled=false):
	var hover=false
	if not disabled:hover=hit(x,y,wi,he,id)
	var glow=glass.feedback(id,hover)
	var bg=LIME.lerp(Color.WHITE,glow) if em else Color("ffffff19").lerp(Color("ffffff45"),glow)
	var fg=INK if em else WHITE
	if disabled:
		bg=Color("100e0c28")
		fg=Color("bdaea6")
	var push=-2. if hover and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else glow*1.8
	surface(Rect2(x,y,wi,he).grow(push),bg,minf(17.,he*.45))
	label(text,x+wi*.5,y+he*.5+7,21,fg,BOLD,1,wi-20)

func marker(x,y,text,color=LIME):
	tile(x,y-10,6,6,color)
	label(text,x+17,y,15,color,MONO)

func stepper(x,y,wi,id,value):
	for d in [-1,1]:
		var cx=x+21 if d<0 else x+wi-21
		var over=hit(cx-21,y-21,42,42,id+("-" if d<0 else "+"))
		var glow=glass.feedback(id+str(d),over)
		var press=over and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		surface(Rect2(cx-20,y-20,40,40).grow(-2. if press else glow*2.),Color("ffffff10").lerp(LIME,glow),22)
		chevron(cx,y,d,WHITE.lerp(INK,glow),6.5)
	label(value,x+wi*.5,y+7,21,WHITE,BOLD,1,wi-95)

func logo(x,y):
	var points=PackedVector2Array()
	for p in [Vector2(0,0),Vector2(9,0),Vector2(9,13),Vector2(24,0),Vector2(37,0),Vector2(20,15),Vector2(38,30),Vector2(24,30),Vector2(13,21),Vector2(0,30)]:
		points.append(p+Vector2(x,y))
	draw_colored_polygon(points,WHITE)
	label("Kiln FPV",x+49,y+27,33,WHITE,HEAD)

func nav(id,text,x,wi):
	var on=sim.page==id or (id=="bench" and sim.page in ["rename","compare","match","parts","aircraft"]) or (id=="home" and sim.page=="map") or (id=="options" and sim.page=="delay")
	var hot=hit(x,23,wi,56,id)
	if on:glass.select_tab(self,Rect2(x,27,wi,48))
	elif hot:surface(Rect2(x,27,wi,48),Color("ffffff17"),24)
	label(text,x+wi*.5,60,21,LIME if on or hot else WHITE,BOLD,1)

func header():
	logo(64,34)
	surface(Rect2(w-198 if sim.page!="home" else w-156,26,148 if sim.page!="home" else 106,50),Color("23191470"),25)
	if hit(57,21,203,60,"home"):line(63,75,244,75,LIME,2)
	nav("home","Free flight",w*.5-399,130)
	nav("bench","Workbench",w*.5-257,146)
	nav("radio","Radio",w*.5-99,90)
	nav("fc","Controller",w*.5+3,134)
	nav("options","Settings",w*.5+149,111)
	nav("help","Controls",w*.5+272,114)
	if sim.page=="home":
		var hot=hit(w-146,31,92,40,"quit")
		label("Quit",w-66,59,20,LIME if hot else WHITE,BOLD,2)
		var c=LIME if hot else WHITE
		draw_arc(Vector2(w-123,51),9,-1.02,4.16,30,c,1.9,true)
		line(w-123,39,w-123,50,c,2)
	else:
		var hot=hit(w-188,31,126,40,"back")
		label("Back  /  Esc",w-76,58,18,LIME if hot else MUTED,BOLD,2)


func title(kicker,heading):
	marker(66,135,kicker)
	label(heading.capitalize(),63,207,62,WHITE,TITLE)

func metric(x,y,title_,value,subtitle="",max_width=290):
	label(title_.capitalize(),x,y,19,MUTED,BODY)
	label(value,x,y+37,32,WHITE,TITLE,0,max_width)
	if subtitle!="":label(subtitle,x,y+64,18,MUTED,BODY,0,max_width)

func preview(x,y,width):
	studio_rect=Rect2(x,y,width,width*880./1360.)
	draw_texture_rect(sim.studio.get_texture(),studio_rect,false,Color("ffe7ce") if sim.page=="home" else Color.WHITE)

func home():
	var a=sim.aircraft
	var spec=sim.spec
	var g=sim.pilot
	var pad=sim.site.meta.pads[sim.pad_index]
	var cx=w*.722
	var size_x=minf(w*.53,938)
	var flybot=h-158
	# The card grows with width on ultrawide screens. Keep the entire
	# rotating aircraft above the divider, including the closest prop.
	var half_height=size_x*440./1360.
	var cy=minf(h*.568,flybot-8.-half_height)
	draw_set_transform(Vector2(cx,cy+size_x*.14),0.,Vector2(1.,.18))
	for i in 15:draw_circle(Vector2.ZERO,size_x*(.21+.012*i),Color("190f0a0c"))
	draw_set_transform(Vector2.ZERO)
	preview(cx-size_x*.5,cy-half_height,size_x)
	var y=h*.50-224
	var title_words=sim.World.NAMES[sim.location].split(" ")
	label(title_words[0],87,y+47,87,WHITE,HEAD,0,431)
	if title_words.size()>1:label(title_words[1],87,y+125,87,WHITE,HEAD,0,431)
	var row=y+187
	label("Launch point",91,row,21,WHITE,BOLD)
	surface(Rect2(89,row+17,295,54),Color("ffffff17"),17)
	stepper(95,row+44,283,"pad",pad[1])
	var more=hit(391,row+17,129,54,"map")
	surface(Rect2(391,row+17,129,54),WHITE if more else Color("ffffff17"),17)
	var color=INK if more else WHITE
	draw_set_transform(Vector2(22,0))
	var path=PackedVector2Array([Vector2(386,row+35),Vector2(394,row+32),Vector2(402,row+35),Vector2(410,row+32),Vector2(410,row+52),Vector2(402,row+55),Vector2(394,row+52),Vector2(386,row+55),Vector2(386,row+35)])
	draw_polyline(path,color,1.75,true)
	line(394,row+32,394,row+52,color,1.4)
	line(402,row+35,402,row+55,color,1.4)
	label("Maps",420,row+50,20,color,BOLD)
	label("M",476,row+50,15,color,MONO)
	draw_set_transform(Vector2.ZERO)
	button(89,row+101,431,74,"launch","",true)
	label("Fly Acro",281,row+149,35,INK,TITLE,1)
	line(374,row+131,374,row+141,INK,2.5)
	line(374,row+141,353,row+141,INK,2.5)
	chevron(357,row+141,-1,INK,6)
	if sim.map.has_guides(sim.World.KEYS[sim.location]):
		button(89,row+190,138,52,"watch","Watch · G",false,not sim.fc.available)
	button(235,row+190,139,52,"practice","DVR · J")
	button(382,row+190,138,52,"race","Race · K")
	var mx=68.
	line(64,flybot,w-64,flybot)
	for i in 4:
		var xx=mx+(w-128)*[0.,.286,.543,.806][i]
		var jump=["bench","bench","radio","fc"][i]
		var width=(w-128)*[.27,.235,.242,.194][i]
		var hover=hit(xx,flybot+3,width,107,jump)
		if hover:tile(xx,flybot,107,2,LIME)
		if i>0:line(xx-26,flybot+25,xx-26,flybot+90)
		match i:
			0:metric(xx,flybot+34,Fleet.badge(Fleet.detect_class(spec)),a.name,"%d g    /    %.1f″ props    /    %d KV"%[roundi(spec.grams),spec.prop_inches,spec.kv],width-14)
			1:metric(xx,flybot+34,"FLIGHT PACK","%dS   %d mAh"%[spec.cells,spec.capacity_mah],"%s    /    %d° camera"%["HD" if spec.hd else "Analog",a.tilt],width-14)
			2:
				var in_title:String="Keyboard"
				var in_sub:String="Open radio setup"
				if g.input=="udp":
					in_title="Wi-Fi UDP" if sim.udp.is_active() else "UDP listening"
					in_sub=sim.udp.status_text()
				elif g.input=="radio":
					in_title="USB radio" if sim.radio_active else "Radio offline"
					in_sub=str(sim.rx.name) if sim.radio_active else "Open radio setup"
				metric(xx,flybot+34,"INPUT",in_title,in_sub,width-14)
			3:
				var offline=a.controller=="firmware" and sim.fc.get("supplied",sim.fc.available) and not sim.fc.active
				var title_text="Offline" if offline else ("Betaflight" if sim.fc.active else "Kiln Acro")
				var info="Open Controller to recover" if offline else ("2025.12  /  SimITL" if sim.fc.active else "Actual Rates")
				metric(xx,flybot+34,"FLIGHT CONTROLLER",title_text,info,width-14)
	label("KILN   /   "+sim.BUILD+"     •     WINDOWS   /   x64",67,h-24,14,Color("d7c8bc"),MONO)
	label("M    Choose map & launch point       /       ←  →    Change launch point",w-66,h-24,15,MUTED,MONO,2)

func aircraft_menu():
	var span=(w-130.+16.)/4.
	var active_class=Fleet.detect_class(sim.spec)
	marker(65,135,"OPEN-PROP PRESETS    /    1 – 4")
	for i in Fleet.ORDER.size():
		var cid=Fleet.ORDER[i]
		var disabled=not sim.saves.allow_write and sim.saves.find_class(cid)<0
		button(65+i*span,155,span-16.,54,"fleet/"+cid,Fleet.short_label(cid),cid==active_class,disabled)
	marker(65,225,"1S WHOOPS")
	var whoop_span=(w-130.+16.)/5.
	for i in Fleet.WHOOP_ORDER.size():
		var cid=Fleet.WHOOP_ORDER[i]
		var disabled=not sim.saves.allow_write and sim.saves.find_class(cid)<0
		button(65+i*whoop_span,246,whoop_span-16.,48,"fleet/"+cid,Fleet.short_label(cid),cid==active_class,disabled)
	marker(65,326,"SAVED AIRCRAFT    /    PgUp PgDn  Switch build")
	var pitch=minf(63.,(h-370.)/8.)
	for i in sim.saves.airframes.size():
		var a=sim.saves.airframes[i]
		button(65+(i%4)*span,345+floori(i/4.)*pitch,span-16.,pitch-8.,"saved/"+str(i),a.name,i==sim.saves.index)

func bench():
	var a=sim.aircraft
	var s=sim.spec
	var which=Parts.slots()[sim.slot]
	var item=Parts.part(which,a.parts[which])
	var width=minf(627,w*.403)
	var status="AUTO-SAVE" if sim.saves.allow_write else "READ ONLY"
	label("AIRCRAFT  %02d / %02d  •  %s"%[sim.saves.index+1,sim.saves.airframes.size(),status],67,125,15,LIME if sim.saves.allow_write else AMBER,MONO)
	button(65+width-192,101,192,34,"aircraft","List & presets   /   B")
	var name_text=a.name
	if width<627. and BOLD.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x>width*.59-95:
		name_text=a.name.left(16)+"…"
	stepper(65,165,width*.59,"bike",name_text)
	hit(107,144,width*.59-84,42,"aircraft")
	button(65+width*.61,143,width*.17,44,"rename","Rename")
	button(65+width*.79,143,width*.21,44,"copy","Duplicate",false,not sim.workshop.can_copy())
	var row=199.
	var spacing=minf(54.,(h-row-138.)/Parts.slots().size())
	for i in Parts.slots().size():
		var key=Parts.slots()[i]
		var part=Parts.part(key,a.parts[key])
		var yy=row+i*spacing
		var hot=hit(65,yy,width,spacing,"slot"+str(i))
		if i==sim.slot:glass.focus_row(self,Rect2(65,yy,width,spacing))
		elif hot:tile(65,yy,width,spacing,Color("ffffff16"))
		else:line(65,yy+spacing,65+width,yy+spacing)
		label(Parts.label(key),76,yy+spacing*.5+6,18,INK if i==sim.slot else MUTED,BODY,0,165)
		label(part.label,260,yy+spacing*.5+6,19,INK if i==sim.slot else WHITE,BOLD,0,width-229)
		chevron(65+width-15,yy+spacing*.5,1,INK if i==sim.slot else MUTED,5.)
		if i==sim.slot:hit(65+width-43,yy,43,spacing,"part+")
	stepper(65,h-66,width-155,"part",item.label)
	button(65+width-145,h-87,145,42,"browse","Browse   /   P")
	var x=width+132
	var ww=w-x-65
	var active_class=Fleet.detect_class(s)
	marker(x,127,Fleet.badge(active_class)+"    /    "+("HD" if s.hd else "ANALOG"))
	var actions=maxf(x+208.,w-535.)
	var action_width=(w-66.-actions-22.)/3.
	label("%d g"%roundi(s.grams),x,194,69,WHITE,HEAD,0,actions-x-10.)
	var source="PILOT MASS" if a.get("match_data",{}).has("grams") else "ALL-UP WEIGHT"
	label(source,x+222,194,15,LIME if source=="PILOT MASS" else MUTED,MONO)
	button(actions,128,action_width,44,"match","Match",false,s.get("whoop",false))
	button(actions+action_width+11,128,action_width,44,"compare","Compare")
	button(actions+2*(action_width+11),128,action_width,44,"accent","Accent color")
	var room=h-468.
	var size_x=minf(ww*.98,room*1360./880.)
	preview(x+(ww-size_x)*.5,208.+(room-size_x*880./1360.)*.5,size_x)
	var y=h-229
	label("Orbit   /   Drag or Shift + arrows",w-67,y-8,17,MUTED,BODY,2)
	line(x,y, x+ww,y)
	label(Parts.label(which).to_upper()+"    /    "+item.source.to_upper(),x,y+33,15,LIME,MONO)
	label(item.label,x,y+72,34,WHITE,TITLE,0,ww-159)
	label("%s g"%str(snappedf(item.grams*item.quantity,.1)),w-67,y+72,25,WHITE,MONO,2)
	label(item.details,x,y+102,19,MUTED,BODY,0,ww)
	var summary="Estimated build   /   %.0f mm   /   %d mAh"%[s.wheelbase_m*1000,s.capacity_mah]
	if not a.get("match_data",{}).is_empty():
		summary="Pilot inputs   /   %.1f mΩ   /   %d%% at reset"%[s.resistance_ohm*1000,roundi(s.get("soc",1.)*100.)]
	var low=s.cells==4 and a.get("motor_limit",100)<=60 and a.controller=="firmware"
	if low:summary="Low motor limit may prevent 4S liftoff. Check Controller → Motors."
	elif not s.warnings.is_empty():summary=s.warnings[0]
	label(summary,x,y+169,19,AMBER if low or not s.warnings.is_empty() else MUTED,BODY,0,ww-230)
	button(w-262,y+135,195,56,"launch","Fly build",true,not s.compatible)
	label("↑ ↓  Slot    /    ← →  Part    /    PgUp PgDn  Build",65,h-15,15,MUTED,MONO)
	var match_key="" if s.get("whoop",false) else "    M Match"
	label("F2 Rename    Ctrl+D Duplicate"+match_key+"    C Compare    A Accent    Enter Fly",w-65,h-15,15,MUTED,MONO,2,ww)

func radio():
	title("INPUT   /   USB & WI-FI UDP","RADIO SETUP")
	var r=sim.rx
	var u=sim.udp
	var is_udp:bool=sim.pilot.input=="udp"
	var x=65.
	var right=w*.536
	var span=right-131
	button(x,250,span*.31,51,"keys","Keyboard",sim.pilot.input=="keys")
	button(x+span*.33,250,span*.32,51,"scan_usb" if is_udp else "use","Scan USB" if is_udp else "USB radio",sim.pilot.input=="radio" and sim.radio_active,not is_udp and not r.calibrated)
	button(x+span*.67,250,span*.33,51,"use_udp","Wi-Fi UDP",is_udp)
	if is_udp:
		var udp_mode:String=sim.UdpJoystick.normalize_mode(sim.pilot.get("udp_mode","off"))
		var udp_port:int=sim.UdpJoystick.normalize_port(sim.pilot.get("udp_port",sim.UdpJoystick.DEFAULT_PORT))
		metric(x,353,"WIRELESS JOYSTICK",u.status_text(),"ELRS 3.4+ (UDP 11000) or TBS Tango 2 / Crossfire / Tracer.",span)
		line(x,482,x+span,482)
		label("Protocol",x,465,21)
		stepper(x+span-290,458,290,"udp_mode",sim.UdpJoystick.mode_label(udp_mode))
		line(x,536,x+span,536)
		label("UDP Port",x,519,21)
		stepper(x+span-290,512,290,"udp_port",str(udp_port))
		marker(x,588,"LINK TELEMETRY",LIME if u.is_active() else AMBER)
		var src_text:String=u.source_ip if not u.source_ip.is_empty() else "Waiting for packets"
		var proto_text:String="TBS / CRSF" if u.detected_protocol=="tbs" else ("ELRS 3.4+" if u.detected_protocol=="elrs" else "Auto-detect")
		if u.tango_raw>=0:proto_text="Tango II  /  34 B"
		label("Source   %s    /    %s"%[src_text,proto_text],x,634,21,WHITE,BOLD,0,span)
		label("Packets   %d    /    Rate   %d Hz    /    Dropped   %d"%[u.packet_count,roundi(u.packet_rate_hz),u.dropped_packets],x,672,18,MUTED,MONO,0,span)
		if u.is_active() and u.tango_raw>=0:
			var step:String=u.tango_step()
			var applied:=step=="clear"
			var hint:String="" if applied else u.capture_hint(Time.get_ticks_msec())
			var caption:String={"low":"Record low","high":"Record high","confirm":"Confirm low","clear":"Clear range"}[step]
			var range_text:String="   /   %d – %d"%[u.tango_range.x,u.tango_range.y] if applied else ""
			label("CH3   %d    /    Throttle   %.2f%%"%[u.tango_raw,u.sticks.w*100]+range_text,x,717,18,LIME if applied else WHITE,MONO,0,span)
			button(x,736,span*.58,46,"tango/"+step,caption,not applied,hint!="")
			if u.calibrating():button(x+span*.60,736,span*.40,46,"tango/cancel","Cancel")
			if applied:hint="Range set. Same Tango address keeps it for 30 s on loss."
			elif hint=="":hint="At the physical stop? Click "+caption+"."
			label(hint,x,810,17,MUTED,BODY,0,span)
		else:
			label("CH1–4   Roll, pitch, throttle, yaw.   Rev reverses the switch.",x,728,18,MUTED,BODY,0,span)
			label("Flight freezes after 250 ms without packets.",x,764,17,MUTED,BODY,0,span)
	else:
		metric(x,353,"USB DEVICE",r.name if r.connected else "No radio detected","Select USB joystick mode on your transmitter.",span)
		button(x,445,200,45,"scan","Rescan")
		button(x+212,445,200,45,"cycle","Next device",false,r.count<2)
		if r.calibrating:
			marker(x,548,"CALIBRATION    /    %d OF 9"%(r.step+1))
			label("HOLD   %.1f s"%maxf(.1,ceilf((r.hold_time-r.held)*10.)*.1),x+span,548,17,LIME,MONO,2)
			label(r.prompt,x,598,29,WHITE,BOLD,0,span)
			var hint="Hold still until the bar fills."
			if r.step>=3:hint="Keep throttle low. Hold still until the bar fills."
			label(r.status if r.status!="" else hint,x,639,20,MUTED,BODY,0,span)
			var hold=clampf(r.held/maxf(.1,r.hold_time),0,1)
			tile(x,653,span,8,LINE)
			tile(x,653,span*hold,8,LIME)
			button(x,686,span*.62,58,"calibrate","Reset calibration")
			button(x+span*.64,686,span*.36,58,"cancel","Cancel")
			label("Enter   /   Capture manually",x,787,17,MUTED,MONO,0,span)
		elif r.calibrated and (r.get("checking",false) or r.get("checked",false) or r.get("center_hint","")!=""):
			var peak=r.center_axes*100
			marker(x,548,"STICK CENTER    /    BEFORE DEADBAND")
			label("%.1f s   /   2 s"%r.center_time,x+span,548,17,LIME,MONO,2)
			label("Roll %.2f%%     Pitch %.2f%%     Yaw %.2f%%"%[peak.x,peak.y,peak.z],x,595,23,WHITE,BOLD,0,span)
			label(r.center_hint,x,635,20,MUTED,BODY,0,span)
			tile(x,653,span,8,LINE)
			tile(x,653,span*clampf(r.center_time*.5,0,1),8,LIME)
			if r.checked:
				button(x,686,span*.47,58,"center_apply","Apply %.1f%% deadband"%(r.suggestion*100),true,not sim.saves.allow_write)
			elif not r.checking:
				button(x,686,span*.47,58,"center","Retry check",true)
			button(x+span*.50,686,span*.5,58,"center_cancel","Cancel test" if r.checking else "Done")
			label("A suggestion only. Apply saves a new deadband.",x,787,17,MUTED,BODY,0,span)
		else:
			marker(x,548,"CALIBRATION    /    "+("SAVED" if r.calibrated else "SETUP"))
			var prompt="Check the live channels." if r.calibrated else "Center all four axes, including throttle."
			var hint="Hold center, then each end stop for %d seconds. Leave the arm switch off."%r.hold_time
			if r.calibrated:hint="Lower throttle and center the other sticks before arming."
			label(prompt if r.connected else "Connect a USB transmitter and rescan.",x,598,29,WHITE,BOLD,0,span)
			label((r.status if r.status!="" else hint) if r.connected else "You can fly now with the keyboard or Wi-Fi UDP.",x,639,20,MUTED,BODY,0,span)
			button(x,686,span*.62,58,"calibrate","Recalibrate" if r.calibrated else "Start calibration",true,not r.connected)
			if r.calibrated:button(x+span*.64,686,span*.36,58,"center","Check center",false,not r.connected)
			label(r.mapping,x,787,17,MUTED,MONO,0,span)
	line(right-37,183,right-37,h-66)
	var len_x=w-right-65
	var show_udp_axes:bool=is_udp
	label("LIVE UDP CHANNELS" if show_udp_axes else "LIVE AXES",right,205,17,WHITE,MONO)
	for i in 8:
		var y=248+i*35 if show_udp_axes else 233+i*25
		var enabled:bool=u.is_active() if show_udp_axes else (r.connected and (int(r.mask)&(1<<i))!=0)
		var amount:float=(u.axes[i] if enabled and i<u.axes.size() else 0.) if show_udp_axes else (r.axes[i] if enabled else 0.)
		var slot_label:String=["R","P","T","Y","A1","A2","A3","A4"][i] if show_udp_axes else ["X","Y","Z","R","U","V","S1","S2"][i]
		label(slot_label,right,y+7,17,MUTED,MONO)
		var wi=len_x-125
		tile(right+50,y-3,wi,6,Color("ffffff21"))
		var center=right+50+wi*.5
		if enabled:tile(min(center,center+amount*wi*.5),y-4,abs(amount)*wi*.5,8,LIME)
		line(center,y-9,center,y+9,MUTED)
		label("%+.2f"%amount if enabled else "—",right+len_x,y+6,16,MUTED,MONO,2)
	if show_udp_axes:
		if u.is_active():
			var uv:Vector4=u.sticks
			label("ROLL %+.2f    PITCH %+.2f    YAW %+.2f    THR %d%%"%[uv.x,uv.y,uv.z,roundi(100*uv.w)],right,529,16,LIME,MONO,0,len_x)
		var arm_state:String=("ON" if u.arm_switch_on else ("OFF" if u.arm_switch_safe else "MID")) if u.has_aux_arm() else ("Missing" if u.arm_required() else ("F" if u.is_active() or u.arm_binding==0 else "—"))
		var mode_state:String="%d µs"%u.aux_mode_us() if u.has_aux_mode() else ("Missing" if u.mode_required() else ("7 / 8 / 9" if u.is_active() or u.mode_binding==0 else "—"))
		var turtle_state:String=("ON" if u.turtle_switch_on else ("OFF" if u.turtle_switch_safe else "MID")) if u.has_aux_turtle() else ("Missing" if u.turtle_required() else "U")
		var width=minf(308.,len_x*.49)
		for i in 3:
			var y=568+i*58
			var binding:int=[u.arm_binding,u.mode_binding,u.turtle_binding][i]
			var value=sim.UdpJoystick.turtle_label(binding) if i==2 else sim.UdpJoystick.aux_label(binding,i==0)
			label(["Arm","Flight mode","Turtle"][i],right,y+7,21,WHITE,BOLD)
			label([arm_state,mode_state,turtle_state][i],right+len_x-width-16,y+7,17,MUTED,MONO,2)
			if sim.saves.allow_write:
				stepper(right+len_x-width,y,width,["udp_arm","udp_flight_mode","udp_turtle"][i],value)
			else:label(value,right+len_x,y+7,19,MUTED,BOLD,2)
		label("Disarm, select Turtle, then arm to flip with roll or pitch.",right,729,18,MUTED,BODY,0,len_x)
		if u.last_loss!="":
			label("Last interruption   /   "+u.last_loss,right,759,17,AMBER,BOLD,0,len_x)
		else:
			label("Invalid %d    Stale %d    Other senders %d"%[u.invalid_packets,u.stale_packets,u.other_packets],right,759,16,MUTED,MONO,0,len_x)
		var u_guidance:String="Lower throttle, center the sticks and switch OFF before arming." if u.is_active() else "Enable Wi-Fi Joystick on your ELRS 3.4+ or TBS transmitter."
		if u.is_active() and not u.has_aux_arm():u_guidance="Lower throttle and center the sticks before pressing F."
		if u.is_active() and not sim.udp_ready():u_guidance="A selected channel is missing. Check the switch assignments."
		if u.calibrating():u_guidance="Calibration in progress. Arming is disabled."
		label(u_guidance,right,789,18,MUTED,BODY,0,len_x)
	else:
		if r.calibrated:
			var v=r.sticks
			label("ROLL %+.2f    PITCH %+.2f    YAW %+.2f    THR %d%%"%[v.x,v.y,v.z,roundi(100*v.w)],right,443,16,LIME,MONO,0,len_x)
		label("Deadband",right,486,22,WHITE if r.calibrated else MUTED)
		if r.calibrated:stepper(right+len_x-287,478,287,"dead","%.1f %%"%(r.deadband*100))
		else:label("Available after calibration",right+len_x,486,19,MUTED,BODY,2)
		label("Arm switch",right,524,21,WHITE if r.calibrated else MUTED)
		if r.calibrated:
			label(("ON" if r.on else ("OFF" if r.safe else "MID")) if r.bound else "Keyboard F",right+len_x,524,19,LIME,BOLD,2)
		for i in 3:button(right+i*len_x/3,534,len_x/3-9,42,["off","bind","unbind"][i],["Record off","Bind on","Clear"][i],false,not r.calibrated)
		var editable:bool=r.calibrated and r.connected and not r.calibrating and sim.saves.allow_write and not (r.get("checking",false) or r.get("checked",false) or r.get("center_hint","")!="")
		for key in ["mode","turtle"]:
			var y=610 if key=="mode" else 696
			var draft:bool=r.get(key+"_pending",false)
			var mapped:bool=r.get(key+"_bound",false)
			label("Flight mode" if key=="mode" else "Turtle",right,y,21,WHITE if r.calibrated else MUTED)
			if r.calibrated:
				var mode_text:="Keys 7 / 8 / 9" if key=="mode" else "Key U"
				if mapped and key=="mode":mode_text="%s   /   %d µs"%[r.mode_mapping,r.mode_us] if r.mode_us else "Unavailable"
				elif mapped:mode_text=r.turtle_mapping+"   /   "+("ON" if r.turtle_on else ("OFF" if r.turtle_safe else "MID"))
				if draft:mode_text="Move switch to high"
				label(mode_text,right+len_x,y,19,AMBER if draft else LIME,BOLD,2,len_x-165)
			for i in 3:
				var disabled:bool=not editable or (i==1 and not draft) or (i==2 and not mapped)
				button(right+i*len_x/3,y+10,len_x/3-9,42,key+["_low","_high","_clear"][i],["Record low","Bind high","Clear"][i],draft and i==1,disabled)
		var guidance="Calibrate to enable radio input." if r.connected else "Connect your radio before calibration."
		if r.calibrating:guidance="Keep the arm switch off during calibration."
		elif r.get("mode_pending",false) or r.get("turtle_pending",false):guidance="Keep arm OFF. Move only the selected switch, then bind high."
		elif r.calibrated:guidance="For setup, switch arm OFF, lower throttle and center the sticks."
		label(guidance,right,789,18,MUTED,BODY,0,len_x)

func toggle(edge,y,key):
	var over=hit(edge-162,y-22,162,44,key)
	var amount=glass.feedback("toggle/"+key,sim.pilot[key])
	surface(Rect2(edge-79,y-19,78,38),Color("ffffff40").lerp(Color("ed924d"),amount),19)
	draw_circle(Vector2(edge-60+40*amount,y),17 if over else 15,WHITE)
	label("On" if sim.pilot[key] else "Off",edge-96,y+7,19,MUTED,BODY,2)

func options():
	title("PILOT VIEW    /    DISPLAY","SETTINGS")
	var g=sim.pilot
	var a=sim.aircraft
	var rows=[
		["Camera tilt","tilt","%d°"%a.tilt],["Horizontal FOV","fov","%d°"%a.fov],
		["Motor volume","volume","%d %%"%g.volume],
		["Daylight","daylight",sim.Day.LABELS[g.daylight]],
		["Graphics","quality",["Low","High","Ultra"][g.quality]],["Frame limit","cap",str(g.limit) if g.limit else "Unlimited"]]
	var left=65.
	var right=w*.537
	var wide=right-152
	var pitch=minf(59.,(h-390.)/7.)
	for i in rows.size():
		var row=rows[i]
		var y=246+pitch*i
		line(left,y+pitch*.5,left+wide,y+pitch*.5)
		label(row[0],left,y+7,21)
		stepper(left+wide-303,y,303,row[1],row[2])
	var battery_y=246+pitch*rows.size()
	label("Infinite battery (keep sag)",left,battery_y+7,21)
	toggle(left+wide,battery_y,"infinite_battery")
	label("Applies at launch or reset in free flight. Races use normal drain.",left,battery_y+39,17,MUTED,BODY,0,wide)
	for i in 8:
		var key=["format","lens","video_fx","latency","osd","sticks","fps","fullscreen"][i]
		var y=246+pitch*i
		label(["Video system","Lens distortion","Signal effects","Simulated delay","On-screen display","Live sticks","Frame counter","Fullscreen"][i],right,y+8,22)
		if key=="latency":button(w-432,y-22,190,44,"delay/open","Latency lab   /   L")
		if i==0:
			button(w-294,y-22,229,44,key,"HD   /   16∶9" if sim.spec.hd else "Analog   /   4∶3",false,sim.spec.get("whoop",false))
		else:
			toggle(w-65,y,key)
		line(right,y+pitch*.5,w-65,y+pitch*.5)
	var info=246+pitch*7+54
	label("CAMERA   /   "+("HD" if sim.spec.hd else "ANALOG"),left,info,15,LIME,MONO)
	label("Integrated analog video" if sim.spec.get("whoop",false) else "Changing video system matches the camera, VTX and goggles.",left,info+35,20,MUTED,BODY,0,wide)
	label(sim.Delay.summary(sim),left,info+71,19,MUTED,BODY,0,wide)
	label("SIGNAL EFFECTS",right,info,15,LIME,MONO)
	label("Simulate breakup from distance and obstacles.",right,info+35,19,MUTED,BODY,0,w-right-324)
	label("This affects video only.",right,info+71,19,MUTED,BODY,0,w-right-324)
	button(w-297,h-113,232,53,"back","Done",true)

func controller():
	preload("res://TuningView.gd").draw(self)

func help():
	var radio_selected=sim.pilot.input in ["radio","udp"]
	var input_badge:String="WI-FI UDP" if sim.pilot.input=="udp" else ("USB RADIO" if sim.pilot.input=="radio" else "KEYBOARD")
	title(("VIRTUAL BETAFLIGHT" if sim.fc.active else "KILN ACRO")+"    /    "+input_badge,"FLIGHT CONTROLS")
	label("G  Watch a line       M  Maps",w-66,181,18,LIME,MONO,2,w-708)
	label("Hangar shortcuts",w-66,208,18,MUTED,BODY,2,w-708)
	var start="Release the flight keys. Press F to arm, then tap Space to lift off. Throttle returns near hover."
	if radio_selected:
		if sim.radio_active:
			var is_udp_in:bool=sim.pilot.input=="udp"
			var bound:bool=sim.udp.has_aux_arm() if is_udp_in else bool(sim.rx.get("bound",false))
			help_column(66,w*.46,[["Arm","Switch ON" if bound else "F"],["Disarm","Switch OFF or F" if bound else "F"],["Pitch, roll and yaw","Center to arm"],["Direct throttle","Low to arm"]])
			marker(66,557,"WI-FI UDP LINK" if is_udp_in else "CALIBRATED CHANNELS")
			label(sim.udp.status_text() if is_udp_in else str(sim.rx.get("mapping","")),66,597,19,WHITE,MONO,0,w*.46-66)
			start="Lower throttle and center the other axes. "
			start+=("Move the arm switch from OFF to ON" if bound else "Press F to arm")+", then raise throttle slowly."
		else:
			marker(66,278,"RADIO UNAVAILABLE",AMBER)
			label("Reconnect the transmitter or select keyboard input.",66,326,22,WHITE,BODY,0,w*.46-66)
			start="Open Radio setup and check the live channels before launching."
		button(66,633,242,52,"radio","Radio setup")
	else:
		help_column(66,w*.46,[["Arm or disarm","F"],["Pitch forward or back","W  /  S"],["Roll left or right","A  /  D"],["Yaw left or right","Q  /  E"],["Raise or lower throttle","Space  /  Ctrl"],["Hold throttle at zero","X"],["Fine keyboard control","Shift"]])
	help_column(w*.54,w-66,[["Reset   /   Turtle","R   /   Switch" if sim.turtle_switch_assigned() else "R   /   U"],["Pause or resume","Esc"],["Camera tilt","[    ]"],["Horizontal FOV","−   ="],["Sticks   /   OSD","I   /   H"],["Flight DVR","J"],["Fullscreen","F11"]])
	if sim.fc.active:
		var chord="Mid throttle + yaw left + pitch forward" if radio_selected else "Space + Q + W"
		label("Disarmed tuning    /    Hold "+chord+" for 0.8 s, then release.",67,724,20,WHITE,BODY,0,w-136)
		var mode_help="Assign Angle or Horizon in Controller → Modes to use keys 7, 8 and 9."
		if sim.modes_enabled():
			var selections=sim.aircraft.mode_ranges
			mode_help="7   Acro        8   "+sim.Modes.mode(selections,1500).capitalize()+"        9   "+sim.Modes.mode(selections,2000).capitalize()+"        /        Reset selects Acro."
			if radio_selected and sim.mode_switch_assigned():
				mode_help="Switch low   Acro        Mid   "+sim.Modes.mode(selections,1500).capitalize()+"        High   "+sim.Modes.mode(selections,2000).capitalize()
		label(mode_help,67,755,19,LIME,BODY,0,w-136)
	label(start,67,h-106,23,WHITE,BOLD,0,w-370)
	var view="Camera level." if sim.aircraft.tilt==0 else "Camera tilted up %d°. Pitch forward to bring the horizon toward center."%sim.aircraft.tilt
	label("Acro does not self-level. "+view,67,h-66,20,MUTED,BODY,0,w-370)
	button(w-276,h-113,211,53,"back","Done",true)

func help_column(x,end,rows):
	for i in rows.size():
		var y=278+i*63
		label(rows[i][0],x,y,22,WHITE)
		label(rows[i][1],end,y,21,LIME,MONO,2)
		line(x,y+23,end,y+23)

func pause():
	var x=w*.5-214
	var name_of_pad="SPOT %02d"%sim.practice.spot_slot if sim.practice.spot_slot else sim.site.meta.pads[sim.pad_index][1].to_upper()
	marker(x,h*.5-228,"FREE FLIGHT     /     "+name_of_pad)
	label("Paused",x-4,h*.5-143,76,WHITE,HEAD)
	for i in 7:
		button(x,h*.5-126+53*i,428,45,["resume","race","practice","reset","delay/inspect","radio","home"][i],["Resume    /    Esc","Race / Track    /    K","Flight DVR    /    J","Reset    /    R","Inspect delay    /    L","Radio setup","Return to hangar"][i],i==0,i==0 and sim.practice.failed)
	label("Reset to fly again." if sim.practice.failed else "Opening radio setup resets the flight.",w*.5,h*.5+267,18,MUTED,BODY,1)

func flight():
	if sim.page=="flight" and sim.stick_menu.active:
		sim.stick_menu.draw(self)
		return
	var s=sim.state
	var g=sim.pilot
	var live=sim.sampled
	if sim.page=="demo" and sim.demo.clean and not sim.demo.paused and not sim.demo.frozen:return
	if g.fps:
		tile(w-168,24,142,32,Color("070b0cd1"))
		label("%d FPS"%Engine.get_frames_per_second(),w-40,47,17,LIME,MONO,2)
	if g.osd and not sim.fc.active:
		tile(43,35,155,44,Color("0a111397"))
		var cells:int=int(sim.spec.get("cells",6))
		var warning_voltage=3.3 if sim.spec.get("whoop",false) else 3.5*cells
		label("%.2f V"%s.volts,58,65,24,WHITE if s.volts>warning_voltage else AMBER,MONO)
		var acro_y=68 if g.fps else 35
		tile(w-145,acro_y,102,44,Color("0a111397"))
		label("ACRO",w-65,acro_y+30,24,WHITE,MONO,2)
	if sim.page=="flight" and s.armed and not sim.pending_hold:
		var warning=sim.Boundary.cue(s.p,s.v,sim.World.limit(sim.location))
		if warning!="":
			var top=96 if sim.note!="" else 42
			tile(w*.5-221,top,442,40,Color("0a1113e3"))
			label(warning,w*.5,top+27,18,AMBER,MONO,1,420)
	if g.sticks:
		var v=live.sticks
		# Match the sensor's lower edge on letterboxed windows. The last
		# firmware rows contain current and the flight timer.
		var picture_bottom=h-.5*maxf(0.,h-w*(9./16. if sim.spec.hd else .75))
		for i in 2:
			var x=99 if i==0 else w-99
			var y=picture_bottom-205
			var p=Vector2(x,y)
			tile(x-49,y-49,98,98,Color("1015155f"))
			draw_rect(Rect2(x-49,y-49,98,98),Color("e0efed99"),false,1.5,true)
			line(x-49,y,x+49,y,Color("d9f4ef99"))
			line(x,y-49,x,y+49,Color("d9f4ef99"))
			var d=Vector2(v.z,1-2*v.w) if i==0 else Vector2(v.x,-v.y)
			draw_circle(p+d*45,7,Color("111612"))
			draw_circle(p+d*45,5,LIME)
	if sim.page=="demo":
		sim.demo.hud(self)
		return
	if sim.page=="flight":sim.race.draw_hud(self)
	if sim.practice.reference and sim.practice.ghost:
		var ghost=sim.practice.ghost
		var status="Next launch" if sim.practice._ghost_pending else ghost.status
		if ghost.running and ghost.distance_m>=0. and not sim.practice._ghost_pending:status="%.1f m"%ghost.distance_m
		var picture_top=.5*maxf(0.,h-w*(9./16. if sim.spec.hd else .75))
		var ghost_y=picture_top+158 if g.osd else 94.
		tile(43,ghost_y,276,36,Color("0a1113cf"))
		label("GHOST   /   "+status,58,ghost_y+24,17,Color("86eced"),MONO,0,247)
	if sim.modes_enabled():
		var position=sim.aux_position
		var observed=["Acro","Angle","Horizon","Assist"][int(s.get("modes",0))&3]
		var desired=sim.Modes.mode(sim.aircraft.mode_ranges,position).capitalize()
		tile(43,38,278,40,Color("0a1113da"))
		label("AUX 2    %d    %s"%[position,observed if s.armed else desired+" set"],58,65,17,LIME,MONO,0,250)
	if not s.armed or sim.pending_hold:
		var x=w*.5-345
		var y=h-(148 if sim.spec.hd or not g.osd else 231)
		tile(x,y,690,94,Color("0a1113e8"))
		tile(x,y,4,94,LIME)
		var heading=live.status
		if live.ready:heading="Switch arm ON" if live.bound else "Press F to arm"
		elif not sim.radio_active and not live.armed:
			heading="Release Space to lower throttle" if live.sticks.w>.05 else "Release the flight keys"
		if sim.pending_hold:heading="Resume   /   "+heading
		elif live.armed and not s.armed:heading="Arming   /   "+s.status
		var sub="Radio   •   Direct throttle     /     R reset     /     Esc pause" if sim.radio_active else "W S pitch   •   A D roll   •   Q E yaw   •   R reset   •   Esc pause"
		if sim.fc.active and not sim.pending_hold and live.ready:
			sub=sim.StickMenu.hint(sim.radio_active)+"    /    Esc pauses"
		if s.get("turtle",false):
			var off="Switch Turtle OFF" if sim.turtle_switch_assigned() else "Press U to exit"
			if s.get("turtle_armed",false):
				heading="Turtle stopped   /   Disarm" if s.turtle_cut else "Turtle armed   /   Roll or pitch"
				sub="Disarm before leaving Turtle Mode" if s.turtle_cut else ("Use full stick, then release and disarm" if sim.radio_active else "Hold A, D, W or S, then release and press F")
			else:
				heading="Turtle   /   "+heading if s.can_turtle else "Turtle   /   Rest upside down to arm"
				sub="Arm to flip   •   "+off if s.can_turtle else off+" for normal flight"
		elif s.get("can_turtle",false):
			sub="Flip over   /   Select Turtle on your radio, then arm" if sim.turtle_switch_assigned() else "Flip over   /   Press U to select Turtle, then arm"
		if s.get("soc",1.)<=0:
			heading="Battery empty"
			sub="R resets the aircraft and restores its starting charge"
		label(heading,w*.5,y+38,29,LIME,BOLD,1,660)
		label(sub,w*.5,y+72,19,WHITE,BODY,1)
	elif not sim.radio_active and not sim.lifting:
		tile(w*.5-183,h-112,366,50,DARK)
		var hint="Tap Space for throttle" if sim.resume_throttle_hint else "Tap Space to lift off"
		label(hint,w*.5,h-79,23,LIME,BOLD,1)
	if s.impact>2.4:
		draw_rect(Rect2(0,0,w,h),Color(1.,.4,.13,clampf(s.impact*.02,.12,.55)),false,10.)

func _draw():
	if not sim or sim.page=="boot":return
	w=size.x
	h=size.y
	targets.clear()
	if shutdown.opened:
		shutdown.draw(self)
		_update_pointer()
		return
	if sim.inspection:
		sim.inspection.draw(self)
		_draw_trail_status()
		return
	spring=glass.update(self)
	if sim.practice.panel!="":
		sim.practice.draw(self)
		_update_pointer()
		return
	if sim.race.panel!="":
		sim.race.draw(self)
		_update_pointer()
		return
	if sim.page not in ["flight","demo","pause","rename"]:header()
	match sim.page:
		"home":home()
		"map":sim.map.draw(self)
		"flight","demo":flight()
		"bench":bench()
		"aircraft":aircraft_menu()
		"parts":sim.part_review.draw(self)
		"rename":sim.workshop.rename_view(self)
		"compare":sim.workshop.comparison(self)
		"match":sim.match_view.draw(self)
		"radio":radio()
		"pause":pause()
		"options":options()
		"delay":sim.Delay.draw(self)
		"help":help()
		"fc":controller()
	if sim.note!="":
		var y=32 if sim.page=="flight" else h-94
		var center=w*.5
		var width=690
		var height=49.
		if sim.page=="home":
			y=h-220
		elif sim.page=="map":
			# Leave the compass clear. Estuary also has a pin at the north
			# edge, so use the gap between Grandstand and Sail loft there.
			var chart=sim.map.chart_rect
			center=chart.get_center().x+32.
			width=minf(560.,chart.size.x-84.)
			y=chart.position.y+12.
			if sim.World.KEYS[sim.location]=="Estuary":
				center=chart.get_center().x
				width=minf(560.,chart.size.x-20.)
				height=minf(height,chart.size.y*.175-38.)
				y=chart.position.y+chart.size.y*.3625-height*.5
		elif sim.page in ["options","delay","help"]:
			y=116
			center=w-410
		elif sim.page=="bench":
			y=h-137
			width=627
			center=65+width*.5
		elif sim.page=="match":y=147
		elif sim.page=="compare":
			y=137
			width=560
		elif sim.page=="fc":
			# Keep status between the heading and App button. Reserve the
			# bottom edge for the import pager and Save / Revert.
			y=147
			width=minf(690.,w-935.)
			center=w-390.-width*.5
		tile(center-width*.5,y,width,height,Color("291f1af5"))
		label(sim.note,center,y+height*.5+6.5,19,LIME,BOLD,1,width-26)
	_draw_trail_status()
	_update_pointer()

func _draw_trail_status():
	# Only the optional Issue #4 tracer sets this; empty in 1.5.0.
	if sim.trail_status=="" or sim.page not in ["flight","pause"]:return
	var y=88 if sim.page=="flight" and sim.note!="" else 32
	if sim.page=="pause":y=h-150
	tile(w*.5-230,y,460,40,Color("0a1113d8"))
	label(sim.trail_status,w*.5,y+26,18,LIME,MONO,1,440)

func _update_pointer():
	var over=false
	for target in targets:
		if target[0].has_point(pointer):over=true
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if over else Control.CURSOR_ARROW
