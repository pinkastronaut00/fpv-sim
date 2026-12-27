extends SceneTree
## Test an alternate KFP3 file without modifying the imported game or real saves.
const Site=preload("res://site/World.gd")
class FixtureSite extends Site:
	var path=""
	func _geometry_file() -> FileAccess:
		return FileAccess.open(path,FileAccess.READ)
	func read_lighting():
		return false

class MissingTexture extends FixtureSite:
	func read_lighting():
		return true
	func _texture(shader:ShaderMaterial,slot:String,asset:String) -> bool:
		# Exercise the real resource lookup. Only the relief map is absent.
		return super._texture(shader,slot,"res://surface/absent.jpg" if slot=="relief" else asset)

var count=0
var failures=0
var core=KilnCore.new()

func expect(value,description):
	count+=1
	if not value:
		failures+=1
		print("SWAP FAIL ",description)

func floor_at(y):
	var t=core.sweep(Vector3(.25,y+4,-.1),Vector3(.25,y-4,-.1),0.)
	return absf(4.-8.*t)<.00001

func city_swap(cases,index):
	# Verify the namespace even if the other file is perfectly flyable.
	# Different floor heights expose a stale or prematurely committed tree.
	for trial in [["violet",2,false,2.],["finish",index,false,2.],["violet",index,true,88.],
			["violet",2,false,88.],["finish",2,true,2.]]:
		var site=FixtureSite.new()
		var label="%s on %s"%[trial[0],Site.KEYS[trial[1]]]
		site.path=cases.path_join(trial[0]+".site")
		expect(site.build(core,false,trial[1])==trial[2],label+" namespace")
		expect(not core.finish_site(true),label+" no pending tree")
		expect(floor_at(trial[3]) and not floor_at(2. if trial[3]==88. else 88.),label+" one active tree")
		site.free()

func _initialize():
	var cases=OS.get_environment("KILN_SWAP_TESTS")
	if not cases.is_absolute_path() or not FileAccess.file_exists(cases.path_join("start.site")):
		quit(2)
		return
	var origin=FixtureSite.new()
	origin.path=cases.path_join("start.site")
	expect(origin.build(core,false,2) and floor_at(0.),"starting floor")
	origin.free()
	for name in ["missing","short","meta","namespace","duplicate","marker","frame","empty","probe",
			"unsupported","blocked","batch","indices","nonfinite","decoration","extra","truncated",
			"normal","uv","color","rotor","wide","body","turned","lighting","texture"]:
		var changed=MissingTexture.new() if name=="texture" else FixtureSite.new()
		var render=name in ["lighting","texture"]
		changed.path=cases.path_join(("finish" if render else name)+".site")
		expect(not changed.build(core,render,2),name+" rejected")
		expect(floor_at(0.),name+" old geometry still active")
		expect(not core.finish_site(true),name+" no pending tree left")
		changed.free()
	# A pending tree must remain invisible to ordinary flight and signal rays.
	core.begin_site()
	expect(core.surface(PackedVector3Array([Vector3(-1,2,-1),Vector3(0,2,1),Vector3(1,2,-1)]),PackedInt32Array([0,1,2]),3),"stage a triangle")
	expect(core.bake()==1,"built pending tree")
	expect(absf(core.probe_site(Vector3.UP*4,Vector3.DOWN*4,0.)-.25)<.00001,"pending height")
	expect(floor_at(0.),"visible height unchanged")
	expect(not core.finish_site(false) and floor_at(0.),"discard pending tree")
	core.begin_site()
	expect(not core.finish_site(true) and floor_at(0.),"empty commit refused")
	var final_site=FixtureSite.new()
	final_site.path=cases.path_join("finish.site")
	expect(final_site.build(core,false,2),"successful retry")
	expect(floor_at(2.),"new floor visible")
	final_site.free()
	var mirror=FixtureSite.new()
	mirror.path=cases.path_join("mirrored.site")
	expect(mirror.build(core,false,2),"reversed panel clears the rotated frame")
	mirror.free()
	var city=Site.KEYS.find("Violet")
	if city<0:
		printerr("SWAP FAIL Violet not registered")
		quit(3)
		return
	city_swap(cases,city)
	var estuary=Site.KEYS.find("Estuary")
	if estuary<0:
		printerr("SWAP FAIL Estuary not registered")
		quit(3)
		return
	for index in [0,1,3,2,city,estuary,Site.KEYS.find(Site.HOUSE),0]:
		var real_site=Site.new()
		var loaded=real_site.build(core,false,index)
		expect(loaded,Site.KEYS[index]+" verified")
		if not loaded:
			real_site.free()
			continue
		for pad in real_site.meta.pads:
			var p=Site.point(pad,2)
			expect(Site.for_pad(pad[0])==index,pad[0]+" belongs to current site")
			expect(core.sweep(p,p+Vector3.DOWN*.12,0.)>=0,pad[0]+" supported")
			expect(core.sweep(p,p+Vector3.UP*1.45,.064)<0,pad[0]+" clear")
		real_site.free()
	print("SITE_SWAP ",count," checks ",("PASS" if failures==0 else "FAIL"))
	quit(0 if failures==0 else 3)
