extends RefCounted
# Builds a legless monkey. If a rigged model exists in res://models/ it is used
# (arms / head are "ripped" by shrinking their bones, walking is animated in code
# unless the model has its own walk / idle animation), otherwise primitives.
# The monkey faces -Z.

const RigMod := preload("res://rig_modifier.gd")

# ---------------- settings for your own model ----------------
const MODEL_YAW_DEG := 180.0   # glTF models face +Z; this turns them to face -Z
const GRINNER_YAW_DEG := 90.0  # grinner.glb faces sideways (+X), so it needs a different turn
const AUTO_FIT := true         # scale the model to TARGET_HEIGHT
const TARGET_HEIGHT := 1.25    # metres, full height of the model (times k)
const FLOAT_HEIGHT := 0.3      # gap between the ground and the bottom of the model (times k)
const HEAD_BONE := ""          # fill these in only if auto-detect fails
const ARM_L_BONE := ""
const ARM_R_BONE := ""
const EXTS := ["glb", "gltf", "fbx"]

# ================= public API =================
static func build(root: Node3D, fur: Color, face: Color, eyes: Color, k: float = 1.0, prefer: String = "monkey") -> Dictionary:
    var rig := _build_rigged(root, k, prefer)
    if not rig.is_empty():
        return rig
    return _build_primitive(root, fur, face, eyes, k)

static func diagnose() -> String:
    var path := _find_model("monkey")
    if path == "":
        return ""
    var scene = load(path)
    if not (scene is PackedScene):
        return "Model failed to load"
    var inst = scene.instantiate()
    var sk := _find_skeleton(inst)
    var msg := ""
    if sk == null:
        msg = "Model has no skeleton - arms can't be ripped"
    else:
        var d := _detect(sk)
        var missing := []
        if d["head"] == -1:
            missing.append("head")
        if d["arm"][0] == -1:
            missing.append("left arm")
        if d["arm"][1] == -1:
            missing.append("right arm")
        if missing.is_empty():
            var a := _anims(inst)
            if a["walk"] != "":
                msg = "Rigged model loaded - using its walk animation"
            else:
                msg = "Rigged model loaded - walk animated in code"
        else:
            msg = "Model: no bone for " + ", ".join(missing)
    inst.queue_free()
    return msg

static func body_pos(m: Dictionary) -> Vector3:
    if m["rigged"]:
        return m["root"].global_position + Vector3(0, 0.85 * m["k"], 0)
    return m["body"].global_position

static func head_pos(m: Dictionary) -> Vector3:
    if m["rigged"]:
        var h: int = m["head"]
        if h >= 0:
            return m["sk"].to_global(m["sk"].get_bone_global_pose(h).origin)
        return m["root"].global_position + Vector3(0, 1.3 * m["k"], 0)
    return m["head"].global_position

static func hand_pos(m: Dictionary, i: int) -> Vector3:
    if m["rigged"]:
        var t: int = m["tip"][i]
        if t >= 0:
            return m["sk"].to_global(m["sk"].get_bone_global_pose(t).origin)
        var side := -1.0 if i == 0 else 1.0
        return m["root"].to_global(Vector3(side * 0.5 * m["k"], 0.9 * m["k"], 0))
    return m["hands"][i].global_position

static func set_arm_visible(m: Dictionary, i: int, vis: bool) -> void:
    if m["rigged"]:
        var idx: int = m["arm"][i]
        if idx >= 0:
            _set_bone(m, idx, vis)
    else:
        m["pivots"][i].visible = vis

static func set_head_visible(m: Dictionary, vis: bool) -> void:
    if m["rigged"]:
        for idx in m["heads"]:
            if idx >= 0:
                _set_bone(m, idx, vis)
    else:
        m["head"].visible = vis

# Arm angle in radians, positive = forward. Works for primitive and rigged monkeys.
static func arm_set(m: Dictionary, i: int, angle: float) -> void:
    if m["rigged"]:
        m["mod"].swing[i] = angle
    else:
        m["pivots"][i].rotation.x = angle

static func arm_swing(m: Dictionary, i: int, angle: float, weight: float) -> void:
    if m["rigged"]:
        var mod = m["mod"]
        mod.swing[i] = lerpf(mod.swing[i], angle, clampf(weight, 0.0, 1.0))
    else:
        var p: Node3D = m["pivots"][i]
        p.rotation.x = lerpf(p.rotation.x, angle, weight)

# Point an arm at a world position (used for the player's hands).
static func arm_aim(m: Dictionary, i: int, world: Vector3) -> void:
    if m["rigged"]:
        m["mod"].aim_world[i] = world

static func set_aim(m: Dictionary, on: bool) -> void:
    if m["rigged"]:
        m["mod"].aim_on = on

# Plays the model's own walk / idle animation if it has them.
static func set_motion(m: Dictionary, moving: bool) -> void:
    if not m["rigged"]:
        return
    var ap = m["ap"]
    if ap == null or m["mod"].use_proc:
        return
    var want: String = m["anim_walk"] if moving else m["anim_idle"]
    if want == "":
        if ap.is_playing():
            ap.pause()
        return
    if ap.current_animation != want or not ap.is_playing():
        ap.play(want, 0.2)

# ================= internals =================
static func _set_bone(m: Dictionary, idx: int, vis: bool) -> void:
    var sk: Skeleton3D = m["sk"]
    var mod = m["mod"]
    if vis:
        mod.hidden.erase(idx)
        sk.set_bone_pose_scale(idx, m["orig"].get(idx, Vector3.ONE))
    else:
        mod.hidden[idx] = true
        sk.set_bone_pose_scale(idx, Vector3.ONE * 0.001)

static func _find_model(base: String) -> String:
    for e in EXTS:
        var p := "res://models/%s.%s" % [base, e]
        if ResourceLoader.exists(p):
            return p
    return ""

static func _find_skeleton(n: Node) -> Skeleton3D:
    if n is Skeleton3D:
        return n
    for c in n.get_children():
        var s := _find_skeleton(c)
        if s != null:
            return s
    return null

static func _find_anim_player(n: Node) -> AnimationPlayer:
    if n is AnimationPlayer:
        return n
    for c in n.get_children():
        var a := _find_anim_player(c)
        if a != null:
            return a
    return null

static func _anims(inst: Node) -> Dictionary:
    var res := {"ap": null, "walk": "", "idle": ""}
    var ap := _find_anim_player(inst)
    if ap == null:
        return res
    var walk := ""
    var idle := ""
    var others := []
    for n in ap.get_animation_list():
        var name := String(n)
        var l := name.to_lower()
        if l == "reset":
            continue
        if walk == "" and (l.contains("walk") or l.contains("run")):
            walk = name
        elif idle == "" and l.contains("idle"):
            idle = name
        else:
            others.append(name)
    if walk == "" and idle == "" and others.size() == 1:
        walk = others[0]
    for n in [walk, idle]:
        if n != "":
            var an := ap.get_animation(n)
            if an != null:
                an.loop_mode = Animation.LOOP_LINEAR
    res["ap"] = ap
    res["walk"] = walk
    res["idle"] = idle
    return res

static func _side(n: String) -> int:
    if n.contains("left"):
        return -1
    if n.contains("right"):
        return 1
    var re := RegEx.new()
    re.compile("(^|[._\\-\\s:])l($|[._\\-\\s])")
    if re.search(n) != null:
        return -1
    re.compile("(^|[._\\-\\s:])r($|[._\\-\\s])")
    if re.search(n) != null:
        return 1
    return 0

static func _arm_score(n: String) -> int:
    if n.contains("armature") or n.contains("hand") or n.contains("fore") or n.contains("lower") or n.contains("twist"):
        return 0
    if n.contains("upperarm") or n.contains("upper_arm") or n.contains("arm_upper"):
        return 3
    if n.contains("arm"):
        return 2
    if n.contains("shoulder") or n.contains("clavicle"):
        return 1
    return 0

static func _pick_arm(sk: Skeleton3D, side: int) -> int:
    var best := -1
    var best_score := 0
    for i in sk.get_bone_count():
        var n := sk.get_bone_name(i).to_lower()
        if _side(n) != side:
            continue
        var score := _arm_score(n)
        if score > best_score:
            best = i
            best_score = score
    return best

static func _x(sk: Skeleton3D, i: int, yaw: float) -> float:
    return sk.get_bone_global_rest(i).origin.rotated(Vector3.UP, deg_to_rad(yaw)).x

static func _tip(sk: Skeleton3D, idx: int) -> int:
    var cur := idx
    for _n in 20:
        var ch := sk.get_bone_children(cur)
        if ch.is_empty():
            return cur
        var nxt: int = ch[0]
        for c in ch:
            if sk.get_bone_name(c).to_lower().contains("hand"):
                nxt = c
        cur = nxt
    return cur

static func _detect(sk: Skeleton3D, yaw: float = MODEL_YAW_DEG) -> Dictionary:
    var head := -1
    if HEAD_BONE != "":
        head = sk.find_bone(HEAD_BONE)
    if head == -1:
        for i in sk.get_bone_count():
            var hn := sk.get_bone_name(i).to_lower()
            if hn.contains("head") and not hn.contains("end") and not hn.contains("top"):
                if head == -1 or hn.length() < sk.get_bone_name(head).length():
                    head = i
    var left := -1
    var right := -1
    if ARM_L_BONE != "":
        left = sk.find_bone(ARM_L_BONE)
    if ARM_R_BONE != "":
        right = sk.find_bone(ARM_R_BONE)
    if left == -1:
        left = _pick_arm(sk, -1)
    if right == -1:
        right = _pick_arm(sk, 1)
    if left == -1 or right == -1:
        # No left/right tags in the names: split the arm bones by position
        var pairs := []
        for i in sk.get_bone_count():
            var an := sk.get_bone_name(i).to_lower()
            if _arm_score(an) >= 2 and _side(an) == 0:
                pairs.append([_x(sk, i, yaw), i])
        pairs.sort()
        if pairs.size() >= 2:
            if left == -1:
                left = pairs[0][1]
            if right == -1:
                right = pairs[pairs.size() - 1][1]
    var tips := [-1, -1]
    if left != -1:
        tips[0] = _tip(sk, left)
    if right != -1:
        tips[1] = _tip(sk, right)
    return {"head": head, "heads": _head_bones(sk, head), "arm": [left, right], "tip": tips}

# Every bone that belongs to the head / neck / face, so the head can be removed fully.
static func _head_bones(sk: Skeleton3D, head: int) -> Array:
    var out := []
    var keys := ["head", "neck", "jaw", "skull", "face", "ear", "eye", "brow", "nose", "mouth", "tongue", "teeth", "lip", "cheek"]
    for i in sk.get_bone_count():
        var n := sk.get_bone_name(i).to_lower()
        if n.contains("arm") or n.contains("hand") or n.contains("shoulder") or n.contains("clavicle") or n.contains("finger") or n.contains("thumb"):
            continue
        for k in keys:
            if n.contains(k):
                out.append(i)
                break
    if head >= 0 and not out.has(head):
        out.append(head)
    return out

static func _bounds(inst: Node3D) -> AABB:
    var out := AABB()
    var first := true
    var inv := inst.global_transform.affine_inverse()
    for mi in inst.find_children("*", "MeshInstance3D", true, false):
        var t: Transform3D = inv * mi.global_transform
        var a: AABB = t * mi.get_aabb()
        if first:
            out = a
            first = false
        else:
            out = out.merge(a)
    return out

static func _build_rigged(root: Node3D, k: float, prefer: String) -> Dictionary:
    var path := ""
    var tint := false
    var yaw := MODEL_YAW_DEG
    if prefer == "grinner":
        path = _find_model("grinner")
        if path != "":
            yaw = GRINNER_YAW_DEG
    if path == "":
        path = _find_model("monkey")
        tint = prefer == "grinner"
    if path == "":
        return {}
    var scene = load(path)
    if not (scene is PackedScene):
        return {}
    var inst = scene.instantiate()
    if not (inst is Node3D):
        inst.queue_free()
        return {}
    var holder := Node3D.new()
    holder.rotation_degrees.y = yaw
    root.add_child(holder)
    holder.add_child(inst)
    var sk := _find_skeleton(inst)
    if sk == null:
        holder.queue_free()
        return {}
    if AUTO_FIT:
        var b := _bounds(inst)
        if b.size.y > 0.001:
            var s := TARGET_HEIGHT * k / b.size.y
            holder.scale = Vector3.ONE * s
            holder.position.y = FLOAT_HEIGHT * k - b.position.y * s
    else:
        holder.scale = Vector3.ONE * k
    if tint:
        var mo := StandardMaterial3D.new()
        mo.albedo_color = Color(0.08, 0.0, 0.04, 0.6)
        mo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        for mi in inst.find_children("*", "MeshInstance3D", true, false):
            mi.material_overlay = mo
    var d := _detect(sk, yaw)
    var orig := {}
    for idx in d["heads"] + [d["arm"][0], d["arm"][1]]:
        if idx >= 0:
            orig[idx] = sk.get_bone_pose_scale(idx)

    # Modifier: keeps ripped bones shrunk + code-made arm swing
    var mod = RigMod.new()
    sk.add_child(mod)
    mod.arm = d["arm"]
    mod.arm_tip = d["tip"]
    var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, -deg_to_rad(yaw))
    for i in 2:
        var ab: int = d["arm"][i]
        var axis := Vector3.RIGHT
        if ab >= 0:
            var ch := sk.get_bone_children(ab)
            if not ch.is_empty():
                var dir := (sk.get_bone_global_rest(ch[0]).origin - sk.get_bone_global_rest(ab).origin).normalized()
                var ax := dir.cross(fwd)
                if ax.length() > 0.1:
                    axis = ax.normalized()
            mod.arm_child[i] = ch[0]
        mod.axes[i] = axis

    # Use the model's own animations if it has a walk / idle
    var a := _anims(inst)
    mod.use_proc = a["ap"] == null or (a["walk"] == "" and a["idle"] == "")

    return {"rigged": true, "sk": sk, "head": d["head"], "heads": d["heads"], "arm": d["arm"], "tip": d["tip"],
            "orig": orig, "root": root, "k": k, "mod": mod,
            "ap": a["ap"], "anim_walk": a["walk"], "anim_idle": a["idle"]}

# ---------- primitive fallback ----------
static func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    return m

static func _mesh(parent: Node, mesh: Mesh, pos: Vector3, col: Color) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.position = pos
    mi.material_override = _mat(col)
    parent.add_child(mi)
    return mi

static func _sph(r: float) -> SphereMesh:
    var m := SphereMesh.new()
    m.radius = r
    m.height = r * 2.0
    return m

static func _cap(r: float, h: float) -> CapsuleMesh:
    var m := CapsuleMesh.new()
    m.radius = r
    m.height = h
    return m

static func _build_primitive(root: Node3D, fur: Color, face: Color, eyes: Color, k: float) -> Dictionary:
    var body := _mesh(root, _cap(0.26 * k, 0.75 * k), Vector3(0, 0.85 * k, 0), fur)
    var head := _mesh(root, _sph(0.2 * k), Vector3(0, 1.38 * k, 0), fur)
    _mesh(head, _sph(0.1 * k), Vector3(0, -0.05 * k, -0.14 * k), face)            # muzzle
    _mesh(head, _sph(0.035 * k), Vector3(-0.07 * k, 0.05 * k, -0.17 * k), eyes)   # eyes
    _mesh(head, _sph(0.035 * k), Vector3(0.07 * k, 0.05 * k, -0.17 * k), eyes)
    _mesh(head, _sph(0.07 * k), Vector3(-0.2 * k, 0.04 * k, 0), fur)              # ears
    _mesh(head, _sph(0.07 * k), Vector3(0.2 * k, 0.04 * k, 0), fur)
    var pivots: Array = []
    var hands: Array = []
    for s in [-1.0, 1.0]:
        var pv := Node3D.new()
        pv.position = Vector3(s * 0.3 * k, 1.1 * k, 0)
        root.add_child(pv)
        _mesh(pv, _cap(0.06 * k, 0.75 * k), Vector3(0, -0.375 * k, 0), fur)
        hands.append(_mesh(pv, _sph(0.09 * k), Vector3(0, -0.74 * k, 0), face))
        pivots.append(pv)
    return {"rigged": false, "body": body, "head": head, "pivots": pivots, "hands": hands}
