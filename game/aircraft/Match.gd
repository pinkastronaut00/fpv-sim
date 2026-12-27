extends RefCounted

## Optional pilot inputs for one aircraft. Missing fields keep catalog behavior.

const Parts := preload("res://catalog/Catalog.gd")
const LIMITS := {"grams": [100, 2500], "milliohm": [3, 250], "charge": [10, 100]}


static func normalize(raw: Variant) -> Dictionary:
	var data := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return data
	for key in LIMITS:
		var value = raw.get(key)
		# JSON numbers arrive as floats. Reject invalid values independently
		# so a bad field never becomes an extreme setting by clamping.
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value):
			continue
		if value >= LIMITS[key][0] and value <= LIMITS[key][1] and value == int(value):
			data[key] = int(value)
	return data


static func spec(aircraft: Dictionary) -> Dictionary:
	var parts = aircraft.get("parts")
	var result := Parts.spec(parts if typeof(parts) == TYPE_DICTIONARY else {})
	if result.get("whoop", false):
		return result
	var data := normalize(aircraft.get("match_data"))
	if data.has("grams"):
		# Assume unchanged mass distribution and scale all three principal
		# body moments. Keep the same per-axis bounds as KilnCore::configure.
		var scale: float = data.grams / result.grams
		var inertia: Vector3 = result.inertia * scale
		result.inertia = inertia.clampf(0.00005, 0.05)
		result.grams = float(data.grams)
		result.mass_kg = data.grams * 0.001
	if data.has("milliohm"):
		result.resistance_ohm = data.milliohm / 1000.0
	if data.has("charge"):
		result.soc = data.charge / 100.0
	return result
