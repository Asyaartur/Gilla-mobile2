extends CharacterBody3D
# Gorilla-Tag style locomotion: each joystick swings one arm.
# When a hand touches something, your body is pushed the opposite way.
#   stick up/down  = swing arm up / down (down slams it into the ground)
#   stick left/right = swing arm sideways
# Easy run: left stick runs, jump button jumps.
# You are a monkey; "Be The Monster" turns you into the Grinner.
# As the Grinner: toggle GRAB, latch hands onto monkeys, spread your arms to rip.

signal message(text: String)

const Debris := preload("res://debris.gd")
const Model := preload("res://monkey_model.gd")

const REACH := 1.0
const SHOULDER_Y := 0.85
const SHOULDER_X := 0.3
const HAND_RADIUS := 0.13
const HAND_SPEED := 9.0
const MAX_SPEED := 11.0
const GRAVITY := 9.8
const LOOK_SENS := 0.004
const EASY_SPEED := 5.0
const JUMP_SPEED := 5.5
const SPAWN := Vector3(-2, 0.6, 0.5)   # on the spawn platform
const REGROW_TIME := 20.0
const GRAB_PAD := 0.3          # how close a hand must get to a monkey part to latch on
const GRAB_PAD_SAME := 0.55    # bigger for the monkey you already hold
const ASSIST_RANGE := 0.6      # hands are gently pulled toward nearby monkey parts
const RIP_STRETCH := 0.35      # how far to spread your hands to rip
const EASY_RIP_TIME := 1.0
# First-person camera: height of the pivot and a forward / back offset (z, negative = forward)
const CAM_PIVOT_Y := {"monkey": 2.4, "grinner": 1.5}
const CAM_FP := {"monkey": Vector3(0.0, 0.0, 0.07), "grinner": Vector3(0.0, 0.0, -0.42)}
const MONKEY_SCALE := 0.7     # gameplay size of the regular monkey (1.0 = Grinner size)
const GRINNER_SCALE := 0.85    # gameplay size of the Grinner
const MONKEY_K := 0.63        # model size of the regular monkey (0.9 * MONKEY_SCALE)
const GRINNER_K := 0.9
const NORMAL_COLORS := [Color(0.35, 0.45, 1.0), Color(1.0, 0.55, 0.25)]
const MONSTER_COLORS := [Color(0.7, 0.1, 0.1), Color(0.45, 0.05, 0.08)]

var controls: Node
var cam_pivot: Node3D
var camera: Camera3D
var yaw := 0.0
var pitch := 0.0
var hand_nodes: Array[MeshInstance3D] = []
var arm_nodes: Array[MeshInstance3D] = []
var hand_mats: Array[StandardMaterial3D] = []
var hand_local: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var hw: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # hand world positions
var hand_shape := SphereShape3D.new()
var body_scale := MONKEY_SCALE
var body_shape: CapsuleShape3D
var body_col: CollisionShape3D

var body_roots := {}    # "monkey" / "grinner" -> Node3D
var body_models := {}   # "monkey" / "grinner" -> model dict
var _walk_t := 0.0
var _fp_head_hidden := false

var dead := false
var held_by: Node3D = null
var arms_lost: Array[bool] = [false, false]
var arm_regrow := 0.0

var is_monster := false
var latch: Array = [null, null]
var pair_d0 := 0.0
var rip_cd := 0.0
var easy_target = null
var easy_t := 0.0

func _ready() -> void:
    hand_shape.radius = HAND_RADIUS

    body_col = CollisionShape3D.new()
    body_shape = CapsuleShape3D.new()
    body_col.shape = body_shape
    add_child(body_col)
    _apply_scale()

    cam_pivot = Node3D.new()
    cam_pivot.position = Vector3(0, CAM_PIVOT_Y["monkey"], 0)
    add_child(cam_pivot)
    camera = Camera3D.new()
    camera.fov = 80.0
    camera.near = 0.05
    cam_pivot.add_child(camera)
    camera.make_current()

    for i in 2:
        var hand := MeshInstance3D.new()
        var sm := SphereMesh.new()
        sm.radius = HAND_RADIUS
        sm.height = HAND_RADIUS * 2.0
        hand.mesh = sm
        var hm := StandardMaterial3D.new()
        hm.albedo_color = NORMAL_COLORS[i]
        hand.material_override = hm
        hand.top_level = true
        add_child(hand)
        hand_nodes.append(hand)
        hand_mats.append(hm)

        var arm := MeshInstance3D.new()
        var cm := CylinderMesh.new()
        cm.top_radius = 0.05
        cm.bottom_radius = 0.05
        cm.height = 1.0
        arm.mesh = cm
        var am := StandardMaterial3D.new()
        am.albedo_color = Color(0.2, 0.2, 0.22)
        arm.material_override = am
        arm.top_level = true
        add_child(arm)
        arm_nodes.append(arm)

        hand_local[i] = _target(i, Vector2.ZERO)

    # Your body: a monkey, or the Grinner when you are the monster
    for role in ["monkey", "grinner"]:
        var root := Node3D.new()
        add_child(root)
        var is_g: bool = role == "grinner"
        var fur := Color(0.13, 0.11, 0.13) if is_g else Color(0.5, 0.35, 0.2)
        var face := Color(0.4, 0.38, 0.42) if is_g else fur.lightened(0.45)
        var eyes := Color(1.0, 0.15, 0.1) if is_g else Color.BLACK
        var m := Model.build(root, fur, face, eyes, GRINNER_K if is_g else MONKEY_K, role)
        if not m["rigged"]:
            # primitive arms just hang; the player's own arm cylinders are used instead
            Model.set_arm_visible(m, 0, false)
            Model.set_arm_visible(m, 1, false)
        body_roots[role] = root
        body_models[role] = m

func look(rel: Vector2) -> void:
    if dead:
        return
    yaw -= rel.x * LOOK_SENS
    pitch = clampf(pitch - rel.y * LOOK_SENS, -1.3, 1.3)
    rotation.y = yaw
    cam_pivot.rotation.x = pitch

func _shoulder(i: int) -> Vector3:
    return Vector3(-SHOULDER_X if i == 0 else SHOULDER_X, SHOULDER_Y, 0.0) * body_scale

func _target(i: int, v: Vector2) -> Vector3:
    var theta := v.y * deg_to_rad(85.0)
    var reach := lerpf(0.55, REACH, clampf(v.length(), 0.0, 1.0)) * body_scale
    var dir := Vector3(v.x * 0.8, sin(theta), -cos(theta)).normalized()
    return _shoulder(i) + dir * reach

func _contact(pos: Vector3) -> Dictionary:
    var q := PhysicsShapeQueryParameters3D.new()
    q.shape = hand_shape
    q.transform = Transform3D(Basis.IDENTITY, pos)
    q.collision_mask = 1
    return get_world_3d().direct_space_state.get_rest_info(q)

# ---------- body model + camera ----------
func _cur_model() -> Dictionary:
    return body_models["grinner" if is_monster else "monkey"]

func _apply_view() -> void:
    var cur := _role()
    var rigged: bool = body_models[cur]["rigged"]
    # first person: you see your model's arms / chest; the head is always removed
    for role in body_roots:
        body_roots[role].visible = rigged and role == cur
    if not dead and rigged != _fp_head_hidden:
        _fp_head_hidden = rigged
        _model_head(not rigged)
    # the model's own arms replace the plain arm sticks and hand balls
    for i in 2:
        var lost: bool = arms_lost[i]
        arm_nodes[i].visible = not lost and not rigged
        hand_nodes[i].visible = not lost and not rigged

func _role() -> String:
    return "grinner" if is_monster else "monkey"

func _update_camera() -> void:
    var role := _role()
    if not dead:
        cam_pivot.position.y = lerpf(cam_pivot.position.y, CAM_PIVOT_Y[role] + controls.cam_height, 0.15)
    camera.rotation.x = lerpf(camera.rotation.x, 0.0, 0.2)
    camera.position = CAM_FP[role] + Vector3(0.0, 0.0, -controls.cam_forward)

func _set_aim(on: bool) -> void:
    for role in body_models:
        Model.set_aim(body_models[role], on)

func _model_arm(i: int, vis: bool) -> void:
    for role in body_models:
        var m: Dictionary = body_models[role]
        if m["rigged"]:
            Model.set_arm_visible(m, i, vis)

func _model_head(vis: bool) -> void:
    for role in body_models:
        Model.set_head_visible(body_models[role], vis)

# ---------- role (monkey / Grinner) ----------
# Body size: the regular monkey is smaller than the Grinner (collision, reach, hands)
func _apply_scale() -> void:
    body_scale = GRINNER_SCALE if is_monster else MONKEY_SCALE
    body_shape.radius = 0.3 * body_scale
    body_shape.height = 1.0 * body_scale
    body_col.position = Vector3(0, 0.5 * body_scale, 0)
    hand_shape.radius = HAND_RADIUS * body_scale
    for i in 2:
        hand_local[i] = _target(i, Vector2.ZERO)

func set_monster_role(role: String) -> void:
    is_monster = role == "Grinner"
    _apply_scale()
    _unlatch_all()
    if held_by != null:
        release(Vector3.ZERO)
    _restore_arms()
    var colors: Array = MONSTER_COLORS if is_monster else NORMAL_COLORS
    for i in 2:
        hand_mats[i].albedo_color = colors[i]
    get_tree().call_group("ai_grinner", "set_active", not is_monster)
    if controls != null:
        _apply_view()

func _unlatch_all() -> void:
    latch = [null, null]
    easy_target = null
    easy_t = 0.0

# ---------- being attacked by the AI Grinner ----------
func grab(by: Node3D) -> void:
    held_by = by
    message.emit("Grinner grabbed you!")

func release(dir: Vector3) -> void:
    held_by = null
    camera.h_offset = 0.0
    camera.v_offset = 0.0
    var d := Vector3(dir.x, 0.0, dir.z).normalized()
    velocity = d * 6.0 + Vector3(0, 2.0, 0)

func rip() -> void:
    arm_regrow = 0.0
    if not arms_lost[0]:
        _lose_arm(0)
        message.emit("Grinner ripped off your left arm!")
    elif not arms_lost[1]:
        _lose_arm(1)
        message.emit("Grinner ripped off your right arm!")
    else:
        _die()

func _lose_arm(i: int) -> void:
    arms_lost[i] = true
    Debris.spawn(get_parent(), hand_nodes[i].global_position, true)
    hand_nodes[i].visible = false
    arm_nodes[i].visible = false
    _model_arm(i, false)

func _restore_arms() -> void:
    for i in 2:
        arms_lost[i] = false
        hand_nodes[i].visible = true
        arm_nodes[i].visible = true
        _model_arm(i, true)
    arm_regrow = 0.0

func _die() -> void:
    dead = true
    held_by = null
    _unlatch_all()
    camera.h_offset = 0.0
    camera.v_offset = 0.0
    Debris.spawn(get_parent(), cam_pivot.global_position, false)
    _model_head(false)
    message.emit("Grinner ripped off your head!")
    await get_tree().create_timer(3.0).timeout
    _respawn()

func _respawn() -> void:
    for n in get_tree().get_nodes_in_group("debris"):
        n.queue_free()
    _restore_arms()
    _model_head(true)
    _fp_head_hidden = false
    dead = false
    held_by = null
    global_position = SPAWN
    velocity = Vector3.ZERO
    pitch = 0.0
    cam_pivot.position = Vector3(0, CAM_PIVOT_Y[_role()] + controls.cam_height, 0)
    cam_pivot.rotation = Vector3.ZERO
    camera.h_offset = 0.0
    camera.v_offset = 0.0
    for i in 2:
        hand_local[i] = _target(i, Vector2.ZERO)

# ---------- movement ----------
func _physics_process(delta: float) -> void:
    _apply_view()
    _update_camera()

    if dead:
        cam_pivot.position.y = lerpf(cam_pivot.position.y, 0.25, 4.0 * delta)
        cam_pivot.rotation.z = lerp_angle(cam_pivot.rotation.z, 1.4, 3.0 * delta)
        velocity = Vector3(0.0, velocity.y - GRAVITY * delta, 0.0)
        move_and_slide()
        return

    if held_by != null:
        _held(delta)
        return

    if arms_lost[0] or arms_lost[1]:
        arm_regrow += delta
        if arm_regrow > REGROW_TIME:
            _restore_arms()
            message.emit("Your arms grew back")

    var yb := Basis(Vector3.UP, yaw)
    if controls.easy_run:
        _easy_move(delta, yb)
    else:
        _gorilla_move(delta, yb)
    move_and_slide()
    if is_monster:
        _grab_update(delta)
    if global_position.y < -20.0:
        _restore_arms()
        global_position = SPAWN
        velocity = Vector3.ZERO

func _held(delta: float) -> void:
    var g := held_by
    var fwd := -g.global_transform.basis.z
    var tgt := g.global_position + fwd * 0.9
    tgt.y = g.global_position.y
    global_position = global_position.lerp(tgt, 10.0 * delta)
    velocity = Vector3.ZERO
    var d := g.global_position - global_position
    yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 5.0 * delta)
    rotation.y = yaw
    camera.h_offset = randf_range(-0.03, 0.03)
    camera.v_offset = randf_range(-0.03, 0.03)
    _set_aim(true)
    var yb := Basis(Vector3.UP, yaw)
    for i in 2:
        if arms_lost[i]:
            continue
        _update_visuals(i, global_position + yb * hand_local[i], yb)

func _easy_move(delta: float, yb: Basis) -> void:
    _set_aim(false)
    for i in 2:
        if arms_lost[i]:
            continue
        var next := hand_local[i].move_toward(_target(i, Vector2.ZERO), HAND_SPEED * delta)
        hand_local[i] = next
        _update_visuals(i, global_position + yb * next, yb)
    var m: Vector2 = controls.left_vec
    var want := yb * Vector3(m.x, 0.0, -m.y) * EASY_SPEED
    var accel := 30.0 if is_on_floor() else 10.0
    velocity.x = move_toward(velocity.x, want.x, accel * delta)
    velocity.z = move_toward(velocity.z, want.z, accel * delta)
    velocity.y -= GRAVITY * delta
    if controls.jump_held and is_on_floor():
        velocity.y = JUMP_SPEED
    # swing the model's arms while running
    var moving := Vector2(velocity.x, velocity.z).length() > 0.4 and is_on_floor()
    if moving:
        _walk_t += delta
    for i in 2:
        var swing := sin(_walk_t * 10.0) * 0.6 * (1.0 if i == 0 else -1.0) if moving else 0.0
        for role in body_models:
            Model.arm_swing(body_models[role], i, swing, 10.0 * delta)

func _gorilla_move(delta: float, yb: Basis) -> void:
    _set_aim(true)
    var push := Vector3.ZERO
    var contacts := 0
    var floor_contact := false

    for i in 2:
        if arms_lost[i]:
            continue
        var v: Vector2 = controls.left_vec if i == 0 else controls.right_vec
        var prev := hand_local[i]
        var tgt := _target(i, v)
        if is_monster and controls.grab_on and latch[i] == null:
            tgt = _assist(i, tgt, yb)
        var next := prev.move_toward(tgt, HAND_SPEED * delta)
        hand_local[i] = next
        var wp := global_position + yb * next
        var info := _contact(wp)
        if not info.is_empty():
            contacts += 1
            push += -(yb * (next - prev)) / delta
            if info["point"].y < wp.y - 0.03:
                floor_contact = true
        _update_visuals(i, wp, yb)

    if contacts > 0:
        velocity = push
        if not floor_contact:
            velocity.y -= 1.5  # slow slide down walls
    else:
        velocity.y -= GRAVITY * delta
        if is_on_floor():
            velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
    if velocity.length() > MAX_SPEED:
        velocity = velocity.normalized() * MAX_SPEED

func _update_visuals(i: int, hand_world: Vector3, yb: Basis) -> void:
    hw[i] = hand_world
    hand_nodes[i].global_position = hand_world
    Model.arm_aim(_cur_model(), i, hand_world)
    var a := global_position + yb * _shoulder(i)
    var d := hand_world - a
    var l := d.length()
    if l < 0.001:
        return
    var y := d / l
    var x := y.cross(Vector3.UP)
    if x.length() < 0.01:
        x = Vector3.RIGHT
    x = x.normalized()
    var z := x.cross(y)
    arm_nodes[i].global_transform = Transform3D(Basis(x, y * l, z), a + d * 0.5)

# ---------- Grinner grabbing ----------
func _grab_update(delta: float) -> void:
    rip_cd = maxf(0.0, rip_cd - delta)
    if not controls.grab_on:
        _unlatch_all()
        return
    if controls.easy_run:
        latch = [null, null]
        _easy_grab(delta)
        return
    easy_target = null
    _hand_grab(delta)

# Closest point on a capsule part [A, B, radius] to point p, and the distance to its surface.
func _seg_point(p: Vector3, info: Array) -> Vector3:
    var a: Vector3 = info[0]
    var b: Vector3 = info[1]
    var ab := b - a
    var l2 := ab.length_squared()
    var t := 0.0
    if l2 > 0.000001:
        t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
    return a + ab * t

func _seg_dist(p: Vector3, info: Array) -> float:
    return p.distance_to(_seg_point(p, info)) - float(info[2])

func _part_label(k: String) -> String:
    return "arm" if k.begins_with("arm") else k

func _try_latch(i: int) -> void:
    var other = latch[1 - i]
    var held_m = other["m"] if other != null else null
    var best_m = null
    var best := ""
    var best_score := 0.0
    for m in get_tree().get_nodes_in_group("monkeys"):
        if m.dead:
            continue
        var pad := GRAB_PAD_SAME if m == held_m else GRAB_PAD
        var parts: Dictionary = m.part_positions()
        for k in parts:
            if other != null and other["m"] == m and other["part"] == k:
                continue
            var info = parts[k]
            var score: float = _seg_dist(hw[i], info) - pad
            if k != "body":
                score -= 0.08   # arms and head win over the big body area
            if score < best_score:
                best_score = score
                best = k
                best_m = m
    if best_m == null:
        return
    latch[i] = {"m": best_m, "part": best, "off": best_m.global_position - hw[i]}
    if other != null and other["m"] == best_m:
        pair_d0 = hw[0].distance_to(hw[1])
        message.emit("Pull your hands apart!")
    else:
        message.emit("Grabbed its " + _part_label(best))

# Aim assist: a free hand is pulled toward the nearest monkey part, so you don't
# have to place it perfectly with the joystick.
func _assist(i: int, tgt_local: Vector3, yb: Basis) -> Vector3:
    var tw := global_position + yb * tgt_local
    var other = latch[1 - i]
    var best := ASSIST_RANGE
    var best_pos := Vector3.ZERO
    var found := false
    for m in get_tree().get_nodes_in_group("monkeys"):
        if m.dead or m.global_position.distance_to(global_position) > 3.5:
            continue
        var parts: Dictionary = m.part_positions()
        for k in parts:
            if other != null and other["m"] == m and other["part"] == k:
                continue
            var info = parts[k]
            var d: float = _seg_dist(tw, info)
            if d < best:
                best = d
                best_pos = _seg_point(tw, info)
                found = true
    if not found:
        return tgt_local
    tw = tw.lerp(best_pos, 0.6)
    return yb.inverse() * (tw - global_position)

func _hand_grab(delta: float) -> void:
    for i in 2:
        if arms_lost[i]:
            latch[i] = null
            continue
        var l = latch[i]
        if l != null and (not is_instance_valid(l["m"]) or l["m"].dead):
            latch[i] = null
        if latch[i] == null and rip_cd <= 0.0:
            _try_latch(i)

    # carry what we hold (a body-latched hand leads)
    var anchor := -1
    for i in 2:
        if latch[i] != null and latch[i]["part"] == "body":
            anchor = i
    if anchor == -1:
        for i in 2:
            if latch[i] != null:
                anchor = i
                break
    if anchor != -1:
        for i in [anchor, 1 - anchor]:
            var l = latch[i]
            if l == null:
                continue
            var a = latch[anchor]
            if i != anchor and a != null and a["m"] == l["m"]:
                continue
            l["m"].global_position = hw[i] + l["off"]
            l["m"].held_t = 0.25

    # spread the arms apart -> rip
    var a0 = latch[0]
    var b0 = latch[1]
    if a0 != null and b0 != null and a0["m"] == b0["m"]:
        if hw[0].distance_to(hw[1]) > pair_d0 + RIP_STRETCH:
            _do_rip(a0, b0)

func _do_rip(a: Dictionary, b: Dictionary) -> void:
    var m = a["m"]
    var pa: String = a["part"]
    var pb: String = b["part"]
    var target := ""
    if pa == "body":
        target = pb
    elif pb == "body":
        target = pa
    elif pa.begins_with("arm") and pb.begins_with("arm") and pa != pb:
        target = "both"
    elif pa == "head" and pb.begins_with("arm"):
        target = pb
    elif pb == "head" and pa.begins_with("arm"):
        target = pa
    if target == "" or target == "body":
        return
    if target == "head":
        m.rip_head()
        message.emit("Ripped off its head!")
    elif target == "both":
        m.rip_arm(0)
        m.rip_arm(1)
        message.emit("Ripped off both arms!")
    else:
        m.rip_arm(int(target.substr(3)))
        message.emit("Ripped off an arm!")
    latch = [null, null]
    rip_cd = 0.6

func _easy_grab(delta: float) -> void:
    if easy_target != null and (not is_instance_valid(easy_target) or easy_target.dead):
        easy_target = null
        easy_t = 0.0
    if easy_target == null:
        if rip_cd > 0.0:
            return
        var best = null
        var bd := 2.2
        for m in get_tree().get_nodes_in_group("monkeys"):
            if m.dead:
                continue
            var d: float = Vector2(m.global_position.x - global_position.x, m.global_position.z - global_position.z).length()
            if d < bd and absf(m.global_position.y - global_position.y) < 2.0:
                bd = d
                best = m
        if best == null:
            return
        easy_target = best
        easy_t = 0.0
    var fwd := -global_transform.basis.z
    easy_target.global_position = global_position + fwd * 0.9
    easy_target.held_t = 0.25
    easy_t += delta
    if easy_t >= EASY_RIP_TIME:
        easy_t = 0.0
        var m = easy_target
        if not m.arms_lost[0]:
            m.rip_arm(0)
            message.emit("Ripped off an arm!")
        elif not m.arms_lost[1]:
            m.rip_arm(1)
            message.emit("Ripped off the other arm!")
        else:
            m.rip_head()
            message.emit("Ripped off its head!")
            easy_target = null
            rip_cd = 1.0
