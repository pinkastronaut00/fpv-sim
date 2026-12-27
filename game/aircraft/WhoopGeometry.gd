extends RefCounted
## Local analog whoop geometry. BenchGeometry accepts millimeters and bakes meters.
const Forge = preload("res://aircraft/BenchGeometry.gd")
const F = Forge.Finish
const DARK := Color("17181c")
const PCB := Color("263834")
const CHIP := Color("242329")
const SILVER := Color("9b9da0")
const COPPER := Color("b76c43")
const GOLD := Color("c8a16b")
const UP := Vector3.UP
const FRONT := Vector3.FORWARD

static func profile(spec: Dictionary) -> Dictionary:
	var model := str(spec.get("airframe", "air75"))
	var champ := str(spec.get("craft_id", "")).ends_with("champion")
	var selection: Dictionary = spec.get("selection", {})
	var meteor := model == "meteor75_pro_ii"
	var small := model == "air65"
	var radius := 22.5 if meteor else (15.5 if small else 20.0)
	var rim := 24.1 if meteor else (18.32 if small else 23.03)
	var frame := Color("37353d") if meteor else (Color("47474d") if champ else Color("392752"))
	var shell := Color("171a20") if meteor else (Color("ba481f") if champ else Color("62418e"))
	var prop := Color("474650") if meteor else (Color("d36b2f") if champ else Color("634580"))
	var collar := Color("383e47") if meteor else (Color("403740") if champ else Color("333139"))
	return {
		"meteor": meteor, "small": small, "champ": champ,
		"radius": clampf(float(spec.get("prop_inches", radius / 12.7)) * 12.7, radius - .55, radius + .55),
		"rim": rim, "frame": frame, "shell": shell, "prop": prop, "collar": collar,
		"height": 6.7 if meteor else (3.8 if small else 4.9),
		"bell": 6.25 if meteor else (4.35 if small else 4.9),
		"struts": 5 if meteor else (3 if small and selection.get("frame", "") == "air65champ" else 4),
		"solder": selection.get("fc", "") == "matrix_solder", "kv": int(spec.get("kv", 0)),
		"mark": "METEOR" if meteor else ("AIR65" if small else "AIR75"),
	}

static func frame(p: Dictionary, centers: Array[Vector3], camera: Vector3, pack: Vector3, battery: Vector3) -> ArrayMesh:
	var g := Forge.new()
	var arm := absf(centers[0].x)
	var y: float = -1.1 - p.height
	var rim: float = p.rim
	var inside: float = p.radius + .29
	var frame_color: Color = p.frame
	for i in centers.size():
		var c := centers[i]
		g.push(c)
		_duct(g, rim, inside, p.height, frame_color)
		for j in p.struts:
			var theta := TAU * (float(j) + .13) / float(p.struts)
			var direction := Vector3(cos(theta), 0, sin(theta))
			var root: Vector3 = direction * (p.bell*.68) + UP * (y-1.2)
			var tip := direction * (rim-.37) + UP * (y+.27)
			_link(g, root, tip, 1.7 if p.meteor else 1.15, .83, frame_color)
			var boss := tip-direction*.63
			g.tube(boss-UP*.36,boss+UP*.42,.87,frame_color,F.SATIN,10,.65)
		g.tube(UP*(y-2.1), UP*(y-.45), p.bell*.92, frame_color, F.SATIN, 20, p.bell*.98, 1.4)
		for j in 3:
			var theta := TAU * float(j) / 3.
			var pt: Vector3 = Vector3(cos(theta),0,sin(theta))*p.bell*.64
			g.tube(pt+UP*(y-2.55), pt+UP*(y-2.02), .63, SILVER, F.METAL, 10)
			g.tube(pt+UP*(y-2.58), pt+UP*(y-2.54), .26, DARK, F.RUBBER, 6)
		_motor(g, p, y)
		g.pop()
		var inward := Vector3(-signf(c.x),0,-signf(c.z)).normalized()
		_link(g, c+inward*(rim-1.)+UP*(y+1.), c*.28+UP*(y-.4), 2.58, 1.55, frame_color)
		for j in 3:
			var start: Vector3 = c + inward * (p.bell*.65) + UP * (y-.81-.33*float(j))
			var finish := Vector3(signf(c.x)*10.5, y+1.61+.37*float(j), signf(c.z)*9.4+float(j))
			var tone: Color = [Color("26242a"), Color("783b32"), Color("9c8267")][j]
			g.cable(start,start+inward*4.0,finish+inward*(-5.2),finish,.24,tone,F.RUBBER,7,5)
	for s in [-1.0, 1.0]:
		var bridge: float = maxf(.35, arm-rim)
		_link(g, Vector3(bridge,y+1.55,s*arm),
			Vector3(-bridge,y+1.55,s*arm),3.1,2.15,frame_color)
		_link(g, Vector3(s*arm,y+1.55,bridge),
			Vector3(s*arm,y+1.55,-bridge),3.1,2.15,frame_color)
		# Two spring loops cradle the single cell along the frame centerline.
		var z: float = s * minf(12.15, battery.z*.33)
		var x := battery.x*.5 + .65
		var top := y-.9
		var bottom := pack.y-battery.y*.5-1.1
		_link(g,Vector3(-x,bottom,z),Vector3(x,bottom,z),3.5,1.2,frame_color)
		for sign_x in [-1.,1.]:
			_link(g,Vector3(sign_x*(x+.2),bottom,z),Vector3(sign_x*x,top,z),3.5,1.25,frame_color)
	_board(g, y, p)
	_canopy(g, p, camera, y)
	_antenna(g, p, y)
	return g.bake("Ducted frame, motors and analog electronics")

static func _duct(g: Forge, rim: float, inside: float, height: float, color: Color) -> void:
	# The outer skirt flares into the four molding bosses. The inner bore is circular.
	var profile := [
		Vector3(inside+.10,-.99-height,0), Vector3(inside+.42,-1.12-height,.25),
		Vector3(rim,-.81-height,1), Vector3(rim-.18,-.66-height*.72,.92),
		Vector3(inside+.99,-.89-height*.33,.13), Vector3(inside+.76,-1.17,.02),
		Vector3(inside+.51,-.93,0), Vector3(inside+.18,-.95,0),
		Vector3(inside+.01,-1.17,0), Vector3(inside,-1.48,0),
		Vector3(inside+.04,-.69-height,0),
	]
	for j in profile.size():
		var a: Vector3 = profile[j]
		var b: Vector3 = profile[(j+1)%profile.size()]
		for k in 64:
			var t := TAU*float(k)/64.
			var next := TAU*float(k+1)/64.
			var u := Vector3(cos(t),0,sin(t))
			var v := Vector3(cos(next),0,sin(next))
			var flare0 := .78*(1.-pow(absf(cos(2.*t)),10.))
			var flare1 := .78*(1.-pow(absf(cos(2.*next)),10.))
			var n0 := (u*(b.y-a.y) + UP*(a.x-b.x-(a.z-b.z)*flare0)).normalized()
			var n1 := (v*(b.y-a.y) + UP*(a.x-b.x-(a.z-b.z)*flare1)).normalized()
			var tone := color.lightened(.055) if j in [4,5,6] else color.darkened(.10 if j >= 8 else 0.)
			g.smooth_quad(u*(a.x-a.z*flare0)+UP*a.y,v*(a.x-a.z*flare1)+UP*a.y,
				v*(b.x-b.z*flare1)+UP*b.y,u*(b.x-b.z*flare0)+UP*b.y,n0,n1,n1,n0,tone,F.GLOSS if j in [4,5,6,7] else F.SATIN)

static func _link(g: Forge, a: Vector3, b: Vector3, width: float, height: float, color: Color) -> void:
	var axis := (b-a).normalized()
	var side := Forge.perpendicular(axis)
	var axes := Basis(side, axis.cross(side), axis)
	g.push((a+b)*.5,axes)
	g.box(Vector3.ZERO,Vector3(width,height,a.distance_to(b)+.26),color,F.SATIN,minf(width,height)*.21)
	g.pop()

static func _motor(g: Forge, p: Dictionary, floor_y: float) -> void:
	var radius: float = p.bell
	var ink: Color = p.collar
	var base := floor_y+.11
	var bore := radius*.885
	g.tube(UP*(base-.87),UP*(base-.35),radius*.89,DARK,F.METAL,28,radius*.91,radius*.61)
	g.tube(UP*(base+.51),UP*(base+.86),radius*.953,ink.darkened(.17),F.BRUSHED,32,radius,bore)
	g.tube(UP*(base+.86),UP* -1.04,radius,ink,F.BRUSHED,36,radius*.985,bore)
	g.tube(UP* -1.04,UP*-.51,radius*.985,ink.lightened(.11),F.METAL,36,radius*.912,bore)
	g.tube(UP*-.51,UP*-.35,radius*.914,ink,F.METAL,36,radius*.9,bore)
	g.tube(UP*(base-.2),UP*-.41,radius*.49,Color("3d3f43"),F.METAL,24,radius*.47,1.2)
	for i in 6:
		var angle := TAU*(float(i)+.17)/6.
		var direction := Vector3(cos(angle),0,sin(angle))
		var tangent := UP.cross(direction)
		_machined_spoke(g,direction,tangent,radius,ink)
		for j in 4:
			var axis := direction.rotated(UP,.16+float(j)*.088)
			var a := axis*radius*.63
			var b := axis*radius*.79
			var bright := COPPER.lightened(.12) if j%2 == 0 else COPPER
			g.cable(a+UP*(base+.05),b+UP*(base-.1),b-UP*.61,a-UP*.68,
				.20 if p.small else .235,bright,F.METAL,5,6)
	g.tube(UP*-.48,UP*-.18,1.62,SILVER,F.METAL,20,1.58,.72)
	g.tube(UP*-.19,UP*1.81,.75 if p.meteor else .50,SILVER,F.METAL,14)
	g.tube(UP*1.81,UP*1.88,.63 if p.meteor else .42,Color("c3c8c8"),F.METAL,14)
	if p.kv > 0:
		g.print_on(str(p.kv),Vector3(0,base*.5,-radius-.02),FRONT,UP,radius*.61,.87,Color("8d9299"))

static func _machined_spoke(g: Forge, direction: Vector3, tangent: Vector3, radius: float, ink: Color) -> void:
	var root := direction*radius*.43 + UP*-.43
	var tip := direction*radius*.91 + UP*-.47
	var skew := tangent*radius*.065
	_link(g,root-skew,tip+skew,radius*.24,.51,ink.lightened(.075))

static func _board(g: Forge, floor_y: float, p: Dictionary) -> void:
	var y := floor_y+1.35
	var outline := PackedVector2Array([
		Vector2(-12.75,-9.5),Vector2(-9.5,-12.75),Vector2(9.5,-12.75),
		Vector2(12.75,-9.5),Vector2(12.75,9.5),Vector2(9.5,12.75),
		Vector2(-9.5,12.75),Vector2(-12.75,9.5)])
	g.plate(outline,y,1.,.12,PCB,F.SATIN,Color("62765f"),F.SATIN)
	for a in [-1.,1.]:
		for b in [-1.,1.]:
			if a < 0. and b < 0. and not p.meteor:
				continue
			var v := Vector3(a*10.65,y,b*10.65)
			g.tube(v-UP*1.4,v+UP*1.18,1.66,DARK,F.RUBBER,14)
			g.tube(v+UP*1.18,v+UP*1.69,.83,SILVER,F.METAL,12)
			g.tube(v+UP*1.69,v+UP*1.72,.29,DARK,F.SATIN,6)
	g.box(Vector3(-.76,y+1.05,1.8),Vector3(6.1,1.05,6.1),CHIP,F.SATIN,.2)
	g.box(Vector3(4.01,y+1.01,-5.61),Vector3(3.15,.89,3.23),CHIP,F.SATIN,.12)
	g.box(Vector3(-5.25,y+1.03,5.29),Vector3(2.61,.91,3.95),SILVER,F.METAL,.19)
	for s in [-1.,1.]:
		for t in [-1.,1.]:
			_chip(g,Vector3(s*6.05,y+.55,t*6.55),2.55,2.01)
			var junction := Vector3(s*9.8,y+.53,t*8.5)
			if not p.solder:
				g.box(junction+UP*.7,Vector3(2.8,1.41,3.76),Color("ded5bd"),F.SATIN,.19)
				g.box(junction+UP*.9+Vector3(s*1.4,0,0),Vector3(.18,.57,2.91),DARK,F.RUBBER)
			for j in 3:
				var pad := junction+Vector3(0,.054,float(j-1)*.86)
				g.box(pad,Vector3(1.83,.125,.61),GOLD,F.METAL,.04)
				if p.solder:
					g.tube(pad+UP*.063,pad+UP*.27,.23,SILVER,F.METAL,10,.16)
			g.box(Vector3(s*4.29,y+.545,t*9.66),Vector3(3.16,.067,.11),Color("a2ab91"),F.SATIN)
			g.box(Vector3(s*2.71,y+.545,t*8.98),Vector3(.11,.067,1.47),Color("a2ab91"),F.SATIN)
	for j in 14:
		for s in [-1.0,1.0]:
			var v := Vector3(s*(8.8 + .43*cos(float(j))),y+.525,-9.2+float(j)*1.396)
			g.box(v,Vector3(1.65,.078,.53),GOLD,F.METAL)
			if j % 3 != 1:
				g.box(v-Vector3(s*1.71,-.185,0),Vector3(1.19,.42,.61),CHIP,F.SATIN,.055)
		var pin := Vector3(float(j)*.52-3.38,y+.565,1.8)
		for s in [-1.,1.]:
			g.box(pin+Vector3(0,0,s*3.17),Vector3(.20,.084,.63),SILVER,F.METAL)
			g.box(Vector3(s*3.14,y+.565,pin.x+1.8),Vector3(.64,.084,.20),SILVER,F.METAL)
	g.box(Vector3(-7.5,y+.68,-9.7),Vector3(1.18,.26,.83),Color("70a6f2"),F.LED,.09)
	g.box(Vector3(5.6,y+.68,9.7),Vector3(1.18,.26,.83),Color("79cf64"),F.LED,.09)
	g.print_on("MATRIX", Vector3(1,y+.56,8.5),UP,FRONT,9.0,1.32,Color("b5c5ab"))

static func _chip(g: Forge, base: Vector3, width: float, depth: float) -> void:
	g.box(base+UP*.28,Vector3(width,.55,depth),CHIP,F.SATIN,.11)
	for i in 4:
		for side in [-1.,1.]:
			g.box(base+Vector3(side*width*.49,.055,(float(i)-1.5)*depth*.218),
				Vector3(.54,.13,.24),SILVER,F.METAL)

static func _canopy(g: Forge, p: Dictionary, eye: Vector3, floor_y: float) -> void:
	var nose := eye.z+3.7
	var rear := 11.8
	var size := rear-nose
	var tint: Color = p.shell
	var skirt := floor_y+2.8
	var crest := 6.5 if p.meteor else 5.65
	var ribs := 12
	var arcs := 8
	# Open front and open sides leave the adjustable camera and circuit visible.
	for side in [-1.,1.]:
		for i in ribs:
			var t0 := float(i)/float(ribs)
			var t1 := float(i+1)/float(ribs)
			for j in arcs:
				var a0 := float(j)/float(arcs)
				var a1 := float(j+1)/float(arcs)
				if j >= 5 and i >= 3 and i <= 8:
					continue
				var a := _canopy_point(side,t0,a0,nose,size,eye.y,skirt,crest)
				var b := _canopy_point(side,t1,a0,nose,size,eye.y,skirt,crest)
				var c := _canopy_point(side,t1,a1,nose,size,eye.y,skirt,crest)
				var d := _canopy_point(side,t0,a1,nose,size,eye.y,skirt,crest)
				var na := _canopy_normal(side,t0,a0)
				var nb := _canopy_normal(side,t1,a0)
				var nc := _canopy_normal(side,t1,a1)
				var nd := _canopy_normal(side,t0,a1)
				var tone := tint.lightened(.10) if j == 1 else tint.darkened(.13) if j >= 5 else tint
				g.smooth_quad(a,b,c,d,na,nb,nc,nd,tone,F.GLOSS)
				g.smooth_quad(a-na*.54,b-nb*.54,c-nc*.54,d-nd*.54,-na,-nb,-nc,-nd,tint.darkened(.29),F.SATIN)
				if i == 0 or (j >= 5 and i == 9):
					g.quad(a-na*.54,a,d,d-nd*.54,FRONT,tint.lightened(.15),F.SATIN)
				if (j == 4 and i >= 3 and i <= 8) or j == arcs-1:
					g.quad(d-nd*.54,d,c,c-nc*.54,Vector3.DOWN,tint.darkened(.15),F.SATIN)
		g.tube(Vector3(side*7.45,skirt-.88,8.65),Vector3(side*7.45,skirt+.44,8.65),2.12,tint,F.GLOSS,16)
		g.tube(Vector3(side*7.45,skirt+.44,8.65),Vector3(side*7.45,skirt+.98,8.65),.71,SILVER,F.METAL,12)
		g.tube(Vector3(side*7.45,skirt+.98,8.65),Vector3(side*7.45,skirt+1.01,8.65),.30,DARK,F.SATIN,6)
		g.tube(Vector3(side*7.11,eye.y,eye.z),Vector3(side*7.46,eye.y,eye.z),.89,DARK,F.METAL,12)
		var lower := Vector3(side*7.92,eye.y-2.71,nose-1.68)
		var foot := Vector3(side*9.65,skirt-1.05,nose+3.55)
		_link(g,lower,foot,1.3,1.08,tint.darkened(.14))
		g.tube(foot-UP*.68,foot+UP*.48,1.34,tint,F.SATIN,14)
		g.tube(foot+UP*.48,foot+UP*.82,.62,SILVER,F.METAL,14)
		g.tube(foot+UP*.82,foot+UP*.85,.26,DARK,F.RUBBER,6)
	var label := _canopy_point(1.,.27,0.,nose,size,eye.y,skirt,crest)
	g.print_on(p.mark,label+UP*.1,UP,FRONT,7.2,1.07,Color("cab8aa"),.18)

static func _canopy_normal(side: float,t: float,a: float) -> Vector3:
	var angle := PI*.5*a
	return Vector3(side*sin(angle),cos(angle),(.2*t-.16)*cos(angle)).normalized()

static func _canopy_point(side: float,t: float,a: float,nose: float,depth: float,eye_y: float,skirt: float,crest: float) -> Vector3:
	var corr := sin(PI*t)
	var width := lerpf(8.21,6.1,t)+1.14*corr+.19*sin(a*PI*2.)
	var high := eye_y+crest + 1.25*corr - 4.1*t*t
	var low := lerpf(eye_y-3.8,skirt,t)
	var angle := a*1.57
	return Vector3(side*width*sin(angle),lerpf(low,high,cos(angle)),nose+depth*t-2.2*a*(1.-t))

static func _antenna(g: Forge, p: Dictionary, floor_y: float) -> void:
	g.cable(Vector3(4.8,floor_y+2.4,8.5),Vector3(3.9,4.6,16.5),
		Vector3(3.9,9.5,17.4),Vector3(3.9,15.1,19.1),.6,DARK,F.RUBBER,11,8)
	g.tube(Vector3(3.9,14.7,19),Vector3(3.9,18.1,20),.63,Color("29292b"),F.RUBBER,10,.35)
	g.cable(Vector3(-5.8,floor_y+2.,8.5),Vector3(-6.2,1.3,17.9),
		Vector3(-5.2,1.92,20.),Vector3(-4.2,1.4,25.1),.24,p.shell,F.RUBBER,8,6)
	g.tube(Vector3(4.03,8.4,17.26),Vector3(3.98,11.35,18),.81,DARK,F.RUBBER,12,.64)
	for j in 3:
		var start := Vector3(-2.4+float(j)*.76,3.2,-8.7)
		var wire: Color = [DARK,Color("ab5143"),Color("b49852")][j]
		g.cable(start,start+Vector3(0,-5.5,1),Vector3(-.8+float(j)*.75,floor_y-2.,-3.8),
			Vector3(-.8+float(j)*.75,floor_y+2.5,.5),.24,wire,F.RUBBER,9,7)

static func optics(p: Dictionary) -> ArrayMesh:
	var g := Forge.new()
	var width := 13.5 if p.meteor else 14.0
	g.rounded(Vector3(0,0,1.85),Vector3(width,11.3,4.3),1.6,DARK,F.SATIN,.45)
	g.box(Vector3(0,0,4.28),Vector3(width-.96,10.62,.83),PCB,F.SATIN,.25)
	g.tube(FRONT*.11,FRONT*3.45,4.56,DARK,F.SATIN,32,4.07,3.3)
	g.tube(FRONT*3.15,FRONT*3.78,4.06,Color("44474e"),F.METAL,40,3.8,3.25)
	g.tube(FRONT*3.77,FRONT*3.85,3.51,Color("232735"),F.METAL,36,3.34,3.19)
	g.lens(FRONT*3.46,FRONT,3.18)
	for s in [-1.,1.]:
		for y in [-3.91,4.0]:
			var screw := Vector3(s*5.3,y,-.31)
			g.tube(screw,screw+FRONT*.18,.57,SILVER,F.METAL,10)
			g.box(screw+FRONT*.193,Vector3(.55,.13,.04),DARK,F.RUBBER)
	return g.bake("Analog camera and optical element")

static func battery(p: Dictionary, size: Vector3, capacity: int) -> ArrayMesh:
	var g := Forge.new()
	var color := Color("a84032")
	g.rounded(Vector3.ZERO,size,minf(size.x,size.y)*.24,color,F.GLOSS,.52)
	g.rounded(Vector3(0,0,-size.z*.47),Vector3(size.x+.13,size.y+.12,size.z*.06),
		1.1,Color("3d302e"),F.GLOSS,.21)
	g.rounded(Vector3(0,0,size.z*.48),Vector3(size.x+.13,size.y+.12,size.z*.06),
		1.1,Color("3d302e"),F.GLOSS,.21)
	for side in [-1.0,1.0]:
		g.print_on("LAVA II",Vector3(side*(size.x*.5+.04),0,-size.z*.11),Vector3(side,0,0),UP,
			size.z*.38,size.y*.63,Color("faf4dd"),.16)
		g.print_on(str(capacity),Vector3(side*(size.x*.5+.04),0,size.z*.24),Vector3(side,0,0),UP,
			size.z*.21,size.y*.47,Color("f5c998"))
	var tail := size.z*.5
	for side in [-1.0,1.0]:
		var x: float = side*.87
		var color_wire := Color("bd4938") if side > 0 else DARK
		g.cable(Vector3(x,0,tail),Vector3(x,0,tail+4.4),Vector3(x,3.3,tail+6.4),
			Vector3(x,3.8,tail+3.34),.55,color_wire,F.RUBBER,9,7)
	g.rounded(Vector3(0,3.84,tail+1.72),Vector3(4.36,2.85,3.6),.66,Color("e5ded0"),F.SATIN,.3)
	g.print_on(p.mark,Vector3(0,-size.y*.5-.04,-size.z*.21),Vector3.DOWN,FRONT,size.x*.71,1.6,Color("f6d8b7"))
	return g.bake("Single-cell LAVA flight pack")

static func propeller(p: Dictionary, hand: float) -> ArrayMesh:
	var g := Forge.new()
	var radius: float = p.radius
	var tint: Color = p.prop
	g.tube(UP*.04,UP*1.72,2.09 if radius < 18. else 2.51,tint,F.GLOSS,24,1.94,1.01)
	for blade in 3:
		g.push(Vector3.ZERO,Basis(UP,float(blade)*TAU/3.))
		var sections: Array[PackedVector3Array] = []
		for profile: Vector4 in [
			Vector4(.10,.12,-.02,.29), Vector4(.22,.19,-.025,.27), Vector4(.42,.24,-.022,.24),
			Vector4(.62,.243,.012,.2), Vector4(.79,.218,.064,.17),Vector4(.91,.172,.113,.15),
			Vector4(.968,.132,.132,.11), Vector4(.99,.072,.139,.07), Vector4(.999,.012,.14,.038)]:
			var ring := PackedVector3Array()
			var twist := .42*(1.-profile.x)+.16
			for j in 12:
				var phi := TAU*float(j)/12.
				var center := profile.z*radius
				var chord := profile.y*radius*.5*cos(phi)
				ring.append(Vector3(radius*sqrt(profile.x*profile.x-profile.z*profile.z),
					.80+chord*sin(twist)+profile.w*sin(phi),
					hand*(center+chord*cos(twist))))
			sections.append(ring)
		for j in sections.size()-1:
			for k in 12:
				var next := (k+1)%12
				var a := sections[j][k]
				var b := sections[j][next]
				var c := sections[j+1][next]
				var d := sections[j+1][k]
				var n := (b-a).cross(d-a).normalized()*(-hand)
				g.quad(a,b,c,d,n,tint,F.GLOSS)
		var end := sections[-1]
		var tip := (end[0]+end[6])*.5
		for j in 12:
			g.tri(tip,end[j],end[(j+1)%12],Vector3.RIGHT,tint,F.GLOSS)
		g.pop()
	return g.bake("Gemfan three-blade propeller")
