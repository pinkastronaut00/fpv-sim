extends SceneTree
## Standalone Godot regression. See docs/Pad-Review.md for isolation and invocation.
const World = preload("res://site/World.gd")
const Parts = preload("res://catalog/Catalog.gd")
const HEAVY = {"antenna":"long", "gps":"gnss", "accessory":"armor", "action_cam":"full", "ballast":"b100"}
const SETS = [
	{},
	{"frame":"light215", "battery":"rl3", "esc":"compact"},
	{"frame":"light215", "motor":"m2020", "prop":"hqv2", "battery":"p4s1500", "esc":"mini45"},
	{"frame":"brace235", "motor":"m2020", "prop":"bi5240", "battery":"p4s1500", "esc":"compact"},
]

func selection(i):
	var parts = SETS[i].duplicate()
	if i > 0: parts.merge(HEAVY)
	return parts

func spec(i):
	return Parts.spec(selection(i))

# Use the actual reset, launch, input, flight and replay paths. Keep the
# scene off the tree so no window, radio scan or renderer is started.
class Visual:
	var shutdown = preload("res://CloseGuard.gd").new()
	var texture
	func refresh(_spec, _accent): pass
	func reset(_game): pass
	func queue_redraw(): pass

class Pilot extends "res://Main.gd":
	func _start_sound(): pass
	func _stop_sound(): pass
	func pilot_view(): pass
	func preview_view(): pass
	func navigate(next): page = next
	func render_flight(_dt, _start, _end): pass

	func prepare():
		headless = true
		auto_mode = true
		page = "map"
		studio = Visual.new()
		deck = Visual.new()
		feed = Visual.new()
		glyphs = Visual.new()
		pilot = saves.global_settings
		map.attach(self)
		demo.attach(self)

	func key(code, down):
		var event = InputEventKey.new()
		event.set_meta("kiln_fixture", true)
		event.keycode = code
		event.pressed = down
		_input(event)

func isolated() -> bool:
	var expected := OS.get_environment("KILN_PAD_ROOT").simplify_path()
	if DisplayServer.get_name() != "headless" or not ClassDB.class_exists("KilnCore"):
		return false
	if not expected.is_absolute_path() or expected != OS.get_user_data_dir().simplify_path() \
			or expected != OS.get_environment("APPDATA").simplify_path().path_join("KilnPadQA"):
		return false
	var root := DirAccess.open("user://")
	return root != null and root.get_files().is_empty() and root.get_directories().is_empty()

var errors = 0
var checks = 0
var pad_cases = 0
var demos = 0

func verify(ok, label):
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label)
	return ok

func stopped(s):
	return not s.armed and s.v == Vector3.ZERO and s.rates == Vector3.ZERO and s.motor == Vector4.ZERO

func stable(a, b):
	return stopped(a) and stopped(b) and a.p == b.p and a.q == b.q and b.mah > a.mah \
			and b.soc < a.soc and b.tick > a.tick and b.drops == 0 and b.contacts == 0

func wait_disarmed(core, blocks):
	for j in blocks: core.tick(.1, Vector4.ZERO, false, false)
	return core.telemetry()

func takeoff(g, i, long_wait):
	g.page = "map"
	var build = spec(i)
	var chosen = selection(i)
	for kind in chosen: verify(build.selection[kind] == chosen[kind], "catalogue " + kind)
	g.saves.active().parts = build.selection
	g.rebuild()
	g.launch()
	var name = "%s g %s" % [g.spec.grams, g.aircraft.controller]
	verify(g.spec.selection == build.selection and g.spec.compatible, "build " + name)
	if not verify(g.page == "flight" and g.fc.active == (g.aircraft.controller == "firmware") \
			and not g.radio_active and not g.fc.port and not g.fc.clients, "launch " + name): return
	for j in 200: g.flight(.01)
	var a = g.state
	var frames = 6000 if long_wait else 300
	var fixed = stopped(a) and a.tick == 2000
	for j in range(200, frames):
		g.flight(.01)
		fixed = fixed and stopped(g.state) and a.p == g.state.p and a.q == g.state.q
	var b = g.state
	verify(fixed and stable(a, b) and b.tick == frames * 10 and g.sampled.ready and not g.sampled.armed, "wait " + name)
	g.key(KEY_F, true)
	g.key(KEY_F, false)
	for j in 100: g.flight(.001)
	verify(g.sampled.armed and g.state.armed and g.state.motor != Vector4.ZERO, "arm " + name)
	g.key(KEY_SPACE, true)
	for j in 40: g.flight(.01)
	g.key(KEY_SPACE, false)
	var rise = g.state.p.y - b.p.y
	verify(rise > .1 and g.state.armed and g.state.drops == 0 and g.state.contacts == 0, "lift " + name)
	print("WAIT ", name, " ms ", b.tick, " mAh ", b.mah, " rise ", rise)
	g.key(KEY_F, true)
	g.key(KEY_F, false)
	for j in 10: g.flight(.01)
	verify(not g.sampled.armed and not g.state.armed, "disarm " + name)
	# Landing after an explicit arm must not opt back into a pad wait.
	for j in 200: g.flight(.01)
	verify(g.state.ground < .14 and g.state.contacts > 0 and not g.state.armed and not stopped(g.state), "land " + name)
	g.reset_craft()
	verify(g.state.tick == 0 and not g.state.armed, "reset " + name)

func inspect_site(g):
	var key = World.KEYS[g.location]
	g.page = "map"
	g.saves.active().controller = "acro"
	for i in SETS.size():
		g.saves.active().parts = spec(i).selection
		g.rebuild()
		verify(g.spec.compatible and not g.fc.active, "airframe " + key + " " + str(i))
		for pad in g.site.meta.pads.size():
			g.pad_index = pad
			g.reset_craft()
			var start = g.state.p
			var row = g.site.meta.pads[pad]
			var ref = World.point(row, 2) + Vector3.UP * maxf(0., g.spec.cg.y)
			var yaw = Quaternion(Vector3.UP, -deg_to_rad(row[5]))
			verify(start == ref and absf(g.state.q.dot(yaw)) > .999999, "spawn " + row[0])
			var a = wait_disarmed(g.core, 15)
			var b = wait_disarmed(g.core, 5)
			var drift = Vector2(b.p.x - start.x, b.p.z - start.z).length()
			verify(stable(a, b) and drift < .0035 and b.tick == 2000, "%s/%s build %d" % [key, pad, i])
			pad_cases += 1

	# A delayed replay start must never inherit the free-flight lock.
	g.pad_index = 0
	g.map.refresh_routes()
	for i in g.map.routes.size():
		g.demo.begin(i)
		if not verify(g.page == "demo" and g.fc.active and not g.fc.port and not g.fc.clients, "demo " + key): return
		var id = g.demo.run.PAD
		var s = wait_disarmed(g.core, 15)
		verify(s.tick == 1500 and not s.armed and not stopped(s), "replay disarmed physics " + id)
		g.demo.restart()
		g.demo.advance_to(g.demo.run.DURATION_MS)
		s = g.state
		verify(g.demo.frozen and g.demo.problem.is_empty() and s.armed and s.firmware and s.modes == 0 \
				and s.tick == g.demo.run.DURATION_MS and not s.contacts and not s.drops, "replay " + id)
		g.demo.leave()
		verify(g.page == "map" and not g.fc.active and g.spec.selection == spec(SETS.size() - 1).selection, "restore " + id)
		demos += 1

func surface(core, extent, slope = 0., height = 0.):
	var x = extent
	var corners = PackedVector3Array([Vector3(-x, height-x*slope, -x), Vector3(-x, height-x*slope, x),
			Vector3(x, height+x*slope, x), Vector3(x, height+x*slope, -x)])
	verify(core.surface(corners, PackedInt32Array([0, 1, 2, 0, 2, 3]), 6), "test surface")

func exclusions(core):
	var stock = spec(0)
	var origin = Vector3.UP * (.072 + maxf(0., stock.cg.y))
	for mode in ["flat", "wind", "gust", "slope", "drop", "narrow"]:
		var config = stock.duplicate()
		if mode == "wind": config.wind = Vector3(2., 0., .4)
		if mode == "gust": config.gust = .42
		core.clear_site()
		surface(core, .03 if mode == "narrow" else 5., .001 if mode == "slope" else 0.)
		verify(core.bake() == 2, "test floor " + mode)
		var p = origin + (Vector3.UP if mode == "drop" else Vector3.ZERO)
		var traces = []
		for pad in [false, true]:
			core.configure(config)
			if pad: core.reset_pad(p, 0.)
			else: core.reset(p, 0.)
			var trace = []
			for j in 20:
				var s = wait_disarmed(core, 1)
				trace.append([s.p, s.q, s.v, s.rates, s.tick, s.soc, s.peak, s.contacts])
			verify(stopped(core.telemetry()) == (mode == "flat" and pad), "eligibility " + mode + " " + str(pad))
			traces.append(trace)
		verify((traces[0] == traces[1]) == (mode != "flat"), "ordinary physics " + mode)
		if mode != "flat": continue
		verify(traces[0].slice(0, 4) == traces[1].slice(0, 4), "settle before hold")
		# Reject obstacles inside either end of the vertical body sweep.
		var world = World.new()
		for y in [-1., .0064, 1.6026]:
			core.begin_site()
			surface(core, 5.)
			if y > 0: surface(core, .015, 0., y)
			verify(core.bake() == (2 if y < 0 else 4), "candidate floor")
			verify(world._pad_clear(core, ["probe", "Probe", 0., .072, 0., 0.]) == (y < 0), "clearance " + str(y))
			verify(not core.finish_site(false), "discard candidate")
		world.free()
		var held = core.telemetry()
		verify(stable(held, wait_disarmed(core, 1)), "rejected site retains support")
		core.begin_site()
		surface(core, 5.)
		verify(core.bake() == 2 and core.finish_site(true), "install replacement")
		verify(not stopped(wait_disarmed(core, 10)), "replacement cancels hold")
		core.reset_pad(origin, 0.)
		held = wait_disarmed(core, 15)
		verify(stopped(held), "hold on replacement")
		core.clear_site()
		core.tick(.001, Vector4.ZERO, false, false)
		var fall = core.telemetry()
		verify(fall.v.y < -.009 and fall.p.y < held.p.y, "support removed")

func _initialize():
	if not isolated():
		printerr("FAIL expected an empty headless KilnPadQA profile and the KilnCore extension")
		quit(2)
		return
	var g = Pilot.new()
	g.prepare()
	var long_wait = "minute" in OS.get_cmdline_user_args()
	for place in World.KEYS.size():
		g.location = place
		g.site = World.new()
		if not verify(g.site.build(g.core, false, place), "map " + World.KEYS[place]):
			g.site.free()
			break
		if place == 0:
			for mode in ["firmware", "acro"]:
				g.saves.active().controller = mode
				for i in SETS.size(): takeoff(g, i, long_wait)
				for w in range(1, g.WINDS.size()):
					g.pilot.wind = w
					g.rebuild()
					verify(not stopped(wait_disarmed(g.core, 15)), "wind preset " + str(w) + " " + mode)
				g.pilot.wind = 0
		inspect_site(g)
		g.site.free()
	g.core.controller("close", "", 0)
	verify(pad_cases == 51 * SETS.size() and demos == 17, "coverage")
	exclusions(g.core)
	g.free()
	print("PAD_CHECK ", "PASS" if errors == 0 else "FAIL", " checks ", checks, " errors ", errors, " starts ", pad_cases, " lines ", demos)
	quit(0 if errors == 0 else 1)
