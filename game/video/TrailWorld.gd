extends "TrailPrints.gd"
## Fixed, non-colliding flight scenery. Rendering this node never owns the
## camera, samples the radio, interrupts the flight gate or moves the quad.
const PAGE=640
enum { BOTH, PAIRS, CYAN, AMBER, HIDDEN }
var cursor=0
var intervals=[]
var mode=0
var built=false
var pages=[]
var focus_point=Vector3.ZERO
var paint

func prepare(host,source):
	sim=host
	clip=source
	paint=ShaderMaterial.new()
	paint.shader=Shader.new()
	# Draw cyan first, then translucent amber with open prop centres.
	# Neither layer masks the other in the depth buffer. Scenery still occludes both.
	paint.shader.code="""shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform float visibility_scale=2.;
uniform bool physical_size=false;
uniform bool overlay=false;
uniform vec2 rotor;
uniform float marker_scale=1.;
varying vec3 local_pos;
void vertex() {
	local_pos=VERTEX;
	float d=distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz);
	float size=physical_size?1.:min(1.5,visibility_scale*max(INSTANCE_CUSTOM.w,min(.9,d*.048)));
	VERTEX*=smoothstep(.18,.54,d)*size*marker_scale;
}
void fragment() {
	float light=mix(.59,1.,abs(dot(normalize(NORMAL),normalize(VIEW))));
	float radius=length(abs(local_pos.xz)-vec2(rotor.x))/rotor.y;
	bool disc=abs(local_pos.y-.016)<.0051 && radius<.96;
	if (disc && overlay && radius<.55) discard;
	ALBEDO=COLOR.rgb*light;
	ALPHA=overlay ? (disc ? .82 : .52) : 1.;
}"""
	for i in 2:
		var model=airframe(i+1)
		var mat=paint.duplicate()
		mat.render_priority=i
		mat.set_shader_parameter("rotor",rotor_geometry())
		mat.set_shader_parameter("marker_scale",marker_scale())
		model.surface_set_material(0,mat)
		models.append(model)
	update_size()
	set_process(false)
	visible=false

func update_size():
	for model in models:
		var mat=model.surface_get_material(0)
		mat.set_shader_parameter("visibility_scale",[.65,1.,1.6,1.][clip.size_index])
		mat.set_shader_parameter("physical_size",clip.size_index==3)

func discard():
	set_process(false)
	visible=false
	built=false
	for group in pages:
		for model in group:
			if model:
				model.visible=false
				model.queue_free()
	pages.clear()
	counts=[0,0]
	intervals=[]

func place(view=BOTH):
	discard()
	if clip.poses.is_empty():return
	mode=view
	cursor=0
	intervals=clip.ms.duplicate()
	focus_point=pose(floori((clip.poses.size()-1)*.5)).origin
	style()
	append_page()
	set_process(not built)

func append_page():
	# Page by time. Half-open windows keep both grids anchored at C.
	var end=clip.poses.size()
	var stop=mini(end,cursor+PAGE*mini(intervals[0],intervals[1]))
	var page=[null,null]
	for i in 2:
		var stride=intervals[i]
		var first=0
		if mode==PAIRS:
			# At each common observation time, compare t-A with t-B.
			stride=maxi(100,2*maxi(intervals[0],intervals[1]))
			first=maxi(intervals[0],intervals[1])
		var begin=first+ceili(maxi(0,cursor-first)/float(stride))*stride
		if begin>=stop:continue
		var times=range(begin,stop,stride)
		var batch=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_custom_data=true
		batch.mesh=models[i]
		batch.instance_count=times.size()
		for k in times.size():
			var tick=times[k]-(intervals[i] if mode==PAIRS else 0)
			var left=maxi(0,tick-20)
			var right=mini(end-1,tick+20)
			var delta=pose(right).origin-pose(left).origin
			var speed=delta.length()/maxi(1,right-left)
			var spacing=absi(intervals[1]-intervals[0]) if mode==PAIRS else mini(intervals[0],intervals[1])
			var size=clampf(speed*spacing/.28,.22,1.)
			batch.set_instance_transform(k,pose(tick))
			batch.set_instance_custom_data(k,Color(0,0,0,size))
		counts[i]+=times.size()
		var node=MultiMeshInstance3D.new()
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=2.5
		node.multimesh=batch
		node.visible=mode!=[AMBER,CYAN][i]
		add_child(node)
		page[i]=node
	pages.append(page)
	cursor=stop
	built=cursor>=end

func _process(_dt):
	if not built and not intervals.is_empty():append_page()
	if built:set_process(false)

func style():
	visible=mode!=HIDDEN
	for i in 2:
		models[i].surface_get_material(0).set_shader_parameter("overlay",i==1 and mode in [BOTH,PAIRS])
		for page in pages:
			if page[i]:page[i].visible=mode!=[AMBER,CYAN][i]

func cycle():
	if intervals.is_empty():return
	var next=(mode+1)%5
	if next==PAIRS and clip.poses.size()<=maxi(intervals[0],intervals[1]):next=CYAN
	if mode==PAIRS or next==PAIRS:place(next)
	else:
		mode=next
		style()

func sync():
	if clip.poses.is_empty() or clip.recording:return
	if intervals!=clip.ms:
		place(BOTH if mode==PAIRS and clip.poses.size()<=maxi(clip.ms[0],clip.ms[1]) else mode)
