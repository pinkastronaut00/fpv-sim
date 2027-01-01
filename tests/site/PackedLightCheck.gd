extends SceneTree

# Read only the two files. The renderer uses this same plane reader.
const World = preload("res://site/World.gd")

func compare(raw: FileAccess, packed: FileAccess, side: int) -> bool:
	var apron := side * 4
	if not raw or not packed or raw.get_length() != 16 + 40 * side * side + 2 * apron * apron:
		return false
	if raw.get_buffer(4).get_string_from_ascii() != "KL02" or packed.get_buffer(4).get_string_from_ascii() != "KL03":
		return false
	for expected in [side, 40, apron]:
		if raw.get_32() != expected or packed.get_32() != expected:
			return false
	for i in 42:
		var width := side if i < 40 else apron
		var original := World.read_light_plane(raw, width * width, false)
		var decoded := World.read_light_plane(packed, width * width, true)
		if decoded.size() != width * width or decoded != original:
			printerr("Different light plane ", i)
			return false
	return raw.get_position() == raw.get_length() and packed.get_position() == packed.get_length()

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_absolute_path():
		printerr("Pass the absolute path of the original KL02 file and optional map key after --")
		quit(2)
		return
	var key := args[1] if args.size() == 2 else "Estuary"
	if key not in World.PACKED_LIGHT_SITES:
		printerr("Expected a map with exported packed lighting")
		quit(2)
		return
	var side := 2048 if key == "Estuary" else 512
	var raw := FileAccess.open(args[0], FileAccess.READ)
	var packed := FileAccess.open("res://%s-light.site" % key, FileAccess.READ)
	if not compare(raw, packed, side):
		quit(1)
		return
	print("LIGHT_PACK PASS 42 planes, ", raw.get_length() - 16, " identical R8 samples")
	quit(0)
