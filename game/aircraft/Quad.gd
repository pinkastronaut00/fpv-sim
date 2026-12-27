extends Node3D
## Kiln / K5. Presentation geometry only. The flight backend owns dynamics and collision.
## Rotor plane at the origin, +Y up, -Z forward. Externally all measurements are meters.

const Forge = preload("res://aircraft/BenchGeometry.gd")
const Whoop = preload("res://aircraft/WhoopGeometry.gd")
const F = Forge.Finish
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const DARK := Color("10141a")
const SOOT := Color("1c2229")
const GRAPHITE := Color("30383d")
const SHELL := Color("454f54")
const FIBER := Color("535b61")
const SILVER := Color("adb8b9")
const WHITE := Color("edf1df")
const COPPER := Color("da7040")
const ENAMEL := Color("c36329")
const GOLD := Color("dfa758")
const CABLE := Color("24252a")
const RED := Color("ca4226")
const DEFAULT_ACCENT := Color("d4fc54")
const SIGNS := [-1.0, 1.0, 1.0, -1.0] # RR, FR, RL, FL. Propellers-in, viewed from above.
const STATIONS := [Vector3(1,0,1), Vector3(1,0,-1), Vector3(-1,0,1), Vector3(-1,0,-1)]
const ROTOR_NAMES := ["RR", "FR", "RL", "FL"]
const START_PHASES := [-19.0, 47.0, 63.0, -34.0]
const MM := 0.001
const NOSE := Vector3(0, -2.2, -48.7)
const SIDES := [-1.0, 1.0]
const CACHE_LIMIT := 16

static var _assemblies := {}
var _accent := DEFAULT_ACCENT
var _rotors: Array[MeshInstance3D] = []
var _frame: MeshInstance3D
var _pack: MeshInstance3D
var _camera: MeshInstance3D
var _equipment: MeshInstance3D
var _rotation_dir := 1.0

func _part(label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	add_child(part)
	return part

func _size_mm(spec: Dictionary, slot: String, fallback: Vector3) -> Vector3:
	for item: Dictionary in spec.get("placements", []):
		if item.get("slot") == slot and item.get("size") is Vector3:
			return item["size"] * 1000.0
	return fallback

func build(spec: Dictionary = {}) -> void:
	if not is_instance_valid(_frame):
		_frame = _part("X frame")
		_camera = _part("FPV optics")
		_pack = _part("Flight pack")
		_equipment = _part("Accessories")
		for i in 4:
			var rotor := _part("M%d %s" % [i + 1, ROTOR_NAMES[i]])
			rotor.rotation.y = deg_to_rad(START_PHASES[i])
			_rotors.push_back(rotor)
	if spec.get("whoop", false):
		_build_whoop(spec)
		return
	_pack.position = Vector3.ZERO
	var diagonal := clampf(float(spec.get("wheelbase_m", .225)) * 1000.0, 120.0, 360.0)
	var radius := clampf(float(spec.get("prop_inches", 5.1)), 2.5, 8.0) * 12.7
	var pitch := clampf(float(spec.get("pitch_inches", 4.3)), 1.5, 6.0)
	var blades := clampi(int(spec.get("blades", 3)), 2, 5)
	var cells := clampi(int(spec.get("cells", 6)), 4, 6)
	var mah := clampi(int(spec.get("capacity_mah", 1300)), 300, 6000)
	var nominal_size := clampf(float(mah - 1300) / 250.0, -1.5, 3.0)
	var dims := Vector3(38,40,76) + Vector3(1,6,4)*nominal_size
	if spec.get("battery_size") is Vector3:
		dims = (Vector3(spec.battery_size)*1000.0).clamp(Vector3(24,20,48),Vector3(56,64,125))
	var hd := bool(spec.get("hd", true))
	var action := bool(spec.get("action_cam", false))
	var gps := bool(spec.get("gps", false))
	var selection: Dictionary = spec.get("selection", {})
	var guard := str(selection.get("accessory", "guards"))
	var long_stem: bool = selection.get("antenna", "stub") == "long"
	var full_cam: bool = selection.get("action_cam", "full") == "full"
	var motor := str(selection.get("motor", "m1850"))
	var can := _size_mm(spec, "motor", Vector3(29,20,29))
	var camera := _size_mm(spec, "camera", Vector3(19,19,22 if hd else 19))
	var kit := {
		"motor": motor, "can": can, "camera": camera,
		"receiver": selection.get("receiver", "rx900"),
		"fc": _size_mm(spec, "fc", Vector3(36,7,36)),
		"esc": _size_mm(spec, "esc", Vector3(40,7,42)),
	}
	# The whole kit participates in the chassis cache key. Two video links
	# may share a format yet use different shells and cooling hardware.
	if selection.get("vtx") in ["hd_dash", "sd_pico"]:
		kit.short_link = _size_mm(spec, "vtx", Vector3(26,11,28) if hd else Vector3(21,8,22))
	if selection.get("antenna") == "rise":
		kit.upright = true
	if selection.get("frame") in ["dash212", "relay242"]:
		kit.rail = selection.frame
	if selection.get("fc") == "f7_mini":
		kit.f7_mini = true
	var prop := str(selection.get("prop", "tri43"))
	_rotation_dir = -1.0 if bool(spec.get("props_out", false)) else 1.0
	_accent = spec.get("accent", DEFAULT_ACCENT)
	_accent.a = 1.0
	var color_id := _accent.to_html(false)
	# Split the expensive frame from the adjustable optics, pack and rotating assemblies.
	_frame.mesh = _cached("frame/%s/%.2f/%d/%s/%s/%s" % [color_id, diagonal, int(hd), guard, long_stem, kit],
			_chassis.bind(diagonal, hd, guard, long_stem, kit))
	var series := str({"micro140":"K3", "cruiser308":"K7"}.get(selection.get("frame", ""), "K5"))
	var ion: bool = spec.get("battery_chemistry", "LiPo") == "Li-Ion"
	var plug := str(spec.get("battery_connector", ""))
	_pack.mesh = _cached("pack/%s/%d/%d/%d/%s/%s/%s/%s/%s" % [color_id, cells, mah, int(action), dims, kit.esc, series, ion, plug],
			_battery.bind(cells, mah, action, dims, kit.esc, series, ion, plug))
	_camera.mesh = _cached("camera/%s/%d/%s" % [color_id, int(hd), camera], _optics.bind(hd, camera))
	_camera.position = NOSE * MM
	_camera.rotation.x = deg_to_rad(clampf(float(spec.get("tilt", 25.0)), -10.0, 60.0))
	_equipment.mesh = _cached("kit/%s/%d/%d/%s" % [color_id, int(gps), int(action), full_cam],
			_kit.bind(gps, action, full_cam)) if action or gps else null
	for i in 4:
		_rotors[i].position = STATIONS[i] * (diagonal * MM / sqrt(8.0))
		var hand: float = _rotation_dir * SIGNS[i]
		_rotors[i].mesh = _cached("rotor/%s/%d/%.3f/%.2f/%d/%s/%s/%s" % [color_id, blades, radius, pitch, hand, motor, can, prop],
				_spinner.bind(radius, pitch, blades, hand, motor, can, prop))

func _build_whoop(spec: Dictionary) -> void:
	var profile := Whoop.profile(spec)
	var diagonal := float(spec.get("wheelbase_m", .075))
	var motors: Array = spec.get("motor_positions", [])
	var centers: Array[Vector3] = []
	for i in 4:
		var fallback: Vector3 = STATIONS[i] * (diagonal / sqrt(8.0))
		var center: Vector3 = motors[i] if i < motors.size() and motors[i] is Vector3 else fallback
		centers.append(center / MM)
	var camera: Vector3 = Vector3(0,5,-14 if profile.meteor else -12) * MM
	var pack := Vector3(0,-13,0) * MM
	var size: Vector3 = spec.get("battery_size", Vector3(12,8,60) * MM)
	for item: Dictionary in spec.get("placements", []):
		if item.get("slot") == "battery":
			pack = item.get("position", pack)
		elif item.get("slot") == "camera":
			camera = item.get("position", camera)
	var capacity := int(spec.get("capacity_mah", 480))
	var key := "%s/%s/%s/%s" % [spec.get("airframe", ""), spec.get("craft_id", ""), diagonal, profile.radius]
	_frame.mesh = _cached("whoop-frame/%s/%s/%s/%s/%s" % [key, centers, camera, pack, size],
			Whoop.frame.bind(profile, centers, camera / MM, pack / MM, size / MM))
	_pack.mesh = _cached("whoop-pack/%s/%s/%d" % [key, size, capacity], Whoop.battery.bind(profile, size / MM, capacity))
	_pack.position = pack
	_camera.mesh = _cached("whoop-optics/%s" % spec.get("airframe", ""), Whoop.optics.bind(profile))
	_camera.position = camera
	_camera.rotation.x = deg_to_rad(clampf(float(spec.get("tilt", 20.0)), -10.0, 60.0))
	_equipment.mesh = null
	_rotation_dir = -1.0 if bool(spec.get("props_out", false)) else 1.0
	for i in 4:
		_rotors[i].position = centers[i] * MM
		var hand: float = _rotation_dir * SIGNS[i]
		_rotors[i].mesh = _cached("whoop-prop/%s/%s" % [key, hand], Whoop.propeller.bind(profile, hand))

func spin(rpm: Vector4, dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0 or not rpm.is_finite():
		return
	for i in _rotors.size():
		var angle: float = _rotation_dir * SIGNS[i] * absf(rpm[i]) * (TAU / 60.0) * dt
		_rotors[i].rotation.y = wrapf(_rotors[i].rotation.y + angle, -PI, PI)

func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _assemblies.has(key):
		if _assemblies.size() >= CACHE_LIMIT:
			_assemblies.erase(_assemblies.keys().front())
		_assemblies[key] = make.call()
	return _assemblies[key]

func _bolt(g: Forge, p: Vector3, axis: Vector3, radius := 2.25, tone := SHELL) -> void:
	var h := radius * .43
	g.tube(p, p + axis*h, radius, tone, F.METAL, 10, radius*.88)
	g.tube(p + axis*h, p + axis*(h+.055), radius*.49, DARK, F.RUBBER, 6, -1, 0, true)

func _chassis(diagonal: float, hd: bool, guard: String, long_stem: bool, kit: Dictionary) -> ArrayMesh:
	var g := Forge.new()
	var span := diagonal * .5
	var micro := diagonal < 170.0
	var compact := diagonal < 220.0
	var front_post := Vector2(8.5,-34.0) if micro else (Vector2(11.7,-55.0) if compact else Vector2(12.25,-56.4))
	var journal := 11.2 if micro else (12.91 if compact else 15.4)
	# The arm roots are captured between the lower and upper carbon plates.
	g.plate(PackedVector2Array([
		Vector2(-11,-31),Vector2(11,-31),Vector2(24,-21),Vector2(24,-14),Vector2(18,-7),
		Vector2(18,7),Vector2(24,14),Vector2(24,21),Vector2(11,31),Vector2(-11,31),
		Vector2(-24,21),Vector2(-24,14),Vector2(-18,7),Vector2(-18,-7),Vector2(-24,-14),Vector2(-24,-21)
	]), -23.05, 2.1, .36, FIBER)
	var deck := PackedVector2Array([
		Vector2(-7,-64),Vector2(7,-64),Vector2(15,-59),Vector2(16.8,-33),
		Vector2(22,-22),Vector2(22,-13),Vector2(19,-9),Vector2(19,9),Vector2(22,13),
		Vector2(22,22),Vector2(17,29),Vector2(15,51),Vector2(10,56),Vector2(-10,56),
		Vector2(-15,51),Vector2(-17,29),Vector2(-22,22),Vector2(-22,13),Vector2(-19,9),
		Vector2(-19,-9),Vector2(-22,-13),Vector2(-22,-22),Vector2(-16.8,-33),Vector2(-15,-59)
	])
	g.plate(deck, -14.95, 2.1, .32, FIBER)
	var roof := PackedVector2Array([
		Vector2(-10.2,-62),Vector2(-8.25,-60),Vector2(-8.25,-46.3),Vector2(8.25,-46.3),
		Vector2(8.25,-60),Vector2(10.2,-62),Vector2(14.9,-58),Vector2(16,-37),Vector2(18.5,-31),Vector2(18.5,-22),
		Vector2(15.7,-18),Vector2(15.7,-7),Vector2(18.5,-3),Vector2(18.5,19),Vector2(15.7,22),
		Vector2(15.7,34),Vector2(17,37),Vector2(15.3,50),Vector2(10,55),Vector2(-10,55),
		Vector2(-15.3,50),Vector2(-17,37),Vector2(-15.7,34),Vector2(-15.7,22),Vector2(-18.5,19),
		Vector2(-18.5,-3),Vector2(-15.7,-7),Vector2(-15.7,-18),Vector2(-18.5,-22),
		Vector2(-18.5,-31),Vector2(-16,-37),Vector2(-14.9,-58)
	])
	g.plate(roof, 11.1, 2.2, .38, FIBER)
	for sign_x: float in SIDES:
		# The micro rear posts sit inboard so 3-inch prop discs clear them.
		var rear_post := Vector2(8.0,49.8) if micro else Vector2(11.4,49.8)
		for post: Vector2 in [front_post,Vector2(14,-31),Vector2(14,19),rear_post]:
			var p := Vector3(post.x * sign_x, 0, post.y)
			# Slim nose posts fit between the tilting camera and prop discs.
			var radius := (1.25 if micro else (1.62 if compact else 2.09)) if post == front_post else (1.6 if micro else 2.35)
			g.tube(p-Y*13.9, p+Y*10, radius, GRAPHITE, F.BRUSHED, 8, -1, 0, true)
			for y: float in [-13.85, 8.25]:
				g.tube(p+Y*y, p+Y*(y+1.68), radius*1.135, ENAMEL, F.METAL, 12)
			_bolt(g, p + Y*12.2, Y, radius+.3)
			_bolt(g, p - Y*16, -Y, radius-.1)
		# Front cage. The lens can move independently of these keyed journals.
		var side := sign_x * X
		g.push(Vector3((11.1 if compact else 12.75)*sign_x,-2.1,-46.3), Basis(Z, PI*.5))
		g.plate(PackedVector2Array([Vector2(-11,-10),Vector2(-7,-14),Vector2(4,-13),Vector2(11,-8),
			Vector2(11,8),Vector2(7,12),Vector2(-7,12),Vector2(-11,8)]),0,2.2 if compact else 3.2,.45,FIBER)
		g.pop()
		g.tube(NOSE+side*(kit.camera.x*.5-.06), NOSE+side*journal, 5.0, COPPER, F.BRUSHED, 20, 4.6)
		g.tube(NOSE+side*journal, NOSE+side*(journal+.5), 3.4, SOOT, F.RUBBER, 14)
		_bolt(g, NOSE+side*(journal+.5), side, 2.15, SILVER)
		# Anodized upper crash rails with three engraved angle ticks.
		var outer := 12.2 if compact else 14.35
		g.tube(Vector3(outer*sign_x,6.8,-57.5), Vector3((outer+1.15)*sign_x,6.8,-35), 1.52, ENAMEL, F.METAL, 8)
		for j in 3:
			g.box(Vector3((outer+.03)*sign_x,3.67,-50.7+float(j)*1.7),Vector3(.10,1.5,.46),WHITE)
		for sign_z: float in SIDES:
			var arm_dir := Vector3(sign_x, 0, sign_z).normalized()
			g.push(Vector3.ZERO, Basis(Y.cross(arm_dir), Y, arm_dir))
			_arm(g, span, guard, kit, sign_x*sign_z)
			g.pop()
		if diagonal > 230.0:
			_brace(g, sign_x)
	if guard != "none":
		g.box(Vector3(0,-17.6,-56.5),Vector3(27,4,14),SOOT,F.RUBBER,1.3)
		g.box(Vector3(0,-16.9,-63.0),Vector3(18,3,2.6),_accent,F.SATIN,.55)
	g.box(Vector3(0,-24.8,0),Vector3(25,1.5,28),DARK,F.RUBBER,.6)
	for i in 5:
		g.box(Vector3(0,-25.65,-9.0+float(i)*4.5),Vector3(22,.56,2.1),GRAPHITE,F.RUBBER)
	_stack_boards(g, hd, kit)
	_tail(g, hd, long_stem, kit.receiver == "rx24", kit.has("upright"))
	return g.bake("K5 • airframe")

func _brace(g: Forge, sx: float) -> void:
	# Removable fore/aft struts stiffen the longer frame below the motor wiring.
	g.push(Vector3(48.5*sx, 0, 0))
	g.plate(PackedVector2Array([
		Vector2(-5.25,-52), Vector2(4.5,-52), Vector2(6.8,-48), Vector2(3.24,-39),
		Vector2(3.24,39), Vector2(6.8,48), Vector2(4.5,52), Vector2(-5.25,52),
		Vector2(-6.2,47), Vector2(-3.24,39), Vector2(-3.24,-39), Vector2(-6.2,-47)
	]), -23.65, 3.35, .51, FIBER)
	for sz: float in SIDES:
		_bolt(g, Vector3(0,-25.32,48.5*sz), -Y, 2.85, SILVER)
		g.box(Vector3(0,-21.94,34.5*sz),Vector3(5,.17,2),_accent)
	g.box(Vector3(0,-21.96,0),Vector3(2.64,.13,51),GRAPHITE)
	g.pop()

func _arm(g: Forge, span: float, guard: String, kit: Dictionary, quadrant: float) -> void:
	# Splayed motor pad and replaceable 6 mm arm, pinched where it exits the main deck.
	var half_width := clampf(6.5 + .16*(span-112.5), 5.7, 7.3)
	if kit.get("rail") == "relay242":
		half_width = 6.5
	g.plate(PackedVector2Array([
		Vector2(-6,11),Vector2(6,11),Vector2(9,19),Vector2(9,31),Vector2(6.8,41),
		Vector2(half_width,span-22),Vector2(11.6,span-12),Vector2(13,span-5),Vector2(13,span+6),
		Vector2(6,span+13),Vector2(-6,span+13),Vector2(-13,span+6),Vector2(-13,span-5),
		Vector2(-11.6,span-12),Vector2(-half_width,span-22),Vector2(-6.8,41),Vector2(-9,31),Vector2(-9,19)
	]), -19, 6, .72, FIBER)
	for z: float in [17.0, 27.0]:
		_bolt(g, Vector3(0,-24.1,z), -Y, 2.55)
	# Three phases terminate at separate solder pads. Two narrow TPU keepers span the bundle.
	for j in 3:
		var x := float(j-1) * 2.15
		var pad := _phase_pad(kit.esc, 1-int(quadrant)*(j-1))
		var from := Vector3(quadrant*(pad.x-pad.z)/sqrt(2.), -9.38, (pad.x+pad.z)/sqrt(2.))
		g.wire_path(PackedVector3Array([
			from, from+Vector3(0,1.31,4.4), Vector3(x,-15.0,35), Vector3(x,-14.92,46),
			Vector3(x,-14.92,span-29), Vector3(x,-14.92,span-17), Vector3(x*.62,-13.7,span-9)
		]), .94, CABLE if j != 1 else SOOT, F.RUBBER, 6)
	for z: float in [45.0, span-30.0]:
		g.box(Vector3(0,-17.6,z), Vector3(half_width*2.+2.4,9.6,6.1),SOOT,F.RUBBER,.78)
		g.box(Vector3(0,-12.76,z),Vector3(11.5,.15,1.25),_accent,F.SATIN)
	# Fine orientation stripe on the arm edge. Its endpoints stop under the clips.
	for s: float in SIDES:
		g.box(Vector3(s*5.12,-15.95,span*.5+7.6),Vector3(.7,.13,span-77.0),SHELL)
		if kit.has("rail"):
			# Paired dashes on the short arms and three swept marks on Relay.
			var short_arm: bool = kit.rail == "dash212"
			for k in (2 if short_arm else 3):
				var mark := Vector3(s*4.57,-15.83,span-40.0-float(k)*3.6)
				g.push(mark, Basis(Y, s*(.38 if short_arm else -.38)))
				g.box(Vector3.ZERO, Vector3(1.94,.15,1.42), _accent if k == 0 else SILVER)
				g.pop()
	g.push(Vector3(0,0,span))
	if guard != "none":
		g.box(Vector3(0,-23.1,1.5),Vector3(28.4,3.2,25),SOOT,F.RUBBER,1.25)
		g.box(Vector3(0,-25.6,3),Vector3(20,2.85,16),GRAPHITE,F.RUBBER,1.2)
		g.box(Vector3(0,-23.1,13.6),Vector3(13,2.35,2.5),_accent,F.SATIN,.54)
	if guard == "armor":
		g.tube(-Y*24.1,-Y*16.3,16.4,GRAPHITE,F.RUBBER,24,16.12,13.6)
		g.tube(-Y*18.01,-Y*16.72,16.33,_accent,F.SATIN,24,16.28,15.94)
	for s: float in SIDES:
		for t: float in SIDES:
			_bolt(g, Vector3(8*s,-22.0 if guard == "none" else -24.7,8*t),-Y,2.25)
	var radius_scale: float = kit.can.x/27.68
	g.push(Vector3.ZERO, Basis.from_scale(Vector3(radius_scale,1.,radius_scale)))
	_stator(g)
	g.pop()
	g.pop()

func _stator(g: Forge) -> void:
	g.tube(-Y*16,-Y*14.3,12.1,GRAPHITE,F.BRUSHED,28,13.0)
	g.tube(-Y*14.3,-Y*13.64,12.9,COPPER,F.METAL,28,12.3)
	g.tube(-Y*13.64,-Y*12.75,11.8,SOOT,F.BRUSHED,20,10.2)
	g.tube(-Y*12.75,-Y*5.8,6.6,DARK,F.METAL,18)
	# Twelve laminated stator teeth with individual copper windings visible through the bell.
	for i in 12:
		g.push(Vector3.ZERO, Basis(Y, TAU*float(i)/12.0))
		g.box(Vector3(8.3,-9.4,0),Vector3(4.1,6.4,2.4),GRAPHITE,F.BRUSHED)
		g.box(Vector3(10.65,-9.5,0),Vector3(1.1,6.7,4.2),SHELL,F.BRUSHED)
		for k in 3:
			var x := 7.2 + float(k)*1.12
			var wire := COPPER if k == 1 else ENAMEL
			g.box(Vector3(x,-9.36,0),Vector3(.99,8.6,3.1),wire,F.METAL,.27)
		g.pop()

func _phase_pad(size: Vector3, index: int) -> Vector3:
	return Vector3(size.x*.5-.76, -9.92, size.z*.5-10.4 + 3.25*float(index))

func _spacers(g: Forge, pitch: float, bottom: float, top: float, board: float) -> void:
	var r := 1.34 if pitch > 12. else .93
	var damper := 2.88 if pitch > 12. else 2.16
	for sx: float in SIDES:
		for sz: float in SIDES:
			var p := Vector3(sx*pitch,0,sz*pitch)
			g.tube(p+Y*bottom,p+Y*top,r,SILVER,F.METAL,8)
			g.tube(p+Y*(board-2.4),p+Y*(board+2.54),damper,Color("bc562f"),F.RUBBER,10)
			if top > 0.:
				g.tube(p+Y*2.64,p+Y*4.4,damper,GRAPHITE,F.METAL,6,-1,0,true)
			else:
				g.tube(p+Y*bottom,p+Y*(bottom+1.2),damper*.87,SHELL,F.BRUSHED,8)

func _stack_boards(g: Forge, hd: bool, kit: Dictionary) -> void:
	# The 20 and 30.5 mm mounting patterns share an adapter only when the
	# ESC and controller use different spacings. Match the motor lead endpoints.
	var fc_size: Vector3 = kit.fc
	var esc_size: Vector3 = kit.esc
	var fc_pitch := 15.25 if fc_size.x > 30 else 10.0
	var esc_pitch := 15.25 if esc_size.x > 35 else 10.0
	_spacers(g, esc_pitch, -13.9, -5.3, -10.65)
	_spacers(g, fc_pitch, -5.33, 5.42, .2)
	if absf(esc_pitch-fc_pitch) > .1:
		g.box(Vector3(0,-5.21,0),Vector3(34.3,1.28,34.3),FIBER,F.CARBON,.61)
	for sx: float in SIDES:
		for sz: float in SIDES:
			for i in 3:
				var pad := _phase_pad(esc_size,i)*Vector3(sx,1,sz)
				g.box(pad,Vector3(4.5,.66,2.6),GOLD,F.METAL)
				g.tube(pad,pad+Y*.6,1.25,SILVER,F.METAL,8,.94)
	g.push(Vector3.ZERO,Basis.from_scale(Vector3(esc_size.x/40.,1.,esc_size.z/42.)))
	g.box(Vector3(0,-10.65,0),Vector3(40,1.34,42),Color("354d48"),F.BRUSHED,.43)
	for side: float in SIDES:
		for i in 6:
			var z := (float(i)-2.5)*4.3
			g.box(Vector3(10*side,-8.93,z),Vector3(7.3,2.1,3.5),DARK,F.SATIN)
			g.box(Vector3(14*side,-8.95,z),Vector3(1.55,.64,2.3),SILVER,F.METAL)
			if esc_size.x > 41.:
				g.box(Vector3(10*side,-7.73,z),Vector3(6.31,.34,2.93),COPPER,F.BRUSHED)
		g.tube(Vector3(side*5.,-10.,18.16),Vector3(side*5.,-8.85,18.16),2.57,GOLD,F.METAL,10,2.29)
	g.pop()
	g.push(Vector3.ZERO, Basis.from_scale(Vector3(fc_size.x/36.,1.,fc_size.z/36.)))
	g.box(Vector3(0,.2,0),Vector3(36,1.36,36),Color("283d43"),F.BRUSHED,.45)
	for side: float in SIDES:
		for i in 8:
			var z := (float(i)-3.5)*3.1
			g.tube(Vector3(16.2*side,.86,z),Vector3(16.2*side,1.06,z),1.03,GOLD,F.METAL,8,-1,.56)
		for i in 5:
			var x := (float(i)-2.0)*2.41
			g.box(Vector3(x,1.36,9.15*side),Vector3(1.7,.93,3.53),SILVER,F.METAL)
			g.box(Vector3(x,1.42,9.15*side),Vector3(1.8,.98,2.06),DARK)
	g.box(Vector3(0,1.66,0),Vector3(11,1.6,11),DARK)
	g.print_on("F4" if fc_pitch == 10. and not kit.has("f7_mini") else "F7",Vector3(0,2.51,0),Y,Z,6.4,3.12,SILVER)
	g.box(Vector3(17.0,2.07,0),Vector3(6.4,3.26,9.4),SILVER,F.METAL,.4)
	g.box(Vector3(20.23,2.07,0),Vector3(.12,2.5,8.1),DARK,F.RUBBER)
	g.box(Vector3(20.34,2.07,0),Vector3(.14,.54,6.6),SHELL)
	g.box(Vector3(13.3,2.1,7.9),Vector3(1.9,1.9,1.2),_accent,F.LED)
	g.pop()
	# Thin receiver board under the transmitter. The rear carrier supports the
	# assembly on its own feet, leaving clearance for the flight stack.
	var nano: bool = kit.receiver == "rx24"
	var rx_len := 15.0 if nano else 25.0
	g.box(Vector3(0,-12.2,39),Vector3(12 if nano else 19,1.27,rx_len),Color("305549"),F.BRUSHED,.4)
	var support_top: float = -4.5-kit.short_link.y*.5 if kit.has("short_link") else -10.52
	for sx: float in SIDES:
		g.tube(Vector3(6.8*sx,-13.94,35.6),Vector3(6.8*sx,support_top,35.6),1.95,SOOT,F.RUBBER,8)
	# Rear transmitter and heat spreader.
	if kit.has("short_link"):
		_short_link(g, hd, kit.short_link)
	else:
		g.box(Vector3(0,-9.5,35.6),Vector3(23.9,2.45,29),GRAPHITE,F.SATIN,.64)
		g.box(Vector3(0,-4.05,35.6),Vector3(22.6,8.4,26.7),SOOT,F.BRUSHED,.72)
		for i in (11 if hd else 6):
			var z := 24.7 + float(i) * (2.2 if hd else 4.35)
			g.box(Vector3(0,1.5,z),Vector3(22.7,4.4 if hd else 3.25,1.12),SHELL,F.BRUSHED)
	# Power supply electrolytic and its gasket.
	g.tube(Vector3(-9.3,-5.7,53.5),Vector3(9.3,-5.7,53.5),5.10,SOOT,F.RUBBER,16)
	for sx: float in SIDES:
		g.tube(Vector3(9.3*sx,-5.7,53.5),Vector3(9.55*sx,-5.7,53.5),4.64,SILVER,F.METAL,16)
	for i in 3:
		var x := -4.0 + float(i)*4.0
		g.cable(Vector3(x,-1,-41),Vector3(x,-3,-27),Vector3(x,-4,-20),Vector3(x,-1,-14),
				.73,[CABLE, RED, GOLD][i],F.RUBBER,7)

func _short_link(g: Forge, hd: bool, size: Vector3) -> void:
	# The smaller analog board has four brass pads and an exposed shield.
	# The digital link has a taller eight-fin heat sink on the same carrier.
	g.push(Vector3(0,-4.5,35.6))
	var top := size.y * .5
	var fins := 8 if hd else 4
	var fin_height := 3.0 if hd else 1.6
	g.box(Vector3(0,-top+.65,0), Vector3(size.x,1.3,size.z), Color("295640"), F.BRUSHED, .32)
	var shell := Vector3(size.x-3.8, size.y-1.3-fin_height, size.z-3.5)
	g.box(Y*(.65-fin_height*.5), shell, GRAPHITE if hd else SILVER, F.BRUSHED, .51)
	for i in fins:
		var z := (float(i) / float(fins-1) - .5) * (size.z-6.2)
		g.box(Vector3(0,top-fin_height*.5,z), Vector3(shell.x-.6,fin_height,1.2), SHELL, F.METAL, .22)
	for sx: float in SIDES:
		for sz: float in SIDES:
			var p := Vector3((size.x*.5-1)*sx, -top+1.3, (size.z*.5-2)*sz)
			g.tube(p,p+Y*.31,.79,GOLD,F.METAL,10)
	g.pop()

func _tail(g: Forge, hd: bool, long_stem: bool, nano: bool, upright: bool) -> void:
	# Low T dipole and separate elevated polarized video antenna.
	g.box(Vector3(0,-6.4,60.3),Vector3(23,13.5,6.4),GRAPHITE,F.RUBBER,1.4)
	g.tube(Vector3(0,-9.6,62),Vector3(0,-9.6,76.4),2.2,SOOT,F.RUBBER,10)
	var width := 22.5 if nano else 33.
	g.tube(Vector3(-width,-9.6,76.4),Vector3(width,-9.6,76.4),1.96,CABLE,F.RUBBER,12)
	for s: float in SIDES:
		g.tube(Vector3((width-3.2)*s,-9.6,76.4),Vector3((width+.4)*s,-9.6,76.4),2.12,_accent,F.SATIN,10)
	var amount := 2 if hd else 1
	for i in amount:
		var spread := (float(i)*2.0-1.0) if hd else 0.0
		var p := Vector3(spread*5,-2.6,61.5)
		var tip := Vector3(spread*16.5,43,115) if long_stem else Vector3(spread*14.5,21,91)
		if upright:
			# Run below the GPS tray before rising behind the rear edge.
			var foot := Vector3(spread*6.5,-2.6,76)
			g.tube(p, foot, 3.1, SOOT, F.RUBBER, 12)
			p = foot
			tip = Vector3(spread*13,42,86)
		var axis := (tip-p).normalized()
		g.tube(p, p+axis*11,3.5,SOOT,F.RUBBER,12,2.57)
		g.tube(p+axis*9,tip,1.93,GRAPHITE,F.RUBBER,12)
		for k in 3:
			var place := p+axis*(4.3+float(k)*2.35)
			g.tube(place,place+axis*1.02,3.52-float(k)*.19,SHELL,F.RUBBER,12)
		g.tube(tip-axis*7,tip-axis*4,3.9,DARK,F.RUBBER,14,6.6)
		g.tube(tip-axis*4,tip+axis*3,6.6,GRAPHITE,F.SATIN,20,7.1)
		g.tube(tip+axis*3,tip+axis*4.7,7.1,_accent,F.SATIN,20)
		g.tube(tip+axis*4.7,tip+axis*8.6,7.0,SOOT,F.RUBBER,20,5.8)
		g.tube(tip+axis*8.6,tip+axis*8.86,3.75,SHELL,F.BRUSHED,14)
		g.tube(tip+axis*8.83,tip+axis*8.97,2.84,GRAPHITE,F.RUBBER,12)
		g.tube(tip+axis*8.95,tip+axis*9.03,.91,_accent,F.SATIN,8)

func _optics(hd: bool, camera: Vector3) -> ArrayMesh:
	var g := Forge.new()
	# A compact square camera tilted about the side journals, with keyed lock-ring and AR glass.
	g.push(Vector3.ZERO, Basis.from_scale(Vector3(camera.x/19.6,camera.y/19.,camera.z/22.)))
	g.box(Vector3(0,0,1.1),Vector3(19.6,18,14.5),SOOT,F.SATIN,1.16)
	g.box(Vector3(0,0,-5.85),Vector3(19.7,18.4,2.4),GRAPHITE,F.BRUSHED,.58)
	for sx: float in SIDES:
		for sy: float in SIDES:
			_bolt(g,Vector3(7.7*sx,7.2*sy,-7.06),-Z,1.03,SILVER)
	g.tube(-Z*7,-Z*9.5,7.52,SHELL,F.BRUSHED,24,7.04)
	g.tube(-Z*9.5,-Z*11.52,7.10,ENAMEL if hd else DARK,F.METAL,24)
	g.tube(-Z*11.5,-Z*13.5,7.46,SOOT,F.RUBBER,28)
	for i in 24:
		g.push(Vector3.ZERO,Basis(Z,TAU*float(i)/24.0))
		g.box(Vector3(7.41,0,-12.55),Vector3(.55,.67,1.93),GRAPHITE,F.BRUSHED)
		g.pop()
	g.tube(-Z*13.5,-Z*14.8,7.25,GRAPHITE,F.BRUSHED,32,6.76)
	g.tube(-Z*14.77,-Z*15.02,6.7,_accent if hd else COPPER,F.METAL,32)
	g.tube(-Z*15,-Z*15.42,6.33,DARK,F.RUBBER,32)
	g.lens(-Z*15.45,-Z,5.54)
	g.pop()
	return g.bake("FPV optics")

func _spinner(radius: float, pitch: float, blades: int, hand: float, motor: String, can: Vector3, prop: String) -> ArrayMesh:
	var g := Forge.new()
	# Open outrunner bell. The silver rim, copper shoulder and propeller nut rotate with it.
	var trim: Color = {"m1750":SILVER, "m1950":_accent, "xing2":Color("dc8051"),
			"m1680":GOLD, "m2020":Color("58bfba"), "m2550":Color("ed6f32")}.get(motor, ENAMEL)
	var radial := can.x/27.68
	g.push(Vector3.ZERO, Basis.from_scale(Vector3(radial,1.,radial)))
	g.tube(-Y*12.58,-Y*11.27,13.34,SOOT,F.BRUSHED,32,13.82,11.92)
	g.tube(-Y*11.27,-Y*10.79,13.84,COPPER,F.METAL,32,-1,11.92)
	g.tube(-Y*7.17,-Y*5.49,13.84,trim,F.METAL,32,13.22,11.92)
	g.tube(-Y*5.49,-Y*4.78,13.21,GRAPHITE,F.BRUSHED,32,12.32,11.35)
	g.tube(-Y*5.72,-Y*3.1,5.65,GRAPHITE,F.BRUSHED,20,5.1)
	var spokes: int = {"m1750":9, "xing2":12, "m1680":11, "m2020":8, "m2550":12}.get(motor, 10)
	for i in spokes:
		g.push(Vector3.ZERO, Basis(Y, TAU*float(i)/float(spokes)))
		g.push(Vector3(12.80,-8.97,0), Basis(X, .30*hand))
		g.box(Vector3.ZERO,Vector3(1.85,4.42,3.42),GRAPHITE,F.BRUSHED,.35)
		g.pop()
		g.push(Vector3(8.28,-4.4,0),Basis(Y,hand*.27) * Basis(Z,-.145))
		g.box(Vector3.ZERO,Vector3(8.4,1.55,2.57),trim if i % 5 == 0 else SHELL,F.BRUSHED,.34)
		if i % 2 == 0:
			g.box(Vector3(.36,.795,0),Vector3(3.71,.13,1.03),DARK,F.RUBBER,.07)
		g.pop()
		g.pop()
	g.pop()
	# Knurled hub, washer, hex nut with dark nylon insert and threaded shaft.
	g.tube(-Y*3.19,-Y*2.58,5.47,COPPER,F.METAL,24)
	g.tube(-Y*2.65,Y*2.58,6.68,GRAPHITE,F.GLOSS,24,6.42)
	g.tube(Y*2.56,Y*3.04,5.25,_accent,F.GLOSS,24,5.05)
	g.tube(Y*3.04,Y*3.43,4.68,SILVER,F.METAL,16)
	g.tube(Y*3.43,Y*6.09,4.43,SHELL,F.METAL,6,-1,0,true)
	g.tube(Y*6.09,Y*6.67,4.43,SILVER,F.METAL,6,3.63,0,true)
	g.tube(Y*6.68,Y*6.83,3.42,DARK,F.RUBBER,14)
	g.tube(Y*6.84,Y*7.14,2.44,SILVER,F.METAL,14,2.24)
	g.tube(Y*7.15,Y*7.22,1.12,SOOT,F.BRUSHED,6,-1,0,true)
	# The catalog defines diameter and pitch. Chord and swept tip variants
	# are estimated visual profiles, independent of the performance model.
	var chord_factor: float = {"tri35":.94, "bi40":1.085, "hqv2":.97, "bms":1.065,
			"tri5038":.96, "quad5038":.90, "bi5240":1.11}.get(prop,1.0)
	for i in blades:
		g.push(Vector3.ZERO, Basis(Y, TAU*float(i)/float(blades)))
		_blade(g, radius, pitch, hand, chord_factor)
		g.pop()
	return g.bake("K5 • %d blade %s" % [blades, "CCW" if hand > 0 else "CW"])

func _blade(g: Forge, radius: float, pitch: float, hand: float, chord_factor: float) -> void:
	# Span fraction, chord, aft sweep and airfoil half-thickness. The twist follows a
	# nominal catalog pitch helix with a flattened root and progressive tip washout.
	# These are visual design sections, not measured propeller performance data.
	const PROFILE := [
		Vector4(.073,6.9,0.0,1.63),Vector4(.119,8.2,-.28,1.43),
		Vector4(.174,9.9,-.58,1.27),Vector4(.235,11.5,-.86,1.14),
		Vector4(.310,13.1,-1.03,1.05),Vector4(.396,14.35,-1.25,.93),
		Vector4(.492,15.1,-1.21,.86),Vector4(.575,15.3,-.92,.80),
		Vector4(.659,14.94,-.25,.72),Vector4(.746,14.1,.91,.66),
		Vector4(.818,13.1,2.23,.62),Vector4(.858,12.42,3.10,.59),
		Vector4(.875,12.1,3.48,.57),Vector4(.897,11.56,3.98,.55),
		Vector4(.913,11.12,4.42,.53),Vector4(.942,10.10,5.20,.49),
		Vector4(.965,8.45,5.74,.43),Vector4(.983,5.82,6.18,.37),
		Vector4(.993,3.27,6.38,.27),Vector4(.999,1.18,6.45,.16)
	]
	const SECTIONS := 16
	var rows: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var size_ratio := radius / 64.77
	for profile: Vector4 in PROFILE:
		var r := profile.x * radius
		var chord := profile.y * size_ratio * chord_factor
		var sweep := profile.z * size_ratio
		var x := sqrt(r*r - sweep*sweep)
		var beta := minf(.663, atan(pitch * 25.4 / (TAU * r))) - .043 * pow(profile.x, 4)
		var ring := PackedVector3Array()
		for i in SECTIONS:
			var theta := TAU * float(i) / float(SECTIONS)
			var u := cos(theta)
			var t := profile.w * sin(theta) * (.91 + .36*u)
			var camber := (.041 * chord) * (1.0 - u*u)
			var y := .5 * chord * u * sin(beta) + (t + camber) * cos(beta)
			var z := hand * (sweep - .5 * chord * u * cos(beta) + (t + camber) * sin(beta))
			ring.push_back(Vector3(x,y,z))
		rows.push_back(ring)
	for j in rows.size():
		var n := PackedVector3Array()
		var lower := maxi(j-1,0)
		var upper := mini(j+1,rows.size()-1)
		for i in SECTIONS:
			var across := rows[j][(i+1)%SECTIONS] - rows[j][i-1]
			var outward := rows[upper][i] - rows[lower][i]
			n.push_back(across.cross(outward).normalized() * hand)
		normals.push_back(n)
	for j in rows.size()-1:
		var ink := Color("364542").lerp(_accent, .045 + .065 * float(j) / float(rows.size()))
		if j == 11 or j >= 14:
			ink = _accent
		elif j == 12 or j == 13:
			ink = SOOT
		for i in SECTIONS:
			var k := (i+1) % SECTIONS
			var tone := ink
			if (i == 0 or i == SECTIONS-1) and j < 11:
				tone = ink.lerp(_accent,.14)
			g.smooth_quad(rows[j][i],rows[j][k],rows[j+1][k],rows[j+1][i],
					normals[j][i],normals[j][k],normals[j+1][k],normals[j+1][i],tone,F.GLOSS)
	var tip := (rows[-1][0] + rows[-1][SECTIONS/2]) * .5
	for i in SECTIONS:
		g.tri(tip, rows[-1][i], rows[-1][(i+1)%SECTIONS], X, _accent, F.GLOSS)

func _battery(cells: int, mah: int, action: bool, dimensions: Vector3, esc: Vector3,
		series: String, ion: bool, connector: String) -> ArrayMesh:
	var g := Forge.new()
	var w := dimensions.x * .5
	var h := dimensions.y
	var l := dimensions.z * .5
	var z := 10.0 if action else 0.0
	var floor_y := 15.45
	var upper := floor_y + h
	g.push(Vector3(0,floor_y,z))
	g.box(Vector3(0,-1.61,0),Vector3(w*2.03,3.40,l*1.96),GRAPHITE,F.RUBBER,.75)
	for side: float in SIDES:
		g.box(Vector3(w*side,-1.61,0), Vector3(.78,.75,l*1.86), SOOT,F.RUBBER)
	# Slightly proud molded end caps and pressed seams under the shrink sleeve.
	g.box(Vector3(0,h*.5,0),Vector3(w*2,h,l*2-2.),Color("262d32"),F.SATIN,1.85)
	for side: float in SIDES:
		g.box(Vector3(0,h*.5,(l-2.4)*side),Vector3(w*2,h,4.8),GRAPHITE,F.SATIN,1.28)
		g.box(Vector3(0,h*.5,(l-4.62)*side),Vector3(w*2+.16,h+.14,1.02),SOOT,F.RUBBER,.18)
		for i in cells-1:
			var y := float(i + 1)*h/cells
			g.box(Vector3(0,y,(l+.03)*side),Vector3(w*1.84,.21,.19),SOOT)
	# Central graphics printed inside the two wrap straps.
	g.box(Vector3(0,h+.06,0),Vector3(w*1.85,.19,30.1),SOOT,F.SATIN,.052)
	g.print_on("KILN",Vector3(0,h+.25,2.32),Y,Z,26.6,11.8,WHITE,.15)
	g.print_on("%dS    /    %d mAh" % [cells, mah],Vector3(0,h+.26,-7.64),Y,Z,25,3.1,_accent)
	for i in 3:
		g.push(Vector3(-10.4+float(i)*3.03,h+.26,11.1),Basis(Y,-.39))
		g.box(Vector3.ZERO,Vector3(1.8,.14,4.48),_accent)
		g.pop()
	g.box(Vector3(5.58,h+.26,11.1),Vector3(15,.13,1.02),_accent)
	# Side capacity panels. Dark print fields and overlaid vector lettering avoid blurry decals.
	var chemistry := "LITHIUM  ION" if ion else "LITHIUM  POLYMER"
	var rating := "%dS" % cells if ion else "%dS    %.1f V" % [cells, cells*3.7]
	# Preserve space between the three lines and the charge bars on short packs.
	var label_scale := minf(1.0, h / 40.0)
	for sx: float in SIDES:
		var n := X*sx
		g.box(Vector3((w+.03)*sx,h*.51,0),Vector3(.19,h*.84,30.1),SOOT)
		g.box(Vector3((w+.15)*sx,h*.78,0),Vector3(.14,3.04*label_scale,26.6),_accent)
		g.print_on(chemistry,Vector3((w+.29)*sx,h*.78,0),n,Y,22.3,2.07*label_scale,DARK)
		g.print_on(str(mah),Vector3((w+.21)*sx,h*.525,0),n,Y,26.4,11.95*label_scale,WHITE,.13)
		g.print_on(rating,Vector3((w+.20)*sx,h*.28,0),n,Y,24.3,3.72*label_scale,_accent)
		for i in 7:
			var tab := Vector3((w+.18)*sx,h*.178,-11.1 + float(i)*3.7)
			g.box(tab,Vector3(.16,1.23*label_scale,2.75),SHELL if i < 3 else COPPER)
	# The nose-facing end stamp is visible over the pilot camera at a front-quarter angle.
	g.box(Vector3(0,h*.5,-l-.18),Vector3(w*1.67,h*.81,.34),SOOT,F.SATIN)
	g.print_on("%dS" % cells, Vector3(1.65,h*.55,-l-.46),-Z,Y,16.4,12.1*label_scale,WHITE,.13)
	g.print_on("KILN    /    %d" % mah, Vector3(0,h*.246,-l-.46),-Z,Y,22.4,3.05*label_scale,_accent)
	for i in 2:
		g.push(Vector3(-10.44+float(i)*2.88,h*.55,-l-.43),Basis(Z,.21))
		g.box(Vector3.ZERO,Vector3(1.54,11.78*label_scale,.17),_accent)
		g.pop()
	for side: float in SIDES:
		_strap(g, side*(l*.63), w, h, side, series)
	g.pop()
	_pack_wires(g,z+l,upper,w,esc,cells,connector)
	return g.bake("%s • %d mAh • %s" % [series, mah, chemistry])

func _strap(g: Forge, z: float, w: float, h: float, side: float, series: String) -> void:
	g.push(Vector3(0,0,z))
	var web := Color("353a3d") if side > 0 else Color("252b30")
	g.box(Vector3(0,h+.93,0),Vector3(2*w+.7,1.85,11.6),web,F.TEXTILE,.48)
	g.box(Vector3(0,-6.12,0),Vector3(2*w+1.5,1.9,11.6),web,F.TEXTILE,.36)
	for sx: float in SIDES:
		g.box(Vector3((w+.86)*sx,(h-4.95)*.5,0),Vector3(1.76,h+7.7,11.6),web,F.TEXTILE,.58)
		# High-contrast bound edges. The weave follows the major plane of the strap.
		for border: float in SIDES:
			var line := _accent if (side < 0 or border > 0) else COPPER
			g.box(Vector3((w+1.76)*sx,(h-4.91)*.5,4.99*border),Vector3(.17,h+6.17,.56),line)
			g.box(Vector3(0,h+1.91,4.99*border),Vector3(w*2,.16,.56),line)
		# Woven short marks down the side, between the seams.
		for i in 3:
			g.push(Vector3((w+1.82)*sx,h*.24+float(i)*2.62,0),Basis(X,.37))
			g.box(Vector3.ZERO,Vector3(.18,1.4,6.73),_accent if side < 0 else SILVER)
			g.pop()
	# Molded rectangular loop and folded free end.
	var x := (w+2.01)*side
	for e: float in SIDES:
		g.box(Vector3(x,h*.74+5.45*e,0),Vector3(3.84,2.34,15.7),SOOT,F.SATIN,.54)
		g.box(Vector3(x,h*.74,6.69*e),Vector3(3.84,10.4,2.31),SOOT,F.SATIN,.54)
	g.box(Vector3(x+.72*side,h*.74,0),Vector3(1.92,8.8,10.7),GRAPHITE,F.TEXTILE,.34)
	g.box(Vector3(x+1.74*side,h*.74,0),Vector3(.2,2.42,8.24),_accent if side < 0 else COPPER)
	# Reinforced patch and readable woven stamp across the top.
	g.box(Vector3(0,h+2.04,0),Vector3(26.05,.46,8.67),_accent if side < 0 else SOOT,F.SATIN,.16)
	g.print_on("KILN   /   " + series,Vector3(0,h+2.36,0),Y,Z,21.4,4.34,DARK if side < 0 else WHITE,.13)
	g.pop()

func _pack_wires(g: Forge, back: float, top: float, half_width: float, esc: Vector3, cells: int, connector: String) -> void:
	# The two return leads follow the outside edge of the transmitter. They
	# only descend through the rotor plane once they have cleared the discs.
	const YELLOW := Color("e6a32f")
	var plug := Vector3(19.8,minf(31.,top-22.0),back+22.0)
	for i in 2:
		var side := float(i)*2.0 - 1.0
		var color := CABLE if i == 0 else RED
		var offset := X*side*3.53
		var inlet := Vector3(4.9+3.1*side,top-7.6,back)
		g.tube(inlet-Z*1.2,inlet+Z*4.8,2.83,SOOT,F.RUBBER,10,2.35)
		g.cable(inlet+Z*3.9,Vector3(inlet.x,top-6.6,back+16.8),plug+offset+Vector3(0,22.7,1.5),
				plug+offset+Y*11.8,2.04,color,F.RUBBER,13,9)
		var elbow := Vector3(17.91+side*2.68,5.8,35.1)
		var root := Vector3(17.92+side*2.69,-6.1,24.6)
		var tangent := Vector3(1.58,2.83,4.6)
		var pad := Vector3(side*esc.x*.125,-8.54,esc.z*(18.16/42.))
		g.wire_path(PackedVector3Array([
			plug+offset-Y*11.1, plug+offset-Y*21.25, elbow+Vector3(1,6.22,12.1), elbow,
			elbow-Vector3(1,3.11,6.05), root+tangent, root,
			root-tangent*1.34, Vector3(pad.x+4.85,-6.55,18.8), pad
		]),2.04,color,F.RUBBER,11,9)
		g.tube(plug+offset+Y*11.7,plug+offset+Y*13.85,2.95,SOOT,F.RUBBER,12,2.28)
		g.tube(plug+offset-Y*11.5,plug+offset-Y*13.12,2.77,SOOT,F.RUBBER,12,2.34)
	g.push(plug)
	g.box(Vector3(0,3.9,0),Vector3(15.6,10.8,8),YELLOW,F.SATIN,1.05)
	g.box(Vector3(0,-4.4,0),Vector3(15.9,7.8,8.25),YELLOW,F.SATIN,1.02)
	g.box(Vector3(0,-.62,0),Vector3(16.14,.49,8.36),SOOT,F.RUBBER)
	g.box(Vector3(0,8.65,0),Vector3(15.54,6.67,8.7),GRAPHITE,F.RUBBER,.75)
	g.box(Vector3(0,-9.37,0),Vector3(15.54,4.7,8.7),GRAPHITE,F.RUBBER,.72)
	if not connector.is_empty():
		for side: float in SIDES:
			g.print_on(connector,Vector3(0,2.38,4.13*side),Z*side,Y,10.3,3.3,SOOT)
	for j in 3:
		for sx: float in SIDES:
			g.box(Vector3(7.83*sx,6.27+float(j)*2.04,0),Vector3(.52,.79,6.06),SHELL)
	for side: float in SIDES:
		g.box(Vector3(side*5.24,-3.83,-4.21),Vector3(3.15,.57,.25),SOOT)
		g.box(Vector3(side*5.24,-3.83,4.21),Vector3(3.15,.57,.25),SOOT)
	g.box(Vector3(5.24,-3.83,-4.21),Vector3(.57,3.15,.25),SOOT)
	g.box(Vector3(5.24,-3.83,4.21),Vector3(.57,3.15,.25),SOOT)
	g.pop()
	# One more balance tap than cells. Center the contacts in the keyed shell.
	var trim := (6 - cells)*1.43
	for i in cells+1:
		var a := Vector3(-13.8+float(i)*1.15,top-8.4,back+.54)
		var end := Vector3(-half_width-1.55,top-13.7+trim*.5+float(i)*1.43,back-4.1)
		g.cable(a,a+Vector3(-4.2,2.2,14.4),end+Vector3(-4.3,.1,12.8),end,
			.52,RED if i == cells else CABLE,F.RUBBER,10,5)
	g.box(Vector3(-half_width-1.55,top-9.41,back-7.6),Vector3(4.1,12.6-trim,7.23),WHITE,F.SATIN,.62)
	g.box(Vector3(-half_width-3.72,top-9.41,back-7.6),Vector3(1.03,6.65,4.5),SILVER)

func _gps_tray(g: Forge) -> void:
	# The tongue lands on the last few millimetres of carbon behind the
	# longest aft-shifted battery. Both antennas pass below the receiver.
	g.box(Vector3(0,13.5,62.38),Vector3(21.8,3.56,21.1),SOOT,F.RUBBER,1.06)
	g.box(Vector3(0,15.94,62.5),Vector3(19.7,1.55,19.6),Color("254a43"),F.BRUSHED,.39)
	g.box(Vector3(0,18.57,62.5),Vector3(15.9,3.82,15.9),Color("e3d8b6"),F.SATIN,.56)
	g.box(Vector3(0,20.73,62.5),Vector3(13.64,.57,13.64),Color("b39d77"),F.BRUSHED,.16)
	g.tube(Vector3(1.23,20.99,61.49),Vector3(1.23,21.47,61.49),1.03,GOLD,F.METAL,8)
	for sx: float in SIDES:
		g.box(Vector3(10.15*sx,16.1,62.5),Vector3(1.74,2.72,12.3),GRAPHITE,F.RUBBER,.53)
		for sz: float in SIDES:
			_bolt(g, Vector3(8.79*sx,16.71,62.5+sz*8.72),Y,.85,GOLD)
	g.box(Vector3(-4.73,14.41,73.03),Vector3(4.62,1.22,.29),_accent)
	g.wire_path(PackedVector3Array([
		Vector3(-8.4,15,58.7), Vector3(-17.2,16.02,59), Vector3(-18.45,12.04,52),
		Vector3(-17.3,9.6,47), Vector3(-16.15,7.16,42), Vector3(-12.1,4.4,31), Vector3(-8.2,.94,13.2)
	]),1.03,CABLE)

func _cradle(g: Forge, full: bool) -> void:
	# A split saddle leaves a clear sight line for the FPV lens at full
	# upward tilt. The rear keys spread the load into the top plate.
	for sx: float in SIDES:
		var nose := -71.3 if full else -61.1
		var heel := -54.2 if full else -48.3
		var support := 15.3 if full else 17.55
		g.push(Vector3(sx*12.04,0,0), Basis(Z,PI*.5))
		g.plate(PackedVector2Array([
			Vector2(12.14,-36.9),Vector2(12.14,-58.43),Vector2(14.8,nose+.4),
			Vector2(20.95,nose),Vector2(support,heel),Vector2(support+.03,-40.32),
			Vector2(14.8,-36.9)
		]),0.,6.97,.66,GRAPHITE,F.RUBBER,GRAPHITE,F.RUBBER)
		g.pop()
		var d := sx*X
		var p := Vector3(sx*15.46,15.65,nose+4.05)
		g.tube(p,p+d*.61,2.39,SOOT,F.RUBBER,14)
		_bolt(g,p+d*.59,d,1.77,SILVER)
		g.box(Vector3(sx*15.54,13.9,-45.23),Vector3(.27,1.02,8.3),_accent)
	g.box(Vector3(0,13.62,-41.2),Vector3(22.4,3.12,7.94),SOOT,F.RUBBER,.64)

func _camera_controls(g: Forge, full: bool, w: float, h: float) -> void:
	# Top shutter with a recessed indicator and two rows of mic perforations.
	var p := Vector3(-w*.52,h-.14,1.83)
	g.tube(p,p+Y*.58,5.48,DARK,F.RUBBER,24)
	g.tube(p+Y*.54,p+Y*1.3,4.85,SHELL,F.BRUSHED,24,4.34)
	g.tube(p+Y*1.26,p+Y*1.44,3.51,RED,F.SATIN,24,-1.,2.33)
	for i in 5:
		for j in 2:
			var hole := Vector3(w*.46+float(i)*1.8,h-.01,1.86*float(j))
			g.tube(hole,hole+Y*.09,.51,DARK,F.RUBBER,8)
	for sx: float in SIDES:
		var side := X*sx
		# Flip the side-panel frame to keep its rounded face pointing out.
		g.push(Vector3(w*sx,0,1.86), Basis(Y, sx*PI*.5))
		if full:
			g.rounded(Vector3(0,-2.,.13),Vector3(19.47,33.8,.53),2.16,DARK,F.RUBBER,.16)
			g.rounded(Vector3(0,-2.,.47),Vector3(18.23,32.61,.53),1.91,GRAPHITE,F.SATIN,.19)
			g.rounded(Vector3(0,7.,.88),Vector3(9.43,6.33,.94),1.74,SOOT,F.RUBBER,.31)
			g.box(Vector3(0,7.,1.43),Vector3(4.9,.85,.19),_accent)
			for k in 5:
				g.box(Vector3(0,-2.1-1.84*k,.79),Vector3(10.64,.76,.19),DARK)
			for edge: float in SIDES:
				_bolt(g,Vector3(6.14*edge,-15.14,.74),Z,.94,SILVER)
		else:
			g.rounded(Vector3(0,0,.38),Vector3(13.64,28.3,1.33),2.1,GRAPHITE,F.RUBBER,.3)
			for k in 7:
				g.box(Vector3(0,-9.9+2.93*k,1.31),Vector3(9.9,1.17,1.13),SHELL,F.BRUSHED)
			g.box(Vector3(0,11.2,1.22),Vector3(8.61,1.17,.47),_accent)
		g.pop()
		var y := -h+4.2
		g.box(Vector3(sx*(w-3.3),y,-7.6),Vector3(5.93,6.8,5.28),SOOT,F.RUBBER,1.12)
		_bolt(g,Vector3(sx*(w-.45),y,-7.6),side,1.21,SILVER)

func _action_camera(g: Forge, full: bool) -> void:
	var w := 34.0 if full else 25.0
	var h := 23.5 if full else 16.0
	var d := 28.5 if full else 20.8
	var back := d-12.0
	var pivot := Vector3(0,42.76,-62.55) if full else Vector3(0,36.4,-55.15)
	_cradle(g, full)
	g.push(pivot, Basis(X,deg_to_rad(18.5)))
	g.rounded(Vector3(0,0,d*.5-12),Vector3(w*2,h*2,d),4.76 if full else 3.42,SOOT,F.RUBBER,1.09)
	g.rounded(Vector3(0,0,-12.12),Vector3(w*2.-2.94,h*2.-2.94,.84),3.58,GRAPHITE,F.SATIN,.32)
	if full:
		g.rounded(Vector3(0,0,back+.07),Vector3(61.3,40.73,1.04),3.14,DARK,F.GLOSS,.31)
		g.rounded(Vector3(0,0,back+.61),Vector3(57.4,36.37,.25),1.73,Color("15232a"),F.GLOSS,.09)
	else:
		# Rear PCB and heatsink on the decased variant.
		g.rounded(Vector3(0,0,back+.46),Vector3(44.2,27.9,1.5),2.1,Color("244942"),F.BRUSHED,.4)
		for j in 10:
			g.box(Vector3(-13.5+float(j)*3.0,0,back+2.0),Vector3(1.58,20.4,2.15),SHELL,F.BRUSHED)
		for sx: float in SIDES:
			for sy: float in SIDES:
				_bolt(g,Vector3(19*sx,11.5*sy,back+1.23),Z,1.41,SILVER)
	# The optical ring and the glass stand proud of a load-bearing frame.
	var lens_center := Vector3(-14.22,3.77,-12.53) if full else Vector3(-10.12,1.06,-12.53)
	g.push(lens_center)
	g.rounded(Vector3(0,0,-1.21),Vector3(27.35,27.35,3.03),3.36,DARK,F.BRUSHED,.39)
	g.tube(-Z*2.72,-Z*3.74,12.18,GRAPHITE,F.BRUSHED,40,11.76)
	g.tube(-Z*3.74,-Z*4.21,11.78,GOLD if full else COPPER,F.METAL,40,11.35)
	g.tube(-Z*4.2,-Z*5.24,11.36,DARK,F.RUBBER,40,10.34)
	g.lens(-Z*5.28,-Z,9.56)
	for sx: float in SIDES:
		for sy: float in SIDES:
			_bolt(g,Vector3(10.84*sx,10.84*sy,-2.71),-Z,.93,SHELL)
	g.pop()
	var display := Vector3(15.7,5.5,-12.62) if full else Vector3(13.,4.9,-12.62)
	g.push(display)
	g.rounded(Vector3.ZERO,Vector3(18.37,14.72,.79),1.32,DARK,F.RUBBER,.28)
	g.rounded(-Z*.46,Vector3(16.54,12.92,.37),.81,Color("162b37"),F.GLOSS,.13)
	g.print_on("4K",Vector3(0,.76,-.78),-Z,Y,9.8,5.1,WHITE)
	g.box(Vector3(1.41,-3.64,-.74),Vector3(9.4,.51,.17),_accent)
	g.tube(Vector3(-5.14,-3.64,-.65),Vector3(-5.14,-3.64,-.86),.67,RED,F.SATIN,12)
	g.print_on("KILN",Vector3(0,-12.4,.0),-Z,Y,14.62,5.51,WHITE,.14)
	g.pop()
	if full:
		g.box(Vector3(28.56,0,-12.62),Vector3(1.29,35,.21),_accent)
		for k in 3:
			g.box(Vector3(-24.+4.*k,-15.22,-12.62),Vector3(2.64,1.3,.19),_accent)
		g.tube(Vector3(5.43,-6.68,-12.6),Vector3(5.43,-6.68,-12.89),.73,_accent,F.LED,10)
	_camera_controls(g,full,w,h)
	g.pop()

func _kit(gps: bool, action: bool, full_cam: bool) -> ArrayMesh:
	var g := Forge.new()
	if gps:
		_gps_tray(g)
	if action:
		_action_camera(g,full_cam)
	return g.bake("K5 • camera and GPS kit")
