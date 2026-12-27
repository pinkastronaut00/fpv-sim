extends SceneTree
## CPU-only. Load generated site collision triangles in an isolated fixture.
## No rendering, native radio sampling or live controller profile is needed.

const Catalog := preload("res://catalog/Catalog.gd")
const Spots := preload("res://practice/Spots.gd")
const ROOT := "user://practice-spots-v1"
const SLOT := ROOT + "/spot-01"
const FINAL := SLOT + "/launch.ksp"
const STAGE := SLOT + "/pending.ksp"
var core
var checks := 0
var failed := 0
var pads := 0


class BadProbe extends RefCounted:
	var value
	func sweep(a: Vector3, b: Vector3, r: float):
		return value if r > 0 else a.y / (a.y - b.y)


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 15:
			printerr("SPOTS FAIL ", detail)


func load_geometry(key: String) -> Dictionary:
	var f := FileAccess.open("res://" + key + ".site", FileAccess.READ)
	if not f or f.get_buffer(4).get_string_from_ascii() != "KFP3":
		return {}
	var header := f.get_32()
	if header < 2 or header > 8 * 1024 * 1024:
		return {}
	var meta = JSON.parse_string(f.get_buffer(header).get_string_from_utf8())
	if not meta is Dictionary or not meta.get("pads") is Array or meta.pads.is_empty():
		return {}
	var batches := f.get_32()
	if batches < 1 or batches > 65536:
		return {}
	core.begin_site()
	var expected := 0
	for i in batches:
		var length := f.get_32()
		if length < 1 or length > 128:
			return {}
		f.seek(f.get_position() + length)
		var n := f.get_32()
		var count := f.get_32()
		var solid := f.get_32()
		if n < 3 or count < 3 or count % 3 or solid % 3 or solid > count \
				or f.get_position() + n * 48 + count * 4 > f.get_length():
			return {}
		expected += solid
		var vertices := f.get_buffer(n * 12).to_vector3_array()
		f.seek(f.get_position() + n * 36)
		var indices := f.get_buffer(count * 4).to_int32_array()
		if f.get_error() != OK or not core.surface(vertices, indices, solid):
			return {}
	if f.get_length() != f.get_position() or expected <= 0:
		return {}
	var baked: int = core.bake()
	check(baked * 3 == expected, "complete solid import " + key)
	if key == "Estuary":
		print("SPOTS Estuary batches=", batches, " collision=", baked)
	f.close()
	return meta


func pose(p: Vector3, yaw: float) -> Dictionary:
	return {"p": p, "q": Quaternion(Vector3.UP, -yaw)}


func sites() -> void:
	var bank := Spots.new()
	# A compatible 4S Dash build with the full action camera and a forward CG.
	var dash := Catalog.spec({"frame": "dash212", "fc": "f4", "esc": "compact", "motor": "m2020",
			"prop": "bi40", "battery": "p4s1500", "receiver": "rx24", "camera": "sd_cam",
			"vtx": "sd_pico", "goggles": "sd_visor", "action_cam": "full", "accessory": "none"})
	check(dash.compatible and dash.wheelbase_m == .212 and dash.cg.z < -.009, "supported forward CG")
	for site in Spots.KEYS.size():
		var name: String = Spots.KEYS[site]
		var meta := load_geometry(name)
		check(not meta.is_empty(), "load " + name)
		if meta.is_empty():
			continue
		for row in meta.pads:
			var p := Vector3(row[2], row[3], row[4])
			var state := pose(p, deg_to_rad(row[5]))
			var spot := bank.project(core, name, state, true)
			check(not spot.is_empty(), "pending %s %s" % [row[0], bank.error])
		check(core.finish_site(true), "install " + name)
		if name == "Estuary":
			harbour(bank, meta.pads)
			longshore(bank, dash)
			for p in [Vector3(499, 20, 0), Vector3(-499, 20, 0), Vector3(0, 20, 499),
					Vector3(0, 20, -499), Vector3(410, 20, 310), Vector3(-410, 20, -310)]:
				var remote := bank.project(core, name, pose(p, 0.))
				if p.x == 0 or p.z == 0:
					check(remote.is_empty() and bank.error == Spots.WATER_ERROR, "Estuary water " + str(p))
					check(bank.save(core, site, pose(p, 0.)) == -1, "cannot save a channel launch")
				else:
					check(not remote.is_empty() and is_equal_approx(remote.p.y, .072), "dry quay " + str(p))
		for row in meta.pads:
			var p := Vector3(row[2], row[3], row[4])
			var yaw := deg_to_rad(row[5])
			var state := pose(p, yaw)
			var spot := bank.project(core, site, state)
			check(not spot.is_empty(), "installed %s %s" % [row[0], bank.error])
			check(bank.project(core, site, state, true).is_empty(), "no pending tree after install")
			if spot.is_empty():
				continue
			pads += 1
			check(spot.key == name and spot.location == site and spot.p.distance_to(p) < .06, "pad " + row[0])
			check(absf(angle_difference(spot.yaw, yaw)) < .00001, "heading " + row[0])
			for variant in [dash, {"wheelbase_m": .215, "prop_inches": 5., "cg": Vector3.ZERO},
					{"wheelbase_m": .242, "prop_inches": 5.2, "cg": Vector3(.003, .009, -.011)}]:
				core.configure(variant)
				var com := Spots.launch_position(spot, variant.cg)
				core.reset(com, spot.yaw)
				var before = core.telemetry()
				check(before.tick == 0 and not before.armed and before.p.is_equal_approx(com), "reset " + row[0])
				check((before.q * Vector3.FORWARD).distance_to(state.q * Vector3.FORWARD) < .00001, "yaw " + row[0])
				for i in 20:
					core.tick(.05, Vector4.ZERO, false, false)
				var rest = core.telemetry()
				check(rest.tick == 1000 and not rest.armed and rest.contacts == 0 and rest.p.distance_to(com) < .09,
						"stable " + row[0])
				var marked := bank.project(core, name, rest)
				check(not marked.is_empty(), "mark disarmed %s %s" % [row[0], bank.error])
				var slot := bank.save(core, name, rest)
				var reopened := Spots.new(false).open(slot, core, site)
				check(slot == 1 and not reopened.is_empty(), "save and reopen " + row[0])
				if not reopened.is_empty():
					check(reopened.p.distance_to(marked.p) < .0001, "saved floor " + row[0])
					check(absf(angle_difference(reopened.yaw, marked.yaw)) < .00001, "saved yaw " + row[0])
				check(bank.erase(slot, true), "delete confirmed " + row[0])
	check(pads == 43, "all 43 stock launches")


func harbour(bank, launches: Array) -> void:
	var ids := ["foundry", "loft", "beacon", "sluice", "drydock", "seagate", "eventpier", "headland",
			"airfield", "railyard", "gardens", "highland"]
	check(launches.size() == ids.size(), "Longshore harbour pad count")
	for i in mini(launches.size(), ids.size()):
		check(launches[i][0] == "Estuary/" + ids[i], "Longshore pad " + ids[i])
	for p in [Vector3(0, 4, 985), Vector3(0, 4, -985), Vector3(985, 4, 0), Vector3(-985, 4, 0),
			Vector3(575, 4, 784), Vector3(-575, 4, -784), Vector3(0, 4, 1985), Vector3(0, 4, -1985),
			Vector3(1985, 4, 0), Vector3(-1985, 4, 0)]:
		check(bank.project(core, 5, pose(p, .5)).is_empty() and bank.error == Spots.WATER_ERROR,
				"outer open water " + str(p))
		check(bank.save(core, 5, pose(p, .5)) == -1, "outer water cannot save")
	# Independent KSP1 bytes for a pre-expansion Foundry launch. No pilot files.
	var legacy := ("4b5350310100050000000000000069c000000080976eb23f00000000000064400000000000000000"
			+ "1a97dd5dcbbb7885297c22d1bbf8d1d23e403d753395e89e865e9ddfd9b88677").hex_decode()
	check(DirAccess.make_dir_recursive_absolute(SLOT) == OK and fixture(FINAL, legacy), "legacy fixture")
	var previous := Spots.new(false).open(1, core, 5)
	check(not previous.is_empty() and previous.p.is_equal_approx(Vector3(-200, .072, 160)), "old Foundry spot")
	var offset := Vector3(.003, .009, -.011)
	core.configure({"wheelbase_m": .242, "prop_inches": 5.2, "cg": offset})
	for p in [Vector3(200, 4, 940), Vector3(-940, 4, 200), Vector3(-200, 4, -940),
			Vector3(940, 4, -200), Vector3(787, 11, 745)]:
		var slot: int = bank.save(core, 5, pose(p, PI / 4.))
		var spot := Spots.new(false).open(slot, core, "Estuary")
		check(slot == 2 and not spot.is_empty(), "outer location " + str(p) + " " + bank.error)
		if not spot.is_empty():
			var y := 3.672 if p.x == 787. else .072
			check(spot.p.is_equal_approx(Vector3(p.x, y, p.z)) and is_equal_approx(spot.yaw, PI / 4.),
					"outer floor and heading " + str(p))
			var com := Spots.launch_position(spot, offset)
			core.reset(com, spot.yaw)
			for tick in 20:
				core.tick(.05, Vector4.ZERO, false, false)
			var rest = core.telemetry()
			check(rest.tick == 1000 and not rest.armed and rest.contacts == 0 and rest.p.distance_to(com) < .09,
					"outer 5.2 inch launch " + str(p))
			check(bank.erase(slot, true), "clear outer fixture")
	check(FileAccess.get_file_as_bytes(FINAL) == legacy, "legacy record unchanged")
	check(bank.erase(1, true), "clear legacy fixture")
	# Independent original-format data for the prior Sea gate and a new quay.
	var sea_gate := ("4b535031010005000000000000208cc000000080976eb23f00000000000069400000000000000000"
			+ "57f8ca1ad87bc186493d1d66dbb0143c60b0094733662e31b548a5fdd77d4b92").hex_decode()
	check(DirAccess.make_dir_recursive_absolute(SLOT) == OK and fixture(FINAL, sea_gate), "prior harbour data")
	var prior := Spots.new(false).open(1, core, 5)
	check(not prior.is_empty() and prior.p == Vector3(-900, .072, 200)
			and FileAccess.get_file_as_bytes(FINAL) == sea_gate, "prior Sea gate record reads unchanged")
	check(bank.erase(1, true), "clear Sea gate fixture")
	var quay := ("4b535031010005000000000000509e4000000080976eb23f00000000000069c00000000000000000"
			+ "c5eecbcbc3d6012a7450c49b07f8aee83f0caf32f0b43b09bb37bf8013d987ec").hex_decode()
	check(bank.save(core, 5, pose(Vector3(1940, 4, -200), 0.)) == 1
			and FileAccess.get_file_as_bytes(FINAL) == quay, "Longshore writes the exact KSP1 format")
	check(bank.erase(1, true), "clear KSP1 output")


func longshore(bank, dash: Dictionary) -> void:
	# A demo instance has no settings file or listening port. Never request arm.
	var fc: Dictionary = core.controller("open", ":demo:", 1)
	var ready: bool = fc.ok and fc.active and fc.port == 0 and fc.clients == 0
	check(ready, "virtual-only controller")
	if not ready:
		core.controller("close", "", 0)
		return
	core.configure(dash)
	var reader := Spots.new(false)
	var yaw := PI / 4.
	# Four quays, one elevated start per new district and the high yard.
	for row in [[Vector3(200, 4, 1940), .072], [Vector3(-1940, 4, 200), .072],
			[Vector3(-200, 4, -1940), .072], [Vector3(1940, 4, -200), .072],
			[Vector3(-958, 100, 1224), 31.482], [Vector3(-1530, 90, 200), 71.872],
			[Vector3(-190, 100, -1490), 73.872], [Vector3(1554, 90, -200), 42.252],
			[Vector3(-1270, 180, -1572), 140.152]]:
		var p: Vector3 = row[0]
		var slot: int = bank.save(core, "Estuary", pose(p, yaw))
		var launch := reader.open(slot, core, 5)
		check(slot == 1 and not launch.is_empty(), "Longshore save and open " + str(p) + " " + bank.error)
		if slot < 1:
			continue
		if not launch.is_empty():
			var expected := Vector3(p.x, row[1], p.z)
			check(launch.p.distance_to(expected) < .0002 and absf(angle_difference(launch.yaw, yaw)) < .00001,
					"Longshore support and heading " + str(p))
			var com := Spots.launch_position(launch, dash.cg)
			core.reset_pad(com, launch.yaw)
			var reset: Dictionary = core.telemetry()
			check(reset.tick == 0 and not reset.armed and reset.p.distance_to(com) < .0002
					and (reset.p - reset.q * dash.cg).distance_to(expected) < .0003,
					"rotated CG puts the frame over the saved launch " + str(p))
			for i in 20:
				core.tick(.05, Vector4.ZERO, false, false)
			var settled: Dictionary = core.telemetry()
			for i in 20:
				core.tick(.05, Vector4.ZERO, false, false)
			var rest: Dictionary = core.telemetry()
			check(rest.firmware and rest.status.is_empty() and not rest.armed and rest.tick == 2000
					and rest.contacts == 0 and rest.drops == 0 and rest.p.distance_to(com) < .009,
					"disarmed Longshore reset " + str(p))
			check(rest.p == settled.p and rest.q == settled.q and rest.v == Vector3.ZERO
					and rest.rates == Vector3.ZERO, "level launch stays still " + str(p))
		check(bank.erase(slot, true), "clear Longshore fixture")
	for p in [Vector3(200, 90, 1540), Vector3(1231, 130, -1375)]:
		check(bank.save(core, 5, pose(p, yaw)) == -1, "reject uneven roof or obstructed descent " + str(p))
	check(bank.list_spots().is_empty(), "no automatic fallback launch")
	var closed: Dictionary = core.controller("close", "", 0)
	check(closed.ok and not closed.active and closed.port == 0, "virtual controller closed")


func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	check(core.surface(PackedVector3Array([a, b, c, d]), PackedInt32Array([0, 1, 2, 0, 2, 3]), 6),
			"synthetic collision panel")


func floor_panel(y: float, extent := 3., slope := 0.) -> void:
	var rise := extent * slope
	panel(Vector3(-extent, y - rise, -extent), Vector3(-extent, y - rise, extent),
			Vector3(extent, y + rise, extent), Vector3(extent, y + rise, -extent))


func wall(x: float, low := 0., high := 3., left := -2., right := 2.) -> void:
	panel(Vector3(x, low, left), Vector3(x, high, left), Vector3(x, high, right), Vector3(x, low, right))


func install() -> void:
	check(core.bake() > 0 and core.finish_site(true), "install synthetic geometry")


func flat(y := 0., extent := 3., slope := 0.) -> void:
	core.begin_site()
	floor_panel(y, extent, slope)
	install()


func geometry() -> void:
	var bank := Spots.new()
	var state := pose(Vector3.UP * .072, 0.)
	check(bank.project(core, 0, state).is_empty(), "empty map")
	flat()
	check(not bank.project(core, 0, state).is_empty(), "normal pad")
	for yaw in [-3., -.3, 0., .5, 2., 3.]:
		for pitch in [-PI / 2., -.7, .8, PI / 2.]:
			var q := Quaternion(Vector3.UP, -yaw) * Quaternion(Vector3.RIGHT, pitch)
			var spot := bank.project(core, 0, {"p": Vector3.UP * 12., "q": q})
			check(not spot.is_empty() and absf(angle_difference(spot.yaw, yaw)) < .00001,
					"horizontal and vertical heading")
	var loaded := bank.project(core, 0, pose(Vector3.UP, PI / 2.))
	var cg := Vector3(.012, .009, .002)
	var com := Spots.launch_position(loaded, cg)
	check(com.is_equal_approx(loaded.p + Vector3(-.002, .009, .012)), "world-space CG adjustment")
	for invalid in [Vector3.INF, Vector3(.1, 0, 0), 0, null]:
		check(not Spots.launch_position(loaded, invalid).is_finite(), "invalid CG")
	for invalid in [null, {}, "bad", state, {"location": 0, "key": "Mesa", "p": Vector3.UP, "yaw": 0.}]:
		check(not Spots.launch_position(invalid).is_finite(), "invalid spot")
	for invalid in [null, -1, Spots.KEYS.size(), 1., true, "Other", "../Mesa"]:
		check(bank.project(core, invalid, state).is_empty(), "invalid site")
	for invalid in [null, {}, 0, {"p": Vector3.UP}, {"p": Vector3.INF, "q": Quaternion.IDENTITY},
			{"p": Vector3.UP, "q": Quaternion(0, 0, 0, 0)}, {"p": Vector3.UP, "q": Vector4.ONE},
			{"p": Vector3.UP, "q": Quaternion(INF, 0, 0, 1)}, state.merged({"location": 1})]:
		check(bank.project(core, 0, invalid).is_empty(), "invalid state")
	check(bank.project(null, 0, state).is_empty(), "no host")
	var invalid_probe := BadProbe.new()
	for value in [null, "miss", -2., -.05, 1.5, INF, NAN]:
		invalid_probe.value = value
		check(bank.project(invalid_probe, 0, state).is_empty(), "noncanonical probe result")
	check(bank.project(invalid_probe, 0, state, true).is_empty(), "missing staged probe")
	flat(0., .08)
	check(bank.project(core, 0, state).is_empty(), "narrow pillar")
	flat(0., 3., .012)
	check(not bank.project(core, 0, state).is_empty(), "gentle slope")
	for grade in [.025, -.025]:
		flat(0., 4., grade)
		for yaw in [0., PI / 4., PI / 2., -PI / 3.]:
			var on_grade := bank.project(core, 0, pose(Vector3.UP, yaw))
			check(not on_grade.is_empty(), "supported slope")
			if on_grade.is_empty():
				continue
			var offset := Vector3(.003, .009, -.011)
			core.configure({"wheelbase_m": .242, "prop_inches": 5.2, "cg": offset})
			var initial := Spots.launch_position(on_grade, offset)
			core.reset(initial, yaw)
			for j in 40:
				core.tick(.05, Vector4.ZERO, false, false)
			var rest = core.telemetry()
			check(not rest.armed and rest.contacts == 0 and rest.p.distance_to(initial) < .009,
					"two seconds disarmed on a grade")
	flat(0., 3., .0262)
	check(bank.project(core, 0, state).is_empty(), "steep slope")
	core.begin_site()
	floor_panel(0.)
	panel(Vector3(.04, .005, -.15), Vector3(.04, .005, .15),
			Vector3(.17, .005, .15), Vector3(.17, .005, -.15))
	install()
	check(bank.project(core, 0, state).is_empty(), "stepped floor")
	# A small step under a 212 mm motor centre misses the 215 mm support ray.
	core.begin_site()
	floor_panel(0.)
	panel(Vector3(.0745, .004, .0745), Vector3(.0745, .004, .0755),
			Vector3(.0755, .004, .0755), Vector3(.0755, .004, .0745))
	install()
	check(bank.project(core, 0, state).is_empty(), "Dash 212 centre support")
	core.begin_site()
	floor_panel(0.)
	wall(.19)
	install()
	check(bank.project(core, 0, state).is_empty(), "sidewall")
	core.begin_site()
	floor_panel(0.)
	wall(.1505, .06, .084, .084, .087)
	install()
	check(bank.project(core, 0, state).is_empty(), "obstacle touching only the longest rotor envelope")
	core.begin_site()
	floor_panel(0.)
	wall(.183, .06, .084, -.002, .002)
	install()
	check(bank.project(core, 0, pose(Vector3.UP, PI / 4.)).is_empty(), "turned rotor envelope")
	core.begin_site()
	floor_panel(0.)
	floor_panel(1.2)
	install()
	check(bank.project(core, 0, state).is_empty(), "insufficient headroom")
	var roof := bank.project(core, 0, pose(Vector3.UP * 6., 0.))
	check(not roof.is_empty() and is_equal_approx(roof.p.y, 1.272), "first reachable roof")
	core.begin_site()
	floor_panel(0.)
	panel(Vector3(.12, 4, -2), Vector3(.12, 4, 2), Vector3(2, 4, 2), Vector3(2, 4, -2))
	install()
	check(not bank.project(core, 0, state).is_empty(), "clear launch below high lip")
	check(bank.project(core, 0, pose(Vector3.UP * 6., 0.)).is_empty(), "descent clipped by lip")
	flat(181.5)
	check(bank.project(core, 0, pose(Vector3.UP * 182., 0.)).is_empty(), "ceiling clearance")
	for height in [-2.421, -2.42, -2.40, -2.38, -2.379, 0.]:
		flat(height)
		var water: bool = height >= -2.42 and height <= -2.38
		check(bank.project(core, "Estuary", state).is_empty() == water, "water band " + str(height))
		check(not bank.project(core, "Tideway", state).is_empty(), "site-specific exclusion")
	flat(0., 2010.)
	for side in [-1., 1.]:
		var estuary := pose(Vector3(499. * side, 2., 440. * side), .55)
		check(not bank.project(core, "Estuary", estuary).is_empty(), "Estuary extent")
		for site in 5:
			check(bank.project(core, site, estuary).is_empty(), "old extent")
			check(not bank.project(core, site, pose(Vector3(254.5 * side, 1., 0.), 0.)).is_empty(), "inner edge")
			check(bank.project(core, site, pose(Vector3(255. * side, 1., 0.), 0.)).is_empty(), "old boundary")
		check(not bank.project(core, 5, pose(Vector3(500. * side, 1., 0.), 0.)).is_empty(), "old edge now inside")
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			for distance in [999.7, 1000., 1005., 1999.7, 1999.72, 2000., 2004.9, 2005., 2005.1]:
				var p: Vector3 = axis * distance * side + Vector3.UP
				var allowed: bool = distance <= 1999.7
				check(Spots._inside(5, p) == allowed, "Estuary safe edge " + str(p))
				var projected := bank.project(core, 5, pose(p, PI / 4.))
				check(projected.is_empty() == (not allowed), "grid and recovery margin " + str(p))
	for h in [-4., -3., 184.]:
		check(bank.project(core, 5, pose(Vector3.UP * h, 0.)).is_empty(), "vertical extent or missing floor")


func fixture(path: String, data: PackedByteArray) -> bool:
	if path not in [FINAL, STAGE, SLOT + "/foreign.bin"]:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		return false
	var stored := f.store_buffer(data)
	f.close()
	return stored


func storage() -> void:
	var bank := Spots.new()
	var readonly := Spots.new(false)
	var state := pose(Vector3.UP * 4., -.45)
	state["status"] = "synthetic data to omit"
	check(bank.list_spots().is_empty(), "empty bank")
	check(not DirAccess.dir_exists_absolute(ROOT) and readonly.save(core, 0, state) == -1, "read only gate")
	check(bank.save(core, 0, pose(Vector3.INF, 0.)) == -1, "invalid save")
	check(not DirAccess.dir_exists_absolute(ROOT), "no automatic writes")
	flat(3.)
	check(bank.save(core, "Estuary", state) == 1, "explicit save")
	var original := FileAccess.get_file_as_bytes(FINAL)
	check(original.size() == 72 and not original.hex_encode().contains(state.status.to_utf8_buffer().hex_encode()),
			"fixed numeric record")
	var rows := readonly.list_spots()
	check(rows.size() == 1 and rows[0].available and rows[0].slot == 1 and rows[0].location == 5
			and rows[0].key == "Estuary" and not rows[0].deletable, "read-only list")
	var launch := readonly.open(1, core, 5)
	check(not launch.is_empty() and is_equal_approx(launch.p.y, 3.072), "read-only open")
	launch.p = Vector3.INF
	rows[0].p = Vector3.INF
	check(bank.open(1, core, 5).p.is_finite(), "return values do not alias stored data")
	check(not readonly.erase(1, true) and readonly.save(core, 5, state) == -1, "read only cannot delete or append")
	check(not bank.erase(1) and not bank.erase(1, "yes") and not bank.erase(1, 1), "strict confirmation")
	for slot in [null, 0, -1, 25, "1", 1., true, "../../spot-01", FINAL]:
		check(bank.open(slot, core, 5).is_empty() and not bank.erase(slot, true), "invalid slot")
	check(bank.open(1, core, 0).is_empty(), "wrong map")
	flat(-2.4)
	var old_water := {"location": 5, "key": "Estuary", "p": Vector3(0, -2.328, 0), "yaw": 0.}
	var old_water_bytes := Spots._encode(old_water)
	check(fixture(FINAL, old_water_bytes) and bank.open(1, core, 5).is_empty() and bank.error == Spots.WATER_ERROR,
			"old water launch cannot reopen")
	check(not Spots.launch_position(old_water).is_finite() and FileAccess.get_file_as_bytes(FINAL) == old_water_bytes,
			"old water record retained without a launch")
	check(fixture(FINAL, original), "restore fixture")
	flat()
	check(bank.open(1, core, 5).is_empty(), "cannot fall through removed roof")
	flat(3.005)
	check(bank.open(1, core, 5).is_empty(), "changed support height")
	core.begin_site()
	floor_panel(3.)
	wall(.16, 3., 6.)
	install()
	check(bank.open(1, core, 5).is_empty(), "new sidewall")
	core.begin_site()
	floor_panel(3.)
	floor_panel(4.)
	install()
	check(bank.open(1, core, 5).is_empty(), "new overhead obstacle")
	core.begin_site()
	floor_panel(3.)
	check(core.bake() == 2, "staged roof")
	check(not bank.open(1, core, 5, true).is_empty() and bank.open(1, core, 5).is_empty(), "independent pending map")
	check(core.finish_site(true) and not bank.open(1, core, 5).is_empty(), "after map switch")
	check(FileAccess.get_file_as_bytes(FINAL) == original, "failed revalidation never edits the spot")
	check(DirAccess.rename_absolute(FINAL, STAGE) == OK, "stage interrupted save")
	check(readonly.list_spots()[0].recovered and not readonly.open(1, core, 5).is_empty(), "recovered state")
	check(not FileAccess.file_exists(FINAL) and FileAccess.get_file_as_bytes(STAGE) == original, "read-only recovery")
	check(fixture(FINAL, original.slice(0, 10)) and not bank.open(1, core, 5).is_empty(), "bad final and good stage")
	check(fixture(STAGE, original.slice(0, 3)) and bank.open(1, core, 5).is_empty(), "both copies damaged")
	check(bank.list_spots()[0].status == "damaged" and bank.save(core, 5, state) == 2, "damaged slot retained")
	check(FileAccess.get_file_as_bytes(FINAL).size() == 10 and bank.erase(2, true), "no overwrite")
	var flipped := original.duplicate()
	flipped[31] ^= 1
	for malformed in [PackedByteArray(), flipped, original.slice(0, -1), original + original]:
		check(fixture(FINAL, malformed) and bank.open(1, core, 5).is_empty(), "bad bytes")
	for patch in [["u32", 0, 0], ["u16", 4, 2], ["u16", 6, Spots.KEYS.size()], ["f64", 8, INF], ["f64", 16, -6.],
			["f64", 8, -2005.], ["f64", 24, 2000.], ["f64", 32, NAN], ["f64", 32, PI + .01]]:
		var body := original.slice(0, Spots.RECORD_BYTES)
		match patch[0]:
			"u32": body.encode_u32(patch[1], patch[2])
			"u16": body.encode_u16(patch[1], patch[2])
			"f64": body.encode_double(patch[1], patch[2])
		check(fixture(FINAL, body + Spots._digest(body)) and not bank.list_spots()[0].available,
				"semantic validation " + str(patch))
	check(fixture(FINAL, original) and fixture(SLOT + "/foreign.bin", original), "unrecognised contents")
	check(not bank.list_spots()[0].deletable and not bank.erase(1, true)
			and bank.open(1, core, 5).is_empty(), "protected folder")
	check(FileAccess.get_file_as_bytes(FINAL) == original and DirAccess.remove_absolute(SLOT + "/foreign.bin") == OK,
			"protected contents unchanged")
	check(bank.erase(1, true), "confirmed erase")
	for i in range(1, Spots.MAX_SLOTS + 1):
		check(bank.save(core, 5, state) == i, "reserve slot " + str(i))
	check(bank.list_spots().size() == Spots.MAX_SLOTS and bank.save(core, 5, state) == -1, "bounded bank")
	check(bank.erase(2, true) and bank.save(core, 5, state) == 2, "reuse empty slot")
	for i in range(1, Spots.MAX_SLOTS + 1):
		check(bank.erase(i, true), "empty slot " + str(i))
	check(bank.list_spots().is_empty(), "all fixture slots cleared")


func _initialize() -> void:
	var expected := OS.get_environment("KILN_SPOTS_ROOT").replace("\\", "/").to_lower()
	var actual := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var dir := DirAccess.open("user://")
	if DisplayServer.get_name() != "headless" or not expected.ends_with("/kilnspotfixture") \
			or actual != expected or not dir or dir.file_exists(Spots.FOLDER) \
			or dir.dir_exists(Spots.FOLDER) or dir.is_link(Spots.FOLDER):
		printerr("Use a fresh isolated headless practice spot fixture.")
		quit(2)
		return
	core = KilnCore.new()
	geometry()
	storage()
	sites()
	print("SPOTS stock pads=", pads, " checks=", checks, " failed=", failed)
	quit(0 if failed == 0 else 1)
