extends RefCounted

const Parts=preload("res://catalog/Catalog.gd")
const Fleet=preload("res://catalog/Fleet.gd")
const Kit=preload("res://catalog/Kit.gd")
const Match=preload("res://aircraft/Match.gd")
const Modes=preload("res://aircraft/ModesView.gd")
const FILE="user://hangar-v1.json"
const MAX_HANGAR_BYTES=1024*1024
const MAX_RADIO_BYTES=1024 # Same limit as the native calibration reader.

# Missing means automatic CH5 / CH6 and keyboard Turtle. Zero means
# keyboard, and a negative channel number reverses the switch direction.
static func _read_aux(source:Dictionary, target:Dictionary) -> bool:
	var used:={}
	var clean:={}
	for key in ["udp_arm","udp_flight_mode","udp_turtle"]:
		var fallback:=0 if key=="udp_turtle" else 1
		var raw=source.get(key,fallback)
		if typeof(raw) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(raw) or absf(raw)>16 or int(raw)!=raw:
			return false
		var choice:=int(raw)
		if choice!=fallback and choice!=0 and absi(choice)<5:return false
		var channel:=(5 if key=="udp_arm" else 6) if choice==1 else absi(choice)
		if channel!=0 and used.has(channel):return false
		used[channel]=true
		if choice!=fallback:clean[key]=choice
	for key in ["udp_arm","udp_flight_mode","udp_turtle"]:
		if clean.has(key):target[key]=clean[key]
		else:target.erase(key)
	return true

const DEFAULT_OPTIONS={
	"input":"keys","radio":"","pad":"apron","volume":55,"sticks":true,"osd":true,
	"infinite_battery":false,"video_fx":true,"lens":true,"latency":false,"wind":0,"quality":1,"limit":165,"fullscreen":false,
	"custom_delay":false,"video_ms":0,"input_ms":0,
	"fps":false,"active":"k5","launches":0,"daylight":0
}
var global_settings=DEFAULT_OPTIONS.duplicate()
var airframes:Array=[]
var index=0
var warning=""
var file_path=FILE
var valid_primary=false
var valid_backup=false
var allow_write=true
var newer_schema=false
var _pending={}

# Byte counts for the pinned SimITL storage format. Its reader does the
# authoritative content validation before a controller can be used.
const IMAGE_BYTES={"controller.eeprom":32768,"hd.osd":172,"analog.osd":172}

func _init(file=FILE):
	file_path=file
	airframes=[_stock()]

func _stock():
	return {"id":"k5","name":"K5 Freestyle","parts":Parts.defaults(),"tilt":25,"fov":118,"accent":0,
			"controller":"firmware","firmware_seen":false,"rates":[70,70,56],"expo":[25,25,20],"center":[14,14,12],
			"optics":{},"last_hd":"hd_cam","match_data":{},"motor_limit":100,"mode_ranges":Modes.normalize(null)}

static func motor_limit(value) -> int:
	if typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(value) and value>=50 and value<=100 and value==int(value):
		return int(value)
	return 100

func active():
	return airframes[index]

func directory(which=-1):
	var item=airframes[index if which<0 else which]
	return ProjectSettings.globalize_path("user://aircraft/"+item.id)

func safe_id(s):
	if typeof(s)!=TYPE_STRING or s.is_empty() or s.length()>40 or not s.is_valid_identifier() or s.to_lower()!=s:return false
	if s in ["con","aux","prn","nul"] or (s.length()==4 and s.left(3) in ["com","lpt"] and s[3].is_valid_int()):return false
	return true

func display_name(raw):
	var result=""
	for c in str(raw):
		var n=c.unicode_at(0)
		# Keep ordinary RTL text and joined emoji. Strip controls, line breaks
		# and directional overrides which can reorder adjacent menu text.
		if n<32 or (n>=127 and n<=159) or n in [0x061c,0x200e,0x200f,0xfeff]:continue
		if (n>=0x2028 and n<=0x202e) or (n>=0x2066 and n<=0x206f):continue
		result+=c
		if result.length()>=23:break
	result=result.strip_edges()
	return "Freestyle" if result=="" else result

func _safe_root() -> bool:
	var user=DirAccess.open("user://")
	return user and not user.is_link("aircraft") and not user.file_exists("aircraft")

func _inspect_images() -> bool:
	if not _safe_root():return false
	var folder=DirAccess.open("user://aircraft")
	if not folder:return not DirAccess.dir_exists_absolute("user://aircraft")
	for a in airframes:
		if folder.is_link(a.id) or folder.file_exists(a.id):return false
		if not folder.dir_exists(a.id):continue
		var dir=DirAccess.open("user://aircraft/"+a.id)
		if not dir:return false
		for file in IMAGE_BYTES:
			if dir.is_link(file):return false
			if dir.file_exists(file) or dir.dir_exists(file):a.firmware_seen=true
	return true

func _read(path:String):
	if not FileAccess.file_exists(path):return {}
	var f=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>MAX_HANGAR_BYTES:return {}
	var parsed=JSON.new()
	if parsed.parse(f.get_as_text())!=OK:return {}
	var data=parsed.data
	if typeof(data)!=TYPE_DICTIONARY or typeof(data.get("version")) not in [TYPE_INT,TYPE_FLOAT]:return {}
	if data.version>1:
		newer_schema=true
		return {}
	if data.version!=1 or typeof(data.get("options"))!=TYPE_DICTIONARY or typeof(data.get("airframes"))!=TYPE_ARRAY:return {}
	# Dropping a damaged row and then saving would rotate a partial hangar
	# over the full backup. Validate the entire set before changing memory.
	if data.airframes.is_empty() or data.airframes.size()>32:return {}
	var valid=[]
	var used={}
	for entry in data.airframes:
		if typeof(entry)!=TYPE_DICTIONARY or not safe_id(entry.get("id")) or used.has(entry.id):return {}
		if typeof(entry.get("parts"))!=TYPE_DICTIONARY:return {}
		var a=_stock()
		a.id=entry.id
		used[a.id]=true
		a.name=display_name(entry.get("name","Freestyle"))
		if entry.has("class_id"):
			var cid=Fleet.normalize_class(entry.get("class_id"))
			if cid!="freestyle5":a.class_id=cid
		a.parts=Parts.normalize(entry.parts)
		a.match_data=Match.normalize(entry.get("match_data"))
		a.motor_limit=motor_limit(entry.get("motor_limit"))
		a.mode_ranges=Modes.normalize(entry.get("mode_ranges"))
		a.tilt=clampi(str(entry.get("tilt",25)).to_int(),0,60)
		a.fov=clampi(str(entry.get("fov",118)).to_int(),75,150)
		if typeof(entry.get("optics"))==TYPE_DICTIONARY:
			for item in Parts.options("camera", Parts.part("frame", a.parts.frame).get("whoop", false)):
				var saved=Kit.lens_pair(entry.optics.get(item.id))
				if not saved.is_empty():a.optics[item.id]=saved
		Kit.restore(a,entry)
		a.accent=clampi(str(entry.get("accent",0)).to_int(),0,4)
		a.controller="acro" if typeof(entry.get("controller"))==TYPE_STRING and entry.controller=="acro" else "firmware"
		# A v1 manifest written before this flag existed could already have a
		# tune. Losing its whole directory must not silently seed a stock one.
		a.firmware_seen=entry.firmware_seen if typeof(entry.get("firmware_seen"))==TYPE_BOOL else a.controller=="firmware"
		for k in ["rates","center","expo"]:
			if typeof(entry.get(k))==TYPE_ARRAY and entry[k].size()==3:
				for i in 3:
					a[k][i]=clampi(str(entry[k][i]).to_int(),0 if k=="expo" else 1,100 if k=="expo" else 199)
		valid.append(a)
	if data.options.has("active") and (typeof(data.options.active)!=TYPE_STRING or not used.has(data.options.active)):return {}
	return {"airframes":valid,"options":data.options}

static func daylight_choice(value) -> int:
	# JSON numbers reopen as floats. Array membership is type-sensitive.
	if typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(value) and value>=0 and value<=2 and int(value)==value:
		return int(value)
	return 0

func _load(data):
	airframes=data.airframes
	var g=global_settings
	g.active=airframes[0].id
	for k in g:
		var v=data.options.get(k)
		if k=="daylight":
			g[k]=daylight_choice(v)
			continue
		if typeof(v)==typeof(g[k]):g[k]=v
		elif typeof(g[k])==TYPE_INT and typeof(v)==TYPE_FLOAT:g[k]=int(v)
	var raw_udp_mode=data.options.get("udp_mode","off")
	var udp_mode:String=str(raw_udp_mode).strip_edges().to_lower() if typeof(raw_udp_mode)==TYPE_STRING else "off"
	if udp_mode not in ["off","auto","elrs","tbs"]:udp_mode="off"
	if udp_mode!="off":g["udp_mode"]=udp_mode
	else:g.erase("udp_mode")
	var raw_udp_port=data.options.get("udp_port",11000)
	var udp_port:int=int(raw_udp_port) if typeof(raw_udp_port) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(raw_udp_port)) and int(raw_udp_port)>=1024 and int(raw_udp_port)<=65535 else 11000
	if udp_port!=11000:g["udp_port"]=udp_port
	else:g.erase("udp_port")
	if g.input not in ["radio","udp"]:g.input="keys"
	if g.input=="udp" and udp_mode=="off":g.input="keys"
	if not _read_aux(data.options,g):
		if g.input=="udp":g.input="keys"
		g.erase("udp_mode")
		warning="Invalid Wi-Fi switch assignments. Check Radio Setup."
	if g.radio.to_utf8_buffer().size()>MAX_RADIO_BYTES:
		g.radio=""
		g.input="keys"
		warning="Radio calibration too large. Using keyboard."
	g.wind=clampi(g.wind,0,3)
	for pair in [["wind_dir",8],["wind_gust",3]]:
		var key:String=pair[0]
		var raw=data.options.get(key,0)
		var val:int=clampi(int(raw),0,int(pair[1])) if typeof(raw) in [TYPE_INT,TYPE_FLOAT] and is_finite(raw) else 0
		if val!=0:g[key]=val
		else:g.erase(key)
	# Moving Chase Targets were removed from 1.5 (deferred to 3.0). Saves written by
	# 1.5 previews may still carry a "chase" option; ignore it and drop it on save.
	g.erase("chase")
	g.video_ms=clampi(g.video_ms,0,120)
	g.input_ms=clampi(g.input_ms,0,120)
	g.volume=clampi(g.volume,0,100)
	g.quality=clampi(g.quality,0,2)
	if not g.limit in [0,60,90,120,144,165,240]:g.limit=165
	index=0
	for i in airframes.size():
		if airframes[i].id==g.active:index=i

func _safe_file(path) -> bool:
	var dir=DirAccess.open(path.get_base_dir())
	return dir and not dir.is_link(path.get_file()) and not dir.dir_exists(path.get_file())

func _preserve(path):
	# Reopening the same damaged save must not produce an unbounded number
	# of recovery files. Compare the entire digest before trusting a copy.
	var digest=FileAccess.get_sha256(path)
	var copy=path+".recovery-"+digest.left(20)
	if digest.is_empty() or not _safe_file(copy):return false
	if not FileAccess.file_exists(copy) and DirAccess.copy_absolute(path,copy)!=OK:return false
	return FileAccess.get_sha256(copy)==digest

func _unique_id(prefix):
	var name=prefix+str(int(Time.get_unix_time_from_system()))+"_"+str(Time.get_ticks_usec())
	var folder=DirAccess.open("user://aircraft")
	for a in airframes:
		if a.id==name:return ""
	if folder and (folder.is_link(name) or folder.file_exists(name) or folder.dir_exists(name)):return ""
	return name

func restore():
	if copying():return false
	warning=""
	newer_schema=false
	allow_write=true
	airframes=[_stock()]
	index=0
	global_settings.clear()
	global_settings.merge(DEFAULT_OPTIONS)
	# A future backup can be the pilot's only save from a newer build.
	# Inspect both generations before accepting or replacing either one.
	var backup=file_path+".bak"
	var primary_ok=_safe_file(file_path)
	var backup_ok=_safe_file(backup)
	var primary=_read(file_path) if primary_ok else {}
	var previous=_read(backup) if backup_ok else {}
	valid_primary=not primary.is_empty()
	valid_backup=not previous.is_empty()
	if newer_schema:
		allow_write=false
		active().controller="acro"
		warning="Hangar requires a newer Kiln. Temporary Acro only."
		return false
	var recovered=not valid_primary and not previous.is_empty()
	if valid_primary:_load(primary)
	elif recovered:
		_load(previous)
		warning=("Recovered the previous hangar save. "+warning).strip_edges()
	# Keep a readable selection available even if the other generation is
	# obstructed. No writes or controller initialization until it is fixed.
	if not primary_ok or not backup_ok or not _inspect_images():
		allow_write=false
		active().controller="acro"
		warning="Hangar storage unavailable. Temporary Acro only."
		return valid_primary or recovered
	if not valid_primary and not recovered and (FileAccess.file_exists(file_path) or FileAccess.file_exists(backup) or DirAccess.dir_exists_absolute(directory())):
		# Never let the first launch of a new hangar change a stranded K5.
		var id=_unique_id("rescue_")
		if id.is_empty():
			allow_write=false
			active().controller="acro"
			warning="Could not reserve a recovery aircraft. Temporary Acro only."
			return false
		active().id=id
		active().firmware_seen=false
		global_settings.active=id
		warning="Hangar missing or damaged. Originals retained. Using a new aircraft."
	var damaged=[]
	if not valid_primary and FileAccess.file_exists(file_path):damaged.append(file_path)
	if previous.is_empty() and FileAccess.file_exists(backup):damaged.append(backup)
	for path in damaged:
		if not _preserve(path):
			allow_write=false
			active().controller="acro"
			warning="Hangar read only. Could not preserve damaged save."
			break
	return valid_primary or recovered

func _saved_airframes() -> Array:
	# Omit empty settings so opening an unchanged older hangar does not
	# replace its last distinct backup just to add an empty object.
	var rows=[]
	for aircraft in airframes:
		var row=aircraft.duplicate()
		var data=Match.normalize(row.get("match_data"))
		if data.is_empty():row.erase("match_data")
		else:row.match_data=data
		var cap=motor_limit(row.get("motor_limit"))
		if cap==100:row.erase("motor_limit")
		else:row.motor_limit=cap
		var ranges=Modes.normalize(row.get("mode_ranges"))
		if ranges.angle==0 and ranges.horizon==0:row.erase("mode_ranges")
		else:row.mode_ranges=ranges
		if row.has("class_id") and Fleet.normalize_class(row.get("class_id"))=="freestyle5":
			row.erase("class_id")
		rows.append(row)
	return rows

func store():
	if not allow_write or copying():return false
	if global_settings.radio.to_utf8_buffer().size()>MAX_RADIO_BYTES:
		warning="Radio calibration too large. Previous save retained."
		return false
	global_settings.active=active().id
	var options=global_settings.duplicate()
	# Preserve the last distinct backup when opening an unchanged older save.
	if not is_same(options.get("infinite_battery"),true):options.erase("infinite_battery")
	for key in ["daylight","wind_dir","wind_gust"]:
		if int(options.get(key,0))==0:options.erase(key)
	var save_udp_mode:String=str(options.get("udp_mode","off")).strip_edges().to_lower()
	if save_udp_mode not in ["auto","elrs","tbs"]:options.erase("udp_mode")
	else:options["udp_mode"]=save_udp_mode
	var save_udp_port_raw=options.get("udp_port",11000)
	var save_udp_port:int=int(save_udp_port_raw) if typeof(save_udp_port_raw) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(save_udp_port_raw)) and int(save_udp_port_raw)>=1024 and int(save_udp_port_raw)<=65535 else 11000
	if save_udp_port==11000:options.erase("udp_port")
	else:options["udp_port"]=save_udp_port
	options.erase("chase")
	if not _read_aux(global_settings,options):
		warning="Invalid Wi-Fi switch assignments. Previous save retained."
		return false
	var body=JSON.stringify({"version":1,"airframes":_saved_airframes(),"options":options},"\t")
	if body.to_utf8_buffer().size()>MAX_HANGAR_BYTES:
		warning="Hangar too large. Previous save retained."
		return false
	var temp=file_path+".new"
	var backup=file_path+".bak"
	for path in [file_path,temp,backup,backup+".new"]:
		if not _safe_file(path):
			warning="Could not open the local save."
			return false
	var rotate=valid_primary and FileAccess.file_exists(file_path)
	# Leaving a menu or closing immediately after Save should not replace
	# the last distinct revision with a second copy of the same hangar.
	# A damaged backup has already been preserved on restore. Repair that
	# generation even when the pilot has made no further edits.
	if rotate and valid_backup and FileAccess.file_exists(backup) and FileAccess.get_sha256(file_path)==body.sha256_text():
		return true
	var stream=FileAccess.open(temp,FileAccess.WRITE)
	if not stream:
		warning="Could not open the local save."
		return false
	stream.store_string(body)
	stream.flush()
	var success=stream.get_error()==OK
	stream.close()
	if not success or FileAccess.get_file_as_string(temp)!=body:
		warning="Save verification failed."
		return false
	var held=""
	var staged_hash=""
	if rotate:
		staged_hash=FileAccess.get_sha256(file_path)
		if staged_hash=="" or DirAccess.copy_absolute(file_path,backup+".new")!=OK or FileAccess.get_sha256(backup+".new")!=staged_hash:
			warning="Could not preserve previous save."
			return false
		# A reader may permit copying the primary but deny its final rename.
		# Keep the old backup intact until the new primary is in place.
		if FileAccess.file_exists(backup):
			held=backup+".rollback-"+str(Time.get_ticks_usec())
			if not _safe_file(held) or FileAccess.file_exists(held) or DirAccess.rename_absolute(backup,held)!=OK:
				warning="Could not preserve previous save."
				return false
		if DirAccess.rename_absolute(backup+".new",backup)!=OK:
			warning="Could not preserve previous save."
			if held!="" and DirAccess.rename_absolute(held,backup)!=OK:_hold_for_recovery()
			return false
	if DirAccess.rename_absolute(temp,file_path)!=OK:
		warning="Save replacement failed."
		if rotate:
			if held!="":
				if DirAccess.rename_absolute(held,backup)!=OK:_hold_for_recovery()
			elif FileAccess.get_sha256(backup)==staged_hash:
				if DirAccess.remove_absolute(backup)!=OK:_hold_for_recovery()
		return false
	valid_primary=true
	if rotate:valid_backup=true
	if held!="":DirAccess.remove_absolute(held)
	return true

func _hold_for_recovery():
	allow_write=false
	warning="Hangar read only. Keep the backup and rollback files."

func copying() -> bool:
	return not _pending.is_empty()

func _safe_folder(id) -> bool:
	if not _safe_root():return false
	var folder=DirAccess.open("user://aircraft")
	if not folder:return not DirAccess.dir_exists_absolute("user://aircraft")
	return not folder.is_link(id) and not folder.file_exists(id)

# Remove only known pristine copies. Never recurse or remove unverified
# files written while testing the candidate controller.
func _discard(id,hashes):
	if not _safe_folder(id):return
	var path=ProjectSettings.globalize_path("user://aircraft/"+id)
	var dir=DirAccess.open(path)
	if not dir:return
	for file in hashes:
		if dir.is_link(file) or not dir.file_exists(file):continue
		if FileAccess.get_sha256(path.path_join(file))==hashes[file]:dir.remove(file)
	dir=null
	DirAccess.remove_absolute(path) # Only succeeds on an empty folder.

func begin_copy(fresh=false) -> bool:
	if copying() or airframes.size()>=32 or not allow_write or not safe_id(active().id):return false
	if not _safe_folder(active().id):return false
	var copy=active().duplicate(true)
	var source=directory()
	copy.id=_unique_id("k")
	if copy.id.is_empty():return false
	copy.name=active().name.left(17)+" "+str(airframes.size()+1)
	var target=ProjectSettings.globalize_path("user://aircraft/"+copy.id)
	var hashes={}
	if not fresh:
		var dir=DirAccess.open(source)
		if not dir and DirAccess.dir_exists_absolute(source):return false
		for file in IMAGE_BYTES:
			if not dir:break
			if dir.is_link(file) or dir.dir_exists(file):return false
			if not dir.file_exists(file):continue
			var path=source.path_join(file)
			var stream=FileAccess.open(path,FileAccess.READ)
			if stream==null or stream.get_length()!=IMAGE_BYTES[file]:return false
			stream.close()
			hashes[file]=FileAccess.get_sha256(path)
			if hashes[file].is_empty():return false
		if not hashes.has("controller.eeprom") and (copy.controller=="firmware" or copy.firmware_seen or not hashes.is_empty()):return false
	if fresh:
		copy.motor_limit=100
		copy.mode_ranges=Modes.normalize(null)
	copy.firmware_seen=hashes.has("controller.eeprom")
	if DirAccess.make_dir_recursive_absolute(target.get_base_dir())!=OK or DirAccess.make_dir_absolute(target)!=OK:return false
	for file in hashes:
		var dest=target.path_join(file)
		if DirAccess.copy_absolute(source.path_join(file),dest)!=OK or FileAccess.get_sha256(dest)!=hashes[file]:
			_discard(copy.id,hashes)
			return false
	# Keep the caller's settings and original aircraft objects alive across
	# rollback. Only the candidate's deep copy is edited during validation.
	_pending={"index":index,"options":global_settings.duplicate(true),"id":copy.id,"hashes":hashes,
			"airframes":airframes.duplicate()}
	airframes.append(copy)
	index=airframes.size()-1
	global_settings.active=copy.id
	return true

func abort_copy():
	if not copying():return
	airframes.assign(_pending.airframes)
	index=_pending.index
	global_settings.clear()
	global_settings.merge(_pending.options)
	_discard(_pending.id,_pending.hashes)
	_pending={}

func commit_copy() -> bool:
	if not copying():return false
	if index!=_pending.airframes.size() or airframes.size()!=index+1 or active().id!=_pending.id:
		abort_copy()
		return false
	var pending=_pending
	_pending={}
	if store():return true
	_pending=pending
	abort_copy()
	return false

func duplicate_active(fresh=false) -> bool:
	return begin_copy(fresh) and commit_copy()

func find_class(class_id:String) -> int:
	var key=Fleet.normalize_class(class_id)
	var stock=Fleet.stock_id(key)
	for i in airframes.size():
		if airframes[i].id==stock:return i
	for i in airframes.size():
		if Fleet.normalize_class(airframes[i].get("class_id","freestyle5"))==key and (key!="freestyle5" or airframes[i].id=="k5"):
			return i
	return -1

func begin_class(class_id:String) -> bool:
	if copying() or airframes.size()>=32 or not allow_write:return false
	var key=Fleet.normalize_class(class_id)
	var preferred=Fleet.stock_id(key)
	var taken=false
	for a in airframes:
		if a.id==preferred:taken=true
	var folder=DirAccess.open("user://aircraft")
	if folder and (folder.is_link(preferred) or folder.file_exists(preferred) or folder.dir_exists(preferred)):
		taken=true
	var id=preferred if not taken else _unique_id(preferred+"_")
	if id.is_empty() or not safe_id(id) or not _safe_folder(id):return false
	var target=ProjectSettings.globalize_path("user://aircraft/"+id)
	if DirAccess.make_dir_recursive_absolute(target.get_base_dir())!=OK or DirAccess.make_dir_absolute(target)!=OK:return false
	var entry=Fleet.airframe(key,id)
	if key=="freestyle5":entry.erase("class_id")
	_pending={"index":index,"options":global_settings.duplicate(true),"id":id,"hashes":{},
			"airframes":airframes.duplicate()}
	airframes.append(entry)
	index=airframes.size()-1
	global_settings.active=id
	return true
