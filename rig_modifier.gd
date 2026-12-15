extends SkeletonModifier3D
# Runs after any AnimationPlayer. It
#  - keeps "ripped" bones shrunk to nothing, even if an animation is playing
#  - aims the arms at target points (the player's hands) when aim_on, and
#    stretches them LENGTH-WISE (not thicker) so they reach the target
#  - otherwise swings the arms in code when the model has no animations (use_proc)
# (needs Godot 4.3)

const MIN_REACH := 0.8
const MAX_REACH := 1.8

var hidden := {}               # bone index -> true while ripped off
var swing := [0.0, 0.0]        # arm swing in radians, positive = forward
var arm := [-1, -1]            # arm bone indices (left, right)
var arm_child := [-1, -1]      # first child bone of each arm bone
var arm_tip := [-1, -1]        # last bone of each arm chain (hand)
var axes := [Vector3.RIGHT, Vector3.RIGHT]   # swing axis per arm (skeleton space)
var use_proc := true
var aim_on := false
var aim_world := [Vector3.ZERO, Vector3.ZERO]  # world-space targets

# Rotation that turns direction `from` into direction `to`. When the two are almost
# opposite (e.g. arm hanging down, target straight up) the normal shortest-arc
# rotation breaks down, so swing around the arm's forward-swing axis instead.
func _aim_basis(from: Vector3, to: Vector3, fallback_axis: Vector3) -> Basis:
    var dotv := clampf(from.dot(to), -1.0, 1.0)
    var c := from.cross(to)
    var axis := fallback_axis
    if dotv > 0.0 or c.length() > 0.15:
        if c.length() < 0.0001:
            return Basis.IDENTITY
        axis = c.normalized()
    return Basis(axis, acos(dotv))

func _process_modification() -> void:
    var sk := get_skeleton()
    if sk == null:
        return
    for i in 2:
        var b: int = arm[i]
        if b < 0 or hidden.has(b):
            continue
        var r := Basis.IDENTITY
        var stretch := Vector3.ONE
        if aim_on and arm_child[i] >= 0:
            var o := sk.get_bone_global_rest(b).origin
            var d_rest := (sk.get_bone_global_rest(arm_child[i]).origin - o).normalized()
            var to_t := sk.to_local(aim_world[i]) - o
            var d_des := to_t.normalized()
            if d_rest.length() < 0.01 or d_des.length() < 0.01:
                continue
            r = _aim_basis(d_rest, d_des, axes[i])
            var t_idx: int = arm_tip[i] if arm_tip[i] >= 0 else arm_child[i]
            var len_rest := (sk.get_bone_global_rest(t_idx).origin - o).length()
            if len_rest > 0.001:
                var reach := clampf(to_t.length() / len_rest, MIN_REACH, MAX_REACH)
                # stretch only along the bone's own length axis
                var ld := (sk.get_bone_global_rest(b).basis.orthonormalized().inverse() * d_rest).normalized()
                stretch = Vector3(
                    1.0 + (reach - 1.0) * ld.x * ld.x,
                    1.0 + (reach - 1.0) * ld.y * ld.y,
                    1.0 + (reach - 1.0) * ld.z * ld.z)
        elif use_proc:
            r = Basis(axes[i], swing[i])
        else:
            continue
        var p := sk.get_bone_parent(b)
        var pg := Basis.IDENTITY
        if p >= 0:
            pg = sk.get_bone_global_rest(p).basis
        var rest_basis := sk.get_bone_rest(b).basis
        var nb := (pg.inverse() * r * pg * rest_basis).orthonormalized()
        sk.set_bone_pose_rotation(b, nb.get_rotation_quaternion())
        sk.set_bone_pose_scale(b, rest_basis.get_scale() * stretch)
    for b in hidden:
        sk.set_bone_pose_scale(b, Vector3.ONE * 0.001)
