extends Node3D
## Each instance belongs to exactly one clock, even for simultaneous samples.
const A=Color("27f7ec")
const B=Color("ff9426")
var clip
var sim
var counts=[0,0]
var models=[]

func pose(t):
	return clip.poses[clampi(t,0,clip.poses.size()-1)]

# Keep the body and motor hubs in proportion on 1S aircraft. Build the
# marker in normalized space, then scale the entire mesh in the shader.
func marker_scale():
	return sim.spec.wheelbase_m/.22 if sim.spec.get("whoop",false) else 1.

func rotor_geometry():
	return Vector2(sim.spec.wheelbase_m/sqrt(8.),sim.spec.prop_inches*.0127)/marker_scale()

func airframe(kind):
	var mesh=Parts.new()
	var span=rotor_geometry().x
	var prop=rotor_geometry().y
	var dark=Color("0b1723")
	for side in [-1.,1.]:
		var color=A if kind==1 else B
		mesh.block(Vector3.ZERO,Vector3(.029,.016,span*2.84),color.darkened(.18),side*PI*.25)
		for sign_x in [-1.,1.]:
			var at=Vector3(sign_x*span,.016,sign_x*side*span)
			var ring=CylinderMesh.new()
			ring.top_radius=prop*.95
			ring.bottom_radius=prop*.95
			ring.height=.008
			ring.radial_segments=12
			ring.rings=0
			mesh.piece(ring,at,dark)
			ring.top_radius=prop*.78
			ring.bottom_radius=prop*.78
			ring.height=.010
			mesh.piece(ring,at,color)
			var hub=CylinderMesh.new()
			hub.top_radius=.014
			hub.bottom_radius=.014
			hub.height=.024
			hub.radial_segments=7
			hub.rings=0
			mesh.piece(hub,at-Vector3.UP*.005,dark)
			mesh.block(at+Vector3.UP*.008,Vector3(.012,.003,.012),Color.WHITE)
		mesh.block(Vector3(side*.012,.024,.002),Vector3(.029,.048,.102),color)
	mesh.block(Vector3(0,.022,.024),Vector3(.061,.054,.013),dark)
	mesh.block(Vector3(0,.022,-.024),Vector3(.061,.054,.013),dark)
	mesh.block(Vector3(0,.014,.067),Vector3(.008,.008,.037),dark)
	mesh.block(Vector3(0,.014,.085),Vector3(.041,.009,.009),Color.WHITE)
	mesh.block(Vector3(0,.019,-.057),Vector3(.039,.036,.022),dark)
	mesh.block(Vector3(0,.019,-.069),Vector3(.021,.021,.006),Color.WHITE)
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=mesh.vertices
	arrays[Mesh.ARRAY_NORMAL]=mesh.normals
	arrays[Mesh.ARRAY_COLOR]=mesh.colors
	arrays[Mesh.ARRAY_INDEX]=mesh.indices
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var model=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	model.surface_set_material(0,mat)

	return model

class Parts extends RefCounted:
	var vertices=PackedVector3Array()
	var colors=PackedColorArray()
	var normals=PackedVector3Array()
	var indices=PackedInt32Array()
	func piece(mesh,loc,paint,rotation=Basis.IDENTITY):
		var data=mesh.surface_get_arrays(0)
		var offset=vertices.size()
		for p in data[Mesh.ARRAY_VERTEX]:
			vertices.append(rotation*p+loc)
			colors.append(paint)
		for n in data[Mesh.ARRAY_NORMAL]:normals.append(rotation*n)
		for i in data[Mesh.ARRAY_INDEX]:indices.append(i+offset)

	func block(p,size,c,angle=0.):
		var mesh=BoxMesh.new()
		mesh.size=size
		piece(mesh,p,c,Basis(Vector3.UP,angle))
