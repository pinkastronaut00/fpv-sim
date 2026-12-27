extends RefCounted

## Editable source catalog. The first entry in every category is the default.
## All lengths here are mm unless the field name states otherwise. Coordinates
## are right/up/aft relative to the motor square at the propeller plane.
## All figures are estimates except the listed manufacturer fields.

const LABELS := {
	"frame": "Frame",
	"fc": "Flight controller",
	"esc": "ESC",
	"motor": "Motors ×4",
	"prop": "Propellers ×4",
	"battery": "Battery",
	"receiver": "Receiver",
	"camera": "FPV camera",
	"vtx": "Video transmitter",
	"antenna": "Video antenna",
	"gps": "GPS",
	"action_cam": "Action camera",
	"accessory": "Accessories",
	"radio": "Radio model",
	"goggles": "Goggles",
	"ballast": "CG ballast",
}

const XING := "https://iflight-rc.eu/en-gb/products/xing2-2207-1855kv-fpv-motor"
const XING_TEST := "https://www.rotorama.com/assets/docs/a7096414bfd47dcb0cecd5ae9a9d2967/46280-1/iflight-xing2-2207-1855kv-manual-en.pdf#page=8"
const HQ_FREESTYLE := "https://www.hqprop.com/hq-freestyle-prop-5x43x3v2s-2cw2ccw-poly-carbonate-p0233.html"
const HQ_BMS := "https://www.hqprop.com/hq-racing-prop-bms-2cw2ccw-poly-carbonate--p0363.html"
const RLINE_3 := "https://www.genstattu.com/ta-rl3-120c-1300-6s1p.html"
const RLINE_5 := "https://genstattu.com/tattu-r-line-version-5-0-1550mah-6s-150c-22-2v-lipo-battery-pack-with-xt60-plug/"


static func _item(id: String, label: String, grams: float, pos: Vector3, size: Vector3,
		details: String, fields: Dictionary = {}, url: String = "", specified: Array = []) -> Dictionary:
	var item := {
		"id": id, "label": label, "grams": grams, "position_mm": pos,
		"size_mm": size, "watts": 0.0, "drag_area": Vector3.ZERO, "details": details,
		"source": "Estimate" if url.is_empty() else "Manufacturer + estimates",
		"source_url": url, "specified": specified,
	}
	item.merge(fields, true)
	return item


static func make() -> Dictionary:
	var o := Vector3.ZERO
	# Frame size is the equivalent box for mass distribution, excluding motors.
	# Frame CdA includes wiring, typical components and the standard size pack.
	var catalog := {
		"frame": [
			_item("yard225", "Works X 225", 178, Vector3(0,-14,0), Vector3(124,22,166),
				"225 mm true X. Includes fasteners, straps and leads.",
				{"wheelbase_m": 0.225, "max_prop": 5.1, "drag_area": Vector3(0.011,0.034,0.0084)}),
			_item("light215", "Light X 215", 134, Vector3(0,-14,0), Vector3(116,17,148),
				"Shorter moment arms and less mass for fast direction changes.",
				{"wheelbase_m": 0.215, "max_prop": 5.1, "drag_area": Vector3(0.010,0.030,0.0079)}),
			_item("brace235", "Braced X 235", 209, Vector3(0,-15,0), Vector3(148,23,175),
				"Longer arms, more inertia and a larger frontal area.",
				{"wheelbase_m": 0.235, "max_prop": 5.2, "drag_area": Vector3(0.012,0.038,0.0094)}),
			_item("dash212", "Dash X 212", 126, Vector3(0,-13,0), Vector3(111,17,139),
				"Race frame. Fits 5-inch props and a 20 mm stack only.",
				{"wheelbase_m": 0.212, "max_prop": 5.0, "mount_mm": 20.0,
				 "drag_area": Vector3(0.0095,0.028,0.0074)}),
			_item("relay242", "Relay X 242", 192, Vector3(0,-15,1), Vector3(141,21,177),
				"Long braced arms clear 5.2-inch props. Narrow side rails limit drag.",
				{"wheelbase_m": 0.242, "max_prop": 5.2, "drag_area": Vector3(0.0114,0.036,0.0088)}),
			_item("micro140", "Micro X 140", 44, Vector3(0,-10,0), Vector3(82,14,102),
				"Sub-250 g 3-inch freestyle frame. Fits 3-inch props and a 20 mm stack.",
				{"wheelbase_m": 0.140, "max_prop": 3.1, "mount_mm": 20.0, "motor_mount_mm": 12.0,
				 "drag_area": Vector3(0.0050,0.0155,0.0038)}),
			_item("cruiser308", "Estuary X 308", 245, Vector3(0,-16,0), Vector3(172,26,224),
				"Long-range 7-inch frame. Stiff arms clear 7-inch props with high-capacity packs.",
				{"wheelbase_m": 0.308, "max_prop": 7.1, "drag_area": Vector3(0.0165,0.052,0.0125)}),
		],
		"fc": [
			_item("f7", "F7 stack", 9, Vector3(0,0,0), Vector3(36,7,36),
				"Mass and power only. Uses the active virtual flight controller.", {"watts": 1.2, "max_cells": 6, "mount_mm": 30.5}),
			_item("f4", "F4 mini", 6.5, Vector3(0,0,0), Vector3(27,6,27),
				"Smaller board. Processor speed and gyro noise are unmodeled.", {"watts": 0.9, "max_cells": 6, "mount_mm": 20.0}),
			_item("f7_mini", "F7 mini · 20 mm", 7.5, Vector3(0,0,0), Vector3(28,6,28),
				"Compact board. Changes mass, fit and draw. Keeps the virtual controller.",
				{"watts": 1.1, "max_cells": 6, "mount_mm": 20.0}),
		],
		"esc": [
			_item("fifty", "50 A four-in-one", 17, Vector3(0,-10,0), Vector3(40,7,42),
				"50 A effective current limit per motor.", {"esc_amps": 50.0, "max_cells": 6, "mount_mm": 30.5}),
			_item("compact", "35 A compact", 12, Vector3(0,-10,0), Vector3(33,6,34),
				"Lower current limit reduces spool-up under heavy load.", {"esc_amps": 35.0, "max_cells": 6, "mount_mm": 20.0}),
			_item("sixty", "60 A four-in-one", 21, Vector3(0,-10,0), Vector3(42,8,44),
				"More transient current available to the motors.", {"esc_amps": 60.0, "max_cells": 6, "mount_mm": 30.5}),
			_item("mini45", "45 A mini · 4S", 13.5, Vector3(0,-10,0), Vector3(31,6,32),
				"20 mm mounting. Shorter board and 45 A per motor. 4S only.",
				{"esc_amps": 45.0, "max_cells": 4, "mount_mm": 20.0}),
			_item("mini52", "52 A mini · 4–6S", 16, Vector3(0,-10,0), Vector3(34,7,35),
				"20 mm mounting. More current headroom than the 35 A compact.",
				{"esc_amps": 52.0, "max_cells": 6, "mount_mm": 20.0}),
		],
		"motor": [
			_item("m1850", "2207 · 1850 KV", 32, Vector3(0,-10,0), Vector3(29,20,29),
				"All-round winding. Each motor drives its own propeller.",
				{"kv": 1850.0, "winding_ohm": 0.16, "bell_inertia": 1.305e-6, "max_cells": 6}),
			_item("m1750", "2306 · 1750 KV", 34, Vector3(0,-10,0), Vector3(30,18,30),
				"Lower speed per volt and a heavier rotor.",
				{"kv": 1750.0, "winding_ohm": 0.169, "bell_inertia": 1.55e-6, "max_cells": 6}),
			_item("m1950", "2207 · 1950 KV", 31, Vector3(0,-10,0), Vector3(29,19,29),
				"Higher speed per volt, with increased pack loading.",
				{"kv": 1950.0, "winding_ohm": 0.148, "bell_inertia": 1.24e-6, "max_cells": 6}),
			_item("xing2", "XING2 2207 · 1855 KV", 31.6, Vector3(0,-10,0), Vector3(29.08,19.1,29.08),
				"iFlight listed mass with wires. Drive losses and rotor inertia estimated.",
				{"kv": 1855.0, "winding_ohm": 0.16, "bell_inertia": 1.32e-6, "max_cells": 6},
				XING, ["grams", "kv", "size_mm"]),
			_item("m1680", "2406 · 1680 KV", 37, Vector3(0,-10,0), Vector3(31,19,31),
				"Wide bell. Higher spin inertia and fewer revolutions per volt.",
				{"kv": 1680.0, "winding_ohm": 0.177, "bell_inertia": 1.8e-6, "max_cells": 6}),
			_item("m2020", "2206 · 2020 KV", 28, Vector3(0,-9,0), Vector3(28,18,28),
				"Light bell. Less mass at the arm tips and faster spool response.",
				{"kv": 2020.0, "winding_ohm": 0.151, "bell_inertia": 1.07e-6, "max_cells": 6}),
			_item("m2550", "2207 · 2550 KV · 4S", 31, Vector3(0,-10,0), Vector3(28.5,20,28.5),
				"High speed per volt and lower drive resistance. 4S only.",
				{"kv": 2550.0, "winding_ohm": 0.105, "bell_inertia": 1.22e-6, "max_cells": 4}),
			_item("m3800", "1404 · 3800 KV · 4S", 9.5, Vector3(0,-7,0), Vector3(19,13,19),
				"Sub-250 g 3-inch micro motor. Low rotor inertia for 4S packs.",
				{"kv": 3800.0, "winding_ohm": 0.24, "bell_inertia": 2.6e-7, "max_cells": 4, "motor_mount_mm": 12.0}),
			_item("m2150", "2207 · 2150 KV · Race", 29.5, Vector3(0,-10,0), Vector3(28.5,19,28.5),
				"High-KV 6S race winding for aggressive pitch and throttle punch.",
				{"kv": 2150.0, "winding_ohm": 0.135, "bell_inertia": 1.12e-6, "max_cells": 6}),
			_item("m1300", "2806.5 · 1300 KV · LR", 49.0, Vector3(0,-12,0), Vector3(34,21,34),
				"High-torque 7-inch long-range stator for efficient 6S cruising.",
				{"kv": 1300.0, "winding_ohm": 0.115, "bell_inertia": 3.8e-6, "max_cells": 6}),
		],
		"prop": [
			_item("tri43", "5.1 × 4.3 · three blade", 4.0, o, Vector3(129.54,7,129.54),
				"Standard pitch and rotational load.",
				{"prop_inches": 5.1, "pitch_inches": 4.3, "blades": 3}),
			_item("tri35", "5.1 × 3.5 · three blade", 3.7, o, Vector3(129.54,7,129.54),
				"Lower pitch changes aerodynamic load and thrust.",
				{"prop_inches": 5.1, "pitch_inches": 3.5, "blades": 3}),
			_item("bi40", "5.0 × 4.0 · two blade", 3.0, o, Vector3(127,6,127),
				"Lower inertia and blade area change both spool and grip.",
				{"prop_inches": 5.0, "pitch_inches": 4.0, "blades": 2}),
			_item("hqv2", "HQProp V2S · 5 × 4.3", 3.8, o, Vector3(127,6.5,127),
				"Three blades. Dimensions and weight from HQProp.",
				{"prop_inches": 5.0, "pitch_inches": 4.3, "blades": 3}, HQ_FREESTYLE,
				["grams", "prop_inches", "pitch_inches", "blades"]),
			_item("bms", "HQProp BMS · 5.1 × 4.3", 4.3, o, Vector3(129.54,6.8,129.54),
				"Three blades. Uses the rounded 4.3 g specification.",
				{"prop_inches": 5.1, "pitch_inches": 4.3, "blades": 3}, HQ_BMS,
				["grams", "prop_inches", "pitch_inches", "blades"]),
			_item("p5140", "5140 · 5.1 × 4.0", 4.0, o, Vector3(129.54,7,129.54),
				"Pairs with XING2 1855 KV for a 24 V static fit. Blade count and mass estimated.",
				{"prop_inches": 5.1, "pitch_inches": 4.0, "blades": 3}, XING_TEST,
				["prop_inches", "pitch_inches"]),
			_item("tri5038", "5.0 × 3.8 · three blade", 3.5, o, Vector3(127,6.4,127),
				"Low pitch and a light hub. Fits the 212 mm frame.",
				{"prop_inches": 5.0, "pitch_inches": 3.8, "blades": 3}),
			_item("quad5038", "5.0 × 3.8 · four blade", 4.6, o, Vector3(127,7,127),
				"Extra blade area and spin inertia at the same diameter and pitch.",
				{"prop_inches": 5.0, "pitch_inches": 3.8, "blades": 4}),
			_item("bi5240", "5.2 × 4.0 · two blade", 3.4, o, Vector3(132.08,6.6,132.08),
				"Larger disc and two blades. Fits the 235 and 242 mm frames.",
				{"prop_inches": 5.2, "pitch_inches": 4.0, "blades": 2}),
			_item("tri3028", "3.0 × 2.8 · three blade", 1.4, o, Vector3(76.2,5.0,76.2),
				"Low-inertia 3-inch micro propeller for tight-gap freestyle.",
				{"prop_inches": 3.0, "pitch_inches": 2.8, "blades": 3}),
			_item("race5048", "5.0 × 4.8 · race three blade", 3.8, o, Vector3(127.0,6.8,127.0),
				"Steep race pitch for rapid acceleration and corner grip on 5-inch frames.",
				{"prop_inches": 5.0, "pitch_inches": 4.8, "blades": 3}),
			_item("tri7037", "7.0 × 3.7 · long-range three blade", 8.2, o, Vector3(177.8,8.5,177.8),
				"Large-disc 7-inch cruiser propeller. Fits the 308 mm frame.",
				{"prop_inches": 7.0, "pitch_inches": 3.7, "blades": 3}),
		],
		"battery": [
			_item("p1300", "6S · 1300 mAh", 232, Vector3(0,35.45,0), Vector3(38,40,76),
				"Standard pack. Estimated 24 mΩ including leads. Connector unknown.",
				{"cells": 6, "capacity_mah": 1300.0, "resistance_ohm": 0.024}),
			_item("p1550", "6S · 1550 mAh", 272, Vector3(0,38.45,0), Vector3(39,46,80),
				"Adds 40 g. Estimated 19.5 mΩ reduces voltage drop. Connector unknown.",
				{"cells": 6, "capacity_mah": 1550.0, "resistance_ohm": 0.0195,
				 "drag_area": Vector3(0.00044,0.00015,0.00023)}),
			_item("rl3", "Tattu R-Line V3 · 1300", 208, Vector3(0,34.45,0), Vector3(38,38,75),
				"6S. Listed mass 208 ± 20 g. Resistance estimated. Connector unknown.",
				{"cells": 6, "capacity_mah": 1300.0, "resistance_ohm": 0.025,
				 "drag_area": Vector3(-0.00014,-0.00003,-0.00007)}, RLINE_3,
				["grams", "size_mm", "cells", "capacity_mah"]),
			_item("rl5", "Tattu R-Line V5 · 1550", 254, Vector3(0,41.45,0), Vector3(37,52,78),
				"6S LiPo. Listed mass 254 ± 20 g. XT60 plug per source. Resistance estimated.",
				{"cells": 6, "capacity_mah": 1550.0, "resistance_ohm": 0.019, "connector": "XT60",
				 "drag_area": Vector3(0.0008,0.00003,0.00035)}, RLINE_5,
				["grams", "size_mm", "cells", "capacity_mah", "connector"]),
			_item("p4s1500", "4S · 1500 mAh", 179, Vector3(0,31.45,0), Vector3(36,32,75),
				"Lower voltage and weight. Estimated 18 mΩ. Connector unknown. Try the 2550 KV motor.",
				{"cells": 4, "capacity_mah": 1500.0, "resistance_ohm": 0.018,
				 "drag_area": Vector3(-0.00056,-0.00016,-0.00029)}),
			_item("p1100", "6S · 1100 mAh", 188, Vector3(0,32.95,0), Vector3(35,35,70),
				"Light pack with less energy and more sag. Estimated 31 mΩ. Connector unknown.",
				{"cells": 6, "capacity_mah": 1100.0, "resistance_ohm": 0.031,
				 "drag_area": Vector3(-0.00051,-0.00035,-0.00024)}),
			_item("p1800", "6S · 1800 mAh", 312, Vector3(0,40.95,0), Vector3(43,51,80),
				"Extra capacity high on the deck. Estimated 17 mΩ including leads. Connector unknown.",
				{"cells": 6, "capacity_mah": 1800.0, "resistance_ohm": 0.017,
				 "drag_area": Vector3(0.00094,0.00044,0.00054)}),
			_item("p4s750", "4S · 750 mAh · micro", 82, Vector3(0,22.0,0), Vector3(28,25,62),
				"Compact 4S pack for sub-250 g 3-inch builds. Estimated 36 mΩ. Connector unknown.",
				{"cells": 4, "capacity_mah": 750.0, "resistance_ohm": 0.036,
				 "drag_area": Vector3(-0.0012,-0.0005,-0.0006)}),
			_item("p6s4200", "6S · 4200 mAh · Li-Ion", 430, Vector3(0,44.0,4), Vector3(44,46,114),
				"High-capacity 21700 6S Li-Ion pack for 7-inch Estuary endurance. Estimated 95 mΩ. Connector unknown.",
				{"cells": 6, "capacity_mah": 4200.0, "resistance_ohm": 0.095, "chemistry": "Li-Ion",
				 "drag_area": Vector3(0.0018,0.0009,0.0008)}),
		],
		"receiver": [
			_item("rx900", "900 MHz · diversity", 4, Vector3(0,-10,40), Vector3(19,7,25),
				"Includes antennas. Mass and electrical load only.", {"watts": 0.4}),
			_item("rx24", "2.4 GHz · nano", 1.5, Vector3(0,-10,40), Vector3(12,5,15),
				"Light receiver. No RF protocol emulation.", {"watts": 0.24}),
		],
		"camera": [
			_item("hd_cam", "HD wide · 118°", 9, Vector3(0,4.5,-63), Vector3(19,19,22),
				"Pairs HD goggles and link. Default uptilt 25°.",
				{"hd": true, "tilt": 25.0, "fov": 118.0, "watts": 0.8, "latency_ms": 6.0}),
			_item("sd_cam", "Analog micro · 112°", 6, Vector3(0,4.5,-63), Vector3(19,19,19),
				"Pairs analog goggles and link. Default uptilt 20°.",
				{"hd": false, "tilt": 20.0, "fov": 112.0, "watts": 0.55, "latency_ms": 3.0}),
			_item("hd_mini", "HD compact · 110°", 6.5, Vector3(0,4.5,-63), Vector3(16,16,19),
				"Narrower lens, lighter module. Default uptilt 30°.",
				{"hd": true, "tilt": 30.0, "fov": 110.0, "watts": 0.65, "latency_ms": 5.0}),
			_item("hd_sprint", "HD sprint · 124°", 8, Vector3(0,4.5,-63), Vector3(18,18,20),
				"Wide race view with 35° uptilt. Estimated sensor delay 4 ms.",
				{"hd": true, "tilt": 35.0, "fov": 124.0, "watts": 1.0, "latency_ms": 4.0}),
			_item("sd_nano", "Analog nano · 120°", 4, Vector3(0,4.5,-63), Vector3(14,14,17),
				"Light analog lens with 27° uptilt. Estimated sensor delay 2 ms.",
				{"hd": false, "tilt": 27.0, "fov": 120.0, "watts": 0.42, "latency_ms": 2.0}),
		],
		"vtx": [
			_item("hd_link", "HD · wideband", 35, Vector3(0,-4.5,35.6), Vector3(33,13,33),
				"Digital video profile. Hardware latency is unknown.",
				{"hd": true, "watts": 5.6, "latency_ms": 14.0}),
			_item("sd_link", "Analog · 5.8 GHz", 11, Vector3(0,-4.5,35.6), Vector3(25,9,25),
				"Analog video profile with a lower power draw.",
				{"hd": false, "watts": 2.3, "latency_ms": 1.5}),
			_item("hd_dash", "HD · short buffer", 23, Vector3(0,-4.5,35.6), Vector3(26,11,28),
				"Smaller heat spreader. Estimated 4.4 W load and 8 ms link delay.",
				{"hd": true, "watts": 4.4, "latency_ms": 8.0}),
			_item("sd_pico", "Analog · pico", 7, Vector3(0,-4.5,35.6), Vector3(21,8,22),
				"Short board. Estimated 1.6 W load and 1 ms link delay.",
				{"hd": false, "watts": 1.6, "latency_ms": 1.0}),
		],
		"antenna": [
			_item("stub", "5.8 GHz · stub", 6, Vector3(0,14,86), Vector3(15,14,28),
				"Compact rear mount. Signal radiation pattern unmodeled."),
			_item("long", "5.8 GHz · long stem", 11, Vector3(0,30,102), Vector3(15,28,65),
				"Adds weight high and aft, with a little more drag.",
				{"drag_area": Vector3(0.0002,0.0002,0.00007)}),
			_item("rise", "5.8 GHz · upright", 8, Vector3(0,28,81), Vector3(15,44,30),
				"Upright stalk. Adds height with less rear overhang than the long stem.",
				{"drag_area": Vector3(0.00016,0.00005,0.00012)}),
		],
		"gps": [
			_item("none", "No GPS", 0, o, o, "No additional board."),
			_item("gnss", "GNSS · rear mount", 10, Vector3(0,17,62), Vector3(22,9,22),
				"Adds board mass and power draw. Navigation is unmodeled.", {"watts": 0.35}),
		],
		"action_cam": [
			_item("none", "No action camera", 0, o, o, "Bare nose."),
			_item("naked", "Decased · 42 g", 42, Vector3(0,32,-56), Vector3(54,32,24),
				"Forward mass with a smaller projected area. Pack powered.",
				{"watts": 2.6, "drag_area": Vector3(0.0007,0.0011,0.0015)}),
			_item("full", "Full camera · 128 g", 128, Vector3(0,39,-61), Vector3(68,47,33),
				"Self powered. Higher nose weight, pitch inertia and drag.",
				{"drag_area": Vector3(0.0015,0.002,0.003)}),
		],
		"accessory": [
			_item("guards", "Skids and bumpers", 36, Vector3(0,-16,-5), Vector3(149,17,152),
				"Distributed mass on the arms. Adds drag.",
				{"drag_area": Vector3(0.001,0.002,0.0006)}),
			_item("none", "No guards", 0, o, o, "Removes printed guards and skids."),
			_item("armor", "Heavy guards", 59, Vector3(0,-16,-4), Vector3(157,22,163),
				"Extra mass near the motors raises roll and pitch inertia.",
				{"drag_area": Vector3(0.0014,0.0032,0.0009)}),
		],
		"radio": [
			_item("usb", "Tango 2 · USB", 0, o, o, "Direct USB input profile. Calibrate the physical radio separately.",
				{"latency_ms": 0.0}),
			_item("generic", "USB · buffered", 0, o, o, "Optional 4 ms input delay estimate. No physical radio changes.",
				{"latency_ms": 4.0}),
		],
		"goggles": [
			_item("hd_visor", "HD · monitor", 0, o, o, "HD view on the monitor. Display timing is estimated.",
				{"hd": true, "latency_ms": 8.0}),
			_item("sd_visor", "Analog · monitor", 0, o, o, "Analog view on the monitor. No physical headset output.",
				{"hd": false, "latency_ms": 3.5}),
			_item("hd_fast", "HD · fast display", 0, o, o, "HD monitor profile with an estimated 4 ms display delay.",
				{"hd": true, "latency_ms": 4.0}),
			_item("sd_box", "Analog · buffered", 0, o, o, "Analog monitor profile with an estimated 8 ms display delay.",
				{"hd": false, "latency_ms": 8.0}),
		],
		"ballast": [
			_item("none", "No ballast", 0, o, o, "Use only fitted components."),
			_item("b25", "25 g at CG", 25, o, o, "Ideal point mass for controlled comparisons."),
			_item("b50", "50 g at CG", 50, o, o, "Adds 50 g without altering inertia, drag or battery."),
			_item("b100", "100 g at CG", 100, o, o, "Isolate weight with an ideal 100 g point mass."),
		],
	}
	_add_whoops(catalog)
	for slot in catalog:
		for item in catalog[slot]:
			item["quantity"] = 4 if slot in ["motor", "prop"] else 1
			item["slot"] = slot
	return catalog


const METEOR := "https://betafpv.com/products/meteor75-pro-ii-brushless-whoop-quadcopter"
const AIR75 := "https://betafpv.com/products/air75-ii-brushless-whoop-quadcopter"
const AIR65 := "https://betafpv.com/products/air65-ii-brushless-whoop-quadcopter"
const AIO := "https://betafpv.com/products/matrix-1s-5in1-ii-brushless-flight-controller"
const LAVA := "https://betafpv.com/products/lava-ii-1s-battery"


static func presets() -> Array[Dictionary]:
	return [
		_preset("meteor75_pro_ii", "BETAFPV Meteor75 Pro II", "meteor80", "m1102_21000",
			"gf1811", "lava580", "matrix_plug", "air_camera", "meteor_fit", 27.98, METEOR),
		_preset("air75_race", "BETAFPV Air75 II Racing", "air75ii", "m0802_25000",
			"gf1614", "lava480", "matrix_plug", "c03", "air75_fit", 20.9, AIR75),
		_preset("air75_champion", "BETAFPV Air75 II Champion", "air75ii", "m0802_28000",
			"gf1614", "lava480", "matrix_solder", "c03", "air75_champ_fit", 20.2, AIR75),
		_preset("air65_race", "BETAFPV Air65 II Racing", "air65ii", "m0702_30000",
			"gf1207", "lava320", "matrix_plug", "c03", "air65_fit", 17.7, AIR65),
		_preset("air65_champion", "BETAFPV Air65 II Champion", "air65champ", "m0702_36000",
			"gf1207", "lava320", "matrix_solder", "c03", "air65_champ_fit", 16.6, AIR65),
	]


static func _preset(id: String, name: String, frame: String, motor: String, prop: String, battery: String,
		aio_board: String, camera: String, fittings: String, dry_grams: float, url: String) -> Dictionary:
	return {
		"id": id, "label": name, "dry_grams": dry_grams, "source_url": url,
		"parts": {"frame": frame, "fc": aio_board, "esc": "matrix_esc12", "motor": motor, "prop": prop,
			"battery": battery, "receiver": "matrix_elrs", "camera": camera, "vtx": "matrix_analog",
			"antenna": "whoop_whip", "gps": "none", "action_cam": "none", "accessory": fittings,
			"radio": "usb", "goggles": "sd_visor", "ballast": "none"},
	}


static func _whoop_item(id: String, name: String, grams: float, pos: Vector3, size: Vector3,
		details: String, fields: Dictionary, url := "", specified := []) -> Dictionary:
	fields["whoop"] = true
	return _item(id, name, grams, pos, size, details, fields, url, specified)


static func _whoop_frame(id: String, name: String, family: String, wheelbase: float, prop_mm: float,
		grams: float, size: Vector3, url: String, size_listed := true) -> Dictionary:
	var listed := ["grams", "wheelbase_m"]
	if size_listed:
		listed.append("size_mm")
	return _whoop_item(id, name, grams, Vector3(0,-3,0), size,
		"Ducted frame with a 26 × 26 mm mounting pattern. Duct clearance and drag are modeled estimates.",
		{"airframe": family, "wheelbase_m": wheelbase * 0.001, "max_prop": prop_mm / 25.4,
			"duct_inside_mm": prop_mm + 1.1, "mount_mm": 26.0,
			"drag_area": Vector3(0.18 * size.z * size.y, 0.24 * size.x * size.z, 0.18 * size.x * size.y) * 1e-6},
		url, listed)


static func _whoop_motor(id: String, name: String, family: String, kv: float, grams: float,
		size: Vector3, ohm: float, inertia: float, url: String, mass_listed: bool) -> Dictionary:
	var listed := ["kv"]
	if mass_listed:
		listed.append("grams")
	return _whoop_item(id, name, grams, Vector3(0,-4,0), size,
		"1S motor. Winding resistance and rotating inertia are simulator estimates.",
		{"airframe": family, "kv": kv, "max_cells": 1, "winding_ohm": ohm, "bell_inertia": inertia,
			"shaft_mm": 1.5 if family == "meteor75_pro_ii" else 1.0},
		url, listed)


static func _whoop_prop(id: String, name: String, dia: float, pitch: float, grams: float, shaft_mm: float, url: String, pitch_confirmed := true) -> Dictionary:
	var listed := ["prop_inches", "blades", "grams", "shaft_mm"]
	var details := "Listed diameter, pitch, blade count and weight per propeller."
	if pitch_confirmed:
		listed.append("pitch_inches")
	else:
		details = "Listed diameter, blade count and weight. Nominal model pitch inferred from the 1811 designation."
	return _whoop_item(id, name, grams, Vector3.ZERO, Vector3(dia, 2, dia), details,
		{"prop_inches": dia / 25.4, "pitch_inches": pitch, "blades": 3, "shaft_mm": shaft_mm},
		url, listed)


static func _whoop_pack(capacity: int, grams: float, length: float, height: float, r_ohm: float) -> Dictionary:
	return _whoop_item("lava%d" % capacity, "LAVA II 1S · %d mAh" % capacity, grams,
		Vector3(0,-13,0), Vector3(12,height,length), "1S LiHV with BT2.0. Resistance is estimated.",
		{"cells": 1, "capacity_mah": float(capacity), "resistance_ohm": r_ohm},
		LAVA, ["cells", "capacity_mah", "grams"])


static func _add_whoops(catalog: Dictionary) -> void:
	var o := Vector3.ZERO
	catalog.frame.append_array([
		_whoop_frame("meteor80", "Meteor75 Pro II · 80 mm", "meteor75_pro_ii", 80, 45, 5.8,
			Vector3(105,18,105), "https://betafpv.com/products/meteor75-pro-ii-brushless-whoop-frame", false),
		_whoop_frame("air75ii", "Air75 II · 75 mm", "air75", 75, 40, 4.0, Vector3(99.1,16.2,99.1),
			"https://betafpv.com/products/air75-ii-brushless-whoop-frame"),
		_whoop_frame("air65ii", "Air65 II · 65 mm", "air65", 65, 31, 2.65, Vector3(82.6,15.1,82.6),
			"https://betafpv.com/products/air65-ii-brushless-whoop-frame"),
		_whoop_frame("air65champ", "Air65 Champion · 65 mm", "air65", 65, 31, 2.2, Vector3(82.6,13.2,82.6),
			"https://betafpv.com/products/air65-champion-brushless-whoop-frame"),
	])
	catalog.fc.append_array([
		_whoop_item("matrix_plug", "Matrix 1S 5IN1 II · plug-in motors", 4.13,
			Vector3(0,-5,0), Vector3(31,5,31), "Includes ESCs, ELRS receiver and analog VTX. 26 mm mounting.",
			{"max_cells": 1, "mount_mm": 26.0, "watts": 0.25}, AIO, ["grams", "max_cells", "mount_mm"]),
		_whoop_item("matrix_solder", "Matrix 1S 5IN1 II · soldered motors", 3.76,
			Vector3(0,-5,0), Vector3(31,4,31), "Includes ESCs, ELRS receiver and analog VTX. 26 mm mounting.",
			{"max_cells": 1, "mount_mm": 26.0, "watts": 0.25}, AIO, ["grams", "max_cells", "mount_mm"]),
	])
	catalog.esc.append(_whoop_item("matrix_esc12", "Matrix integrated · 12 A", 0, o, o,
		"12 A continuous and 18 A peak. Already included in the FC weight.",
		{"esc_amps": 12.0, "max_cells": 1, "mount_mm": 26.0}, AIO, ["esc_amps", "max_cells", "mount_mm"]))
	catalog.motor.append_array([
		_whoop_motor("m1102_21000", "1102 · 21000 KV", "meteor75_pro_ii", 21000, 2.85,
			Vector3(14,8,14), 0.109, 1.16e-8, "https://betafpv.com/products/1102-brushless-motors-2026", true),
		_whoop_motor("m0802_25000", "0802 · 25000 KV", "air75", 25000, 1.89,
			Vector3(11,7,11), 0.136, 4.1e-9, AIR75, false),
		_whoop_motor("m0802_28000", "0802 · 28000 KV", "air75", 28000, 1.80,
			Vector3(11,7,11), 0.114, 4.1e-9, AIR75, false),
		_whoop_motor("m0702_30000", "0702 · 30000 KV", "air65", 30000, 1.57,
			Vector3(10,6,10), 0.149, 3.1e-9, AIR65, false),
		_whoop_motor("m0702_36000", "0702 · 36000 KV", "air65", 36000, 1.47,
			Vector3(10,6,10), 0.109, 3.1e-9, AIR65, false),
	])
	catalog.prop.append_array([
		_whoop_prop("gf1811", "Gemfan 1811 · 45 mm · three blade", 45, 1.1, 0.32, 1.5,
			"https://betafpv.com/products/gemfan-1811-3-blade-propellers-1-5mm-shaft", false),
		_whoop_prop("gf1614", "Gemfan 1614 · 40 mm · three blade", 40, 1.4, 0.24, 1.0,
			"https://betafpv.com/products/gemfan-1614-3-blade-propellers-1-0mm-shaft"),
		_whoop_prop("gf1207", "Gemfan 1207 · 31 mm · three blade", 31, 0.7, 0.15, 1.0,
			"https://betafpv.com/products/gemfan-1207-3-blade-propellers-1-0mm-shaft"),
	])
	catalog.battery.append_array([
		_whoop_pack(280, 6.8, 54, 6, 0.051),
		_whoop_pack(320, 8.2, 57, 6.5, 0.045),
		_whoop_pack(480, 12.6, 63, 8, 0.031),
		_whoop_pack(580, 14.1, 66, 9, 0.027),
	])
	catalog.receiver.append(_whoop_item("matrix_elrs", "Matrix integrated · ELRS 2.4 GHz", 0, o, o,
		"Integrated with the Matrix FC. Radio timing simulation uses the selected USB profile.", {}, AIO))
	catalog.camera.append_array([
		_whoop_item("air_camera", "BETAFPV Air Camera · 16:9", 1.48, Vector3(0,5,-14), Vector3(14,14,11),
			"Manufacturer lists 173° without an axis. Virtual tilt and horizontal FOV are estimates.",
			{"hd": false, "tilt": 20.0, "fov": 125.0, "watts": 0.25, "latency_ms": 3.0},
			"https://betafpv.com/products/air-camera", ["grams"]),
		_whoop_item("c03", "BETAFPV C03 · 4:3", 1.45, Vector3(0,5,-12), Vector3(14,14,11),
			"Manufacturer lists 160° without an axis. Virtual tilt and horizontal FOV are estimates.",
			{"hd": false, "tilt": 20.0, "fov": 120.0, "watts": 0.25, "latency_ms": 3.0},
			"https://betafpv.com/products/c03-fpv-micro-camera", ["grams"]),
	])
	catalog.vtx.append(_whoop_item("matrix_analog", "Matrix integrated · analog 5.8 GHz", 0, o, o,
		"Mass included in the FC. Simulated power draw and link delay are estimates.",
		{"hd": false, "watts": 0.65, "latency_ms": 1.0}, AIO))
	catalog.antenna.append(_whoop_item("whoop_whip", "Micro whip", 0.22,
		Vector3(0,9,15), Vector3(2,24,2), "Estimated antenna mass and position.", {}))
	for row in presets():
		# Budget the remaining known assembled mass into canopy, wiring and fasteners.
		var slots := ["frame", "fc", "motor", "prop", "camera", "antenna"]
		var remaining: float = row.dry_grams
		for slot in slots:
			for item in catalog[slot]:
				if item.id == row.parts[slot]:
					remaining -= item.grams * (4.0 if slot in ["motor", "prop"] else 1.0)
					break
		var frame_family := ""
		for frame in catalog.frame:
			if frame.id == row.parts.frame:
				frame_family = frame.airframe
				break
		catalog.accessory.append(_whoop_item(row.parts.accessory, "Canopy and fittings · %s" % row.label.trim_prefix("BETAFPV "),
			remaining, Vector3(0,1,0), Vector3(27,13,30),
			"Remaining stock dry mass attributed to canopy, wires and fasteners. Distribution estimated.",
			{"airframe": frame_family}))
