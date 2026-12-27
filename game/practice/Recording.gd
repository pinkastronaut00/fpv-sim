extends RefCounted
## Bounded history of observed KilnCore endpoints. All playhead times are
## absolute simulation milliseconds. This object never advances a controller.

const WINDOW_MS := 120000
const MAX_COUNT := WINDOW_MS + 1
const MAX_TICK := 1000000000000
const PAGE_SHIFT := 9
const PAGE_ROWS := 1 << PAGE_SHIFT
const ROW_BYTES := 240
const MAGIC := 0x3152564b # KVR1
const VERSION := 1
const HEADER_BYTES := 56
const DIGEST_BYTES := 32
const MAX_BYTES := HEADER_BYTES + MAX_COUNT * ROW_BYTES + DIGEST_BYTES
const ESTUARY := 5
const ESTUARY_LIMIT := 2000. + 5. # Half the 4 km chart plus the host's return margin.
# Persistent numeric codes. Append new launch sites, never reorder these.
const PADS := [
	["apron", "boilers", "silos", "inside", "field", "roof", "rail", "east", "cooling", "switchyard", "dispatch"],
	["Tideway/tide_cranes", "Tideway/tide_freight", "Tideway/tide_ship", "Tideway/tide_light"],
	["Mesa/wash", "Mesa/trestle", "Mesa/lookout", "Mesa/chimney"],
	["Meridian/ribbon", "Meridian/crown", "Meridian/depot", "Meridian/terrace"],
	["Violet/prism", "Violet/spire", "Violet/arcade", "Violet/orbit"],
	["Estuary/foundry", "Estuary/loft", "Estuary/beacon", "Estuary/sluice",
		"Estuary/drydock", "Estuary/seagate", "Estuary/eventpier", "Estuary/headland",
		"Estuary/airfield", "Estuary/railyard", "Estuary/gardens", "Estuary/highland"],
	["House/driveway", "House/garage", "House/kitchen", "House/landing"],
]

var _location := -1
var _pad_id := ""
var _view := {}
var _pages := {}
var _first := 0
var _next := 0
var _cursor := 0.
var _clock_error := 0.
var _first_powered := -1 # Derived from observed powered flags, never stored in KVR1.
var location: int:
	get: return _location
var pad_id: String:
	get: return _pad_id
var view: Dictionary:
	get: return _view.duplicate()
var count: int:
	get: return _next - _first
var start_tick: int:
	get: return _tick(_first) if count else 0
var end_tick: int:
	get: return _tick(_next - 1) if count else 0
var duration_ms: int:
	get: return end_tick - start_tick
var cursor_ms: float:
	get: return _cursor


static func _number(value, low: float, high: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low and value <= high


static func _uint(value, limit: int) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= limit


# An empty pad denotes a custom start. Its recorded pose is never proof of
# launch clearance. Only the host can validate it against the current site.
static func _valid_launch(site, pad) -> bool:
	return _uint(site, PADS.size() - 1) and pad is String and (pad == "" or pad in PADS[site])


static func _vector(v, bound: float) -> bool:
	return v is Vector3 and v.is_finite() and v.length_squared() <= bound * bound


static func _position(p, site: int, allowance := 0.) -> bool:
	if not _vector(p, 16384.):
		return false
	# A square map includes both axes at their limit simultaneously.
	return site != ESTUARY or maxf(absf(p.x), absf(p.z)) <= ESTUARY_LIMIT + allowance


static func _orientation(q) -> bool:
	return q is Quaternion and q.is_finite() and absf(q.length_squared() - 1.) < .001


static func _quad(v, low: float, high: float) -> bool:
	return v is Vector4 and v.is_finite() and v[v.min_axis_index()] >= low and v[v.max_axis_index()] <= high


static func _sticks(v) -> bool:
	return _quad(v, -1., 1.) and v.w >= 0.


static func _camera(data) -> Dictionary:
	if not data is Dictionary:
		return {}
	var tilt = data.get("tilt", 25.)
	var fov = data.get("fov", 118.)
	var offset = data.get("camera_position", Vector3.ZERO)
	var hd = data.get("hd", true)
	if not _number(tilt, 0., 60.) or not _number(fov, 75., 150.) or not _vector(offset, 2.) or not hd is bool:
		return {}
	return {"tilt": float(tilt), "fov": float(fov), "camera_position": offset, "hd": hd}


static func _valid(s, sticks, channels, site: int) -> bool:
	if not s is Dictionary or not _uint(s.get("tick"), MAX_TICK) or not _sticks(sticks) or not _sticks(channels):
		return false
	if not _position(s.get("p"), site) or not _orientation(s.get("q")):
		return false
	return _position(s.get("camera_p", s.p), site, 2.) and _orientation(s.get("camera_q", s.q)) \
			and _vector(s.get("v", Vector3.ZERO), 5000.) and _vector(s.get("rates", Vector3.ZERO), 100000.) \
			and _vector(s.get("target", Vector3.ZERO), 100000.) and _quad(s.get("motor", Vector4.ZERO), 0., 1.) \
			and _quad(s.get("drive", Vector4.ZERO), 0., 1.) and _quad(s.get("rpm", Vector4.ZERO), 0., 1000000.) \
			and _number(s.get("impact", 0.), 0., 100000.) and _number(s.get("peak", 0.), 0., 100000.) \
			and _number(s.get("volts", 0.), 0., 100.) and _number(s.get("amps", 0.), 0., 100000.) \
			and _number(s.get("mah", 0.), 0., 10000000.) and _number(s.get("soc", 0.), 0., 1.) \
			and _number(s.get("ground", 0.), -16384., 16384.) and _number(s.get("hover", 0.), 0., 1.) \
			and _number(s.get("motor_limit", 100.), 0., 100.) and _number(s.get("elapsed", 0.), 0., MAX_TICK * .001) \
			and _uint(s.get("contacts", 0), 0xffffffff) and _uint(s.get("drops", 0), 0xffffffff) \
			and _uint(s.get("camera_lag", 0), 120) and _uint(s.get("control_lag", 0), 120) \
			and _uint(s.get("modes", 0), 3) and s.get("armed", false) is bool and s.get("firmware", false) is bool


func begin(site, state, sticks = Vector4.ZERO, pad = "", camera = {}) -> bool:
	var optics := _camera(camera)
	if not _valid_launch(site, pad):
		return false
	if optics.is_empty() or not _valid(state, sticks, sticks, site):
		return false
	_location = site
	_pad_id = pad
	_view = optics
	_pages.clear()
	_first = 0
	_next = 0
	_first_powered = -1
	_append(state, sticks, sticks)
	return true


func capture(state, sticks, channels = null) -> bool:
	if channels == null:
		channels = sticks
	if not count or not _valid(state, sticks, channels, _location) or state.tick <= end_tick:
		return false
	_append(state, sticks, channels)
	return true


# A trimmed recording may contain a re-arm, but cannot establish first
# launch. Tick zero powered is also ineligible as no rising edge was seen.

# Take an immutable branch for comparing the current recording on a later
# launch. No simulation commands, files or live cursor are shared.
func snapshot():
	var result = get_script().new()
	result._location = _location
	result._pad_id = _pad_id
	result._view = _view.duplicate()
	for key in _pages:
		result._pages[key] = _pages[key].duplicate()
	result._first = _first
	result._next = _next
	result._first_powered = _first_powered
	result._cursor = _cursor
	return result


# A powered attempt may begin at a custom spot or outlast the rolling
# window. It still belongs in Last flight, independent of ghost timing.
func has_armed() -> bool:
	return _first_powered >= 0


func first_arm_tick() -> int:
	if count < 2 or _first_powered <= 0 or start_tick != 0 or _pad_id.is_empty():
		return -1
	return _first_powered if _valid_launch(_location, _pad_id) else -1


static func _put3(b: PackedByteArray, i: int, v: Vector3) -> void:
	b.encode_float(i, v.x)
	b.encode_float(i + 4, v.y)
	b.encode_float(i + 8, v.z)


static func _put4(b: PackedByteArray, i: int, v) -> void:
	b.encode_float(i, v.x)
	b.encode_float(i + 4, v.y)
	b.encode_float(i + 8, v.z)
	b.encode_float(i + 12, v.w)


static func _get3(b: PackedByteArray, i: int) -> Vector3:
	return Vector3(b.decode_float(i), b.decode_float(i + 4), b.decode_float(i + 8))


static func _get4(b: PackedByteArray, i: int) -> Vector4:
	return Vector4(b.decode_float(i), b.decode_float(i + 4), b.decode_float(i + 8), b.decode_float(i + 12))


static func _getq(b: PackedByteArray, i: int) -> Quaternion:
	return Quaternion(b.decode_float(i), b.decode_float(i + 4), b.decode_float(i + 8), b.decode_float(i + 12))


func _tick(index: int) -> int:
	return _pages[index >> PAGE_SHIFT].decode_s64((index % PAGE_ROWS) * ROW_BYTES)


func _append(s: Dictionary, sticks: Vector4, channels: Vector4) -> void:
	# Discard whole pages as they age out. The 1 ms minimum spacing also
	# bounds sample count at the fastest possible host presentation rate.
	while _first < _next and _tick(_first) < s.tick - WINDOW_MS:
		_first += 1
		if _first % PAGE_ROWS == 0:
			_pages.erase((_first - 1) >> PAGE_SHIFT)
	var page := _next >> PAGE_SHIFT
	var i := (_next % PAGE_ROWS) * ROW_BYTES
	if not i:
		var block := PackedByteArray()
		block.resize(PAGE_ROWS * ROW_BYTES)
		_pages[page] = block
	var b: PackedByteArray = _pages[page]
	b.encode_s64(i, s.tick)
	_put3(b, i + 8, s.p)
	_put4(b, i + 20, s.q)
	_put3(b, i + 36, s.get("v", Vector3.ZERO))
	_put3(b, i + 48, s.get("camera_p", s.p))
	_put4(b, i + 60, s.get("camera_q", s.q))
	_put3(b, i + 76, s.get("rates", Vector3.ZERO))
	_put3(b, i + 88, s.get("target", Vector3.ZERO))
	_put4(b, i + 100, sticks)
	_put4(b, i + 116, channels)
	_put4(b, i + 132, s.get("motor", Vector4.ZERO))
	_put4(b, i + 148, s.get("rpm", Vector4.ZERO))
	_put4(b, i + 164, s.get("drive", Vector4.ZERO))
	b.encode_float(i + 180, s.get("impact", 0.))
	b.encode_float(i + 184, s.get("peak", 0.))
	b.encode_float(i + 188, s.get("volts", 0.))
	b.encode_float(i + 192, s.get("amps", 0.))
	b.encode_float(i + 196, s.get("mah", 0.))
	b.encode_float(i + 200, s.get("soc", 0.))
	b.encode_float(i + 204, s.get("ground", 0.))
	b.encode_float(i + 208, s.get("hover", 0.))
	b.encode_float(i + 212, s.get("motor_limit", 100.))
	b.encode_double(i + 216, s.get("elapsed", 0.))
	b.encode_u32(i + 224, s.get("contacts", 0))
	b.encode_u32(i + 228, s.get("drops", 0))
	b.encode_u16(i + 232, s.get("camera_lag", 0))
	b.encode_u16(i + 234, s.get("control_lag", 0))
	var flags := int(s.get("armed", false)) | (int(s.get("firmware", false)) << 1)
	b.encode_u32(i + 236, flags | (s.get("modes", 0) << 2))
	if _first_powered < 0 and flags & 1:
		_first_powered = s.tick
	_next += 1
	_cursor = s.tick
	_clock_error = 0.


static func _decode(b: PackedByteArray, i: int) -> Dictionary:
	var flags := b.decode_u32(i + 236)
	return {
		"tick": b.decode_s64(i), "p": _get3(b, i + 8), "q": _getq(b, i + 20),
		"v": _get3(b, i + 36), "camera_p": _get3(b, i + 48), "camera_q": _getq(b, i + 60),
		"rates": _get3(b, i + 76), "target": _get3(b, i + 88),
		"sticks": _get4(b, i + 100), "channels": _get4(b, i + 116),
		"motor": _get4(b, i + 132), "rpm": _get4(b, i + 148), "drive": _get4(b, i + 164),
		"impact": b.decode_float(i + 180), "peak": b.decode_float(i + 184),
		"volts": b.decode_float(i + 188), "amps": b.decode_float(i + 192),
		"mah": b.decode_float(i + 196), "soc": b.decode_float(i + 200),
		"ground": b.decode_float(i + 204), "hover": b.decode_float(i + 208),
		"motor_limit": b.decode_float(i + 212), "elapsed": b.decode_double(i + 216),
		"contacts": b.decode_u32(i + 224), "drops": b.decode_u32(i + 228),
		"camera_lag": b.decode_u16(i + 232), "control_lag": b.decode_u16(i + 234),
		"armed": bool(flags & 1), "firmware": bool(flags & 2), "modes": flags >> 2,
	}


func _frame(index: int) -> Dictionary:
	return _decode(_pages[index >> PAGE_SHIFT], (index % PAGE_ROWS) * ROW_BYTES)


func sample(ms: float) -> Dictionary:
	if not count or not is_finite(ms):
		return {}
	var lo := _first
	var hi := _next - 1
	if ms <= _tick(lo):
		return _frame(lo)
	if ms >= _tick(hi):
		return _frame(hi)
	while hi > lo + 1:
		var mid := (lo + hi) >> 1
		var tick := _tick(mid)
		if tick == ms:
			return _frame(mid)
		if tick < ms:
			lo = mid
		else:
			hi = mid
	var a := _frame(lo)
	var b := _frame(hi)
	var t: float = (ms - a.tick) / (b.tick - a.tick)
	# Inputs, modes, peak, counters and flags stay at the observed left
	# endpoint. Never invent a command or arm before the reported tick.
	for key in ["p", "v", "camera_p", "rates", "target", "motor", "rpm", "drive"]:
		a[key] = a[key].lerp(b[key], t)
	for key in ["q", "camera_q"]:
		a[key] = a[key].normalized().slerp(b[key].normalized(), t).normalized()
	for key in ["volts", "amps", "mah", "soc", "ground", "hover", "impact", "elapsed"]:
		a[key] = lerpf(a[key], b[key], t)
	a.tick = ms
	return a


func seek(ms: float) -> Dictionary:
	if not count or not is_finite(ms):
		return {}
	_cursor = clampf(ms, start_tick, end_tick)
	_clock_error = 0.
	return sample(_cursor)


func advance(dt_seconds: float, signed_speed := 1.) -> Dictionary:
	var step := dt_seconds * signed_speed * 1000.
	if not count or dt_seconds < 0. or not is_finite(step):
		return {}
	if not step:
		return sample(_cursor)
	# Keep fractional steps even far into a flight. At an exact event tick,
	# remove only accumulated floating point noise (less than a picosecond).
	var corrected := step - _clock_error
	var next := _cursor + corrected
	var rounded := roundf(next)
	if absf(next - rounded) < 1e-9:
		next = rounded
	_clock_error = (next - _cursor) - corrected
	_cursor = clampf(next, start_tick, end_tick)
	if _cursor != next:
		_clock_error = 0.
	return sample(_cursor)


func byte_count() -> int:
	return HEADER_BYTES + count * ROW_BYTES + DIGEST_BYTES


func _header() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(HEADER_BYTES)
	b.encode_u32(0, MAGIC)
	b.encode_u16(4, VERSION)
	b.encode_u16(6, ROW_BYTES)
	b.encode_u16(8, location)
	b.encode_u16(10, PADS[location].find(pad_id) + 1)
	b.encode_u32(12, count)
	b.encode_s64(16, start_tick)
	b.encode_s64(24, end_tick)
	b.encode_float(32, _view.tilt)
	b.encode_float(36, _view.fov)
	_put3(b, 40, _view.camera_position)
	b.encode_u32(52, int(_view.hd))
	return b


static func _metadata(b: PackedByteArray, size: int) -> Dictionary:
	if b.size() != HEADER_BYTES or b.decode_u32(0) != MAGIC or b.decode_u16(4) != VERSION \
			or b.decode_u16(6) != ROW_BYTES or b.decode_u32(52) > 1:
		return {}
	var site := b.decode_u16(8)
	var pad := b.decode_u16(10)
	var rows := b.decode_u32(12)
	var first := b.decode_s64(16)
	var last := b.decode_s64(24)
	if site >= PADS.size() or pad > PADS[site].size() or rows < 2 or rows > MAX_COUNT \
			or size != HEADER_BYTES + rows * ROW_BYTES + DIGEST_BYTES \
			or first < 0 or last < first or last > MAX_TICK or last - first > WINDOW_MS or last - first < rows - 1:
		return {}
	var optics := _camera({"tilt": b.decode_float(32), "fov": b.decode_float(36),
			"camera_position": _get3(b, 40), "hd": bool(b.decode_u32(52))})
	if optics.is_empty():
		return {}
	return {"location": site, "pad_id": PADS[site][pad - 1] if pad else "", "count": rows,
			"start_tick": first, "end_tick": last, "duration_ms": last - first, "view": optics}


# The library owns paths, slot admission, staging and recovery. Stream the
# live pages in order and never emit the evicted part of the oldest page.
func _write_stream(file: FileAccess) -> bool:
	var hash := HashingContext.new()
	var header := _header()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(header) != OK or not file.store_buffer(header):
		return false
	var index := _first
	while index < _next:
		var block: PackedByteArray = _pages[index >> PAGE_SHIFT]
		var offset := index % PAGE_ROWS
		var rows := mini(PAGE_ROWS - offset, _next - index)
		if rows != PAGE_ROWS:
			block = block.slice(offset * ROW_BYTES, (offset + rows) * ROW_BYTES)
		if hash.update(block) != OK or not file.store_buffer(block):
			return false
		index += rows
	if not file.store_buffer(hash.finish()):
		return false
	file.flush()
	return file.get_error() == OK and file.get_length() == byte_count()


# Checking a library listing only needs the header and integrity check.
# Opening a slot also validates every field before returning a recording.
static func _read_stream(file: FileAccess, output = null) -> Dictionary:
	var size := file.get_length()
	if size < HEADER_BYTES + DIGEST_BYTES + 2 * ROW_BYTES or size > MAX_BYTES:
		return {}
	var header := file.get_buffer(HEADER_BYTES)
	var meta := _metadata(header, size)
	if meta.is_empty():
		return {}
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(header) != OK:
		return {}
	var pages := {}
	var index := 0
	var previous: int = meta.start_tick - 1
	var first_powered := -1
	while index < meta.count:
		var rows := mini(PAGE_ROWS, meta.count - index)
		var block := file.get_buffer(rows * ROW_BYTES)
		if block.size() != rows * ROW_BYTES or hash.update(block) != OK:
			return {}
		if output != null:
			for j in rows:
				var s := _decode(block, j * ROW_BYTES)
				if not _valid(s, s.sticks, s.channels, meta.location) or s.tick <= previous \
						or (index == 0 and j == 0 and s.tick != meta.start_tick):
					return {}
				if first_powered < 0 and s.armed:
					first_powered = s.tick
				previous = s.tick
			if rows < PAGE_ROWS:
				block.resize(PAGE_ROWS * ROW_BYTES)
			pages[index >> PAGE_SHIFT] = block
		index += rows
	if hash.finish() != file.get_buffer(DIGEST_BYTES) or file.get_length() != size:
		return {}
	if output != null:
		if previous != meta.end_tick:
			return {}
		output._location = meta.location
		output._pad_id = meta.pad_id
		output._view = meta.view.duplicate()
		output._pages = pages
		output._first = 0
		output._next = meta.count
		output._first_powered = first_powered
		output._cursor = meta.start_tick
		output._clock_error = 0.
	return meta
