extends RefCounted
# Loose arm / head pieces that drop to the ground.

static func spawn(parent: Node, pos: Vector3, is_arm: bool, color: Color = Color(0.85, 0.72, 0.58), s: float = 1.0) -> void:
    var rb := RigidBody3D.new()
    rb.collision_layer = 16
    rb.collision_mask = 1
    var cs := CollisionShape3D.new()
    var sh := SphereShape3D.new()
    sh.radius = (0.12 if is_arm else 0.2) * s
    cs.shape = sh
    rb.add_child(cs)
    var mi := MeshInstance3D.new()
    if is_arm:
        var cm := CapsuleMesh.new()
        cm.radius = 0.06 * s
        cm.height = 0.6 * s
        mi.mesh = cm
    else:
        var sm := SphereMesh.new()
        sm.radius = 0.2 * s
        sm.height = 0.4 * s
        mi.mesh = sm
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mi.material_override = mat
    rb.add_child(mi)
    rb.add_to_group("debris")
    parent.add_child(rb)
    rb.global_position = pos
    rb.apply_impulse(Vector3(randf_range(-1.0, 1.0), 2.5, randf_range(-1.0, 1.0)))
    rb.get_tree().create_timer(25.0).timeout.connect(rb.queue_free)
