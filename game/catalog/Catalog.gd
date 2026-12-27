extends RefCounted

## Pure workbench calculations. Persist selection IDs only, never the derived spec.

const Data := preload("res://catalog/PartsData.gd")
const VIDEO := ["camera", "vtx", "goggles"]
const OFFBOARD := ["radio", "goggles"]
const SCHEMA := 1
static var _table: Dictionary = Data.make()
static var _whoops: Array[Dictionary] = Data.presets()


static func slots() -> Array[String]:
	var result: Array[String] = []
	result.assign(Data.LABELS.keys())
	return result


static func label(slot: String) -> String:
	return Data.LABELS.get(slot, slot.capitalize())


static func options(slot: String, whoop := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in _table.get(slot, []):
		var fits: bool = item.get("whoop", false) == whoop
		if whoop and slot == "goggles":
			fits = not item.hd
		elif whoop and (slot == "radio" or item.id == "none"):
			fits = true
		if fits:
			result.append(item.duplicate(true))
	return result


static func _lookup(slot: String, id: Variant) -> Dictionary:
	if typeof(id) not in [TYPE_STRING, TYPE_STRING_NAME]:
		return {}
	for item in _table.get(slot, []):
		if item.id == id:
			return item
	return {}


static func part(slot: String, id: Variant) -> Dictionary:
	return _lookup(slot, id).duplicate(true)


static func defaults() -> Dictionary:
	var result := {}
	for slot in Data.LABELS:
		result[slot] = _table[slot][0].id
	return result


static func _frame_preset(frame: String, motor := "") -> Dictionary:
	var matching_frame := {}
	for row in _whoops:
		if row.parts.frame != frame:
			continue
		if matching_frame.is_empty():
			matching_frame = row
		if row.parts.motor == motor:
			return row
	return matching_frame


static func normalize(selection: Dictionary) -> Dictionary:
	# Invalid or removed IDs fall back independently. No mutation of saved data.
	var result := defaults()
	for slot in result:
		var entry := _lookup(slot, selection.get(slot))
		if not entry.is_empty():
			result[slot] = entry.id
	return result


static func _clearance(frame: Dictionary, prop: Dictionary) -> Vector2:
	# Adjacent rotor discs and the closest front post in the prop plane.
	# Keep post centers and radii in sync with Quad._chassis. All units mm.
	var arm: float = frame.wheelbase_m * 1000.0 / sqrt(8.0)
	if frame.has("duct_inside_mm"):
		var radius: float = prop.prop_inches * 12.7
		return Vector2(2.0 * (arm - radius), frame.duct_inside_mm * 0.5 - radius)
	var micro: bool = frame.wheelbase_m < 0.170
	var compact: bool = frame.wheelbase_m < 0.220
	var post := Vector2(8.5, 34.0) if micro else (Vector2(11.7, 55.0) if compact else Vector2(12.25, 56.4))
	var post_radius := 1.25 if micro else (1.62 if compact else 2.09)
	var radius: float = prop.prop_inches * 12.7
	return Vector2(2.0 * (arm - radius), Vector2(arm, arm).distance_to(post) - post_radius - radius)


static func clearance(selection: Dictionary) -> Dictionary:
	var ids := normalize(selection)
	var frame := _lookup("frame", ids.frame)
	var gap := _clearance(frame, _lookup("prop", ids.prop))
	return {"disc_gap_mm": gap.x, "post_gap_mm": gap.y, "max_prop": frame.max_prop,
			"fc_mount_mm": _lookup("fc", ids.fc).mount_mm, "esc_mount_mm": _lookup("esc", ids.esc).mount_mm}


static func _prop_fits(frame: Dictionary, prop: Dictionary) -> bool:
	var gap := _clearance(frame, prop)
	if frame.has("airframe") or prop.get("whoop", false):
		return frame.has("airframe") and prop.get("whoop", false) and prop.prop_inches <= frame.max_prop and gap.x > 0 and gap.y > 0
	var min_prop := 4.5 if frame.max_prop >= 5.0 else 2.5
	return prop.prop_inches >= min_prop and prop.prop_inches <= frame.max_prop and gap.x > 0 and gap.y > 0


static func _board_fits(frame: Dictionary, board: Dictionary) -> bool:
	# Dual-pattern frames accept mixed boards via an adapter.
	return not frame.has("mount_mm") or frame.mount_mm == board.mount_mm


static func _motor_fits(frame: Dictionary, motor: Dictionary) -> bool:
	return float(frame.get("motor_mount_mm", 16.0)) == float(motor.get("motor_mount_mm", 16.0))


static func change(selection: Dictionary, slot: String, id: String, preferred_hd := "") -> Dictionary:
	var result := normalize(selection)
	var entry := _lookup(slot, id)
	if entry.is_empty():
		return result
	var previous := _lookup("frame", result.frame)
	if slot == "frame" and entry.has("airframe"):
		if result.frame == id:
			return result
		var preset := _frame_preset(id, result.motor)
		var build: Dictionary = preset.parts.duplicate(true)
		build.radio = result.radio
		return build
	result[slot] = id
	if previous.has("airframe") or entry.get("whoop", false):
		# Ducted systems keep their integrated electronics. Cross-family parts
		# remain visible as incompatible previews, without open-prop substitutions.
		return result
	if slot in VIDEO:
		# Keep a compatible non-default lens if only the goggles changed.
		for linked in VIDEO:
			if _lookup(linked, result[linked]).hd == entry.hd:
				continue
			if linked == "camera" and entry.hd and _lookup("camera", preferred_hd).get("hd", false):
				result.camera = preferred_hd
				continue
			for candidate in _table[linked]:
				if candidate.hd == entry.hd:
					result[linked] = candidate.id
					break
	# Only an explicit edit can adapt its dependents. Do not repair unrelated
	# conflicts while loading, comparing or changing an independent part.
	if slot == "frame":
		if entry.max_prop <= 3.5:
			if not _prop_fits(entry, _lookup("prop", result.prop)):
				result.prop = "tri3028"
			if _lookup("motor", result.motor).kv < 3000.0:
				result.motor = "m3800"
			if _lookup("battery", result.battery).cells > 4:
				result.battery = "p4s750"
			if not _board_fits(entry, _lookup("fc", result.fc)):
				result.fc = "f7_mini"
			if not _board_fits(entry, _lookup("esc", result.esc)):
				result.esc = "mini45"
		else:
			if not _prop_fits(entry, _lookup("prop", result.prop)):
				result.prop = "tri5038" if entry.max_prop < 5.1 else "tri43"
			if _lookup("motor", result.motor).kv >= 3000.0:
				result.motor = "m2550" if _lookup("battery", result.battery).cells == 4 else "m1850"
			if not _board_fits(entry, _lookup("fc", result.fc)):
				result.fc = "f7_mini"
			if not _board_fits(entry, _lookup("esc", result.esc)):
				result.esc = "mini52"
	if slot == "prop" and not _prop_fits(_lookup("frame", result.frame), entry):
		if entry.prop_inches <= 3.5:
			result.frame = "micro140"
			if not _board_fits(_lookup("frame", result.frame), _lookup("fc", result.fc)):
				result.fc = "f7_mini"
			if not _board_fits(_lookup("frame", result.frame), _lookup("esc", result.esc)):
				result.esc = "mini45"
			if _lookup("motor", result.motor).kv < 3000.0:
				result.motor = "m3800"
			if _lookup("battery", result.battery).cells > 4:
				result.battery = "p4s750"
		elif entry.prop_inches > 5.2:
			result.frame = "cruiser308"
			if _lookup("motor", result.motor).kv > 1600.0:
				result.motor = "m1300"
		else:
			result.frame = "brace235" if entry.prop_inches > 5.1 else "yard225"
			if _lookup("motor", result.motor).kv >= 3000.0:
				result.motor = "m2550" if _lookup("battery", result.battery).cells == 4 else "m1850"
	if slot == "motor" and not _motor_fits(_lookup("frame", result.frame), entry):
		if float(entry.get("motor_mount_mm", 16.0)) == 12.0:
			result.frame = "micro140"
			result.prop = "tri3028"
			if not _board_fits(_lookup("frame", result.frame), _lookup("fc", result.fc)):
				result.fc = "f7_mini"
			if not _board_fits(_lookup("frame", result.frame), _lookup("esc", result.esc)):
				result.esc = "mini45"
			result.battery = "p4s750"
		else:
			result.frame = "light215"
			if not _prop_fits(_lookup("frame", result.frame), _lookup("prop", result.prop)):
				result.prop = "tri43"
	if slot in ["esc", "fc"] and not _board_fits(_lookup("frame", result.frame), entry):
		result.frame = "light215"
		if not _prop_fits(_lookup("frame", result.frame), _lookup("prop", result.prop)):
			result.prop = "tri43"
		if _lookup("motor", result.motor).kv >= 3000.0:
			result.motor = "m2550" if _lookup("battery", result.battery).cells == 4 else "m1850"
	if slot in ["esc", "fc", "motor"] and entry.max_cells < _lookup("battery", result.battery).cells:
		result.battery = "p4s750" if _lookup("frame", result.frame).max_prop <= 3.5 else "p4s1500"
	if slot == "battery":
		if entry.cells > _lookup("motor", result.motor).max_cells:
			result.motor = "m1850"
			if not _motor_fits(_lookup("frame", result.frame), _lookup("motor", result.motor)):
				result.frame = "light215"
				if not _prop_fits(_lookup("frame", result.frame), _lookup("prop", result.prop)):
					result.prop = "tri43"
		if entry.cells > _lookup("esc", result.esc).max_cells:
			result.esc = "mini52"
	return result


static func preview(selection: Dictionary, slot: String, id: String, preferred_hd := "") -> Dictionary:
	# Reversible transaction for Workbench. The caller owns commit and cancel.
	var before := normalize(selection)
	var after := change(before, slot, id, preferred_hd)
	var changed: Array[String] = []
	var linked: Array[String] = []
	for key in before:
		if before[key] != after[key]:
			changed.append(key)
			if key != slot:
				linked.append(key)
	var assembly := spec(after)
	return {"before": before, "after": after, "changed": changed, "linked": linked,
			"valid": not _lookup(slot, id).is_empty(), "compatible": assembly.compatible, "warnings": assembly.warnings}


static func _place(row: Dictionary, center: Vector3) -> Dictionary:
	return {
		"slot": row.slot, "id": row.id, "grams": row.grams, "position": center,
		"size": row.size_mm * 0.001,
	}


static func _moments(placements: Array[Dictionary], cg: Vector3) -> Vector3:
	# Local box inertia about each component's centre, then the parallel axis
	# theorem. Store the diagonal in body X, Y, Z order. Cross terms are omitted.
	var moment := Vector3.ZERO
	for item in placements:
		var d: Vector3 = item.position - cg
		var dims: Vector3 = item.size
		var spread := d * d + dims * dims / 12.0
		var m: float = item.grams * 0.001
		moment += m * Vector3(spread.y + spread.z, spread.x + spread.z, spread.x + spread.y)
	return moment


static func spec(selection: Dictionary) -> Dictionary:
	var ids := normalize(selection)
	var p := {}
	var warnings: Array[String] = []
	var placements: Array[Dictionary] = []
	var compatible := true
	for slot in ids:
		p[slot] = _lookup(slot, ids[slot])
		if selection.has(slot) and _lookup(slot, selection[slot]).is_empty():
			warnings.append("%s reset to default." % label(slot))
	for slot in VIDEO:
		if p[slot].hd != p.camera.hd:
			compatible = false
			warnings.append("Select a matching camera, VTX and goggle format.")
			break
	if not _prop_fits(p.frame, p.prop):
		compatible = false
		warnings.append("Prop diameter exceeds the frame allowance.")
	for slot in ["fc", "esc"]:
		if not _board_fits(p.frame, p[slot]):
			compatible = false
			warnings.append("%s needs a %.0f mm mount on this frame." % [label(slot), p.frame.mount_mm])
	var airframe: String = p.frame.get("airframe", "")
	var whoop := not airframe.is_empty()
	for slot in ["motor", "fc", "esc", "battery", "receiver", "camera", "vtx", "antenna"]:
		var row: Dictionary = p[slot]
		var family: String = row.get("airframe", "")
		if whoop != row.get("whoop", false) or (not family.is_empty() and airframe != family):
			compatible = false
			warnings.append("%s does not fit this frame family." % label(slot))
	var canopy_family: String = p.accessory.get("airframe", "")
	if not canopy_family.is_empty() and canopy_family != airframe:
		compatible = false
		warnings.append("This canopy fits only its ducted frame.")
	if whoop:
		if p.prop.get("shaft_mm", 0.0) != p.motor.get("shaft_mm", 0.0):
			compatible = false
			warnings.append("The propeller bore does not fit the motor shaft.")
		for slot in ["gps", "action_cam", "accessory"]:
			if p[slot].grams > 0 and not p[slot].get("whoop", false):
				compatible = false
				warnings.append("%s has no mount on this frame." % label(slot))
	for slot in ["motor", "esc", "fc"]:
		if p[slot].max_cells < p.battery.cells or p[slot].get("min_cells", 1) > p.battery.cells:
			compatible = false
			warnings.append("%s exceeds its simulated cell limit." % label(slot))
	if not whoop and not _motor_fits(p.frame, p.motor):
		compatible = false
		warnings.append("Motor mount pattern does not fit this frame.")
	if whoop and p.ballast.grams > 0:
		compatible = false
		warnings.append("Diagnostic ballast is only available for open-prop builds.")
	if p.esc.esc_amps <= 35.0 and p.motor.kv >= 1850.0 and p.prop.pitch_inches >= 4.0:
		warnings.append("Current limit may slow punch-outs.")
	if p.battery.cells == 4 and p.motor.kv < 2100.0:
		warnings.append("Lower motor speed on 4S. Try the 2550 KV winding.")

	var arm: float = 0.5 * p.frame.wheelbase_m / sqrt(2.0)
	var centers: Array[Vector3] = [
		Vector3(arm,0,arm), Vector3(arm,0,-arm), Vector3(-arm,0,arm), Vector3(-arm,0,-arm),
	]
	var grams := 0.0
	var drag := Vector3.ZERO
	var watts := 0.0
	var first_moment := Vector3.ZERO
	for slot in ids:
		if slot in OFFBOARD or slot == "ballast":
			continue
		var row: Dictionary = p[slot]
		for index in range(row.quantity):
			var pos: Vector3 = row.position_mm * 0.001
			if row.quantity == 4:
				pos += centers[index]
			elif slot == "battery" and p.action_cam.grams > 0:
				pos.z += 0.010  # move aft to clear the nose camera and mount
			grams += row.grams
			first_moment += pos * row.grams
			drag += row.drag_area
			watts += row.watts
			if row.grams > 0.0:
				placements.append(_place(row, pos))
	var cg: Vector3 = first_moment / grams
	# Ideal diagnostic ballast leaves COM, inertia, drag and battery unchanged.
	if p.ballast.grams > 0.0:
		grams += p.ballast.grams
		placements.append(_place(p.ballast, cg))
	var inertia := _moments(placements, cg)
	if absf(cg.z) > 0.008:
		warnings.append("The CG is %.1f mm %s of centre." % [1000.0 * absf(cg.z), "ahead" if cg.z < 0 else "aft"])

	var r: float = p.prop.prop_inches * 0.0127
	# Component spin estimate is separate from the principal body moments.
	var spin: float = p.motor.bell_inertia + 0.25 * p.prop.grams * 0.001 * r * r
	var video_delay: float = p.camera.latency_ms + p.vtx.latency_ms + p.goggles.latency_ms
	var result := {
		"selection": ids, "schema": SCHEMA, "compatible": compatible, "warnings": warnings,
		"grams": grams, "mass_kg": grams * 0.001, "cg": cg, "inertia": inertia,
		"drag_area": drag, "wheelbase_m": p.frame.wheelbase_m, "motor_positions": centers,
		"placements": placements, "kv": p.motor.kv, "winding_ohm": p.motor.winding_ohm,
		# The 24 V reference does not describe the 4S combination.
		"xing_5140_fit": ids.motor == "xing2" and ids.prop == "p5140" and p.battery.cells == 6,
		"rotor_inertia": spin, "prop_inches": p.prop.prop_inches,
		"pitch_inches": p.prop.pitch_inches, "blades": p.prop.blades,
		"cells": p.battery.cells, "capacity_mah": p.battery.capacity_mah,
		"battery_chemistry": p.battery.get("chemistry", "LiPo"),
		"battery_connector": p.battery.get("connector", ""),
		"resistance_ohm": p.battery.resistance_ohm, "esc_amps": p.esc.esc_amps,
		"avionics_watts": watts, "gps": p.gps.grams > 0, "action_cam": p.action_cam.grams > 0,
		"hd": p.camera.hd, "tilt": p.camera.tilt, "fov": p.camera.fov,
		"video_latency_ms": video_delay, "radio_latency_ms": p.radio.latency_ms,
		"camera_position": p.camera.position_mm * 0.001 - cg,
		"battery_size": p.battery.size_mm * 0.001, "battery_grams": p.battery.grams,
		"ballast_grams": p.ballast.grams,
	}
	if whoop:
		result.whoop = true
		result.airframe = airframe
		result.craft_id = _frame_preset(ids.frame, ids.motor).get("id", "")
	return result
