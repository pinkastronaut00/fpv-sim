extends Node3D

const MAIN_FONT=preload("res://fonts/BarlowCondensed-Bold.ttf")
const SURFACE=preload("res://site/Weather.gdshader")
const PLANTS=preload("res://site/Foliage.gdshader")
const Day=preload("res://site/Day.gd")
# Only these packaged names can be selected, including from saved pad IDs.
const HOUSE="House"
const KEYS=["Northbank","Tideway","Mesa","Meridian","Violet","Estuary",HOUSE]
const NAMES=["Northbank Works","Tideway Docks","Red Mesa","Meridian Plaza","Violet City","Estuary Quays","House"]

static func map_width(index:int) -> float:
	match KEYS[index]:
		"Estuary":return 4000.
		HOUSE:return 64.
		_:return 500.

static func sight_range(index:int) -> float:
	match KEYS[index]:
		"Estuary":return 8000.
		HOUSE:return 200.
		_:return 2000.

static func limit(index:int) -> float:
	return map_width(index)*.5+5.

const MATERIALS={
	"rock":["aerial_grass_rock",4.9,4.6,0.,.94,.17,1.],
	"brick":["factory_brick",1.88,1.68,.03,.72,.83,.02],
	"floor":["damaged_concrete_floor_02",5.34,1.16,.0,.65,1.32,.15],
	"asphalt":["worn_asphalt",4.25,1.9,.0,.71,1.25,.36],
	"crack":["cracked_concrete",5.3,1.12,.0,.53,1.1,.12],
	"iron":["rusty_metal_02",1.63,2.05,.36,.55,.68,.72],
	"paint":["rusty_metal_02",1.77,2.5,.08,.26,.42,.82],
	"green":["green_metal_rust",1.44,1.06,.26,.49,.74,.11],
	"wall":["concrete_wall_006",3.45,1.41,.02,.65,1.04,.21],
	"clad":["worn_corrugated_iron",2.75,1.85,.24,.88,.93,.50],
	"plate":["metal_plate",1.12,1.45,.47,.8,.61,.55],
	"red":["rusty_painted_metal",2.7,1.6,.18,.72,.61,.18],
}
static func for_pad(id:String) -> int:
	return maxi(0,KEYS.find(id.get_slice("/",0))) if "/" in id else 0

var location=0
var daylight=-1
var initial_light=0
var meta:Dictionary
var mats:Dictionary={}
var sun:DirectionalLight3D
var env:Environment
var solids:int
var _base_solids:Array=[]
var failures:Array=[]
var batches:int
var tri_count:int
var sky_field:ImageTexture3D
var sky_floor:ImageTexture
var occlusion:ImageTexture

static func _numbers(row:Array,offset:int,count:int) -> bool:
	for i in range(offset,offset+count):
		if not (row[i] is float or row[i] is int) or not is_finite(row[i]):return false
	return true

func _valid_meta(data) -> bool:
	if not data is Dictionary or not data.get("seed") is float or not is_finite(data.seed):return false
	for key in ["pads","labels","views","tests"]:
		if not data.get(key) is Array:return false
	if data.pads.is_empty() or data.tests.is_empty() or data.views.is_empty():return false
	var seen={}
	for pad in data.pads:
		if not pad is Array or pad.size() not in [6,9,10]:return false
		if not pad[0] is String or pad[0]=="" or not pad[1] is String or seen.has(pad[0]):return false
		if location==0:
			if "/" in pad[0]:return false
		elif not pad[0].begins_with(KEYS[location]+"/") or pad.size()<9:return false
		if not _numbers(pad,2,4) or preload("res://site/Boundary.gd").outside(point(pad,2),limit(location)):return false
		if pad.size()>6:
			for i in range(6,9):
				if not pad[i] is String:return false
		if pad.size()==10 and not _numbers(pad,9,1):return false
		seen[pad[0]]=true
	for probe in data.tests:
		if not probe is Array or probe.size()!=9 or not probe[0] is String:return false
		if not _numbers(probe,1,7) or probe[7]<0 or not probe[8] is bool:return false
	for item in data.views:
		if not item is Array or item.size()!=8 or not item[0] is String or not _numbers(item,1,7):return false
	for item in data.labels:
		if not item is Array or item.size()!=7 or not _numbers(item,0,3) or not _numbers(item,4,2):return false
		if not item[3] is String or not item[6] is String:return false
	return true

static func read_light_plane(f:FileAccess,size:int,packed:bool) -> PackedByteArray:
	if not packed:return f.get_buffer(size)
	if f.get_position()+4>f.get_length():return PackedByteArray()
	var length=f.get_32()
	if length<=0 or length>size+int(size*0.01)+64 or f.get_position()+length>f.get_length():
		return PackedByteArray()
	return f.get_buffer(length).decompress(size,FileAccess.COMPRESSION_DEFLATE)

func read_floor_layer(f:FileAccess,n:int,packed:bool):
	var data=read_light_plane(f,n*n,packed)
	if data.size()!=n*n:return null
	var source=Image.create_from_data(n,n,false,Image.FORMAT_R8,data)
	source.generate_mipmaps()
	return ImageTexture.create_from_image(source)

func read_lighting():
	var f=FileAccess.open("res://%s-light.site"%KEYS[location],FileAccess.READ)
	if not f or f.get_length()<16:return false
	var magic=f.get_buffer(4).get_string_from_ascii()
	var packed=magic=="KL03" and KEYS[location]=="Estuary"
	if not packed and magic!="KL02":return false
	var n=f.get_32()
	var count=f.get_32()
	var apron=f.get_32()
	var side=2048 if KEYS[location]=="Estuary" else 512
	if n!=side or count!=40 or apron!=side*4:return false
	if not packed and f.get_length()!=16+n*n*count+apron*apron*2:return false
	var images:Array[Image]=[]
	for i in count:
		var data=read_light_plane(f,n*n,packed)
		if data.size()!=n*n:return false
		images.append(Image.create_from_data(n,n,false,Image.FORMAT_R8,data))
	sky_field=ImageTexture3D.new()
	if sky_field.create(Image.FORMAT_R8,n,n,count,false,images)!=OK:return false
	sky_floor=read_floor_layer(f,apron,packed)
	if sky_floor==null:return false
	occlusion=read_floor_layer(f,apron,packed)
	return occlusion!=null and f.get_position()==f.get_length()

func _texture(shader:ShaderMaterial,slot:String,path:String) -> bool:
	if not ResourceLoader.exists(path,"Texture2D"):return false
	var texture=load(path) as Texture2D
	if not texture:return false
	shader.set_shader_parameter(slot,texture)
	return true

func material(key:String):
	# Mesh and collision groups stay separate. The overlapping apron, lip
	# and visual hills all sample the same terrain in world metres.
	if key in ["grass","wild"]:
		key="yard"
	if mats.has(key):
		return mats[key]
	var m
	if key=="yard":
		m=ShaderMaterial.new()
		m.shader=preload("res://site/Ground.gdshader")
		var file=FileAccess.open("res://Northbank-ground.site",FileAccess.READ)
		if not file or file.get_buffer(4).get_string_from_ascii()!="KG01":return null
		var n=file.get_32()
		if n not in [1024,2048,4096] or file.get_length()!=8+4*n*n:return null
		var sheet=Image.create_from_data(n,n,false,Image.FORMAT_RGBA8,file.get_buffer(4*n*n))
		sheet.generate_mipmaps()
		m.set_shader_parameter("grade",ImageTexture.create_from_image(sheet))
		var names=["worn_asphalt","damaged_concrete_floor_02","leafy_grass","cracked_concrete","aerial_grass_rock"]
		var ids=["asphalt","slab","meadow","split","ridge"]
		for j in names.size():
			for channel in ["diff","nor_gl"]:
				if not _texture(m,ids[j]+"_"+channel,"res://surface/"+names[j]+"_"+channel+"_1k.jpg"):return null
		m.set_shader_parameter("ridge_arm",preload("res://surface/aerial_grass_rock_arm_1k.jpg"))
	elif key=="canopy":
		m=ShaderMaterial.new()
		m.shader=preload("res://site/Canopy.gdshader")
		if not _texture(m,"leaves","res://Northbank-canopy.png"):return null
	elif key in ["tuft","twig","leaf","ivy"]:
		var file={"tuft":"grass_medium_01","twig":"pine_tree_01_twig","leaf":"tree_small_02_leaves","ivy":"nettle_plant"}[key]
		m=ShaderMaterial.new()
		m.shader=PLANTS
		if not _texture(m,"leaves","res://surface/"+file+"_diff_1k.jpg"):return null
		if not _texture(m,"cutout","res://surface/"+file+"_alpha_1k.jpg"):return null
		m.set_shader_parameter("light_level",2.3 if key=="tuft" else (1.65 if key=="ivy" else 1.55))
	elif key=="water":
		m=ShaderMaterial.new()
		m.shader=preload("res://site/Water.gdshader")
		m.set_shader_parameter("ripples",preload("res://surface/aerial_grass_rock_nor_gl_1k.jpg"))
		m.set_shader_parameter("sky_floor",sky_floor)
		m.set_shader_parameter("contact",occlusion)
		m.set_shader_parameter("harbor_bake",KEYS[location] in ["Tideway","Estuary"])
	elif key=="glass":
		m=ShaderMaterial.new()
		m.shader=preload("res://site/Glass.gdshader")
		m.set_shader_parameter("night",KEYS[location]=="Violet")
		m.set_shader_parameter("frost",preload("res://surface/concrete_wall_006_diff_1k.jpg"))
		m.set_shader_parameter("ripples",preload("res://surface/metal_plate_nor_gl_1k.jpg"))
	elif key=="lamp" and KEYS[location]=="Violet":
		m=ShaderMaterial.new()
		m.shader=preload("res://site/Neon.gdshader")
	elif key in ["house","house_glass"]:
		m=StandardMaterial3D.new()
		m.vertex_color_use_as_albedo=true
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		if key=="house_glass":
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color=Color(.74,.91,1.,.32)
			m.roughness=.14
		else:
			m.roughness=.78
	elif key in ["lamp","bark"]:
		m=StandardMaterial3D.new()
		m.vertex_color_use_as_albedo=true
		if key=="lamp":
			m.emission_enabled=true
			m.emission=Color("ffbf76")
			m.emission_energy_multiplier=2.3 if KEYS[location]=="Meridian" else 3.3
		if key=="bark":
			m.albedo_texture=preload("res://surface/pine_tree_01_bark_diff_1k.jpg")
			m.roughness=.92
			m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		var a=MATERIALS[key]
		var file="res://surface/"+a[0]+"_"
		m=ShaderMaterial.new()
		m.shader=SURFACE
		if not _texture(m,"patina",file+"diff_1k.jpg"):return null
		if not _texture(m,"relief",file+"nor_gl_1k.jpg"):return null
		if not _texture(m,"packed_arm",file+"arm_1k.jpg"):return null
		m.set_shader_parameter("erosion",preload("res://surface/concrete_wall_006_diff_1k.jpg"))
		m.set_shader_parameter("tile",a[1])
		m.set_shader_parameter("brightness",a[2])
		m.set_shader_parameter("metal",a[3])
		m.set_shader_parameter("depth",a[4])
		m.set_shader_parameter("age",a[5])
		m.set_shader_parameter("tint_mix",a[6])
		m.set_shader_parameter("kind",2 if key=="rock" else (1 if key in ["floor","crack","asphalt"] else 0))
		m.set_shader_parameter("night",KEYS[location]=="Violet")
	if key=="yard" or MATERIALS.has(key):
		m.set_shader_parameter("sky_floor",sky_floor)
		m.set_shader_parameter("contact",occlusion)
	if MATERIALS.has(key):
		m.set_shader_parameter("sky_field",sky_field)
		if KEYS[location]=="Estuary":
			m.set_shader_parameter("quay",true)
			m.set_shader_parameter("sheet_metal",key=="clad")
	if MATERIALS.has(key) or key=="water":
		m.set_shader_parameter("sky_span",4096. if KEYS[location]=="Estuary" else 512.)
	mats[key]=m
	return m

func build(core,render=true,index=0):
	if index<0 or index>=KEYS.size():return false
	location=index
	core.begin_site()
	var valid=_load_site(core,render)
	# Failed reads, bad pads and failed collision probes must all leave the
	# active collision tree untouched, even if the deck has already rendered.
	return core.finish_site(valid and failures.is_empty())

func rebuild_collision(core,extra_surfaces:Array=[]) -> int:
	if core==null or _base_solids.is_empty():return -1
	core.begin_site()
	for batch in _base_solids:
		if not core.surface(batch.pos,batch.idx,batch.solid):
			core.finish_site(false)
			return -1
	for surf in extra_surfaces:
		if not surf is Dictionary:
			core.finish_site(false)
			return -1
		var pos=surf.get("pos")
		var idx=surf.get("idx")
		if not (pos is PackedVector3Array) or not (idx is PackedInt32Array):
			core.finish_site(false)
			return -1
		if idx.is_empty():continue
		var solid_count:int=int(surf.get("solid",idx.size()))
		if not core.surface(pos,idx,solid_count):
			core.finish_site(false)
			return -1
	var count:int=core.bake()
	if count<=0:
		core.finish_site(false)
		return -1
	if not core.finish_site(true):return -1
	solids=count
	return count

func _geometry_file() -> FileAccess:
	return FileAccess.open("res://%s.site"%KEYS[location],FileAccess.READ)

func _load_site(core,render:bool) -> bool:
	var start=Time.get_ticks_msec()
	_base_solids.clear()
	var f=_geometry_file()
	if not f or f.get_length()<12 or f.get_buffer(4).get_string_from_ascii()!="KFP3":return false
	var length=f.get_32()
	if length<2 or length>8*1024*1024 or length>f.get_length()-12:return false
	var decoded=JSON.parse_string(f.get_buffer(length).get_string_from_utf8())
	if not _valid_meta(decoded):return false
	meta=decoded
	if render and KEYS[location]!=HOUSE and not read_lighting():return false
	batches=f.get_32()
	if batches<=0 or batches>65536:return false
	for i in batches:
		var size=f.get_32()
		if size<1 or size>128 or f.get_position()+size+12>f.get_length():return false
		var key=f.get_buffer(size).get_string_from_utf8()
		if not MATERIALS.has(key) and key not in ["yard","grass","wild","canopy","tuft","twig","leaf","ivy","water","glass","lamp","bark","house","house_glass"]:return false
		var n=f.get_32()
		var count=f.get_32()
		var solid=f.get_32()
		if n<3 or count<3 or count%3 or solid>count or solid%3:return false
		if f.get_position()+n*48+count*4>f.get_length():return false
		var pos=f.get_buffer(n*12).to_vector3_array()
		var normal=f.get_buffer(n*12).to_vector3_array()
		var uv=f.get_buffer(n*8).to_vector2_array()
		var col=f.get_buffer(n*16).to_color_array()
		var idx=f.get_buffer(count*4).to_int32_array()
		if f.get_error()!=OK or not core.vertex_data(normal,uv,col,n) or not core.surface(pos,idx,solid):return false
		if solid>0:
			_base_solids.append({"pos":pos,"idx":idx.slice(0,solid),"solid":solid})
		tri_count+=int(count/3.)
		if not render:continue
		var mat=material(key)
		if not mat:return false
		var a=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=pos
		a[Mesh.ARRAY_NORMAL]=normal
		a[Mesh.ARRAY_TEX_UV]=uv
		a[Mesh.ARRAY_COLOR]=col
		a[Mesh.ARRAY_INDEX]=idx
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		mesh.surface_set_material(0,mat)
		var inst=MeshInstance3D.new()
		inst.mesh=mesh
		if key in ["tuft","lamp","wild","house_glass"]:
			inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key=="tuft":
			inst.visibility_range_end=136.
			inst.visibility_range_end_margin=22.
		add_child(inst)
	if f.get_position()!=f.get_length():return false
	f.close()
	solids=core.bake()
	if solids<=0:return false
	for test in meta.tests:
		var t=core.probe_site(point(test,1),point(test,4),test[7])
		if (t<0)!=test[8]:
			failures.append(test[0])
			print("BLOCK ",test[0]," at ",t," ",point(test,1).lerp(point(test,4),t))
	for pad in meta.pads:
		if not _pad_clear(core,pad):
			failures.append(pad[1])
			print("PAD BLOCK ",pad[1])
	if render and failures.is_empty():
		for data in meta.labels:
			var signboard=Label3D.new()
			signboard.font=MAIN_FONT
			signboard.outline_size=0
			signboard.font_size=128
			signboard.text=data[3]
			signboard.modulate=Color(data[6])
			signboard.shaded=KEYS[location]!="Violet"
			signboard.double_sided=false
			signboard.alpha_cut=Label3D.ALPHA_CUT_DISCARD
			signboard.position=point(data,0)
			signboard.pixel_size=data[4]/108.
			signboard.rotation_degrees.y=data[5]
			add_child(signboard)
		lighting()
	print(KEYS[location].to_upper()," ",meta.seed," | ",batches," batches | ",tri_count," faces | ",solids," solid | ",meta.tests.size()," probes + ",meta.pads.size()," pads | ",failures.size()," failed | ",Time.get_ticks_msec()-start," ms")
	return true

func _pad_clear(core,pad:Array) -> bool:
	# Test the body and four prop envelopes from Collision.hpp for a level
	# lift at the authored yaw. Include all catalogue arm lengths.
	var origin=point(pad,2)
	var lift=Vector3.UP*1.45
	var floor_hit=core.probe_site(origin,origin+Vector3.DOWN*.12,0.)
	if floor_hit<0:return false
	var body=origin+Vector3.UP*.008
	# Flight headings increase to the right. Positive Godot yaw turns left.
	var yaw=Basis(Vector3.UP,-deg_to_rad(pad[5]))
	const Parts=preload("res://catalog/Catalog.gd")
	var radius=0.
	for prop in Parts.options("prop"):radius=maxf(radius,prop.prop_inches*.0127)
	# Large propellers add a lower body support. Sweep from the lowest
	# start to the original upper limit, keeping ceiling checks intact.
	var extra=maxf(0.,radius-5.1*.0127)
	# The lower support reaches 65 mm + extra below the motor plane, and the
	# authored origin sits about 72 mm above the pad. Past roughly 5.65-inch
	# props that support starts inside the pad, and the solver lifts the
	# craft until it rests on it. Sweep from that settled height instead of
	# from inside the pad surface. Props that already clear the pad keep the
	# original sweep exactly.
	var floor_y=origin.y-.12*floor_hit
	var settled=maxf(0.,floor_y+.065+extra-origin.y)
	var rise=Vector3.UP*settled
	if core.probe_site(body-Vector3.UP*extra+rise,body+lift+rise,.073)>=0:return false
	for frame in Parts.options("frame"):
		var arm=frame.wheelbase_m/sqrt(8.)
		for dx in [-arm,arm]:
			for dz in [-arm,arm]:
				var motor=origin+yaw*Vector3(dx,0,dz)+rise
				if core.probe_site(motor,motor+lift,radius)>=0:return false
	return true

static func point(a:Array,i:int):
	return Vector3(a[i],a[i+1],a[i+2])

func lighting():
	var world=WorldEnvironment.new()
	env=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_white=6.4
	env.fog_enabled=true
	env.ssao_enabled=true
	env.ssao_radius=1.21
	env.ssao_detail=1.04
	env.ssao_light_affect=.43
	env.glow_enabled=true
	world.environment=env
	add_child(world)
	sun=DirectionalLight3D.new()
	sun.shadow_enabled=true
	sun.shadow_bias=.043
	sun.shadow_normal_bias=.66
	sun.directional_shadow_max_distance=156
	sun.directional_shadow_split_1=.083
	sun.directional_shadow_split_2=.23
	sun.directional_shadow_split_3=.53
	sun.directional_shadow_blend_splits=true
	add_child(sun)
	if KEYS[location]=="Violet":
		preload("res://site/Night.gd").light(self)
		return
	Day.set_light(self,initial_light)
	if KEYS[location]==HOUSE:preload("res://site/HouseLight.gd").add_room_lights(self)
	if KEYS[location]=="Meridian":Day.garage(self)
	if location!=0:return
	# Surviving sodium work lights pick out columns on either side of the
	# aisle. The fixtures themselves are already part of the structure.
	for z in [-24,-8,0,16,24]:
		for s in [-1,1]:
			if (s==1 and z==-8) or (s==-1 and z==16):continue
			var spot=SpotLight3D.new()
			spot.position=Vector3(s*9,13.49,z)
			spot.rotation_degrees.x=-90
			spot.spot_angle=44
			spot.spot_angle_attenuation=.74
			spot.spot_range=16.
			spot.spot_attenuation=.95
			spot.light_color=Color("ffbf79")
			spot.light_energy=.98
			spot.light_specular=.58
			add_child(spot)
