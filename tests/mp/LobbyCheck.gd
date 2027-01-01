extends SceneTree
## Exercise the race hub with synthetic game states and real loopback TCP.

const Fixtures := preload("../race/RaceCheck.gd")
const Lobby := preload("res://mp/LoopbackLobby.gd")
const Race := preload("res://race/RaceController.gd")
const Fleet := preload("res://mp/RemoteFleet.gd")
const Snapshot := preload("res://mp/Snapshot.gd")

# Give the automatic test an ephemeral port so it cannot join a running game.
class TestRace extends Race:
	var test_port := 0

	func open_lobby(host: bool, _port := Lobby.PORT) -> void:
		super.open_lobby(host, test_port)


class HudDeck extends Fixtures.MouseDeck:
	var labels: Array[String] = []

	func label(value, _x, _y, _px = 21, _color = Color.WHITE, _font = null, _align = 0, _limit = 0.0) -> void:
		labels.append(str(value))


class Sim extends Fixtures.MouseSim:
	var pilot := {"input": "keys"}
	var remote_fleet := Fleet.new()
	var saves := {"allow_write": false}
	var state := {"p": Vector3(0, 2, 64), "armed": true}
	var notice := ""

	func notify(text: String) -> void:
		notice = text

var failures := 0
var checks := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", detail)


func _initialize() -> void:
	run.call_deferred()


func make_sim(x: float) -> Sim:
	var sim := Sim.new()
	sim.state.p.x = x
	root.add_child(sim.remote_fleet)
	sim.race = TestRace.new()
	sim.race.sim = sim
	sim.deck = Fixtures.MouseDeck.new()
	sim.deck.sim = sim
	sim.race.show()
	sim.race.draw(sim.deck)
	return sim


func click(sim: Sim, id: String) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = sim.deck.center_of(id)
	check(event.position.x >= 0, "hub target " + id)
	sim.race.input(event)


func dispose(sim: Sim) -> void:
	sim.race.end_session()
	sim.race.sim = null
	sim.deck.sim = null
	sim.remote_fleet.free()
	sim.shade.free()
	sim.glyphs.free()


func pump(sim: Sim) -> void:
	sim.race.poll_lobby(0.01)
	sim.race.tick_flight(0.01)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var a := make_sim(-2)
	var b := make_sim(2)
	var args := OS.get_cmdline_user_args()
	if "--partner" in args or "--test-host" in args:
		await partner(b, "--test-host" in args)
	else:
		await exercise(a, b)
	dispose(a)
	dispose(b)
	print("LOBBY_CHECK checks=", checks, " failed=", failures)
	quit(1 if failures else 0)


func exercise(a: Sim, b: Sim) -> void:
	click(a, "race/host")
	a.deck.targets.clear()
	a.race.draw(a.deck)
	check(a.deck.center_of("race/start").x < 0, "no solo launch while waiting")
	click(a, "race/close")
	check(a.race.lobby == null and not a.launched, "cancel before launch")
	a.race.show()
	a.race.draw(a.deck)
	click(a, "race/host")
	b.aircraft = {"class_id": "racer5"}
	b.race.test_port = a.race.lobby.server.get_local_port()
	click(b, "race/join")
	for i in 100:
		pump(a)
		pump(b)
		if not a.race.lobby and not b.race.lobby:
			break
		await process_frame
	check(not a.launched and not b.launched and "Match" in a.race.message, "class mismatch")
	b.aircraft = {}
	click(a, "race/host")
	b.race.test_port = a.race.lobby.server.get_local_port()
	click(b, "race/join")
	# The lobby enforces its own connection and preflight deadlines.
	# Measure countdown and live exchange from the scheduled race start.
	var deadline := -1
	var checked_ready := false
	var frame := 0
	while a.race.lobby and b.race.lobby and (deadline < 0 or Time.get_ticks_msec() < deadline):
		pump(a)
		if frame % 2 == 0:
			pump(b)
		if a.race.lobby and b.race.lobby and a.race.lobby.phase == Lobby.Phase.LIVE and not checked_ready:
			checked_ready = true
			deadline = a.race.lobby.start_ms + 1500
			for sim in [a, b]:
				var craft = sim.remote_fleet.get_peer(3 - sim.race.lobby.local_id)
				check(craft != null and not craft.visible and craft.buffer_size() == 0, "avatar prepared before first packet")
		frame += 1
		if a.race.loop.race_elapsed_ms > 120 and b.race.loop.race_elapsed_ms > 120:
			break
		await process_frame
	check(a.launched and b.launched, "both preflights")
	if not a.race.lobby or not b.race.lobby:
		check(false, "session lost: " + a.notice + b.notice + a.race.message + b.race.message)
		return
	var host: Lobby = a.race.lobby
	var guest: Lobby = b.race.lobby
	check(host.start_ms > 0 and absi(host.start_ms - guest.start_ms) <= 10, "shared GO")
	check(a.race.loop.race_elapsed_ms > 0 and b.race.loop.race_elapsed_ms > 0, "racing")
	# After pumping at unequal rates, compare each clock with GO in the same
	# measured interval. The guest's previous sample can be a frame older.
	var sample_start := Time.get_ticks_msec()
	pump(a)
	pump(b)
	var sample_end := Time.get_ticks_msec()
	var host_sample := host.start_ms + roundi(a.race.loop.race_elapsed_ms)
	var guest_sample := guest.start_ms + roundi(b.race.loop.race_elapsed_ms)
	check(mini(host_sample, guest_sample) >= sample_start and maxi(host_sample, guest_sample) <= sample_end,
		"unequal FPS clocks track shared GO")
	check(host.last_seq >= 25 and guest.last_seq >= 25, "bidirectional snapshots")
	for sim in [a, b]:
		var avatar = sim.remote_fleet.get_peer(3 - sim.race.lobby.local_id)
		check(avatar != null and avatar.visible and avatar.position.x == -sim.state.p.x, "remote pose")
	check_finish_hints(a.race)
	var now := Time.get_ticks_msec()
	var snap := Snapshot.make(2, host.last_seq, host.last_stamp + 1, Vector3.ZERO)
	snap.course_id = a.race.selected_course.id
	check(not host._receive(Snapshot.encode_binary(snap), now), "duplicate sequence")
	snap.seq += 1
	snap.sim_ms = host.last_stamp
	check(not host._receive(Snapshot.encode_binary(snap), now), "old timestamp")
	snap.sim_ms = host.elapsed_ms(now) + 600
	check(not host._receive(Snapshot.encode_binary(snap), now), "future timestamp")
	snap.sim_ms = host.elapsed_ms(now) + 1
	snap.peer_id = 1
	check(not host._receive(Snapshot.encode_binary(snap), now), "wrong peer")
	snap.peer_id = 2
	var bad := Snapshot.encode_binary(snap)
	bad[0] = 0
	check(guest.socket.put_data(bad) == OK, "inject malformed frame")
	for i in 100:
		pump(a)
		pump(b)
		if not a.race.lobby and not b.race.lobby:
			break
		await process_frame
	check("Invalid" in a.notice and "disconnected" in b.notice, "malformed and disconnect")
	check(a.remote_fleet.peer_count() == 0 and b.remote_fleet.peer_count() == 0, "remove avatars")
	check(a.race.mode == "off" and b.race.mode == "off", "clear race")
	var waiting := Lobby.new()
	waiting.open(true, a.race.selected_course, "freestyle5", a.remote_fleet, 0)
	waiting.poll(Time.get_ticks_msec() + 31000)
	check("timed out" in waiting.error, "silent lobby timeout")


func check_finish_hints(race: Race) -> void:
	var previous_state := race.loop.state
	race.loop.state = Race.RaceLoop.State.FINISHED
	var hud := HudDeck.new()
	race.draw_hud(hud)
	check(hud.labels.has("R to leave local race   ·   K for Race menu"), "local finish explains reset leaves the race")

	var solo := Race.new()
	solo.mode = "race"
	solo.loop = race.loop
	hud.labels.clear()
	solo.draw_hud(hud)
	check(hud.labels.has("R to race again   ·   K for Race menu"), "solo finish offers retry")
	race.loop.state = previous_state


func partner(sim: Sim, host: bool) -> void:
	# Optional second process for a staged desktop game at Northbank.
	sim.race.test_port = Lobby.PORT
	sim.state.p.x = -2 if host else 2
	click(sim, "race/host" if host else "race/join")
	var exchanged := false
	var deadline := Time.get_ticks_msec() + 60000
	while sim.race.lobby and Time.get_ticks_msec() < deadline:
		pump(sim)
		if sim.race.lobby and sim.race.lobby.last_seq > 20 and sim.race.loop.race_elapsed_ms > 0:
			exchanged = true
		if host and sim.race.loop.race_elapsed_ms > 500:
			break
		sim.state.p.z = 64.0 - minf(40.0, sim.race.loop.race_elapsed_ms * 0.005)
		await process_frame
	check(sim.launched, "local launch")
	check(exchanged, "received live snapshots through GO")
