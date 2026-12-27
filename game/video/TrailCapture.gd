extends RefCounted
## One post-contact pose per simulated millisecond allows re-spacing after flight.
## No input, camera or firmware state is written by this recorder.
const LIMIT_MS = 180000
var poses:Array[Transform3D] = []
var ms = [5,12]
var recording = false
var status = "idle"
var first_tick = 0
var size_index = 1

func spacing(a:int,b:int):
	ms = [clampi(a,1,120),clampi(b,1,120)]

func clear():
	poses.clear()
	recording = false
	status = "idle"

func begin(core,tick:int,a:int,b:int):
	clear()
	spacing(a,b)
	first_tick = tick
	poses.append(core.past_pose(0))
	recording = true
	status = "recording"

## True only on the transition to automatic stop. Don't bridge a history gap.
func advance(core,tick:int) -> bool:
	if not recording:return false
	var elapsed = tick-first_tick
	var age = elapsed-poses.size()
	if age < -1 or age > 120:
		status = "gap"
	elif age == -1:
		return false
	else:
		for offset in range(poses.size(),mini(elapsed,LIMIT_MS)+1):
			poses.append(core.past_pose(elapsed-offset))
		if elapsed < LIMIT_MS:return false
		status = "full"
	recording = false
	return true

func finish(core,tick:int):
	if recording and not advance(core,tick):
		status = "finished"
		recording = false
