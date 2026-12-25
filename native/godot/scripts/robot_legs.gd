extends RefCounted
## The robot dog's walk: a trot, diagonal legs together, its pace set by the ground it covers. The model's Leg_* swing at the hip and
## their Shin_* fold at the knee (native/tools/models/blender/build_robots.py).
const SWING := 0.45          # radians a leg swings each way
const FOLD := 0.95           # radians the knee folds as the foot comes forward
const LEG := 0.8             # metres from hip to foot

## The legs of a model, or an empty list for anything that rolls.
static func find(root: Node3D) -> Array:
	var out := []
	for leg in root.find_children("Leg_*", "Node3D", true, false):
		if leg is MeshInstance3D:
			continue
		var name := str(leg.name).trim_suffix("_LOD1")
		var shin := leg.find_child("Shin_*", false, false) as Node3D
		if shin != null:
			out.append({"leg": leg, "shin": shin, "shift": 0.0 if name in ["Leg_FL", "Leg_BR"] else PI})
	return out

static func walk(unit: Dictionary, delta: float) -> void:
	var legs: Array = unit.get("limbs", [])
	if legs.is_empty() or delta <= 0.0 or unit.dead:
		return
	var at: Vector3 = unit.node.position
	var gone := Vector2(at.x - unit.get("limbs_at", at).x, at.z - unit.get("limbs_at", at).z).length()
	unit.limbs_at = at
	var pace: float = move_toward(float(unit.get("limbs_pace", 0.0)), clampf(gone / delta / 1.5, 0.0, 1.0), delta * 4.0)
	if pace <= 0.0 and float(unit.get("limbs_pace", 0.0)) <= 0.0:
		return
	unit.limbs_pace = pace
	unit.limbs_phase = fmod(float(unit.get("limbs_phase", 0.0)) + minf(gone, 1.0) * PI / (2.0 * LEG * SWING), TAU)
	for l in legs:
		var a: float = unit.limbs_phase + l.shift
		l.leg.rotation.x = -sin(a) * SWING * pace
		l.shin.rotation.x = maxf(cos(a), 0.0) * FOLD * pace
