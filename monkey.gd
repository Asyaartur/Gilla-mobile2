extends CharacterBody3D
# Legless monkey NPC. Wanders around, runs away when the player is a monster.
# Can be carried, and have its arms / head ripped off.

const Model := preload("res://monkey_model.gd")
const Debris := preload("res://debris.gd")
const GRAVITY := 9.8
const K := 0.5             # monkey size (1.0 = full size)
const STAND_STILL := true  # false = they wander and run away from the monster again

var player
var fur := Color(0.5, 0.35, 0.2)
var home := Vector3.ZERO
var dead := false
var has_head := true
var arms_lost := [false, false]
var held_t := 0.0          # >0 while the player is carrying this monkey
var visual: Node3D
var model := {}
var st := 0.0
var wander_len := 4.0
var target := Vector3.ZERO
var regrow := 0.0
var _t := 0.0

func _ready() -> void:
    collision_layer = 8
    collision_mask = 1
    home = global_position
    target = home
    add_to_group("monkeys")
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.17
    cap.height = 0.65
    cs.shape = cap
    cs.position = Vector3(0, 0.325, 0)
    add_child(cs)
    visual = Node3D.new()
    add_child(visual)
    model = Model.build(visual, fur, fur.lightened(0.45), Color.BLACK, K, "monkey")
    _t = randf() * 10.0
    rotation.y = randf_range(0.0, TAU)   # each one faces a different way

# ---------- API used by the player ----------
# Grab hit areas, each as [point A, point B, radius] (a capsule from A to B):
# the whole torso, the head, and each arm from shoulder to hand.
func part_positions() -> Dictionary:
    var d := {}
    if dead:
        return d
    var bp: Vector3 = Model.body_pos(model)
    var yaw_basis := global_transform.basis
    d["body"] = [bp + Vector3(0, -0.25 * K, 0), bp + Vector3(0, 0.3 * K, 0), 0.5 * K]
    if has_head:
        var hp: Vector3 = Model.head_pos(model)
        d["head"] = [hp, hp, 0.38 * K]
    for i in 2:
        if not arms_lost[i]:
            var side := -1.0 if i == 0 else 1.0
            var sh: Vector3 = bp + yaw_basis * Vector3(side * 0.3 * K, 0.2 * K, 0.0)
            d["arm%d" % i] = [sh, Model.hand_pos(model, i), 0.28 * K]
    return d

func rip_arm(i: int) -> void:
    if arms_lost[i]:
        return
    arms_lost[i] = true
    regrow = 0.0
    Debris.spawn(get_parent(), Model.hand_pos(model, i), true, fur, K)
    Model.set_arm_visible(model, i, false)

func rip_head() -> void:
    if not has_head:
        return
    has_head = false
    dead = true
    Debris.spawn(get_parent(), Model.head_pos(model), false, fur, K)
    Model.set_head_visible(model, false)
    await get_tree().create_timer(10.0).timeout
    _revive()

func _restore_arms() -> void:
    for i in 2:
        arms_lost[i] = false
        Model.set_arm_visible(model, i, true)
    regrow = 0.0

func _revive() -> void:
    _restore_arms()
    has_head = true
    Model.set_head_visible(model, true)
    dead = false
    visual.rotation.x = 0.0
    held_t = 0.0
    velocity = Vector3.ZERO
    global_position = home

# ---------- behaviour ----------
func _move(dir: Vector3, speed: float, delta: float) -> void:
    velocity.x = dir.x * speed
    velocity.z = dir.z * speed
    rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 8.0 * delta)

func _physics_process(delta: float) -> void:
    _t += delta
    if held_t > 0.0:
        held_t -= delta
        velocity = Vector3.ZERO
        for i in 2:
            if not arms_lost[i]:
                Model.arm_set(model, i, sin(_t * 14.0 + i * 2.0) * 0.7)
        visual.position.y = sin(_t * 20.0) * 0.03
        return

    velocity.y -= GRAVITY * delta
    if dead:
        visual.rotation.x = lerp_angle(visual.rotation.x, -1.4, 3.0 * delta)
        velocity.x = 0.0
        velocity.z = 0.0
        move_and_slide()
        return
    visual.rotation.x = lerp_angle(visual.rotation.x, 0.0, 6.0 * delta)

    if arms_lost[0] or arms_lost[1]:
        regrow += delta
        if regrow > 20.0:
            _restore_arms()

    var no_arms: bool = arms_lost[0] and arms_lost[1]
    var to_p: Vector3 = player.global_position - global_position
    var moving := false
    var swing_speed := 9.0
    if STAND_STILL:
        velocity.x = 0.0
        velocity.z = 0.0
    elif player.is_monster and Vector2(to_p.x, to_p.z).length() < 14.0:
        var away := Vector3(-to_p.x, 0.0, -to_p.z).normalized()
        _move(away, 1.0 if no_arms else 4.2, delta)
        moving = true
        swing_speed = 16.0
    else:
        st += delta
        var d := target - global_position
        d.y = 0.0
        if st > wander_len or d.length() < 0.6:
            target = home + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))
            wander_len = randf_range(3.0, 7.0)
            st = 0.0
        if d.length() > 0.6:
            _move(d.normalized(), 0.6 if no_arms else 1.6, delta)
            moving = true
        else:
            velocity.x = 0.0
            velocity.z = 0.0

    for i in 2:
        if arms_lost[i]:
            continue
        var want := 0.0
        if moving:
            want = sin(_t * swing_speed) * 0.6 * (1.0 if i == 0 else -1.0)
        Model.arm_swing(model, i, want, 10.0 * delta)
    var bob := absf(sin(_t * swing_speed * 0.5)) * 0.05 if moving else 0.0
    visual.position.y = lerpf(visual.position.y, bob, 10.0 * delta)

    Model.set_motion(model, moving)
    move_and_slide()
    if global_position.y < -20.0:
        global_position = home
        velocity = Vector3.ZERO
