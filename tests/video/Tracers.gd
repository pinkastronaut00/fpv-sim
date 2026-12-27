extends SceneTree
# Run Godot 4.8 --headless --path <scratch> --script res://tests/video/Tracers.gd
# Copy this script and game/video/Trail*.gd to the same relative paths there.
const Capture = preload("../../game/video/TrailCapture.gd")
const World = preload("../../game/video/TrailWorld.gd")
var spec = {"wheelbase_m":0.22,"prop_inches":5.1}
var reads = 0
var tick = 1457

func past_pose(age):
	assert(age >= 0 and age <= 120)
	assert(tick-age == 1457+reads)
	reads += 1
	return Transform3D(Basis(Vector3.UP,(tick-age)*0.002), Vector3(tick-age,0,0))

func _initialize():
	var clip = Capture.new()
	var world = World.new()
	root.add_child(world)
	world.prepare(self,clip)
	world.cycle()
	assert(world.mode == World.BOTH and world.pages.is_empty())
	clip.begin(self,tick,5,12)
	var steps = [1,17,100,0,0,3,41]
	var frame = 0
	while tick < 3040:
		tick = mini(3040,tick+steps[frame%steps.size()])
		frame += 1
		if tick < 3040:clip.advance(self,tick)
	clip.finish(self,tick)
	assert(reads == 1584 and clip.status == "finished")
	world.place()
	assert(world.counts == [317,132] and world.built)
	var total = 0
	for group in world.pages[0]:
		total += group.multimesh.instance_count
	assert(total == 449 and world.pages[0].size() == 2)
	clip.spacing(10,24)
	world.sync()
	assert(world.counts == [159,66])
	# The headless dummy renderer does not store MultiMesh transforms.
	for i in (0 if DisplayServer.get_name()=="headless" else 2):
		var batch = world.pages[0][i].multimesh
		for k in batch.instance_count:
			assert(batch.get_instance_transform(k).is_equal_approx(clip.poses[k*clip.ms[i]]))
	world.cycle()
	assert(world.mode == World.PAIRS and world.counts == [16,16])
	# The headless dummy renderer does not store MultiMesh transforms.
	for i in (0 if DisplayServer.get_name()=="headless" else 2):
		var batch = world.pages[0][i].multimesh
		for k in batch.instance_count:
			assert(batch.get_instance_transform(k).is_equal_approx(clip.poses[24+100*k-clip.ms[i]]))
	world.cycle()
	world.cycle()
	world.cycle()
	world.cycle()
	clip.spacing(1,1)
	world.sync()
	while not world.built:world.append_page()
	assert(world.counts == [1584,1584] and world.pages.size()==3)
	assert(world.pages[0][0].multimesh.mesh != world.pages[0][1].multimesh.mesh)
	world.cycle()
	assert(world.mode == World.PAIRS)
	world.discard()
	tick = 1457
	reads = 0
	clip.begin(self,tick,5,12)
	world.cycle()
	assert(world.mode == World.PAIRS and world.pages.is_empty() and not world.visible)
	clip.finish(self,tick)
	assert(reads == 1 and clip.status == "finished")
	reads = 0
	clip.begin(self,tick,5,12)
	for n in 1715:
		tick += 100
		clip.advance(self,tick)
	assert(clip.recording and reads == 171501)
	for n in 86:
		tick += 99
		clip.advance(self,tick)
	assert(reads == 180001 and clip.status == "full" and not clip.recording)
	assert(clip.poses[-1].origin.x == 181457)
	clip.clear()
	tick = 1457
	reads = 0
	clip.begin(self,tick,5,12)
	assert(clip.advance(self,tick+122) and clip.status == "gap" and reads == 1)
	world.free()
	print("TRACER PASS 449 separate instances, 10/24 timing, pause, disarm, 171.5 s, 180 s cap and gap")
	quit()
