extends RefCounted
## Short-range fixtures fill the rooms that receive little direct sunlight.

static func add_room_lights(site):
	site.env.ssao_radius=.38
	site.sun.shadow_bias=.055
	site.sun.shadow_normal_bias=.26
	for position in [
		Vector3(-1.9,2.25,1.1), Vector3(-1.9,2.25,-2.5),
		Vector3(2.3,2.25,1.1), Vector3(1.9,2.25,-2.3),
		Vector3(2.5,2.25,-5.7), Vector3(4.4,2.25,-7.6),
		Vector3(7.8,3.9,-4.3), Vector3(3.3,4.82,-3.4),
		Vector3(3.3,4.82,-7.5), Vector3(6.2,4.82,-7.7),
	]:
		var lamp=OmniLight3D.new()
		lamp.position=position
		lamp.omni_range=3.65
		lamp.omni_attenuation=1.15
		lamp.light_color=Color("fff1dc")
		lamp.light_energy=1.58
		lamp.light_specular=.38
		site.add_child(lamp)
