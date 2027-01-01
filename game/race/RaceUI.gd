extends RefCounted
## Draws the Race & Track Creator panel (course picker, Fly-to-Build, Review &
## Nudge) and the live Race HUD (3-2-1 countdown, split/lap timer, missed gate).

const Course := preload("res://race/Course.gd")
const RaceLoop := preload("res://race/RaceLoop.gd")
const COURSES_PER_PAGE := 6


func draw_panel(ctrl, d) -> void:
	var w: float = d.w
	var h: float = d.h
	d.tile(0, 0, w, h, Color("070c0ee6") if ctrl.panel != "editor" else Color("070c0e66"))
	if ctrl.panel == "editor":
		_draw_editor(ctrl, d)
	else:
		_draw_hub(ctrl, d)


func _draw_hub(ctrl, d) -> void:
	var w: float = d.w
	var h: float = d.h
	var x := maxf(64.0, w * 0.5 - 460.0)
	var pw := minf(920.0, w - 128.0)
	var y := 64.0
	d.marker(x, y, "RACE MODES   /   FLY-TO-BUILD TRACK CREATOR")
	d.label(ctrl.sim.World.NAMES[ctrl.sim.location], x - 2, y + 58, 54, d.WHITE, d.HEAD)
	d.button(x + pw - 148, y + 10, 148, 46, "race/close", "Close · Esc")

	if ctrl.lobby:
		d.label(ctrl.message, x, y + 128, 22, d.LIME, d.BOLD, 0, pw)
		d.label(ctrl.selected_course.name + "   /   " + ctrl.active_class_id(), x, y + 168, 20, d.WHITE, d.MONO, 0, pw)
		return

	var list_y := y + 86.0
	var courses: Array = ctrl.available_courses()
	d.label("COURSES ON THIS MAP (%d)" % courses.size(), x, list_y, 17, d.MUTED, d.MONO)
	list_y += 18.0
	var row_h := 54.0
	var first: int = ctrl.course_page * COURSES_PER_PAGE
	var max_rows := mini(maxi(courses.size() - first, 0), COURSES_PER_PAGE)
	for row in max_rows:
		var i := first + row
		var c = courses[i]
		var sel: bool = ctrl.selected_course != null and ctrl.selected_course.id == c.id
		var ry := list_y + row * (row_h + 8.0)
		d.surface(Rect2(x, ry, pw * 0.58, row_h), Color("a8ff3e24") if sel else Color("ffffff12"), 12)
		if d.hit(x, ry, pw * 0.58, row_h, "race/select/%d" % i):
			d.tile(x, ry, 4, row_h, d.LIME)
		elif sel:
			d.tile(x, ry, 4, row_h, d.LIME)
		var tag := "STOCK" if c.stock else "CUSTOM"
		d.label("%s   [%s]" % [c.name, tag], x + 16, ry + 24, 20, d.LIME if sel else d.WHITE, d.BOLD, 0, pw * 0.54)
		var pb := RaceLoop.load_pb(c.map_key, c.id, ctrl.active_class_id())
		var pb_txt := "PB " + RaceLoop.format_time_ms(float(pb.get("total_time_ms", -1.0))) if not pb.is_empty() else "No PB yet"
		d.label("%d gates · %d laps · %s · %s" % [c.gates.size(), c.laps, c.pad_id, pb_txt], x + 16, ry + 45, 15, d.MUTED, d.MONO, 0, pw * 0.54)

	var pages := maxi(1, ceili(float(courses.size()) / COURSES_PER_PAGE))
	if pages > 1:
		var py := list_y + COURSES_PER_PAGE * (row_h + 8.0) + 2.0
		d.button(x, py, 116, 38, "race/page/prev", "Previous", false, ctrl.course_page == 0)
		d.label("%d / %d" % [ctrl.course_page + 1, pages], x + 175, py + 25, 16, d.MUTED, d.MONO, 1)
		d.button(x + 234, py, 116, 38, "race/page/next", "Next", false, ctrl.course_page >= pages - 1)

	# Right action column
	var rx := x + pw * 0.61
	var rw := pw * 0.39
	var ay := list_y
	d.button(rx, ay, rw, 56, "race/start", "Start Race (3-2-1)", true, ctrl.selected_course == null)
	ay += 68.0
	if ctrl.builder.recording_active:
		d.button(rx, ay, rw, 52, "race/build_finish", "Stop & Auto-Generate Gates", true)
	else:
		d.button(rx, ay, rw, 52, "race/build_start", "Fly-to-Build: Record Track")
	ay += 64.0
	d.button(rx, ay, rw, 48, "race/edit", "Review & Nudge Gates", false, ctrl.selected_course == null)
	ay += 58.0
	d.button(rx, ay, rw, 48, "race/export", "Save / Export Course JSON", false, ctrl.selected_course == null)
	ay += 58.0
	if ctrl.mode != "off":
		d.button(rx, ay, rw, 44, "race/clear", "Exit Active Race")
	elif ctrl.sim.page == "home" and OS.has_feature("pc"):
		var disabled: bool = not ctrl.selected_course or not ctrl.selected_course.stock
		var half := (rw - 8.0) * 0.5
		d.button(rx, ay, half, 44, "race/host", "Host local", false, disabled)
		d.button(rx + half + 8, ay, half, 44, "race/join", "Join local", false, disabled)

	if not ctrl.message.is_empty():
		d.tile(x, h - 78, pw, 42, Color("0a1417e0"))
		d.tile(x, h - 78, 4, 42, d.LIME)
		d.label(ctrl.message, x + 16, h - 51, 18, d.WHITE, d.BODY, 0, pw - 32)


func _draw_editor(ctrl, d) -> void:
	var w: float = d.w
	var h: float = d.h
	var ed = ctrl.editor
	var g: Dictionary = ed.current_gate()
	var x := 36.0
	var pw := 396.0
	d.surface(Rect2(x, 32, pw, h - 64), Color("0a1114e6"), 16)
	d.marker(x + 18, 62, "REVIEW & NUDGE   /   G TO STEP")
	d.label(ed.course.name if ed.has_course() else "Track Editor", x + 18, 102, 30, d.WHITE, d.HEAD, 0, pw - 36)
	if not g.is_empty():
		var p: Vector3 = g.position
		d.label("Gate %02d / %02d  ·  %s" % [ed.selected + 1, ed.course.gates.size(), Course.gate_label(g.type)], x + 18, 134, 18, d.LIME, d.BOLD)
		d.label("POS (%.1f, %.1f, %.1f)  YAW %.0f°  PITCH %.0f°" % [p.x, p.y, p.z, g.yaw, g.pitch], x + 18, 160, 15, d.MUTED, d.MONO, 0, pw - 36)

	var by := 184.0
	var bw := (pw - 44.0) * 0.5
	d.button(x + 18, by, bw, 42, "race/ed/prev", "Prev · Shift+G")
	d.button(x + 26 + bw, by, bw, 42, "race/ed/next", "Next · G")
	by += 52.0
	d.button(x + 18, by, bw, 40, "race/ed/left", "Nudge Left")
	d.button(x + 26 + bw, by, bw, 40, "race/ed/right", "Nudge Right")
	by += 48.0
	d.button(x + 18, by, bw, 40, "race/ed/fwd", "Nudge Fwd")
	d.button(x + 26 + bw, by, bw, 40, "race/ed/back", "Nudge Back")
	by += 48.0
	d.button(x + 18, by, bw, 40, "race/ed/up", "Height +1m")
	d.button(x + 26 + bw, by, bw, 40, "race/ed/down", "Height -1m")
	by += 48.0
	d.button(x + 18, by, bw, 40, "race/ed/yaw-", "Yaw -10°")
	d.button(x + 26 + bw, by, bw, 40, "race/ed/yaw+", "Yaw +10°")
	by += 52.0
	d.button(x + 18, by, pw - 36, 42, "race/ed/type", "Swap Gate Type · T")
	by += 50.0
	d.button(x + 18, by, bw, 40, "race/ed/add", "Add Gate")
	d.button(x + 26 + bw, by, bw, 40, "race/ed/del", "Delete Gate")
	by += 52.0
	d.button(x + 18, by, bw, 44, "race/ed/save", "Save Course", true)
	d.button(x + 26 + bw, by, bw, 44, "race/ed/race", "Fly Course", true)
	by += 54.0
	d.button(x + 18, by, bw, 38, "race/ed/undo", "Undo")
	d.button(x + 26 + bw, by, bw, 38, "race/ed/close", "Back · Esc")

	if not ed.status.is_empty():
		d.label(ed.status, x + 18, h - 46, 15, d.LIME, d.MONO, 0, pw - 36)


func draw_hud(ctrl, d) -> void:
	var w: float = d.w
	var h: float = d.h
	# Fly-to-Build live recording badge
	if ctrl.builder.recording_active:
		var bx := w * 0.5 - 230.0
		d.tile(bx, 22, 460, 40, Color("140a0ad9"))
		d.tile(bx, 22, 4, 40, Color("ff5c28"))
		d.label("REC TRACK · %d DROPPED · T DROP GATE · K FINISH" % ctrl.builder.live_drops.size(), w * 0.5, 48, 17, d.WHITE, d.MONO, 1, 444)
		return

	if ctrl.mode != "race" or ctrl.loop.state == RaceLoop.State.IDLE:
		return

	var lp = ctrl.loop
	# Countdown / GO banner
	var cd: String = lp.countdown_label()
	if not cd.is_empty():
		var cx := w * 0.5 - 120.0
		var cy := h * 0.34
		d.tile(cx, cy, 240, 102, Color("070c0ee6"))
		d.tile(cx, cy, 240, 4, d.LIME)
		d.label(cd, w * 0.5, cy + 74, 68, d.LIME, d.HEAD, 1)

	# Top-center compact timer & split bar
	var tw := 430.0
	var tx := w * 0.5 - tw * 0.5
	d.tile(tx, 20, tw, 68, Color("081012d9"))
	d.tile(tx, 20, 4, 68, d.LIME)
	var time_str := RaceLoop.format_time_ms(lp.total_time_ms if lp.state == RaceLoop.State.FINISHED else lp.race_elapsed_ms)
	var gate_txt: String = lp.target_gate_label()
	var lap_txt: String = "LAP %d/%d" % [lp.current_lap, lp.course.laps]
	if lp.course.closed and not lp.lap_started and lp.state != RaceLoop.State.FINISHED:
		lap_txt = "TO START"
	d.label("%s  ·  %s  ·  %s" % [lap_txt, gate_txt, time_str], tx + 16, 46, 18, d.WHITE, d.MONO, 0, tw - 28)
	var sub: String = str(lp.course.name)
	if lp.has_split_delta:
		var dcol: Color = d.LIME if lp.last_split_delta_ms <= 0.0 else Color("ffaa44")
		d.label("SPLIT %s   ·   %s" % [RaceLoop.format_delta_ms(lp.last_split_delta_ms), sub], tx + 16, 74, 15, dcol, d.MONO, 0, tw - 28)
	elif not lp.pb_record.is_empty():
		d.label("PB %s   ·   %s" % [RaceLoop.format_time_ms(float(lp.pb_record.get("total_time_ms", -1.0))), sub], tx + 16, 74, 15, d.MUTED, d.MONO, 0, tw - 28)
	else:
		d.label(sub + "   ·   K menu", tx + 16, 74, 15, d.MUTED, d.MONO, 0, tw - 28)

	# Missed-gate warning
	if lp.missed_gate >= 0:
		var mx := w * 0.5 - 180.0
		d.tile(mx, 96, 360, 38, Color("2a0d08e6"))
		d.tile(mx, 96, 4, 38, Color("ff5c28"))
		d.label("MISSED GATE %02d  —  RETURN TO GATE" % (lp.missed_gate + 1), w * 0.5, 121, 17, Color("ff9068"), d.MONO, 1)

	# Finish banner
	if lp.state == RaceLoop.State.FINISHED:
		var fx := w * 0.5 - 240.0
		var fy := h * 0.36
		d.tile(fx, fy, 480, 124, Color("071012eb"))
		d.tile(fx, fy, 480, 4, d.LIME)
		var hdr := "NEW PERSONAL BEST!" if lp.is_new_pb else "RACE COMPLETE"
		d.label(hdr, w * 0.5, fy + 44, 34, d.LIME, d.HEAD, 1)
		d.label("TOTAL %s   ·   BEST LAP %s" % [RaceLoop.format_time_ms(lp.total_time_ms), RaceLoop.format_time_ms(lp.best_lap_ms)], w * 0.5, fy + 82, 18, d.WHITE, d.MONO, 1)
		var reset_hint := "R to leave local race" if ctrl.lobby else "R to race again"
		d.label(reset_hint + "   ·   K for Race menu", w * 0.5, fy + 110, 16, d.MUTED, d.BODY, 1)
