extends RefCounted
## Local practice only. Live input, replay and guide playback never share a clock.
const World = preload("res://site/World.gd")
const Recording = preload("res://practice/Recording.gd")
const Spots = preload("res://practice/Spots.gd")
const Ghost = preload("res://practice/Ghost.gd")
const SPEEDS = [1., .5, .25, 2., -1.]
const LABELS = ["1×", "½×", "¼×", "2×", "Reverse"]
var ui = preload("res://practice/PracticeUI.gd").new()
var library = preload("res://practice/Library.gd").new()
var bank = Spots.new(false)
var journal = preload("res://practice/Retry.gd").new()
var sim
var ghost: Ghost
var reference: Recording
var live: Recording
var recent: Recording
var tape: Recording
var frame := {}
var rows: Array[Dictionary] = []
var strip := PackedFloat32Array()
var panel := ""
var message := ""
var saved_slot := 0
var confirm := 0
var switch_slot := 0
var page := 0
var instruments := true
var playing := false
var dragging := false
var speed := 0
var failed := false
var starting := false
var spot := {}
var spot_slot := 0
var _arm_tick := -1
var _ghost_pending := false
var _ghost_pad := ""
var _pad := ""
var wants_spot := false
var _last_tab := "library"
var _saved_end := -1
var _live_slot := 0


func attach(owner):
	sim = owner
	bank.writable = sim.saves.allow_write


func _identity() -> Dictionary:
	return {"location":sim.location, "aircraft_id":sim.aircraft.id, "spec":sim.spec,
			"pad_id":_pad if spot.is_empty() else "spot%d"%spot_slot,
			"mode_ranges":sim.aircraft.get("mode_ranges",{}), "controller":sim.aircraft.controller,
			"pad_rest":true}


func _remember_live():
	if live and live.count > 1:
		# An immediate second reset should not discard the last armed attempt.
		if live.has_armed() or not recent or recent.location!=live.location or not recent.has_armed():
			recent = live


func end_live():
	_remember_live()
	if ghost:ghost.visible = false
	live = null
	_arm_tick = -1
	_saved_end = -1
	_live_slot = 0
	journal.invalidate()
	spot = {}
	spot_slot = 0
	failed = false


func clear_ghost():
	if ghost:ghost.clear()
	reference = null
	_ghost_pad = ""
	_ghost_pending = false


func hide_ghost():
	if ghost:ghost.visible = false


func reset_live(keep_spot: bool) -> bool:
	var selected := spot if keep_spot else {}
	var slot := spot_slot if keep_spot else 0
	end_live()
	spot = selected
	spot_slot = slot
	starting = true
	sim.reset_craft()
	starting = false
	if failed:
		if sim.page == "flight":sim.pause_flight()
		sim.notify(message)
		return false
	return true


func begin(pad):
	var spawn: Vector3 = sim.launch_position(sim.site.point(pad,2))
	var yaw := deg_to_rad(float(pad[5]))
	_pad = pad[0]
	if not spot.is_empty():
		spawn = Spots.launch_position(spot,sim.spec.cg)
		if sim.spec.get("whoop",false):
			spawn.y += float(sim.core.telemetry().pad_offset)-.072-sim.spec.cg.y
		yaw = spot.yaw
		_pad = ""
	if not sim.core.reset_practice(spawn,yaw):
		failed = true
		message = sim.core.telemetry().get("status","Reopen the aircraft.")
		if message=="":message = "Reopen the aircraft before flying."
		sim.fc = sim.core.firmware_state()
		return
	sim.fc = sim.core.firmware_state()
	journal.begin(sim.core,_identity(),spawn,yaw)
	_start_tape(sim.core.telemetry())
	if reference and (_pad!=_ghost_pad or reference.location!=sim.location):
		clear_ghost()
	if ghost:ghost.reset()
	_ghost_pending = false


func _start_tape(origin):
	live = Recording.new()
	_saved_end = -1
	_live_slot = 0
	var view = {"tilt":sim.aircraft.tilt, "fov":sim.aircraft.fov,
			"camera_position":sim.spec.camera_position, "hd":sim.spec.hd}
	if not live.begin(sim.location,origin,Vector4.ZERO,_pad,view):
		live = null
		journal.invalidate("No recording is available for this start.")


func camera_changed():
	if live:
		_remember_live()
		journal.invalidate("Camera changed. Reset to start a new retry.")
		_start_tape(sim.state)
		if ghost:ghost.reset()
		_ghost_pending = reference != null


func capture(channels: Vector4):
	if not live:return
	var s = sim.state
	if s.tick == live.end_tick:return
	if not live.capture(s,sim.sampled.sticks,channels):
		journal.invalidate("Recording ended. Reset for a fresh flight.")
		_remember_live()
		live = null
		hide_ghost()
		sim.notify("DVR stopped. Reset for a new recording.")
		return
	if _arm_tick<0 and s.armed:_arm_tick = s.tick
	if journal.valid:
		var mode := -1
		if sim.modes_enabled():
			mode = ["acro","angle","horizon"].find(sim.Modes.mode(sim.aircraft.mode_ranges,sim.aux_position))
		journal.capture(s,channels,sim.sampled.armed,mode,sim.aux_position)


func project_ghost():
	if ghost and reference and not _ghost_pending and live and sim.page=="flight":
		ghost.step(sim.state,sim.location,_pad,sim.camera.global_position,sim.spec.hd,live)


func _select_ghost():
	if not can_ghost():return
	if reference==tape:
		clear_ghost()
		message = "Ghost cleared."
		return
	# Validate in isolation first. A bad reference must leave a working
	# comparison intact, including its original clock and disarm cutoff.
	var candidate := Ghost.new()
	var source: Recording = tape.snapshot() if tape==live else tape
	if not candidate.select(source,sim.location,tape.pad_id,live):
		message = candidate.error
		candidate.free()
		return
	if ghost:
		ghost.clear()
		ghost.queue_free()
	ghost = candidate
	sim.add_child(ghost)
	ghost.occlusion_probe = Callable(sim.core,"sweep")
	reference = tape
	_ghost_pad = tape.pad_id
	_ghost_pending = live != null and (_arm_tick >= 0 or live.pad_id != _ghost_pad)
	message = "Ghost ready. Use R at this pad." if _ghost_pending and live.pad_id==_ghost_pad else "Ghost ready at "+name_of_start(tape.location,tape.pad_id)+"."
	if sim.page=="home":
		for index in sim.site.meta.pads.size():
			if sim.site.meta.pads[index][0]==_ghost_pad:
				sim.pad_index = index
				sim.change_pad(0)
				break


func previous_here() -> bool:
	return recent != null and recent.location==sim.location and recent.count>1


func current_here() -> bool:
	return live != null and live.location==sim.location and live.count>1


func recent_here() -> bool:
	return current_here() or previous_here()


func name_of_start(location, pad_id) -> String:
	var label: String = World.NAMES[location]
	if pad_id=="":return label+"   /   Practice spot"
	if location==sim.location:
		for item in sim.site.meta.pads:
			if item[0]==pad_id:return label+"   /   "+item[1]
	return label+"   /   Pad %02d"%(Recording.PADS[location].find(pad_id)+1)


func name_of_clip() -> String:
	if saved_slot:return "Clip %02d"%saved_slot
	return "Current" if tape==live else "Last flight"


func speed_label() -> String:
	return LABELS[speed]


func page_count() -> int:
	return maxi(1,ceili(float(rows.size())/ui.PAGE))


func can_save() -> bool:
	return sim.saves.allow_write and saved_slot==0 and tape and tape.count>1 and (tape!=live or _saved_end!=live.end_tick)


func can_mark() -> bool:
	return sim.saves.allow_write and tape and tape.location==sim.location and not frame.is_empty()


func can_ghost() -> bool:
	if not tape:return false
	if tape==reference:return true
	if tape.location!=sim.location or tape.first_arm_tick()<0 or tape.end_tick<=tape.first_arm_tick():return false
	return not live or live.pad_id==tape.pad_id


func can_retry() -> bool:
	return not failed and sim.page=="pause" and tape and tape==live and journal.valid and journal.end_tick==live.end_tick and tape.cursor_ms < live.end_tick and journal.snap(tape.cursor_ms)>=0 and frame.soc>0.


func draw(deck):
	ui.draw(self,deck)


func _panel(id: String):
	panel = id
	playing = false
	dragging = false
	message = ""
	confirm = 0
	switch_slot = 0
	sim.deck.targets.clear()
	sim.deck.queue_redraw()
	sim.shade.visible = panel!="view"
	sim.glyphs.visible = false
	hide_ghost()


func show():
	if panel!="" or sim.page not in ["home","pause","flight"]:return
	if sim.page=="flight":sim.pause_flight()
	bank.writable = sim.saves.allow_write
	sim.note = ""
	if sim.page=="pause" and live and live.count>1:
		_player(live,0,true)
	else:
		_list("library")


func close():
	_panel("")
	tape = null
	frame = {}
	rows.clear()
	sim.deck.pointer = Vector2(-1,-1)
	if sim.page=="pause":sim.pilot_view()
	elif sim.page=="home":sim.preview_view()
	sim.last_us = Time.get_ticks_usec()


func _list(tab: String, stay := false):
	_panel(tab)
	if tab!=_last_tab or not stay:page = 0
	_last_tab = tab
	if sim.page=="pause":sim.pilot_view()
	else:sim.preview_view()
	bank.writable = sim.saves.allow_write
	rows = bank.list_spots() if tab=="spots" else library.list_recordings()
	page = mini(page,page_count()-1)
	message = bank.error if tab=="spots" else library.error


func _player(clip: Recording,slot: int,at_end := false):
	if not clip or clip.count<2 or clip.location!=sim.location:
		message = "Open the matching flight area to review this clip."
		return
	_panel("view")
	tape = clip
	saved_slot = slot
	speed = 0
	frame = tape.seek(tape.end_tick if at_end else tape.start_tick)
	strip.clear()
	for i in 240:
		var at: float = lerpf(tape.start_tick,tape.end_tick,float(i)/239.)
		strip.append(tape.sample(at).sticks.w)
	if clip==live and not journal.valid:
		message = journal.error
	elif tape.start_tick>0:
		message = "This clip starts mid-flight. A ghost needs the original launch."
	elif live and tape.pad_id!="" and tape.pad_id!=live.pad_id:
		message = "Choose this ghost from the hangar to fly from its original pad."
	_display()


func _display():
	var v := tape.view
	sim.feed.project(sim,v)
	var q := Basis(frame.camera_q)
	sim.camera.global_transform = Transform3D(q.rotated(q.x,deg_to_rad(v.tilt)),frame.camera_p+q*v.camera_position)


func _seek(ms):
	playing = false
	frame = tape.seek(ms)
	message = ""
	_display()


func _scrub(x:float):
	var bar: Rect2 = ui.rail
	if bar.size.x>0.:
		_seek(tape.start_tick+tape.duration_ms*clampf((x-bar.position.x)/bar.size.x,0.,1.))


func _toggle():
	if not playing:
		if SPEEDS[speed]>0 and tape.cursor_ms>=tape.end_tick:_seek(tape.start_tick)
		if SPEEDS[speed]<0 and tape.cursor_ms<=tape.start_tick:_seek(tape.end_tick)
	playing = not playing
	message = ""

func _row(slot: int) -> Dictionary:
	for item in rows:
		if item.slot==slot:return item
	return {}


func _save():
	if not can_save():return
	playing = false
	var saved: int = library.save(tape)
	if saved<1:
		message = library.error
		return
	saved_slot = saved
	if tape==live:
		_saved_end = live.end_tick
		_live_slot = saved
	message = "Saved clip %02d to your local library."%saved


func _mark():
	if not can_mark():return
	playing = false
	bank.writable = sim.saves.allow_write
	var slot: int = bank.save(sim.core,sim.location,frame)
	message = "Spot %02d saved at the surface below. Open Library → Launch spots."%slot if slot>0 else bank.error


func _open(slot: int, allow_switch := false):
	var item := _row(slot)
	if not item.get("available",false):return
	if item.location!=sim.location:
		if not allow_switch:
			confirm = 0
			switch_slot = slot
			message = "Switch to "+World.NAMES[item.location]+"? Your current run will end."
			return
		if switch_slot!=slot:return
		var tab := panel
		close()
		sim.open_menu("map")
		sim.select_location(item.location)
		sim.navigate("home")
		_list(tab,true)
		if sim.location!=item.location:
			message = "Could not open this map. Check your game files."
			return
	if panel=="spots":
		var target: Dictionary = bank.open(slot,sim.core,sim.location)
		if target.is_empty():
			message = bank.error
			return
		if not sim.spec.compatible or not sim.flight_input_ready():
			message = "Check the aircraft and radio before launching."
			return
		close()
		var previous := spot
		var before := spot_slot
		spot = target
		spot_slot = slot
		wants_spot = true
		sim.launch()
		wants_spot = false
		if sim.page!="flight":
			spot = previous
			spot_slot = before
	else:
		var clip = library.open(slot)
		if not clip:
			message = library.error
			return
		_player(clip,slot)


func _erase(slot: int):
	if confirm!=slot or not sim.saves.allow_write or not _row(slot).get("deletable",false):return
	var store = bank if panel=="spots" else library
	var ok: bool = store.erase(slot,true)
	var why: String = store.error
	if ok and panel=="library" and slot==_live_slot:
		_saved_end = -1
		_live_slot = 0
	_list(panel,true)
	message = "Deleted slot %02d."%slot if ok else why


func _retry():
	if not can_retry():return
	var tick: int = journal.snap(tape.cursor_ms)
	if tick<tape.start_tick:
		message = "Choose a point inside this clip."
		return
	_seek(tick)
	_panel("retry")
	if not journal.start(_identity(),tick):_abort()


func _abort():
	journal.cancel()
	failed = true
	_remember_live()
	live = null
	sim.arm_edge = false
	sim.arm_repeated = false
	sim.keys = Vector4.ZERO
	sim.pending_hold = false
	sim.lifting = false
	sim.core.interrupt()
	sim.state = sim.core.telemetry()
	sim.fc = sim.core.firmware_state()
	close()
	sim.notify(journal.error if journal.error!="" else "Retry interrupted. Press R to reset.")


func _arrive():
	sim.state = journal.state
	sim.fc = sim.core.firmware_state()
	sim.keys = Vector4.ZERO
	sim.arm_edge = false
	sim.arm_repeated = false
	sim.aux_position = journal.aux_position
	sim.lifting = false
	sim.armed_once = sim.state.elapsed>0.
	sim.pending_hold = sim.state.armed
	sim.resume_throttle_hint = sim.pending_hold and not sim.radio_active
	sim.sampled = sim.core.sample(0.,false,Vector4.ZERO,false)
	sim.flight_clock = float(sim.state.tick)*.001
	sim.osd_clock = 1.
	sim.osd_first_tick = 125
	sim.glyphs.texture = null
	sim.trace.clear()
	sim.feed.reset(sim,true)
	_remember_live()
	_start_tape(sim.state)
	if _arm_tick>sim.state.tick:_arm_tick = -1
	if reference and ghost and not _ghost_pending:
		if _arm_tick>=0:ghost.restart(_arm_tick,sim.state.tick)
		else:ghost.reset()
	close()
	var hint := "Resume, centre sticks and arm again." if sim.state.armed else "Resume to continue disarmed."
	sim.notify("Restored "+ui.timecode(sim.state.tick)+". "+hint)


func _change_page(delta: int):
	page = clampi(page+delta,0,page_count()-1)
	confirm = 0
	switch_slot = 0
	sim.deck.targets.clear()


func press(id: String):
	if not id.begins_with("dvr/"):return
	var action := id.trim_prefix("dvr/")
	if panel=="retry":
		if action=="cancel":_abort()
		return
	if action=="close" or action=="back":
		close()
		return
	if action in ["library","spots"]:
		_list(action)
		return
	if panel=="view":
		match action:
			"play":_toggle()
			"speed":
				speed = (speed+1)%SPEEDS.size()
				message = "Playback    /    "+speed_label()
			"seek":
				dragging = true
				_scrub(sim.deck.pointer.x)
			"save":_save()
			"spot":_mark()
			"ghost":
				playing = false
				_select_ghost()
			"retry":_retry()
		return
	var slot := action.get_slice("/",1).to_int()
	match action.get_slice("/",0):
		"open":_open(slot)
		"switch":_open(slot,true)
		"keep":
			confirm = 0
			switch_slot = 0
			message = ""
		"delete":
			confirm = slot
			switch_slot = 0
		"erase":_erase(slot)
		"prev":_change_page(-1)
		"next":_change_page(1)
		"clear":
			clear_ghost()
			message = "Ghost cleared."
		"fly":
			if sim.page!="home":return
			close()
			sim.launch()
		"latest":
			if recent_here():_player(live if current_here() else recent,0,true)
		"previous":
			if previous_here():_player(recent,0,true)


func input(event):
	if event is InputEventMouseMotion:
		sim.deck.pointer = event.position
		if dragging and panel=="view":_scrub(event.position.x)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			sim.deck.pointer = event.position
			if event.pressed:sim.deck.activate(event.position)
			else:dragging = false
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := -1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1
			if panel=="view":_seek(tape.cursor_ms+250*direction)
			elif panel!="retry":_change_page(direction)
	elif event is InputEventKey and event.pressed:
		if event.echo and event.keycode not in [KEY_LEFT,KEY_RIGHT]:return
		if event.keycode==KEY_ESCAPE:
			if panel=="retry":_abort()
			elif confirm or switch_slot:press("dvr/keep")
			else:close()
		elif panel=="retry":return
		elif event.keycode==KEY_J:close()
		elif panel=="view":
			match event.keycode:
				KEY_SPACE:_toggle()
				KEY_HOME:_seek(tape.start_tick)
				KEY_END:_seek(tape.end_tick)
				KEY_LEFT,KEY_RIGHT:_seek(tape.cursor_ms+(50 if event.shift_pressed else 1000)*(1 if event.keycode==KEY_RIGHT else -1))
				KEY_I:instruments = not instruments
				KEY_TAB:press("dvr/speed")
				KEY_S:_save()
				KEY_B:_list("library")
		else:
			match event.keycode:
				KEY_TAB:_list("spots" if panel=="library" else "library")
				KEY_LEFT,KEY_PAGEUP:_change_page(-1)
				KEY_RIGHT,KEY_PAGEDOWN:_change_page(1)


func focus_lost():
	dragging = false
	playing = false
	if switch_slot:message = ""
	confirm = 0
	switch_slot = 0
	if panel=="retry":_abort()


func process(dt):
	if panel=="view":
		if playing:
			var factor: float = SPEEDS[speed]
			frame = tape.advance(minf(.1,dt),factor)
			if (factor>0 and tape.cursor_ms>=tape.end_tick) or (factor<0 and tape.cursor_ms<=tape.start_tick):
				playing = false
		_display()
	elif panel=="retry":
		# Spend a little more time per slice at slower frame rates. Keep
		# sending frames and handling Escape even on a long recovery.
		var budget := clampi(roundi(dt*500000.),2500,8000)
		if not journal.step(_identity(),budget):
			if journal.ready:_arrive()
			else:_abort()
