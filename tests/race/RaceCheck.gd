extends SceneTree
## Headless verification suite for Kiln FPV 1.5b (Race Modes & Fly-to-Build).
## Run in an isolated scratch user:// directory so %APPDATA%\KilnFPV is never touched.

const World := preload("res://site/World.gd")
const Recording := preload("res://practice/Recording.gd")
const Course := preload("res://race/Course.gd")
const StockCourses := preload("res://race/StockCourses.gd")
const TrackBuilder := preload("res://race/TrackBuilder.gd")
const GateEditor := preload("res://race/GateEditor.gd")
const RaceLoop := preload("res://race/RaceLoop.gd")
const GateRenderer := preload("res://race/GateRenderer.gd")
const RaceController := preload("res://race/RaceController.gd")

const CAMERA := {"tilt": 25.0, "fov": 118.0, "hd": true, "camera_position": Vector3(0.0, 0.03, -0.08)}
const INPUT := Vector4(0.0, 0.2, 0.0, 0.5)

var checks := 0
var failed := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 25:
			printerr("RACE FAIL: ", detail)


func _make_state(ms: int, pos: Vector3, vel: Vector3, armed := true) -> Dictionary:
	return {
		"tick": ms, "p": pos, "q": Quaternion.IDENTITY, "v": vel,
		"camera_p": pos, "camera_q": Quaternion.IDENTITY,
		"camera_lag": 0, "control_lag": 0,
		"rates": Vector3.ZERO, "target": Vector3.ZERO,
		"motor": Vector4(0.3, 0.3, 0.3, 0.3), "rpm": Vector4(12000, 12000, 12000, 12000),
		"drive": Vector4(0.3, 0.3, 0.3, 0.3), "impact": 0.0, "peak": 0.0,
		"volts": 24.0, "amps": 18.0, "mah": 40.0, "soc": 0.9,
		"ground": pos.y, "hover": 0.22, "motor_limit": 100.0, "elapsed": ms * 0.001,
		"contacts": 0, "drops": 0, "armed": armed, "modes": 0, "firmware": true,
	}


func _test_stock_courses() -> void:
	check(Course.GATE_TYPES == ["standard", "flag", "dive"], "GATE_TYPES exposes only standard, flag, dive")
	check(not ("double" in Course.GATE_TYPES), "double/split-S removed from Course.GATE_TYPES")
	var all := StockCourses.all()
	check(all.size() == 4, "4 stock courses loaded (got %d)" % all.size())
	var expected_maps := {"Northbank": false, "Tideway": false, "Violet": false, "Estuary": false}
	var seen_ids := {}
	var seen_types := {}
	var renderer := GateRenderer.new()
	root.add_child(renderer)
	for c in all:
		check(c.is_valid(), "stock course valid: " + c.id)
		check(not seen_ids.has(c.id), "unique stock id: " + c.id)
		seen_ids[c.id] = true
		expected_maps[c.map_key] = true
		check(c.pad_id in Recording.PADS[c.location], "stock pad valid: " + c.pad_id)
		check(c.gates.size() >= 8, "stock course has >= 8 gates: " + c.id)
		var lim := World.limit(c.location)
		for g in c.gates:
			check(g.type != "double", "no double/split-S gate in stock course: " + c.id + "/" + g.id)
			var p: Vector3 = g.position
			check(absf(p.x) <= lim and absf(p.z) <= lim and p.y >= 2.0, "gate in bounds: " + c.id + "/" + g.id)
			var b := Course.gate_basis(g)
			check(absf(b.forward.length() - 1.0) < 0.001 and absf(b.right.dot(b.forward)) < 0.001, "orthonormal gate basis")
			seen_types[g.type] = true
		renderer.rebuild(c)
		check(renderer.get_child_count() == c.gates.size(), "renderer built %d gate nodes for %s" % [c.gates.size(), c.id])
		renderer.update_highlight(0, 1, -1)
	for m in expected_maps:
		check(expected_maps[m], "stock course present for map " + m)
	for t in Course.GATE_TYPES:
		check(seen_types.has(t), "stock courses cover gate type " + t)
	check(not seen_types.has("double"), "no stock course uses double gate type")
	renderer.clear()
	renderer.queue_free()


func _test_course_json_and_store() -> void:
	var stock = StockCourses.by_id("kiln.stock.northbank.apron-circuit.v1")
	check(stock != null, "lookup stock course by id")
	var json_text: String = stock.to_json()
	var parsed = Course.from_json(json_text, true)
	check(parsed.is_valid(), "JSON round-trip valid")
	check(parsed.id == stock.id and parsed.name == stock.name and parsed.gates.size() == stock.gates.size(), "JSON round-trip metadata")
	check(parsed.gates[3].position.distance_to(stock.gates[3].position) < 0.01, "JSON round-trip gate position")
	check(absf(parsed.gates[3].pitch - stock.gates[3].pitch) < 0.05, "JSON round-trip dive pitch")

	# Legacy Split-S / double aliases normalize safely to standard; pylon -> flag
	check(Course.normalize_gate_type("double") == "standard", "legacy double normalizes to standard")
	check(Course.normalize_gate_type("split_s") == "standard", "legacy split_s normalizes to standard")
	check(Course.normalize_gate_type("split-s") == "standard", "legacy split-s normalizes to standard")
	check(Course.normalize_gate_type("pylon") == "flag", "alias pylon -> flag")

	# Legacy JSON payload with double / split_s / split-s loads cleanly as standard
	var legacy_dict: Dictionary = stock.to_dict()
	legacy_dict["gates"][0]["type"] = "double"
	legacy_dict["gates"][1]["type"] = "split_s"
	legacy_dict["gates"][2]["type"] = "split-s"
	var legacy_course = Course.from_json(JSON.stringify(legacy_dict), false)
	check(legacy_course.is_valid(), "legacy double/split_s JSON loads safely")
	check(legacy_course.gates[0].type == "standard" and legacy_course.gates[1].type == "standard" and legacy_course.gates[2].type == "standard", "legacy double/split_s gates normalized to standard")

	# Invalid schema rejection
	var bad_ver: Dictionary = stock.to_dict()
	bad_ver["schema_version"] = 99
	check(not Course.from_dict(bad_ver).is_valid(), "reject unsupported schema_version")

	var bad_pad: Dictionary = stock.to_dict()
	bad_pad["pad_id"] = "Violet/prism"
	check(not Course.from_dict(bad_pad).is_valid(), "reject cross-map pad_id")

	var bad_gates: Dictionary = stock.to_dict()
	bad_gates["gates"] = [bad_gates["gates"][0]]
	check(not Course.from_dict(bad_gates).is_valid(), "reject < 2 gates")

	var bad_oob: Dictionary = stock.to_dict()
	bad_oob["gates"][0]["position"] = [9999.0, 5.0, 0.0]
	check(not Course.from_dict(bad_oob).is_valid(), "reject out-of-bounds gate")

	# Save / load / list / delete custom course JSON in isolated user://
	var custom = stock.duplicate_course()
	custom.id = Course.make_custom_id("Unit Test Circuit", "Northbank")
	custom.name = "Unit Test Circuit"
	custom.stock = false
	var save_res := Course.save_custom(custom)
	check(save_res.ok, "save_custom succeeded")
	var loaded = Course.load_custom(custom.id)
	check(loaded.is_valid() and loaded.name == "Unit Test Circuit" and not loaded.stock, "load_custom round-trip")
	var listed := Course.list_custom(0)
	check(listed.size() >= 1, "list_custom finds saved course on Northbank")
	check(Course.list_custom(4).is_empty(), "list_custom filters by location")
	check(Course.delete_custom(custom.id), "delete_custom removes saved course")
	check(not Course.load_custom(custom.id).is_valid(), "deleted course no longer loads")


func _test_fly_to_build_spline() -> void:
	# Build a real Recording with:
	# 1) 120 m north straightaway (tests start gate + straightaway interval fill)
	# 2) Tight 120-degree right hairpin turn (tests turn apex detection + velocity-perpendicular yaw)
	# 3) Steep -42 deg dive (tests altitude transition -> dive gate)
	# 4) Live mid-flight gate drop via drop_gate_live()
	var builder := TrackBuilder.new()
	check(builder.begin_recording(0, "apron"), "begin_recording valid")
	var tape := Recording.new()
	var p := Vector3(0.0, 4.0, 66.0)
	check(tape.begin(0, _make_state(0, p, Vector3.ZERO, false), Vector4.ZERO, "apron", CAMERA), "tape.begin")

	var ms := 50
	var dropped_pos := Vector3.ZERO
	# Segment 1: straight north (-Z) at 20 m/s for 6.0 s = 120 m
	for i in range(1, 121):
		p = Vector3(0.0, 5.0, 66.0 - float(i) * 1.0)
		var v := Vector3(0.0, 0.0, -20.0)
		var s := _make_state(ms, p, v, true)
		tape.capture(s, INPUT)
		if i == 50:
			var drop := builder.drop_gate_live(s, "double")
			check(not drop.is_empty() and drop.type == "standard", "legacy double live gate drop normalizes to standard")
			dropped_pos = drop.position
		ms += 50

	# Segment 2: sharp right turn arc (radius 10 m, 120 deg -> curvature 0.10 rad/m > SHARP_CURVATURE)
	var center := Vector3(10.0, 5.0, -54.0)
	for i in range(1, 41):
		var ang := PI + (float(i) / 40.0) * deg_to_rad(120.0)
		p = Vector3(center.x + cos(ang) * 10.0, 5.0 + float(i) * 0.45, center.z + sin(ang) * 10.0)
		var tangent := Vector3(-sin(ang), 0.25, cos(ang)).normalized() * 18.0
		tape.capture(_make_state(ms, p, tangent, true), INPUT)
		ms += 50

	# Segment 3: steep -42 deg dive for 2.5 s
	var dive_dir := Vector3(0.5, -0.9, 0.5).normalized()
	for i in range(1, 51):
		p += dive_dir * 0.9
		p.y = maxf(p.y, 3.0)
		tape.capture(_make_state(ms, p, dive_dir * 18.0, true), INPUT)
		ms += 50

	var course = builder.stop_and_generate(tape, {"name": "Auto Generated Line"})
	check(course.is_valid(), "Fly-to-Build generated valid course: " + course.error)
	check(course.gates.size() >= 4, "Fly-to-Build placed >= 4 gates (got %d)" % course.gates.size())

	# Check live-dropped gate was preserved near dropped_pos with normalized type standard
	var found_live := false
	var found_dive := false
	var found_flag := false
	var flag_inside_apex := false
	var any_double := false
	for g in course.gates:
		if g.type == "double":
			any_double = true
		if g.position.distance_to(dropped_pos) < 1.0 and g.type == "standard":
			found_live = true
		if g.type == "dive" and g.pitch < -20.0:
			found_dive = true
		if g.type == "flag":
			found_flag = true
			var horiz_r := Vector2(g.position.x - center.x, g.position.z - center.z).length()
			# Recorded arc has radius 10m; inside-apex offset must pull pylon strictly closer to turn center.
			if horiz_r < 9.0:
				flag_inside_apex = true
	check(not any_double, "Fly-to-Build never generates double gate type")
	check(found_live, "live-dropped gate preserved in generated course")
	check(found_dive, "steep dive auto-generated dive gate with negative pitch")
	check(found_flag, "sharp turn auto-generated flag gate")
	check(flag_inside_apex, "Fly-to-Build places flag pylon on the inside turn apex (closer to turn center than flight arc)")

	# Check first gate is oriented perpendicular to north velocity (-Z -> yaw ~ 0 deg)
	var b0 := Course.gate_basis(course.gates[0])
	check(b0.forward.dot(Vector3(0.0, 0.0, -1.0)) > 0.95, "start gate oriented perpendicular to velocity")


func _test_review_and_nudge() -> void:
	var stock = StockCourses.by_id("kiln.stock.northbank.apron-circuit.v1")
	var ed := GateEditor.new()
	check(ed.open(stock), "editor open stock copy")
	var orig_count: int = ed.course.gates.size()
	var p0: Vector3 = ed.current_gate().position
	var yaw0: float = ed.current_gate().yaw

	# Stepping (G / Shift+G)
	check(ed.step(1) == 1, "step forward to gate 1")
	check(ed.step(-1) == 0, "step backward to gate 0")
	check(ed.step(-1) == orig_count - 1, "step backward wraps to last gate")
	ed.select(0)

	# Nudge position, height, yaw, pitch
	check(ed.nudge_position(2.0, 3.0, true), "nudge_position")
	check(ed.current_gate().position.distance_to(p0) > 3.0, "position changed")
	var y_before: float = ed.current_gate().position.y
	check(ed.nudge_height(2.5), "nudge_height")
	check(absf(ed.current_gate().position.y - (y_before + 2.5)) < 0.001, "height changed +2.5m")
	check(ed.nudge_yaw(45.0), "nudge_yaw")
	check(absf(ed.current_gate().yaw - Course.normalize_yaw_deg(yaw0 + 45.0)) < 0.01, "yaw changed +45deg")
	check(ed.nudge_pitch(-30.0), "nudge_pitch")
	check(absf(ed.current_gate().pitch + 30.0) < 0.01, "pitch changed -30deg")

	# Swap gate types (3-type palette: standard -> flag -> dive -> standard)
	var t1 := ed.cycle_type(1)
	check(t1 == "flag", "cycle_type -> flag")
	var t2 := ed.cycle_type(1)
	check(t2 == "dive" and ed.current_gate().pitch <= -10.0, "cycle_type -> dive")
	var t3 := ed.cycle_type(1)
	check(t3 == "standard", "cycle_type wraps back to standard (no double)")
	check(ed.set_type("double") and ed.current_gate().type == "standard", "editor set_type('double') normalizes to standard")

	# Add & Delete gate + Undo
	var added_idx := ed.add_gate_after(0)
	check(added_idx == 1 and ed.course.gates.size() == orig_count + 1, "add_gate_after inserted gate")
	check(ed.delete_gate(1) and ed.course.gates.size() == orig_count, "delete_gate removed gate")
	check(ed.undo() and ed.course.gates.size() == orig_count + 1, "undo restored deleted gate")

	# Camera preview transform
	var cam := ed.preview_camera_transform()
	check(cam.origin.is_finite() and cam.basis.is_finite(), "preview_camera_transform finite")

	# Cannot delete below MIN_GATES
	while ed.course.gates.size() > Course.MIN_GATES:
		ed.delete_gate(0)
	check(not ed.delete_gate(0), "refuses deleting below MIN_GATES")


func _test_race_loop_and_pb_ghost() -> void:
	# Small 2-gate, 2-lap course for deterministic timing & PB/ghost checks
	var c = Course.from_dict({
		"schema_version": 1,
		"id": "custom.northbank.loop-test.v1",
		"name": "Loop Test",
		"map": "Northbank",
		"location": 0,
		"pad_id": "apron",
		"laps": 2,
		"closed": true,
		"gates": [
			Course.make_gate(0, Vector3(0.0, 5.0, 40.0), 0.0, "standard"),
			Course.make_gate(1, Vector3(0.0, 5.0, 10.0), 0.0, "flag"),
		],
	})
	check(c.is_valid(), "2-gate test course valid")

	var lp := RaceLoop.new()
	check(lp.begin(c, "freestyle5", false), "race begin with countdown")
	check(lp.state == RaceLoop.State.COUNTDOWN and lp.countdown_label() == "3", "countdown starts at 3")
	lp.step(1.1, Vector3(0.0, 5.0, 60.0), Vector3.ZERO, false)
	check(lp.countdown_label() == "2", "countdown reaches 2")
	lp.step(1.0, Vector3(0.0, 5.0, 60.0), Vector3.ZERO, false)
	check(lp.countdown_label() == "1", "countdown reaches 1")
	lp.step(1.0, Vector3(0.0, 5.0, 60.0), Vector3.ZERO, false)
	check(lp.state == RaceLoop.State.RACING and lp.countdown_label() == "GO!", "countdown transitions to RACING + GO!")

	# Reverse pass should NOT trigger gate 0
	lp.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, 10.0), true)
	var rev := lp.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, 10.0), true)
	check(rev.passed == -1, "reverse pass rejected")

	# Outside-aperture forward pass triggers MISSED GATE
	lp.step(0.1, Vector3(12.0, 5.0, 42.0), Vector3(0.0, 0.0, -10.0), true)
	var miss := lp.step(0.1, Vector3(12.0, 5.0, 38.0), Vector3(0.0, 0.0, -10.0), true)
	check(miss.missed == 0 and lp.missed_gate == 0 and lp.missed_count == 1, "missed-gate detected on outside pass")

	# Build a valid ghost Recording for PB save
	var tape := Recording.new()
	tape.begin(0, _make_state(0, Vector3(0.0, 5.0, 66.0), Vector3.ZERO, false), Vector4.ZERO, "apron", CAMERA)
	tape.capture(_make_state(500, Vector3(0.0, 5.0, 40.0), Vector3(0.0, 0.0, -20.0), true), INPUT)
	tape.capture(_make_state(1000, Vector3(0.0, 5.0, 10.0), Vector3(0.0, 0.0, -20.0), true), INPUT)

	# Closed loop: GO! -> Gate 0 starts Lap 1 (holeshot) -> Gate 1 -> Gate 0 closes Lap 1
	# -> Gate 1 -> Gate 0 closes Lap 2 and finishes.
	check(not lp.lap_started and lp.next_gate == 0, "closed loop waits for Start/Finish before Lap 1")
	check(lp.target_gate_label() == "START / FINISH", "Gate 0 is labelled START / FINISH at launch")
	lp.step(0.5, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -10.0), true, tape)
	var p1 := lp.step(0.5, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -10.0), true, tape)
	check(p1.passed == 0 and lp.missed_gate == -1, "passing gate 0 clears missed state")
	check(lp.lap_started and lp.holeshot_ms > 0.0 and p1.lap_completed == -1, "first Gate 0 crossing starts Lap 1 and records holeshot")
	check(lp.lap_times_ms.is_empty() and lp.current_lap == 1 and lp.next_gate == 1, "Lap 1 is not completed by the holeshot")
	check(absf(lp.holeshot_ms - lp.last_split_ms) < 0.01, "holeshot time matches the first Start/Finish split")
	lp.step(0.5, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -10.0), true, tape)
	var p2 := lp.step(0.5, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -10.0), true, tape)
	check(p2.passed == 1 and p2.lap_completed == -1 and lp.next_gate == 0 and lp.current_lap == 1, "Gate 1 wraps back to Start/Finish without closing the lap")
	check(lp.target_gate_label() == "START / FINISH", "return to Gate 0 before the final lap is START / FINISH")

	# Crossing Gate 0 closes Lap 1 and starts Lap 2
	lp.step(0.5, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -10.0), true, tape)
	var lap1 := lp.step(0.5, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -10.0), true, tape)
	check(lap1.passed == 0 and lap1.lap_completed == 1 and not lap1.finished, "Gate 0 closes Lap 1")
	check(lp.current_lap == 2 and lp.next_gate == 1 and lp.lap_times_ms.size() == 1, "Lap 2 starts at the same Start/Finish crossing")
	check(lp.target_gate_label() == "GATE 02", "next target after closing a lap is Gate 1")
	lp.step(0.5, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -10.0), true, tape)
	var mid := lp.step(0.5, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -10.0), true, tape)
	check(mid.passed == 1 and mid.lap_completed == -1 and lp.next_gate == 0 and lp.state == RaceLoop.State.RACING, "final-lap Gate 1 does not finish the race")
	check(lp.target_gate_label() == "FINISH", "final return to Gate 0 is labelled FINISH")

	# Crossing Gate 0 on the final lap finishes and saves PB + ghost
	lp.step(0.5, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -10.0), true, tape)
	var fin := lp.step(0.5, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -10.0), true, tape)
	check(fin.finished and fin.new_pb and fin.lap_completed == 2 and lp.state == RaceLoop.State.FINISHED, "final Gate 0 crossing finishes the race and saves first PB")
	check(lp.lap_times_ms.size() == 2 and lp.best_lap_ms > 0.0 and lp.total_time_ms > 0.0, "lap & total times recorded")
	check(absf(lp.total_time_ms - (lp.holeshot_ms + lp.lap_times_ms[0] + lp.lap_times_ms[1])) < 0.05, "total time is holeshot plus both laps")

	# Verify PB + Ghost loaded back cleanly for freestyle5
	var pb := RaceLoop.load_pb("Northbank", c.id, "freestyle5")
	check(not pb.is_empty() and absf(float(pb.total_time_ms) - lp.total_time_ms) < 1.0, "PB persisted for freestyle5")
	var ghost_tape = RaceLoop.load_pb_ghost("Northbank", c.id, "freestyle5")
	check(ghost_tape != null and ghost_tape.count == 3, "PB ghost KVR persisted & verified")

	# Verify class isolation: racer5 has no PB yet
	check(RaceLoop.load_pb("Northbank", c.id, "racer5").is_empty(), "PB isolated per aircraft_class (racer5 empty)")

	# Run a faster race on freestyle5 -> verifies negative split delta & PB overwrite
	var fast := RaceLoop.new()
	fast.begin(c, "freestyle5", true)
	fast.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -25.0), true, tape)
	fast.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -25.0), true, tape)
	check(fast.has_split_delta and fast.last_split_delta_ms < 0.0, "faster run produces negative split delta vs PB")
	check(fast.lap_started and fast.lap_times_ms.is_empty(), "faster run holeshot does not close a lap")
	fast.step(0.1, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -25.0), true, tape)
	fast.step(0.1, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -25.0), true, tape)
	fast.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -25.0), true, tape)
	var fast_lap := fast.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -25.0), true, tape)
	check(fast_lap.lap_completed == 1 and not fast_lap.finished, "faster run closes Lap 1 on Start/Finish")
	fast.step(0.1, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -25.0), true, tape)
	fast.step(0.1, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -25.0), true, tape)
	fast.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -25.0), true, tape)
	var fast_fin := fast.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -25.0), true, tape)
	check(fast_fin.finished and fast_fin.new_pb, "faster run updates PB")

	# Run a slower race -> must NOT overwrite PB
	var slow := RaceLoop.new()
	slow.begin(c, "freestyle5", true)
	# Holeshot, then two full laps, each closed by returning through Gate 0.
	for _pass in 5:
		slow.step(1.0, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -5.0), true, tape)
		slow.step(1.0, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -5.0), true, tape)
		slow.step(1.0, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -5.0), true, tape)
		slow.step(1.0, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -5.0), true, tape)
	slow.step(1.0, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -5.0), true, tape)
	slow.step(1.0, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -5.0), true, tape)
	check(slow.state == RaceLoop.State.FINISHED and not slow.is_new_pb, "slower run does not overwrite PB")

	# Open / point-to-point still finishes on the last gate.
	var open_course = Course.from_dict({
		"schema_version": 1,
		"id": "custom.northbank.sprint-test.v1",
		"name": "Sprint Test",
		"map": "Northbank",
		"location": 0,
		"pad_id": "apron",
		"laps": 1,
		"closed": false,
		"gates": [
			Course.make_gate(0, Vector3(0.0, 5.0, 40.0), 0.0, "standard"),
			Course.make_gate(1, Vector3(0.0, 5.0, 10.0), 0.0, "standard"),
		],
	})
	check(open_course.is_valid() and not open_course.closed, "open point-to-point course valid")
	var sprint := RaceLoop.new()
	sprint.begin(open_course, "freestyle5", true)
	sprint.step(0.2, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -20.0), true)
	var open_start := sprint.step(0.2, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -20.0), true)
	check(open_start.passed == 0 and sprint.next_gate == 1 and not open_start.finished, "open course advances from Gate 0")
	sprint.step(0.2, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -20.0), true)
	var open_fin := sprint.step(0.2, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -20.0), true)
	check(open_fin.finished and sprint.state == RaceLoop.State.FINISHED, "open course finishes on the last gate")



class MockCollisionCore extends RefCounted:
	var active_tris := 0
	var pending_tris := 0
	var in_begin := false
	var begin_calls := 0
	var finish_true_calls := 0
	var finish_false_calls := 0
	var surface_calls := 0

	func begin_site() -> void:
		in_begin = true
		pending_tris = 0
		begin_calls += 1

	func surface(vertices: PackedVector3Array, index: PackedInt32Array, n: int) -> bool:
		surface_calls += 1
		if not in_begin or n < 0 or n > index.size() or n % 3 != 0 or index.size() % 3 != 0:
			return false
		var vcount := vertices.size()
		for v in vertices:
			if not v.is_finite():
				return false
		for idx in index:
			if idx < 0 or idx >= vcount:
				return false
		pending_tris += int(n / 3)
		return true

	func bake() -> int:
		return pending_tris

	func finish_site(valid: bool) -> bool:
		var ok := valid and in_begin and pending_tris > 0
		if ok:
			active_tris = pending_tris
			finish_true_calls += 1
		else:
			finish_false_calls += 1
		in_begin = false
		pending_tris = 0
		return ok


class CollisionSim extends RefCounted:
	var page := "home"
	var location := 0
	var aircraft := {}
	var shade := ColorRect.new()
	var glyphs := TextureRect.new()
	var deck = null
	var site = null
	var core = null
	var practice = null
	var camera = null
	var pad_index := 0
	var pilot := {"pad": "apron"}

	func launch() -> void:
		page = "flight"

	func resume() -> void:
		page = "flight"

	func notify(_msg: String) -> void:
		pass


static func _ray_hits_triangle(orig: Vector3, dir: Vector3, max_t: float, v0: Vector3, v1: Vector3, v2: Vector3) -> bool:
	var e1 := v1 - v0
	var e2 := v2 - v0
	var h := dir.cross(e2)
	var a := e1.dot(h)
	if absf(a) < 1e-7:
		return false
	var f := 1.0 / a
	var s := orig - v0
	var u := f * s.dot(h)
	if u < 0.0 or u > 1.0:
		return false
	var q := s.cross(e1)
	var v := f * dir.dot(q)
	if v < 0.0 or u + v > 1.0:
		return false
	var t := f * e2.dot(q)
	return t >= 0.0 and t <= max_t


static func _segment_hits_surface(p0: Vector3, p1: Vector3, surf: Dictionary) -> bool:
	var seg := p1 - p0
	var length := seg.length()
	if length < 1e-6:
		return false
	var dir := seg / length
	var pos: PackedVector3Array = surf.pos
	var idx: PackedInt32Array = surf.idx
	var i := 0
	while i + 2 < idx.size():
		if _ray_hits_triangle(p0, dir, length, pos[idx[i]], pos[idx[i + 1]], pos[idx[i + 2]]):
			return true
		i += 3
	return false


func _test_gate_collision_geometry_and_world_rebuild() -> void:
	var c = Course.from_dict({
		"schema_version": 1,
		"id": "custom.northbank.collision-test.v1",
		"name": "Collision Test",
		"map": "Northbank",
		"location": 0,
		"pad_id": "apron",
		"laps": 1,
		"closed": true,
		"gates": [
			Course.make_gate(0, Vector3(0.0, 5.0, 40.0), 0.0, "standard"),
			Course.make_gate(1, Vector3(0.0, 12.0, 0.0), 0.0, "dive", -45.0),
			Course.make_gate(2, Vector3(36.0, 5.0, 0.0), 135.0, "flag"),
		],
	})
	check(c.is_valid(), "collision test course valid")

	var surfaces := GateRenderer.build_collision_surfaces(c)
	check(surfaces.size() == 3, "collision surfaces generated for all 3 gate types")
	for si in surfaces.size():
		var surf: Dictionary = surfaces[si]
		var verts: PackedVector3Array = surf.pos
		var idxs: PackedInt32Array = surf.idx
		check(verts.size() > 0 and idxs.size() > 0 and idxs.size() % 3 == 0, "surface %d has valid non-zero triangle indices" % si)
		var all_ok := true
		for v in verts:
			if not v.is_finite():
				all_ok = false
		for k in idxs:
			if k < 0 or k >= verts.size():
				all_ok = false
		check(all_ok, "surface %d vertices finite and indices in bounds" % si)

	# Standard gate (index 0): frame hits, interior center unobstructed
	var std_surf: Dictionary = surfaces[0]
	check(not _segment_hits_surface(Vector3(0.0, 5.0, 43.0), Vector3(0.0, 5.0, 37.0), std_surf), "standard gate interior center is unobstructed")
	check(_segment_hits_surface(Vector3(-3.0, 5.0, 43.0), Vector3(-3.0, 5.0, 37.0), std_surf), "standard gate left post collides")
	check(_segment_hits_surface(Vector3(3.0, 5.0, 43.0), Vector3(3.0, 5.0, 37.0), std_surf), "standard gate right post collides")
	check(_segment_hits_surface(Vector3(0.0, 7.4, 43.0), Vector3(0.0, 7.4, 37.0), std_surf), "standard gate top crossbar collides")

	# Dive gate (index 1): perimeter rails & corner struts hit, vertical dive opening unobstructed
	var dive_g: Dictionary = c.gates[1]
	var dive_b := Course.gate_basis(dive_g)
	var dive_c: Vector3 = dive_g.position
	var dive_surf: Dictionary = surfaces[1]
	check(not _segment_hits_surface(dive_c - dive_b.forward * 4.0, dive_c + dive_b.forward * 4.0, dive_surf), "dive gate interior opening is unobstructed")
	check(_segment_hits_surface(dive_c - dive_b.right * 3.2 - dive_b.forward * 3.0, dive_c - dive_b.right * 3.2 + dive_b.forward * 3.0, dive_surf), "dive gate left rail collides")
	check(_segment_hits_surface(dive_c + dive_b.right * 3.2 - dive_b.forward * 3.0, dive_c + dive_b.right * 3.2 + dive_b.forward * 3.0, dive_surf), "dive gate right rail collides")
	check(_segment_hits_surface(dive_c + dive_b.up * 3.2 - dive_b.forward * 3.0, dive_c + dive_b.up * 3.2 + dive_b.forward * 3.0, dive_surf), "dive gate top rail collides")
	check(_segment_hits_surface(dive_c - dive_b.up * 3.2 - dive_b.forward * 3.0, dive_c - dive_b.up * 3.2 + dive_b.forward * 3.0, dive_surf), "dive gate bottom rail collides")
	var strut_pt: Vector3 = dive_c + dive_b.right * 3.2 + dive_b.up * 3.2 + dive_b.forward * 0.55
	check(_segment_hits_surface(strut_pt - dive_b.right * 1.5, strut_pt + dive_b.right * 1.5, dive_surf), "dive gate corner support strut collides")

	# Flag gate (index 2): vertical mast hits, outside turn airspace unobstructed
	var flag_g: Dictionary = c.gates[2]
	var flag_b := Course.gate_basis(flag_g)
	var flag_c: Vector3 = flag_g.position
	var flag_out_sign := Course.flag_outside_sign(c.gates, 2, c.closed)
	var flag_surf: Dictionary = surfaces[2]
	check(_segment_hits_surface(flag_c - flag_b.forward * 3.0, flag_c + flag_b.forward * 3.0, flag_surf), "flag gate vertical flagpole collides")
	var outside_pt: Vector3 = flag_c + flag_b.right * (flag_out_sign * 2.5)
	check(not _segment_hits_surface(outside_pt - flag_b.forward * 3.0, outside_pt + flag_b.forward * 3.0, flag_surf), "flag gate outside turn airspace is unobstructed")

	# Godot StaticBody3D + CollisionShape3D parity on rendered gates
	var renderer := GateRenderer.new()
	root.add_child(renderer)
	renderer.rebuild(c)
	for i in c.gates.size():
		var gnode: Node3D = renderer.get_child(i)
		var body := gnode.get_node_or_null("FrameCollision")
		check(body is StaticBody3D, "gate %d has StaticBody3D FrameCollision" % i)
		var expected_boxes := GateRenderer.gate_collider_boxes(c.gates[i], flag_out_sign if i == 2 else 1.0).size()
		check(body != null and body.get_child_count() == expected_boxes, "gate %d has %d CollisionShape3D children" % [i, expected_boxes])
		if body != null and body.get_child_count() > 0:
			var first_shape = body.get_child(0)
			check(first_shape is CollisionShape3D and first_shape.shape is BoxShape3D, "gate %d collider uses BoxShape3D" % i)
	renderer.clear()
	renderer.queue_free()

	# World.rebuild_collision + RaceController lifecycle wiring
	var world := World.new()
	var base_verts := PackedVector3Array([Vector3(-50, 0, -50), Vector3(50, 0, -50), Vector3(50, 0, 50), Vector3(-50, 0, 50)])
	var base_idx := PackedInt32Array([0, 1, 2, 0, 2, 3])
	world._base_solids = [{"pos": base_verts, "idx": base_idx, "solid": 6}]
	world.solids = 2
	var mock_core := MockCollisionCore.new()
	mock_core.active_tris = 2

	var with_gates := world.rebuild_collision(mock_core, surfaces)
	check(with_gates > 2 and world.solids == with_gates and mock_core.active_tris == with_gates, "World.rebuild_collision bakes base + gate triangles")
	var bad_res := world.rebuild_collision(mock_core, [{"pos": PackedVector3Array([Vector3(NAN, 0, 0)]), "idx": PackedInt32Array([0, 0, 0])}])
	check(bad_res == -1 and mock_core.active_tris == with_gates and mock_core.finish_false_calls >= 1, "failed rebuild_collision leaves active collision untouched")
	var restored := world.rebuild_collision(mock_core, [])
	check(restored == 2 and world.solids == 2 and mock_core.active_tris == 2, "World.rebuild_collision([]) restores base map collision")

	var csim := CollisionSim.new()
	csim.site = world
	csim.core = mock_core
	var ctrl := RaceController.new()
	ctrl.sim = csim
	check(ctrl.start_race(c), "RaceController.start_race succeeds with collision world")
	check(mock_core.active_tris > 2, "start_race installs gate collision triangles")
	check(ctrl.open_editor(c), "RaceController.open_editor succeeds")
	var calls_before := mock_core.begin_calls
	ctrl.editor.nudge_position(1.0, 0.0)
	ctrl._refresh_editor()
	check(mock_core.begin_calls > calls_before and mock_core.active_tris > 2, "editing a gate rebuilds collision")
	ctrl.press("race/clear")
	check(mock_core.active_tris == 2, "clearing race restores base map collision")
	check(ctrl.start_race(c) and mock_core.active_tris > 2, "re-starting race installs gate collision again")
	ctrl.location_changed()
	check(mock_core.active_tris == 2, "location_changed restores base collision when world persists")

	csim.shade.free()
	csim.glyphs.free()
	world.free()


func _test_cleared_gate_visual_state_and_lap_reset() -> void:
	var c = Course.from_dict({
		"schema_version": 1,
		"id": "custom.northbank.cleared-test.v1",
		"name": "Cleared Visual Test",
		"map": "Northbank",
		"location": 0,
		"pad_id": "apron",
		"laps": 2,
		"closed": true,
		"gates": [
			Course.make_gate(0, Vector3(0.0, 5.0, 40.0), 0.0, "standard"),
			Course.make_gate(1, Vector3(0.0, 5.0, 10.0), 0.0, "standard"),
			Course.make_gate(2, Vector3(24.0, 5.0, 25.0), 180.0, "standard"),
		],
	})
	var lp := RaceLoop.new()
	var renderer := GateRenderer.new()
	root.add_child(renderer)
	renderer.rebuild(c)
	check(lp.begin(c, "freestyle5", true), "cleared test race begins")
	renderer.update_highlight(lp.next_gate, lp.missed_gate, -1, lp.cleared_gates)
	check(not lp.is_gate_cleared(0) and not lp.is_gate_cleared(1) and not lp.is_gate_cleared(2), "all gates start uncleared")
	check(renderer.gate_visual_state(0) == "active" and renderer.gate_visual_state(1) == "next" and renderer.gate_visual_state(2) == "idle", "initial gate highlight states")

	# Pass Gate 0 (holeshot -> begins Lap 1)
	lp.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -20.0), true)
	lp.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -20.0), true)
	renderer.update_highlight(lp.next_gate, lp.missed_gate, -1, lp.cleared_gates)
	check(lp.next_gate == 1 and not lp.is_gate_cleared(1), "after holeshot next gate is 1 and uncleared")

	# Pass Gate 1 -> Gate 1 enters distinct cleared state
	lp.step(0.1, Vector3(0.0, 5.0, 12.0), Vector3(0.0, 0.0, -20.0), true)
	lp.step(0.1, Vector3(0.0, 5.0, 8.0), Vector3(0.0, 0.0, -20.0), true)
	renderer.update_highlight(lp.next_gate, lp.missed_gate, -1, lp.cleared_gates)
	check(lp.is_gate_cleared(1) and not lp.is_gate_cleared(2), "Gate 1 marked cleared on current lap")
	check(renderer.gate_visual_state(1) == "cleared" and renderer.gate_visual_state(2) == "active", "Gate 1 visually cleared while Gate 2 is active")
	var mat1 := renderer.gate_material(1)
	var mat2 := renderer.gate_material(2)
	check(mat1.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and mat1.albedo_color.a < 0.5, "cleared gate material is dimmed and translucent")
	check(mat1.albedo_color != GateRenderer.COLOR_IDLE and mat1.albedo_color != GateRenderer.COLOR_ACTIVE, "cleared gate tint distinct from idle and active")
	check(mat2.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat2.albedo_color == GateRenderer.COLOR_ACTIVE, "active gate stays opaque and bright")

	# Pass Gate 2 -> Gates 1 and 2 cleared, Gate 0 active (Start/Finish)
	lp.step(0.1, Vector3(24.0, 5.0, 23.0), Vector3(0.0, 0.0, 20.0), true)
	lp.step(0.1, Vector3(24.0, 5.0, 27.0), Vector3(0.0, 0.0, 20.0), true)
	renderer.update_highlight(lp.next_gate, lp.missed_gate, -1, lp.cleared_gates)
	check(lp.is_gate_cleared(1) and lp.is_gate_cleared(2) and lp.next_gate == 0, "Gates 1 & 2 cleared before Start/Finish")
	check(renderer.gate_visual_state(1) == "cleared" and renderer.gate_visual_state(2) == "cleared" and renderer.gate_visual_state(0) == "active", "both cleared gates stay dimmed until lap reset")

	# Cross Gate 0 to start Lap 2 -> all cleared gates reset cleanly to uncleared
	lp.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -20.0), true)
	var lap_ev := lp.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -20.0), true)
	renderer.update_highlight(lp.next_gate, lp.missed_gate, -1, lp.cleared_gates)
	check(lap_ev.lap_completed == 1 and lp.current_lap == 2, "crossed Start/Finish into Lap 2")
	check(not lp.is_gate_cleared(0) and not lp.is_gate_cleared(1) and not lp.is_gate_cleared(2), "cleared_gates reset on new lap")
	check(renderer.gate_visual_state(1) == "active" and renderer.gate_visual_state(2) == "next" and renderer.gate_visual_state(0) == "idle", "all gates visually reset to uncleared with new lap next gate active")
	check(renderer.gate_material(2).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "reset gate material returns to opaque")

	renderer.clear()
	renderer.queue_free()


func _test_directional_cues_and_sharp_turn_arrows() -> void:
	var nb = StockCourses.by_id("kiln.stock.northbank.apron-circuit.v1")
	check(nb != null, "Northbank stock course loaded for cue check")
	var renderer := GateRenderer.new()
	root.add_child(renderer)
	renderer.rebuild(nb)

	# Verify front EntryCue (+Z) vs back BackCue (-Z) on all directional gates
	for i in nb.gates.size():
		var g: Dictionary = nb.gates[i]
		var gnode: Node3D = renderer.get_child(i)
		if g.type in ["standard", "dive"]:
			var entry_node := gnode.get_node_or_null("EntryCue")
			var back_node := gnode.get_node_or_null("BackCue")
			check(entry_node != null and entry_node.get_child_count() >= 6, "gate %d has front EntryCue geometry" % i)
			check(back_node != null and back_node.get_child_count() >= 3, "gate %d has back BackCue geometry" % i)
			if entry_node != null and back_node != null:
				var e_first: Node3D = entry_node.get_child(0)
				var b_first: Node3D = back_node.get_child(0)
				check(e_first.position.z > 0.0 and b_first.position.z < 0.0, "gate %d EntryCue is on front (+Z) and BackCue is on back (-Z)" % i)
		elif g.type == "flag":
			check(gnode.get_node_or_null("OutsideCue") != null and gnode.get_node_or_null("InsideCue") != null, "flag gate %d has OutsideCue and InsideCue" % i)

	# Verify sharp-turn next-gate arrow on Northbank Gate 2 (Silo Entry -> East Chute Dive)
	var nb_turn2 := Course.gate_turn_info(nb.gates, 2, nb.closed)
	check(nb_turn2.sharp and nb_turn2.turn_deg > 40.0, "Northbank Gate 2 detected as sharp right turn (%.1f deg)" % nb_turn2.turn_deg)
	check(renderer.has_turn_arrow(2), "Northbank Gate 2 renders 3D TurnArrow")
	var to_g3: Vector3 = nb.gates[3].position - nb.gates[2].position
	var to_g3_h := Vector3(to_g3.x, 0.0, to_g3.z).normalized()
	var arrow2_dir := renderer.turn_arrow_world_dir(2)
	var arrow2_h := Vector3(arrow2_dir.x, 0.0, arrow2_dir.z).normalized()
	check(arrow2_h.dot(to_g3_h) > 0.92, "Northbank Gate 2 TurnArrow points toward Gate 3")
	check(not renderer.has_turn_arrow(7), "Northbank Gate 7 gentle straight return has no TurnArrow")

	# Synthetic 90-degree sharp turn vs straight course
	var sharp_course = Course.from_dict({
		"schema_version": 1,
		"id": "custom.northbank.sharp-turn.v1",
		"name": "Sharp Turn Test",
		"map": "Northbank",
		"location": 0,
		"pad_id": "apron",
		"laps": 1,
		"closed": false,
		"gates": [
			Course.make_gate(0, Vector3(0.0, 5.0, 40.0), 0.0, "standard"),
			Course.make_gate(1, Vector3(0.0, 5.0, 0.0), 0.0, "standard"),
			Course.make_gate(2, Vector3(40.0, 5.0, 0.0), 90.0, "standard"),
		],
	})
	renderer.rebuild(sharp_course)
	check(not renderer.has_turn_arrow(0), "straight Gate 0 has no TurnArrow")
	check(renderer.has_turn_arrow(1), "90-deg corner Gate 1 displays TurnArrow")
	var dir1 := renderer.turn_arrow_world_dir(1)
	check(dir1.dot(Vector3(1.0, 0.0, 0.0)) > 0.95, "90-deg corner TurnArrow points East (+X) toward Gate 2")
	check(not renderer.has_turn_arrow(2), "final gate of open course has no TurnArrow")

	renderer.clear()
	renderer.queue_free()


func _test_flag_inside_apex_and_outside_rounding() -> void:
	# Verify all stock course flag gates sit at real turn apexes and enforce outside rounding
	for c in StockCourses.all():
		var flag_count := 0
		for i in c.gates.size():
			var g: Dictionary = c.gates[i]
			if g.type != "flag":
				continue
			flag_count += 1
			var inward := Course.flag_inward_dir(c.gates, i, c.closed)
			var out_sign := Course.flag_outside_sign(c.gates, i, c.closed)
			check(inward.length() > 0.9 and absf(out_sign) >= 0.5, "%s/%s sits on a defined turn apex" % [c.id, g.id])
			var b := Course.gate_basis(g)
			var center: Vector3 = g.position
			var out_center: Vector3 = center + b.right * (out_sign * 2.5)
			var in_center: Vector3 = center - b.right * (out_sign * 2.5)
			var out_hit := RaceLoop.check_gate_crossing(g, out_center - b.forward * 2.0, out_center + b.forward * 2.0, b.forward * 15.0, out_sign)
			var in_hit := RaceLoop.check_gate_crossing(g, in_center - b.forward * 2.0, in_center + b.forward * 2.0, b.forward * 15.0, out_sign)
			check(out_hit.crossed and out_hit.forward and out_hit.inside, "%s/%s accepts outside-edge rounding" % [c.id, g.id])
			check(in_hit.crossed and in_hit.forward and not in_hit.inside, "%s/%s rejects inside-apex shortcut" % [c.id, g.id])
		check(flag_count >= 1, "%s includes at least one flag gate" % c.id)

	# Full RaceLoop step test on a 90-deg right-turn inside-apex flag course
	var apex_course = Course.from_dict({
		"schema_version": 1,
		"id": "custom.northbank.flag-apex.v1",
		"name": "Flag Apex Test",
		"map": "Northbank",
		"location": 0,
		"pad_id": "apron",
		"laps": 1,
		"closed": false,
		"gates": [
			Course.make_gate(0, Vector3(0.0, 5.0, 40.0), 0.0, "standard"),
			Course.make_gate(1, Vector3(4.0, 5.0, 4.0), 45.0, "flag"),
			Course.make_gate(2, Vector3(40.0, 5.0, 0.0), 90.0, "standard"),
		],
	})
	var out_sign := Course.flag_outside_sign(apex_course.gates, 1, false)
	check(out_sign < 0.0, "right-turn flag outside side is -right (left of gate)")
	var lp := RaceLoop.new()
	lp.begin(apex_course, "freestyle5", true)
	# Pass Gate 0
	lp.step(0.1, Vector3(0.0, 5.0, 42.0), Vector3(0.0, 0.0, -20.0), true)
	var g0 := lp.step(0.1, Vector3(0.0, 5.0, 38.0), Vector3(0.0, 0.0, -20.0), true)
	check(g0.passed == 0 and lp.next_gate == 1, "flag apex test advances to flag gate 1")

	var fg: Dictionary = apex_course.gates[1]
	var fb := Course.gate_basis(fg)
	# Attempt inside-apex shortcut (+right side for a right turn) -> must be rejected and flagged missed
	var inside_pt: Vector3 = fg.position + fb.right * 2.5
	lp.step(0.1, inside_pt - fb.forward * 2.0, fb.forward * 18.0, true)
	var cut_ev := lp.step(0.1, inside_pt + fb.forward * 2.0, fb.forward * 18.0, true)
	check(cut_ev.passed == -1 and cut_ev.missed == 1 and lp.next_gate == 1, "RaceLoop rejects inside-apex flag shortcut and flags missed")

	# Round outside edge (-right side for a right turn) -> must pass cleanly
	var outside_pt: Vector3 = fg.position - fb.right * 2.5
	lp.step(0.1, outside_pt - fb.forward * 2.0, fb.forward * 18.0, true)
	var round_ev := lp.step(0.1, outside_pt + fb.forward * 2.0, fb.forward * 18.0, true)
	check(round_ev.passed == 1 and lp.missed_gate == -1 and lp.next_gate == 2, "RaceLoop accepts outside-edge flag rounding")


class MouseWorld:
	const NAMES := ["Northbank Works", "Tideway Docks", "Red Mesa", "Meridian Plaza", "Violet City", "Estuary Quays"]


class PagedRace extends "res://race/RaceController.gd":
	var fixture: Array = []

	func available_courses() -> Array:
		return fixture


class MouseDeck extends RefCounted:
	var pointer := Vector2(-1, -1)
	var targets: Array = []
	var w := 1920.0
	var h := 1080.0
	var sim
	var LIME := Color("fff1dd")
	var WHITE := Color("fffaf6")
	var MUTED := Color("e4dbd6")
	var HEAD = null
	var MONO = null
	var BOLD = null
	var BODY = null

	func tile(_x, _y, _wi, _he, _c = Color.BLACK) -> void:
		pass

	func marker(_x, _y, _text, _color = Color.WHITE) -> void:
		pass

	func label(_value, _x, _y, _px = 21, _color = Color.WHITE, _font = null, _align = 0, _limit = 0.0) -> void:
		pass

	func surface(_rect, _c, _radius) -> void:
		pass

	func hit(x, y, wi, he, id) -> bool:
		var rect := Rect2(x, y, wi, he)
		targets.append([rect, id])
		return rect.has_point(pointer)

	func button(x, y, wi, he, id, _text, _em = false, disabled = false) -> void:
		if not disabled:
			hit(x, y, wi, he, id)

	func activate(p: Vector2) -> void:
		for i in range(targets.size() - 1, -1, -1):
			if targets[i][0].has_point(p):
				sim.action(targets[i][1])
				return

	func queue_redraw() -> void:
		pass

	func center_of(id: String) -> Vector2:
		for t in targets:
			if t[1] == id:
				return t[0].get_center()
		return Vector2(-1, -1)


class MouseSim extends RefCounted:
	var deck
	var page := "home"
	var location := 0
	var aircraft := {}
	var shade := ColorRect.new()
	var glyphs := TextureRect.new()
	var World = MouseWorld
	var launched := false
	var site = null
	var practice = null
	var camera = null
	var race

	func action(id: String) -> void:
		if race and race.panel != "":
			race.press(id)

	func launch() -> void:
		launched = true
		page = "flight"

	func pause_flight() -> void:
		page = "pause"

	func dispose() -> void:
		# The controller and deck point back to this RefCounted fixture.
		race = null
		deck = null
		shade.free()
		glyphs.free()


func _mouse_motion(pos: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	return ev


func _mouse_button(pos: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.pressed = pressed
	ev.button_index = button
	return ev


func _paint_race(ctrl, deck) -> void:
	deck.targets.clear()
	ctrl.draw(deck)


func _click_race(ctrl, deck, id: String) -> bool:
	_paint_race(ctrl, deck)
	var pos: Vector2 = deck.center_of(id)
	if pos.x < 0.0:
		return false
	ctrl.input(_mouse_motion(pos))
	ctrl.input(_mouse_button(pos, true))
	ctrl.input(_mouse_button(pos, false))
	return true


func _test_race_menu_mouse() -> void:
	var deck := MouseDeck.new()
	var sim := MouseSim.new()
	sim.deck = deck
	deck.sim = sim
	var ctrl = RaceController.new()
	ctrl.sim = sim
	ctrl._sync_default_course()
	sim.race = ctrl
	ctrl.panel = "hub"
	ctrl._sync_default_course()
	check(ctrl.selected_course != null, "mouse fixture has a selected course")

	_paint_race(ctrl, deck)
	var start_pos: Vector2 = deck.center_of("race/start")
	check(start_pos.x >= 0.0, "hub draws race/start hit target")
	check(deck.center_of("race/edit").x >= 0.0, "hub draws race/edit hit target")
	check(deck.center_of("race/export").x >= 0.0, "hub draws race/export hit target")
	check(deck.center_of("race/close").x >= 0.0, "hub draws race/close hit target")
	check(deck.center_of("race/build_start").x >= 0.0, "hub draws race/build_start hit target")

	var hover := Vector2(start_pos.x + 3.0, start_pos.y + 2.0)
	ctrl.input(_mouse_motion(hover))
	check(deck.pointer == hover, "mouse motion forwards to deck.pointer")

	deck.pointer = Vector2(-1, -1)
	ctrl.input(_mouse_button(start_pos, false))
	check(deck.pointer == start_pos, "left-button release updates deck.pointer")
	check(ctrl.panel == "hub" and ctrl.mode == "off", "left-button release does not activate a race button")

	ctrl.input(_mouse_button(start_pos, true, MOUSE_BUTTON_RIGHT))
	check(ctrl.panel == "hub" and ctrl.mode == "off", "right click does not activate a race button")

	check(_click_race(ctrl, deck, "race/export"), "click race/export hits its target")
	check(ctrl.message.begins_with("Saved JSON:"), "clicking race/export saves the selected course (" + ctrl.message + ")")
	check(ctrl.panel == "hub", "export leaves the race hub open")

	check(_click_race(ctrl, deck, "race/edit"), "click race/edit hits its target")
	check(ctrl.panel == "editor", "clicking race/edit opens Review & Nudge")

	_paint_race(ctrl, deck)
	check(deck.center_of("race/ed/close").x >= 0.0, "editor draws race/ed/close hit target")
	check(_click_race(ctrl, deck, "race/ed/close"), "click race/ed/close hits its target")
	check(ctrl.panel == "hub", "clicking race/ed/close returns to the hub")

	check(_click_race(ctrl, deck, "race/start"), "click race/start hits its target")
	check(ctrl.mode == "race" and ctrl.panel == "" and sim.launched, "clicking race/start starts the race")

	ctrl.panel = "hub"
	ctrl.mode = "off"
	sim.page = "home"
	sim.launched = false
	check(_click_race(ctrl, deck, "race/close"), "click race/close hits its target")
	check(ctrl.panel == "", "clicking race/close closes the race menu")

	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	ctrl.panel = "hub"
	ctrl.input(esc)
	check(ctrl.panel == "", "Escape still closes the race menu after the mouse fix")

	sim.dispose()


func _test_course_paging() -> void:
	var deck := MouseDeck.new()
	var sim := MouseSim.new()
	sim.deck = deck
	deck.sim = sim
	var ctrl := PagedRace.new()
	ctrl.sim = sim
	sim.race = ctrl
	var stock = StockCourses.by_id("kiln.stock.northbank.apron-circuit.v1")
	for i in 14:
		var course = stock.duplicate_course()
		course.id = "custom.northbank.paging-%02d.v1" % i
		course.name = "Paging course %02d" % i
		ctrl.fixture.append(course)
	ctrl.show()
	_paint_race(ctrl, deck)
	check(deck.center_of("race/select/5").x >= 0 and deck.center_of("race/select/6").x < 0,
		"first page shows six courses")
	check(deck.center_of("race/page/prev").x < 0, "first page has no previous action")
	check(_click_race(ctrl, deck, "race/page/next"), "advance to second page")
	check(ctrl.course_page == 1 and ctrl.selected_course.id == ctrl.fixture[6].id,
		"seventh course becomes visible and selected")
	check(_click_race(ctrl, deck, "race/select/8"), "select course on second page")
	ctrl.close()
	ctrl.show()
	_paint_race(ctrl, deck)
	check(ctrl.course_page == 1 and deck.center_of("race/select/8").x >= 0,
		"reopen on selected course page")
	check(_click_race(ctrl, deck, "race/page/next"), "advance to final page")
	check(_click_race(ctrl, deck, "race/select/13"), "select final course")
	ctrl.close()
	ctrl.show()
	_paint_race(ctrl, deck)
	check(ctrl.course_page == 2 and ctrl.selected_course.id == ctrl.fixture[13].id and
		deck.center_of("race/select/13").x >= 0, "final course restored on reopen")
	check(deck.center_of("race/page/next").x < 0, "last page has no next action")
	check(_click_race(ctrl, deck, "race/page/prev") and ctrl.course_page == 1,
		"previous returns to second page")
	sim.dispose()


func _test_stock_export_identity() -> void:
	var stock = StockCourses.by_id("kiln.stock.northbank.apron-circuit.v1")
	var first := Course.save_custom(stock)
	check(first.ok and first.id != stock.id and stock.stock, "stock export gets a separate ID")
	var again := Course.save_custom(stock)
	check(again.ok and again.id == first.id, "repeated export reuses identical copy")
	var edited = Course.load_custom(first.id)
	edited.name = "Edited export"
	check(Course.save_custom(edited).ok, "edit synthetic exported copy")
	var second := Course.save_custom(stock)
	check(second.ok and second.id != first.id, "export does not overwrite edited copy")
	check(Course.load_custom(first.id).name == "Edited export", "edited copy preserved")
	var repeated := Course.save_custom(stock)
	check(repeated.ok and repeated.id == second.id, "repeat reuses alternate ID")
	# Simulate the old stock-ID export. Listing must not modify its file.
	var legacy_path: String = "user://" + Course.FOLDER + "/" + stock.id + ".json"
	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	check(file != null, "create legacy synthetic export")
	if file:
		file.store_string(stock.to_json())
		file.close()
		var before := FileAccess.get_file_as_string(legacy_path)
		var seen := {}
		for course in Course.list_custom(0):
			check(course.id != stock.id and not seen.has(course.id), "custom IDs are unique")
			seen[course.id] = true
		check(seen.has(first.id) and seen.has(second.id), "both exports remain listed")
		check(FileAccess.get_file_as_string(legacy_path) == before, "legacy file unchanged")
		Course.delete_custom(stock.id)
	Course.delete_custom(first.id)
	Course.delete_custom(second.id)


func _test_export_page_reopen() -> void:
	var stock = StockCourses.by_id("kiln.stock.northbank.apron-circuit.v1")
	var ids := []
	for i in 7:
		var custom = stock.duplicate_course()
		custom.stock = false
		custom.id = "custom.northbank.paging-export-%02d.v1" % i
		custom.name = "Paging export fixture %02d" % i
		check(Course.save_custom(custom).ok, "save synthetic paging course")
		ids.append(custom.id)
	var sim := MouseSim.new()
	var ctrl := RaceController.new()
	ctrl.sim = sim
	ctrl.show()
	ctrl.press("race/export")
	check(ctrl.message.begins_with("Saved JSON:"), "export stock through race hub")
	var exported_id := ""
	var index := -1
	var courses := ctrl.available_courses()
	for i in courses.size():
		if courses[i].id != stock.id and courses[i].name == stock.name:
			exported_id = courses[i].id
			index = i
			break
	check(index >= 6, "export appears beyond first page")
	if index >= 0:
		ctrl.press("race/select/%d" % index)
		ctrl.close()
		ctrl.show()
		check(ctrl.selected_course.id == exported_id and ctrl.course_page == floori(float(index) / 6),
			"exported course selected on its page after reopening")
		Course.delete_custom(exported_id)
	for id in ids:
		Course.delete_custom(id)
	sim.dispose()


func _initialize() -> void:
	# This suite writes legacy names as well as synthetic courses and personal
	# bests. Never replace a pilot's export when rerunning the fixture.
	var user := DirAccess.open("user://")
	if DisplayServer.get_name() != "headless" or user == null:
		printerr("RaceCheck requires an isolated headless profile.")
		quit(2)
		return
	for folder in [Course.FOLDER, RaceLoop.RECORDS_FOLDER]:
		if user.is_link(folder) or user.file_exists(folder) or user.dir_exists(folder):
			printerr("RaceCheck requires a fresh profile without courses or records.")
			quit(2)
			return
	_test_stock_courses()
	_test_course_json_and_store()
	_test_fly_to_build_spline()
	_test_review_and_nudge()
	_test_race_loop_and_pb_ghost()
	_test_gate_collision_geometry_and_world_rebuild()
	_test_cleared_gate_visual_state_and_lap_reset()
	_test_directional_cues_and_sharp_turn_arrows()
	_test_flag_inside_apex_and_outside_rounding()
	_test_race_menu_mouse()
	_test_course_paging()
	_test_stock_export_identity()
	_test_export_page_reopen()
	print("RACE_CHECK checks=%d failed=%d" % [checks, failed])
	quit(0 if failed == 0 else 1)
