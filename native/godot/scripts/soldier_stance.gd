extends SkeletonModifier3D
## Puts a soldier on one knee behind cover, or hunched low under fire, on top of whatever his clips
## do with the rifle: the legs and the lean are posed here, the arms stay with the animation. Works on
## any rig with the bones of the infantry models (people.gd); on another it does nothing.

const LOWER := 0.47           # the hips come down this far (metres of the model)
const BLEND := 5.0            # per second

var want := 0.0
var hunch := 0.0
var blend := 0.0
var lean := 0.0
var _bones := {}

## Asks the unit's soldier to kneel (0..1), hunched when `low`. Made the first time it is needed.
static func hold(unit: Dictionary, kneel: float, low: bool) -> void:
	var s = unit.get("stance_mod")
	if s == null:
		if kneel <= 0.0 or unit.get("model") == null:
			return
		if s == null and unit.has("no_stance"):
			return
		var rigs: Array = unit.model.find_children("*", "Skeleton3D", true, false)
		if rigs.is_empty() or (rigs[0] as Skeleton3D).find_bone("thigh_L") < 0 or (rigs[0] as Skeleton3D).find_bone("shin_L") < 0:
			unit.no_stance = true
			return
		s = load("res://scripts/soldier_stance.gd").new()
		rigs[0].add_child(s)
		unit.stance_mod = s
	if not is_instance_valid(s):
		return
	s.want = kneel
	s.hunch = 1.0 if low else 0.0
	if kneel > 0.0:
		s.active = true

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		for n in ["hips", "spine", "chest", "head", "thigh_L", "shin_L", "thigh_R", "shin_R", "foot_R"]:
			_bones[n] = sk.find_bone(n)
	blend = move_toward(blend, want, BLEND * delta)
	lean = move_toward(lean, hunch * want, BLEND * delta)
	if blend <= 0.0:
		if want > 0.0:
			return   # (the first pass after waking comes with no time gone by)
		active = false
		return
	var k := smoothstep(0.0, 1.0, blend)
	_shift(sk, "hips", Vector3.DOWN * LOWER * k)
	_turn(sk, "spine", 0.12 * k + 0.45 * lean)
	_turn(sk, "head", -0.25 * lean)
	_bend(sk, "thigh_L", -1.5, k)
	_bend(sk, "shin_L", 1.55, k)
	_bend(sk, "thigh_R", 0.1, k)
	_bend(sk, "shin_R", 1.5, k)

func _shift(sk: Skeleton3D, bone: String, by: Vector3) -> void:
	var i: int = _bones[bone]
	if i >= 0:
		sk.set_bone_pose_position(i, sk.get_bone_pose_position(i) + by)

func _turn(sk: Skeleton3D, bone: String, angle: float) -> void:
	var i: int = _bones[bone]
	if i >= 0 and absf(angle) > 0.001:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(Vector3.RIGHT, angle))

## The leg bone blended from its clip to `angle` about the hip-to-hip axis, from its rest.
func _bend(sk: Skeleton3D, bone: String, angle: float, k: float) -> void:
	var i: int = _bones[bone]
	if i >= 0:
		var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(rest * Quaternion(Vector3.RIGHT, angle), k))
