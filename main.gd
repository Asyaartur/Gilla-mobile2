extends Node3D
# Builds the whole level in code so everything is placeholder geometry.

const PlayerScript := preload("res://player.gd")
const TouchScript := preload("res://touch_controls.gd")
const GrinnerScript := preload("res://grinner.gd")
const MonkeyScript := preload("res://monkey.gd")
const MonkeyModel := preload("res://monkey_model.gd")

const MONKEY_SPOTS := [
    Vector3(-30, 0.1, -30), Vector3(30, 0.1, -35), Vector3(-35, 0.1, 10),
    Vector3(35, 0.1, 25), Vector3(-25, 0.1, 30), Vector3(10, 0.1, 35),
    Vector3(-45, 0.1, -10), Vector3(45, 0.1, 5), Vector3(25, 0.1, -45),
    Vector3(-15, 0.1, -40), Vector3(40, 0.1, -15), Vector3(0, 0.1, 45),
]
const FURS := [
    Color(0.5, 0.35, 0.2), Color(0.35, 0.25, 0.15), Color(0.6, 0.5, 0.35),
    Color(0.3, 0.3, 0.32), Color(0.7, 0.45, 0.2),
]

func _ready() -> void:
    _build_environment()
    _build_level()

    var controls := TouchScript.new()
    add_child(controls)

    var player := PlayerScript.new()
    player.controls = controls
    player.collision_layer = 2
    player.collision_mask = 1
    add_child(player)
    player.global_position = PlayerScript.SPAWN
    controls.look_moved.connect(player.look)
    player.message.connect(controls.show_message)
    controls.role_changed.connect(player.set_monster_role)

    # Monkeys + the AI Grinner
    for i in MONKEY_SPOTS.size():
        var m := MonkeyScript.new()
        m.player = player
        m.fur = FURS[i % FURS.size()]
        m.position = MONKEY_SPOTS[i]
        add_child(m)
    _spawn_grinner(player, Vector3(-18, 0.1, 14))
    var diag := MonkeyModel.diagnose()
    if diag != "":
        controls.show_message(diag, 6.0)

func _spawn_grinner(player: Node3D, pos: Vector3) -> void:
    var g := GrinnerScript.new()
    g.player = player
    g.position = pos
    add_child(g)

func _build_environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.55, 0.75, 0.95)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.85, 0.85, 0.85)
    env.ambient_light_energy = 0.7
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55, -30, 0)
    add_child(sun)

func _box(pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.position = pos
    var shape := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = size
    shape.shape = bs
    body.add_child(shape)
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mi.material_override = mat
    body.add_child(mi)
    add_child(body)

func _build_level() -> void:
    # Ground
    _box(Vector3(0, -0.5, 0), Vector3(120, 1, 120), Color(0.30, 0.55, 0.30))
    # Boundary walls
    var wall_c := Color(0.45, 0.45, 0.5)
    _box(Vector3(0, 4, -60), Vector3(120, 8, 1), wall_c)
    _box(Vector3(0, 4, 60), Vector3(120, 8, 1), wall_c)
    _box(Vector3(-60, 4, 0), Vector3(1, 8, 120), wall_c)
    _box(Vector3(60, 4, 0), Vector3(1, 8, 120), wall_c)
    # Pillars to climb / push off
    for i in 10:
        var a := TAU * float(i) / 10.0
        var p := Vector3(cos(a) * 14.0, 0, sin(a) * 14.0)
        var h := 2.0 + float(i % 4) * 1.5
        _box(p + Vector3(0, h / 2.0, 0), Vector3(1.5, h, 1.5), Color(0.6, 0.4, 0.25))
    # Stepping platforms going up
    for i in 8:
        _box(Vector3(-10 + i * 3.0, 1.0 + i * 1.2, -20), Vector3(2.5, 0.5, 2.5), Color(0.75, 0.7, 0.3))
    # Big climbing wall + high platform
    _box(Vector3(20, 3, 0), Vector3(1, 6, 12), Color(0.5, 0.5, 0.7))
    _box(Vector3(24, 6, 0), Vector3(6, 0.5, 12), Color(0.5, 0.7, 0.7))
    # Low blocks near spawn
    _box(Vector3(9, 0.4, -6), Vector3(2, 0.8, 2), Color(0.8, 0.4, 0.4))
    _box(Vector3(-9, 0.7, -6), Vector3(2, 1.4, 2), Color(0.4, 0.4, 0.8))
    _box(Vector3(0, 1.0, -8), Vector3(6, 2, 1), Color(0.8, 0.6, 0.2))
    _spawn_area()

func _spawn_area() -> void:
    # Platform you spawn on
    _box(Vector3(0, 0.25, 0), Vector3(12, 0.5, 9), Color(0.42, 0.48, 0.5))
    # Pillar with the SPAWN sign (the sign faces the spawn point)
    _box(Vector3(5.0, 2.0, -3.2), Vector3(1.6, 3.0, 1.6), Color(0.33, 0.37, 0.4))
    var board := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(1.3, 0.7, 0.06)
    board.mesh = bm
    var bmat := StandardMaterial3D.new()
    bmat.albedo_color = Color(0.1, 0.5, 0.25)
    board.material_override = bmat
    board.position = Vector3(5.0, 2.2, -2.37)
    add_child(board)
    var label := Label3D.new()
    label.text = "SPAWN"
    label.font_size = 64
    label.pixel_size = 0.004
    label.modulate = Color(0.85, 0.9, 0.85)
    label.position = Vector3(5.0, 2.2, -2.33)
    add_child(label)
    # Green spawn pad where you appear
    var pad := MeshInstance3D.new()
    var cm := CylinderMesh.new()
    cm.top_radius = 0.9
    cm.bottom_radius = 0.9
    cm.height = 0.02
    pad.mesh = cm
    var pmat := StandardMaterial3D.new()
    pmat.albedo_color = Color(0.2, 0.85, 0.4)
    pad.material_override = pmat
    pad.position = Vector3(PlayerScript.SPAWN.x, 0.51, PlayerScript.SPAWN.z)
    add_child(pad)
