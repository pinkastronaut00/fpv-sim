extends SceneTree

## Run on an imported development project with a fresh, isolated profile.
const Fleet := preload("res://catalog/Fleet.gd")
const Parts := preload("res://catalog/Catalog.gd")
const Profiles := preload("res://Profiles.gd")
const Quad := preload("res://aircraft/Quad.gd")

# Compare the published dry weights plus the reference LAVA II pack.
const MASS := [42.08, 33.5, 32.8, 25.9, 24.8]
const KV := [21000, 25000, 28000, 30000, 36000]
const PACK := [580, 480, 480, 320, 320]

var checks := 0
var failures := 0


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WHOOP_FAIL ", message)


func _initialize() -> void:
	if not ClassDB.class_exists("KilnCore"):
		printerr("WHOOP_FAIL KilnCore extension is required")
		quit(1)
		return
	var save_path := "user://whoop_test_%d.json" % Time.get_ticks_usec()
	var profiles := Profiles.new(save_path)
	var core: Object = ClassDB.instantiate("KilnCore")
	var model := Quad.new()
	core.surface(
		PackedVector3Array([Vector3(-50,0,-50), Vector3(-50,0,50), Vector3(50,0,50), Vector3(50,0,-50)]),
		PackedInt32Array([0,1,2,0,2,3]), 6)
	core.bake()

	for i in Fleet.WHOOP_ORDER.size():
		var id := Fleet.WHOOP_ORDER[i]
		var parts := Fleet.parts(id)
		var spec := Parts.spec(parts)
		expect(spec.compatible and spec.whoop and not spec.hd and spec.cells == 1, id + " compatible 1S analog assembly")
		expect(absf(spec.grams - MASS[i]) < .001 and spec.kv == KV[i] and spec.capacity_mah == PACK[i], id + " distinct fitted configuration")
		expect(Fleet.detect_class(spec) == id, id + " detects fitted class")
		expect(Parts.options("frame", true).any(func(row): return row.id == parts.frame), id + " frame available in whoop Workbench")
		expect(not Parts.options("frame").any(func(row): return row.id == parts.frame), id + " frame excluded from legacy pad envelopes")
		expect(not Parts.preview(parts, "battery", "p4s750").compatible, id + " rejects open-prop battery")
		expect(profiles.begin_class(id) and profiles.commit_copy(), id + " save stock build")
		expect(profiles.active().controller == "acro", id + " uses the simulated 1S controller")

		model.build(spec)
		var frame: MeshInstance3D = model.get_node("X frame")
		var rotor: MeshInstance3D = model.get_node("M1 RR")
		expect(frame.mesh.get_aabb().size.x < .13 and rotor.position.length() < .05, id + " ducted model built at scale")

		core.configure(spec)
		var pad: float = core.telemetry().pad_offset
		core.reset_pad(Vector3(0,pad,0), 0.)
		var start: Dictionary = core.telemetry()
		expect(start.cells == 1 and absf(start.volts - 4.35) < .001, id + " 1S LiHV voltage")
		expect(absf(start.mass_kg - spec.mass_kg) < 1e-6 and start.duct_radius_m > spec.prop_inches * .0127, id + " native mass and ducts")
		expect(pad > start.duct_radius_m + spec.cg.y and pad < .045 and start.hover > .14 and start.hover < .65, id + " whoop pad and hover")
		for step in 35:
			core.tick(.01, Vector4.ZERO, false, false)
		expect(not core.telemetry().armed and core.telemetry().p.y > 0., id + " disarmed on pad")
		for step in 35:
			core.tick(.01, Vector4.ZERO, true, false)
		expect(core.telemetry().armed, id + " keyboard-style arm")
		for step in 60:
			core.tick(.01, Vector4(0,0,0,.6), true, false)
		var launch: Dictionary = core.telemetry()
		expect(launch.armed and launch.p.y > .12 and launch.v.y > 0. and launch.volts < start.volts, id + " climbs and shows loaded sag")
		for step in 20:
			core.tick(.01, Vector4(.4,0,0,.5), true, false)
		var roll: Dictionary = core.telemetry()
		expect(roll.rates.x > 40. and roll.rates.x < 450. and roll.drops == 0, id + " controlled roll")
		core.reset_pad(Vector3(0,pad,0), 0.)
		expect(not core.telemetry().armed and core.telemetry().tick == 0, id + " clean reset")
		print("WHOOP_FLIGHT %s | %.2f g | hover %.1f%% | launch %.2f m | roll %.1f deg/s" %
				[id, spec.grams, 100. * start.hover, launch.p.y, roll.rates.x])

	var restored := Profiles.new(save_path)
	expect(restored.restore() and restored.airframes.size() == 6, "all five whoops plus stock restore")
	expect(restored.active().class_id == Fleet.WHOOP_ORDER.back(), "selected class persists")
	for id in Fleet.WHOOP_ORDER:
		expect(restored.find_class(id) >= 0, id + " preset reuses the saved slot")
	var stock := Parts.spec(Parts.defaults())
	model.build(stock)
	expect(model.get_node("Flight pack").position == Vector3.ZERO, "switching back rebuilds the open-prop pack position")
	model.free()
	core.configure(stock)
	core.reset_pad(Vector3(0,.072,0), 0.)
	var k5: Dictionary = core.telemetry()
	expect(k5.cells == 6 and absf(k5.volts - 25.2) < .001 and absf(k5.mass_kg - .67) < .00001 and k5.duct_radius_m == 0, "K5 mass, voltage and envelope preserved")
	print("WHOOP_CHECK ", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failed=", failures)
	quit(0 if failures == 0 else 1)
