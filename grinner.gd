extends CharacterBody3D
# AI Grinner: a big dark legless monkey that hunts you while you play as a
# normal monkey. Wanders, chases when he sees you, grabs you and rips off an
# arm (twice), then your head on the third grab.
# (Disabled while you are playing AS the Grinner.)

const Model := preload("res://monkey_model.gd")

const WALK_SPEED := 1.6
const CHASE_SPEED := 3.6
const SIGHT := 18.0
const LOSE := 28.0
const GRAB_DIST := 1.2
const GRAB_TIME := 1.5
const RIP_AT := 0.8
const COOLDOWN := 3.0
const GRAVITY := 9.8

var player            # set by main.gd
var home := Vector3.ZERO
var state := "wander"
var st := 0.0
var wander_len := 5.0
var target := Vector3.ZERO
var ripped := false
var model := {}

func _ready() -> void:
    collision_layer = 8
    collision_mask = 1
    add_to_group("ai_grinner")
    home = global_position
    target = home
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.28
    cap.height = 1.2
    cs.shape = cap
    cs.position = Vector3(0, 0.6, 0)
    add_child(cs)
    model = Model.build(self, Color(0.13, 0.11, 0.13), Color(0.4, 0.38, 0.42), Color(1.0, 0.15, 0.1), 0.9, "grinner")

func set_active(on: bool) -> void:
    visible = on
    set_physics_process(on)
    collision_layer = 8 if on else 0
    if on:
        global_position = home
        velocity = Vector3.ZERO
        _set_state("wander")

func _set_state(s: String) -> void:
    state = s
    st = 0.0

func _face(dir: Vector3, delta: float) -> void:
    var a := atan2(-dir.x, -dir.z)
    rotation.y = lerp_angle(rotation.y, a, 8.0 * delta)

func _arms(deg: float, delta: float) -> void:
    for i in 2:
        Model.arm_swing(model, i, deg_to_rad(deg), 6.0 * delta)

func _walk_to(pos: Vector3, speed: float, delta: float) -> void:
    var d := pos - global_position
    d.y = 0.0
    if d.length() > 0.3:
        var dir := d.normalized()
        velocity.x = dir.x * speed
        velocity.z = dir.z * speed
        _face(dir, delta)
    else:
        velocity.x = 0.0
        velocity.z = 0.0

func _physics_process(delta: float) -> void:
    st += delta
    velocity.y -= GRAVITY * delta
    var to_p: Vector3 = player.global_position - global_position
    var dist := Vector2(to_p.x, to_p.z).length()
    var free_target: bool = (not player.dead) and player.held_by == null

    match state:
        "wander":
            _arms(0.0, delta)
            if free_target and dist < SIGHT:
                _set_state("chase")
            else:
                if st > wander_len or global_position.distance_to(target) < 1.0:
                    target = home + Vector3(randf_range(-15, 15), 0, randf_range(-15, 15))
                    wander_len = randf_range(4.0, 8.0)
                    st = 0.0
                _walk_to(target, WALK_SPEED, delta)
        "chase":
            _arms(85.0, delta)
            if not free_target or dist > LOSE:
                _set_state("wander")
            else:
                _walk_to(player.global_position, CHASE_SPEED, delta)
                if dist < GRAB_DIST and absf(to_p.y) < 2.2:
                    _set_state("grab")
                    ripped = false
                    player.grab(self)
        "grab":
            velocity.x = 0.0
            velocity.z = 0.0
            _face(to_p, delta)
            _arms(85.0, delta)
            if not ripped and st >= RIP_AT:
                ripped = true
                player.rip()
            if st >= GRAB_TIME:
                if not player.dead:
                    player.release(-to_p)
                _set_state("cooldown")
        "cooldown":
            _arms(20.0, delta)
            velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
            if st >= COOLDOWN:
                _set_state("wander")

    Model.set_motion(model, Vector2(velocity.x, velocity.z).length() > 0.2)
    move_and_slide()
    if global_position.y < -20.0:
        global_position = home
        velocity = Vector3.ZERO
