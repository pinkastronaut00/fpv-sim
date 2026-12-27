extends RefCounted
## Directional light, environment and horizon share one world-space direction.
## The night district owns its own environment and never enters this pass.

const LABELS=["Late sun","High cloud","Blue hour"]
const CODES=["sun","cloud","blue"]
const SKY=preload("res://site/Cloud.gdshader")
const HAZE={
	"Northbank":["aec4d3",.00083,"ffddb0"],
	"Tideway":["a1c9d4",.00109,"ffebd3"],
	"Estuary":["9cc8cd",.00083,"ffe9c9"],
	"Mesa":["dfbb9b",.00094,"ffdfb4"],
	"Meridian":["b1c4d5",.00121,"ffe5cf"],
}

static func set_light(site,setting:int):
	var key=site.KEYS[site.location]
	if key=="Violet" or site.env==null or site.daylight==setting:return
	var index=clampi(setting,0,LABELS.size()-1)
	var tint=HAZE.get(key,HAZE.Northbank)
	var env:Environment=site.env
	var sun:DirectionalLight3D=site.sun
	var material=ShaderMaterial.new()
	material.shader=SKY
	material.set_shader_parameter("panorama",preload("res://surface/industrial_sunset_02_puresky_4k.hdr"))
	material.set_shader_parameter("period",index)
	# Do not touch view quality, the flight camera or the shadow distances.
	sun.rotation_degrees=[Vector3(-22,-42,0),Vector3(-52,128,0),Vector3(-11,32,0)][index]
	material.set_shader_parameter("sun_dir",sun.basis.z.normalized())
	sun.light_color=Color([tint[2],"fff8ed","ffc6a2"][index])
	sun.light_energy=[4.1,2.58,1.14][index]
	sun.light_specular=[.9,.53,.58][index]
	sun.light_angular_distance=[.56,2.4,1.12][index]
	env.sky_rotation=Vector3.ZERO
	env.sky.sky_material=material
	env.ambient_light_color=Color(["b8cad7","c3d3df","a6b6dc"][index])
	env.ambient_light_sky_contribution=[.48,.57,.34][index]
	env.ambient_light_energy=[.70,.88,.93][index]
	env.tonemap_exposure=[.96,.92,1.15][index]
	env.tonemap_white=[5.7,5.45,4.95][index]
	env.fog_light_color=Color([tint[0],"bacfdc","9f92b5"][index])
	env.fog_density=tint[1]*[1.,1.20,1.47][index]
	env.fog_light_energy=[.67,.70,.46][index]
	env.fog_sun_scatter=[.071,.025,.14][index]
	env.fog_sky_affect=[.08,.10,.05][index]
	env.fog_aerial_perspective=[.43,.35,.42][index]
	env.ssao_intensity=[2.85,3.18,2.42][index]
	env.glow_intensity=[.30,.2,.53][index]
	env.glow_strength=[.68,.6,.77][index]
	env.glow_hdr_threshold=[1.57,1.76,1.22][index]
	env.ssr_enabled=key in ["Tideway","Estuary"]
	if key=="House":
		env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_sky_contribution=0.
		env.ambient_light_energy=.68
		env.fog_enabled=false
		env.ssao_intensity=1.65
	if key=="Northbank" and site.mats.has("glass"):
		site.mats.glass.set_shader_parameter("frosted_light",[.10,.93,.34][index])
	if key=="Meridian" and site.mats.has("paint"):
		site.mats.paint.set_shader_parameter("garage_stripes",true)
	site.daylight=index

static func garage(site):
	# Small pools at the ends of the ceiling strips beside the painted
	# columns. Keep the radius short to avoid lighting the floor below.
	for deck in 4:
		for z in [16.,30.,42.,56.]:
			for x in [-138.4,-120.4,-108.4,-96.4,-84.4,-69.6]:
				var lamp=SpotLight3D.new()
				lamp.position=Vector3(x,3.65+4.25*deck,z)
				lamp.rotation_degrees.x=-90
				lamp.light_color=Color("e8f3ff")
				lamp.light_energy=7.25
				lamp.light_specular=.35
				lamp.spot_attenuation=.69
				lamp.spot_angle_attenuation=.63
				lamp.spot_angle=62.
				lamp.spot_range=4.82
				lamp.distance_fade_enabled=true
				lamp.distance_fade_begin=48.
				lamp.distance_fade_length=27.
				site.add_child(lamp)
