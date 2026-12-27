extends RefCounted
## Saved practice launches. Mark the first supported surface directly beneath
## the aircraft. Only the site, level launch origin and heading persist.

# Stable numeric site codes. Append new locations without reordering.
const KEYS := ["Northbank", "Tideway", "Mesa", "Meridian", "Violet", "Estuary", "House"]
# Reserve the full support grid inside the playable square, before the reset zone.
const LIMITS := [255., 255., 255., 255., 255., 2000., 37.]
const BELOW := -4.
const CEILING := 183.
const ORIGIN_HEIGHT := .072
const LIFT := 1.45
const MARGIN := .20
const EDGE_MARGIN := .29 # Half the diagonal of the rotated 40 cm support grid, rounded up.
const WHEELBASES := [.212, .215, .225, .235, .242]
const PROP_RADIUS := 5.2 * .0127
const MAX_SLOPE := .02618 # tan(1.5 degrees)
const FLATNESS := .0015
const WATER_ERROR := "Choose a quay or another surface away from Estuary's water."
const MAX_SLOTS := 24
const FOLDER := "practice-spots-v1"
const STAGED := "pending.ksp"
const SAVED := "launch.ksp"
const MAGIC := 0x3150534b # KSP1
const VERSION := 1
const RECORD_BYTES := 40
const DIGEST_BYTES := 32

var writable := true
var error := ""


func _init(allow_write := true) -> void:
	writable = allow_write


static func site_index(site) -> int:
	if site is String:
		return KEYS.find(site)
	return site if typeof(site) == TYPE_INT and site >= 0 and site < KEYS.size() else -1


static func _inside(site: int, p) -> bool:
	return site >= 0 and site < KEYS.size() and p is Vector3 and p.is_finite() \
			and maxf(absf(p.x), absf(p.z)) + EDGE_MARGIN <= LIMITS[site] and p.y > BELOW and p.y <= CEILING


static func _valid(spot) -> bool:
	if not spot is Dictionary or typeof(spot.get("location")) != TYPE_INT or not _inside(spot.location, spot.get("p")):
		return false
	return spot.get("key") is String and spot.key == KEYS[spot.location] and spot.p.y >= BELOW + ORIGIN_HEIGHT - .0001 \
			and spot.p.y + LIFT + MARGIN <= CEILING and typeof(spot.get("yaw")) in [TYPE_INT, TYPE_FLOAT] \
			and absf(spot.yaw) <= PI


static func _water(site: int, height: float) -> bool:
	# The host exposes solid surfaces without material labels. Include one
	# micrometre for single-precision vertices at the inclusive 2 cm boundary.
	return KEYS[site] == "Estuary" and absf(height + 2.4) <= .020001


static func launch_position(spot, cg = Vector3.ZERO) -> Vector3:
	if not _valid(spot) or not cg is Vector3 or not cg.is_finite() or cg != cg.clampf(-.08, .08):
		return Vector3.INF
	if _water(spot.location, spot.p.y - ORIGIN_HEIGHT):
		return Vector3.INF
	# The solver subtracts body-space CG from every envelope. Place the COM
	# so those envelopes are centred on the exact origin we checked.
	var com: Vector3 = spot.p + Basis(Vector3.UP, -spot.yaw) * cg
	return com if com.y > BELOW else Vector3.INF


static func _heading(q: Quaternion) -> float:
	var nose := q * Vector3.FORWARD
	if nose.x * nose.x + nose.z * nose.z > .000001:
		return atan2(nose.x, -nose.z)
	# At a vertical dive the projected nose is undefined. Keep the right
	# axis and level the launch, including for an inverted recording.
	var right := q * Vector3.RIGHT
	return atan2(right.z, right.x)


static func _probe(cast: Callable, a: Vector3, b: Vector3, radius: float) -> float:
	var t = cast.call(a, b, radius)
	if typeof(t) in [TYPE_FLOAT, TYPE_INT] and (t == -1 or (t >= 0 and t <= 1)):
		return t
	return INF


static func _height(cast: Callable, a: Vector3, b: Vector3) -> float:
	var t := _probe(cast, a, b, 0.)
	if t <= 0. or t > 1.:
		return INF
	return lerpf(a.y, b.y, t)


# A five-by-five support grid aligned with the launch heading rejects
# isolated centre hits, rails and deck edges. Require a shallow plane and
# test each possible motor centre against that plane as well.
static func _supported(cast: Callable, floor_point: Vector3, basis: Basis) -> bool:
	var heights := PackedFloat32Array()
	var up := Vector3.UP * .04
	for z in range(-2, 3):
		for x in range(-2, 3):
			var p := floor_point + basis * Vector3(x * .1, 0., z * .1)
			var h := _height(cast, p + up, p - up)
			if not is_finite(h):
				return false
			heights.append(h - floor_point.y)
	var slope := Vector2(heights[14] - heights[10], heights[22] - heights[2]) / .4
	if slope.length() > MAX_SLOPE:
		return false
	for z in range(-2, 3):
		for x in range(-2, 3):
			var expected := slope.dot(Vector2(x, z) * .1)
			if absf(heights[(z + 2) * 5 + x + 2] - expected) > FLATNESS:
				return false
	for width in WHEELBASES:
		var arm: float = width / sqrt(8.)
		for x in [-arm, arm]:
			for z in [-arm, arm]:
				var p := floor_point + basis * Vector3(x, 0., z)
				var h := _height(cast, p + up, p - up)
				if absf(h - floor_point.y - slope.dot(Vector2(x, z))) > FLATNESS:
					return false
	return true


static func _clear(cast: Callable, origin: Vector3, basis: Basis, source_y: float) -> bool:
	var lift := Vector3.UP * maxf(LIFT, source_y - origin.y)
	# Sweep the entire descent path too. A narrow slot through an overhang
	# can admit the central ray while blocking the propellers.
	var wide := origin + Vector3.UP * (MARGIN + .01 - ORIGIN_HEIGHT)
	if _probe(cast, wide, origin + lift, MARGIN) != -1.:
		return false
	var body := origin + Vector3.UP * .008
	if _probe(cast, body, body + lift, .073) != -1.:
		return false
	for width in WHEELBASES:
		var arm: float = width / sqrt(8.)
		for x in [-arm, arm]:
			for z in [-arm, arm]:
				var motor := origin + basis * Vector3(x, 0., z)
				if _probe(cast, motor, motor + lift, PROP_RADIUS) != -1.:
					return false
	return true


func _project(core, site: int, source: Vector3, yaw: float, pending: bool) -> Dictionary:
	if not _inside(site, source):
		error = "Move inside the flight area before marking a launch."
		return {}
	# probe_site only sees a pending baked tree. sweep sees the installed map.
	var method := "probe_site" if pending else "sweep"
	if not core is Object or not is_instance_valid(core) or not core.has_method(method):
		error = "Launch geometry is unavailable."
		return {}
	var cast := Callable(core, method)
	var ground := _height(cast, source, Vector3(source.x, BELOW, source.z))
	if not is_finite(ground) or source.y - ground < .012:
		error = "No supporting surface below this point."
		return {}
	if _water(site, ground):
		error = WATER_ERROR
		return {}
	var base := Vector3(source.x, ground, source.z)
	var origin := base + Vector3.UP * ORIGIN_HEIGHT
	var spot := {"location": site, "key": KEYS[site], "p": origin, "yaw": yaw}
	if not _valid(spot):
		error = "Leave room to lift inside the flight area."
		return {}
	var basis := Basis(Vector3.UP, -yaw)
	if not _supported(cast, base, basis):
		error = "Choose a wider, level surface away from edges."
		return {}
	if not _clear(cast, origin, basis, source.y):
		error = "A wall, ledge or overhead obstacle blocks this launch."
		return {}
	return spot


func project(core, location, state, pending := false) -> Dictionary:
	error = ""
	var site := site_index(location)
	if site < 0 or not state is Dictionary or not state.get("p") is Vector3 \
			or (state.has("location") and site_index(state.location) != site) \
			or not state.get("q") is Quaternion or not state.q.is_finite() \
			or absf(state.q.length_squared() - 1.) > .001:
		error = "Choose a valid flight position on this map."
		return {}
	return _project(core, site, state.p, _heading(state.q.normalized()), pending)


static func _digest(data: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(data) != OK:
		return PackedByteArray()
	return hash.finish()


static func _encode(spot: Dictionary) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(RECORD_BYTES)
	data.encode_u32(0, MAGIC)
	data.encode_u16(4, VERSION)
	data.encode_u16(6, spot.location)
	data.encode_double(8, spot.p.x)
	data.encode_double(16, spot.p.y)
	data.encode_double(24, spot.p.z)
	data.encode_double(32, spot.yaw)
	data.append_array(_digest(data))
	return data


static func _read(dir: DirAccess, name: String) -> Dictionary:
	if name not in [SAVED, STAGED] or dir.is_link(name) or not dir.file_exists(name):
		return {}
	var f := FileAccess.open(dir.get_current_dir().path_join(name), FileAccess.READ)
	if not f or f.get_length() != RECORD_BYTES + DIGEST_BYTES:
		return {}
	var data := f.get_buffer(RECORD_BYTES)
	var digest := f.get_buffer(DIGEST_BYTES)
	f.close()
	if data.size() != RECORD_BYTES or digest.size() != DIGEST_BYTES or digest != _digest(data) \
			or data.decode_u32(0) != MAGIC or data.decode_u16(4) != VERSION:
		return {}
	var site := data.decode_u16(6)
	if site >= KEYS.size():
		return {}
	var point := Vector3(data.decode_double(8), data.decode_double(16), data.decode_double(24))
	var spot := {"location": site, "key": KEYS[site], "p": point, "yaw": data.decode_double(32)}
	return spot if _valid(spot) else {}


func _root(create: bool) -> DirAccess:
	var user := DirAccess.open("user://")
	if not user or user.is_link(FOLDER) or user.file_exists(FOLDER):
		error = "Practice spot folder unavailable."
		return null
	if not user.dir_exists(FOLDER):
		if not create:
			return null
		if not writable or user.make_dir(FOLDER) != OK:
			error = "Could not create practice spot storage."
			return null
	var root := DirAccess.open("user://" + FOLDER)
	if not root:
		error = "Could not open practice spot storage."
	return root


static func _slot(slot) -> bool:
	return typeof(slot) == TYPE_INT and slot > 0 and slot <= MAX_SLOTS


static func _name(slot: int) -> String:
	return "spot-%02d" % slot


static func _directory(root: DirAccess, slot: int) -> DirAccess:
	var name := _name(slot)
	if root.is_link(name) or not root.dir_exists(name):
		return null
	var dir := DirAccess.open(root.get_current_dir().path_join(name))
	if not dir:
		return null
	dir.include_hidden = true
	if not dir.get_directories().is_empty():
		return null
	for file in dir.get_files():
		if file not in [SAVED, STAGED] or dir.is_link(file):
			return null
	return dir


func _describe(root: DirAccess, slot: int) -> Dictionary:
	var name := _name(slot)
	if not root.dir_exists(name) and not root.file_exists(name) and not root.is_link(name):
		return {}
	var dir := _directory(root, slot)
	var row := {"slot": slot, "available": false, "recovered": false,
			"deletable": writable and dir != null, "status": "protected" if not dir else "damaged"}
	if dir:
		for file in [SAVED, STAGED]:
			var spot := _read(dir, file)
			if spot.is_empty():
				continue
			row.merge(spot)
			row.available = true
			row.recovered = file == STAGED
			row.status = "recovered" if row.recovered else "saved"
			break
	return row


func list_spots() -> Array[Dictionary]:
	error = ""
	var root := _root(false)
	var rows: Array[Dictionary] = []
	if root:
		for slot in range(1, MAX_SLOTS + 1):
			var row := _describe(root, slot)
			if not row.is_empty():
				rows.append(row)
	return rows


func save(core, location, state, pending := false) -> int:
	if not writable:
		error = "Practice spots are read only."
		return -1
	var spot := project(core, location, state, pending)
	if spot.is_empty():
		return -1
	var root := _root(true)
	if not root:
		return -1
	for slot in range(1, MAX_SLOTS + 1):
		if not _describe(root, slot).is_empty():
			continue
		if root.make_dir(_name(slot)) != OK:
			error = "Could not reserve a practice spot."
			return -1
		var dir := _directory(root, slot)
		if not dir or not dir.get_files().is_empty() or dir.is_link(STAGED):
			error = "Practice spot changed. Refresh the list."
			return -1
		var f := FileAccess.open(dir.get_current_dir().path_join(STAGED), FileAccess.WRITE)
		if not f:
			error = "Could not write the practice spot."
			return -1
		var written := f.store_buffer(_encode(spot))
		f.flush()
		var ok := written and f.get_error() == OK
		f.close()
		if not ok or _read(dir, STAGED) != spot:
			error = "Could not verify the practice spot."
			return -1
		if dir.file_exists(SAVED) or dir.is_link(SAVED) or dir.rename(STAGED, SAVED) != OK:
			error = "Save interrupted. Check the list for a recovered spot."
			return -1
		return slot
	error = "Practice spots full. Delete a spot to make room."
	return -1


func open(slot, core, current_location, pending := false) -> Dictionary:
	error = ""
	if not _slot(slot):
		error = "Choose a practice spot."
		return {}
	var root := _root(false)
	var row := _describe(root, slot) if root else {}
	if not row.get("available", false):
		if error.is_empty():
			error = "This practice spot is missing or unreadable."
		return {}
	var site := site_index(current_location)
	if site != row.location:
		error = "Load " + row.key + " before returning to this spot."
		return {}
	if _water(site, row.p.y - ORIGIN_HEIGHT):
		error = WATER_ERROR
		return {}
	# Recheck against the installed or staged geometry. Never fall through a
	# missing roof to a different floor, even when that floor looks safe.
	var launch := _project(core, site, row.p, row.yaw, pending)
	if not launch.is_empty() and absf(launch.p.y - row.p.y) > .002:
		error = "The launch surface has moved. Mark a new spot."
		return {}
	return launch


func erase(slot, confirmed = false) -> bool:
	error = ""
	if not writable or not _slot(slot) or not is_same(confirmed, true):
		error = "Confirm deletion of a writable practice spot."
		return false
	var root := _root(false)
	var dir := _directory(root, slot) if root else null
	if not dir:
		error = "This practice spot is missing or protected."
		return false
	for name in [STAGED, SAVED]:
		if dir.file_exists(name) and (dir.is_link(name) or dir.remove(name) != OK):
			error = "Could not finish deleting the practice spot."
			return false
	if root.remove(_name(slot)) != OK:
		error = "Could not remove the empty practice spot."
		return false
	return true
