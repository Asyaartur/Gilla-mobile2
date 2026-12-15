extends CanvasLayer
# Floating joysticks, jump / grab buttons, settings and "Be The Monster" menu.
# Normal mode: left stick = left hand, right stick = right hand.
# Easy run:    left stick = run, right side = jump button.
# Dragging anywhere else = look around.

signal look_moved(rel: Vector2)
signal role_changed(role: String)

const RADIUS := 100.0
const JUMP_R := 75.0
const GRAB_R := 58.0
const SAVE_PATH := "user://settings.cfg"

var left_vec := Vector2.ZERO   # y is +1 when pushed up
var right_vec := Vector2.ZERO
var jump_held := false
var easy_run := false
var cam_height := 0.0    # extra camera height (settings)
var cam_forward := 0.0   # camera moved forward (settings)
var sensitivity := 1.0   # controller sensitivity: higher = less finger movement needed
var panel_open := false
var menu_open := false
var monster := ""        # "" = normal monkey, "Grinner" = playing the monster
var grab_on := false

var _touches := {}
var _canvas: Control
var _msg := ""
var _msg_t := 0.0

func _ready() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(SAVE_PATH) == OK:
        easy_run = cfg.get_value("game", "easy_run", false)
        cam_height = cfg.get_value("game", "cam_h2", 0.0)
        cam_forward = cfg.get_value("game", "cam_fwd", 0.0)
        sensitivity = cfg.get_value("game", "sens", 1.0)
    _canvas = Control.new()
    _canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
    _canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _canvas.draw.connect(_on_draw)
    add_child(_canvas)

func show_message(text: String, secs: float = 2.5) -> void:
    _msg = text
    _msg_t = secs
    _canvas.queue_redraw()

func _process(delta: float) -> void:
    if _msg_t > 0.0:
        _msg_t -= delta
        if _msg_t <= 0.0:
            _msg = ""
            _canvas.queue_redraw()

func _save() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("game", "easy_run", easy_run)
    cfg.set_value("game", "cam_h2", cam_height)
    cfg.set_value("game", "cam_fwd", cam_forward)
    cfg.set_value("game", "sens", sensitivity)
    cfg.save(SAVE_PATH)

# ---------- layout helpers ----------
func _gear_rect(size: Vector2) -> Rect2:
    return Rect2(size.x - 96, 20, 76, 76)

func _monster_rect(size: Vector2) -> Rect2:
    return Rect2(size.x - 96 - 12 - 230, 20, 230, 76)

func _menu_rect(size: Vector2) -> Rect2:
    var m := _monster_rect(size)
    return Rect2(m.position.x, m.end.y + 6, 230, 2 * 56 + 12)

func _menu_row(size: Vector2, i: int) -> Rect2:
    var r := _menu_rect(size)
    return Rect2(r.position + Vector2(6, 6 + i * 56), Vector2(r.size.x - 12, 52))

func _grab_center(size: Vector2) -> Vector2:
    return Vector2(size.x * 0.5, size.y * 0.84)

func _panel_rect(size: Vector2) -> Rect2:
    var s := Vector2(560, 540)
    return Rect2((size - s) / 2.0, s)

func _row_rect(size: Vector2) -> Rect2:
    var p := _panel_rect(size)
    return Rect2(p.position + Vector2(24, 110), Vector2(p.size.x - 48, 100))

func _row2_rect(size: Vector2) -> Rect2:
    var p := _panel_rect(size)
    return Rect2(p.position + Vector2(24, 226), Vector2(p.size.x - 48, 100))

func _row3_rect(size: Vector2) -> Rect2:
    var p := _panel_rect(size)
    return Rect2(p.position + Vector2(24, 226), Vector2(p.size.x - 48, 84))

func _row4_rect(size: Vector2) -> Rect2:
    var p := _panel_rect(size)
    return Rect2(p.position + Vector2(24, 322), Vector2(p.size.x - 48, 84))

func _row5_rect(size: Vector2) -> Rect2:
    var p := _panel_rect(size)
    return Rect2(p.position + Vector2(24, 418), Vector2(p.size.x - 48, 84))

func _minus_rect(row: Rect2) -> Rect2:
    return Rect2(row.end.x - 230, row.position.y + 14, 64, 56)

func _plus_rect(row: Rect2) -> Rect2:
    return Rect2(row.end.x - 80, row.position.y + 14, 64, 56)

func _close_rect(size: Vector2) -> Rect2:
    var p := _panel_rect(size)
    return Rect2(p.position + Vector2(p.size.x - 84, 12), Vector2(72, 72))

func _jump_center(size: Vector2) -> Vector2:
    return Vector2(size.x * 0.86, size.y * 0.74)

func _stepper(font: Font, row: Rect2, title: String, value: float, label: String = "") -> void:
    _round(row, Color(1, 1, 1, 0.07), 16)
    _canvas.draw_string(font, row.position + Vector2(24, 52), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
    var minus := _minus_rect(row)
    var plus := _plus_rect(row)
    _round(minus, Color(1, 1, 1, 0.18), 14)
    _round(plus, Color(1, 1, 1, 0.18), 14)
    _canvas.draw_string(font, minus.position + Vector2(22, 42), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
    _canvas.draw_string(font, plus.position + Vector2(18, 42), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
    _canvas.draw_string(font, Vector2(minus.end.x + 6, row.position.y + 50), (label if label != "" else "%+.2f" % value), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.8))

func _set_role(role: String) -> void:
    if role == monster:
        return
    monster = role
    grab_on = false
    role_changed.emit(role)
    if role == "":
        show_message("You are a monkey again")
    else:
        show_message("You are " + role + "! Toggle GRAB, then spread your arms")

# ---------- input ----------
func _ui_press(p: Vector2, size: Vector2) -> bool:
    if panel_open:
        if _close_rect(size).has_point(p) or not _panel_rect(size).has_point(p):
            panel_open = false
        elif _row_rect(size).has_point(p):
            easy_run = not easy_run
            _save()
        elif _minus_rect(_row3_rect(size)).has_point(p):
            cam_height = clampf(cam_height - 0.25, -1.0, 5.0)
            _save()
        elif _plus_rect(_row3_rect(size)).has_point(p):
            cam_height = clampf(cam_height + 0.25, -1.0, 5.0)
            _save()
        elif _minus_rect(_row4_rect(size)).has_point(p):
            cam_forward = clampf(cam_forward - 0.1, -1.5, 2.0)
            _save()
        elif _plus_rect(_row4_rect(size)).has_point(p):
            cam_forward = clampf(cam_forward + 0.1, -1.5, 2.0)
            _save()
        elif _minus_rect(_row5_rect(size)).has_point(p):
            sensitivity = clampf(sensitivity - 0.25, 0.5, 3.0)
            _save()
        elif _plus_rect(_row5_rect(size)).has_point(p):
            sensitivity = clampf(sensitivity + 0.25, 0.5, 3.0)
            _save()
        _refresh()
        return true
    if menu_open:
        for i in 2:
            if _menu_row(size, i).has_point(p):
                _set_role("" if i == 0 else "Grinner")
        menu_open = false
        _refresh()
        return true
    if _gear_rect(size).has_point(p):
        panel_open = true
        _touches.clear()
        _refresh()
        return true
    if _monster_rect(size).has_point(p):
        menu_open = true
        _touches.clear()
        _refresh()
        return true
    if monster != "" and p.distance_to(_grab_center(size)) < GRAB_R + 14.0:
        grab_on = not grab_on
        _refresh()
        return true
    return false

func _input(event: InputEvent) -> void:
    var size := get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed:
            var p: Vector2 = event.position
            if _ui_press(p, size):
                return
            var role := "look"
            if easy_run:
                if p.distance_to(_jump_center(size)) < JUMP_R + 20.0:
                    role = "jump"
                elif p.y > size.y * 0.4 and p.x < size.x * 0.4:
                    role = "left"
            elif p.y > size.y * 0.4:
                if p.x < size.x * 0.38:
                    role = "left"
                elif p.x > size.x * 0.62:
                    role = "right"
            _touches[event.index] = {"role": role, "origin": p, "pos": p}
        else:
            _touches.erase(event.index)
        _refresh()
    elif event is InputEventScreenDrag and _touches.has(event.index):
        var t: Dictionary = _touches[event.index]
        if t["role"] == "look":
            look_moved.emit(event.relative)
        t["pos"] = event.position
        _refresh()

# How far (in pixels) your finger travels for a fully pushed stick.
func _radius() -> float:
    return RADIUS / sensitivity

func _stick(t: Dictionary) -> Vector2:
    var d: Vector2 = t["pos"] - t["origin"]
    var rad := _radius()
    d = d.limit_length(rad) / rad
    return Vector2(d.x, -d.y)

func _refresh() -> void:
    left_vec = Vector2.ZERO
    right_vec = Vector2.ZERO
    jump_held = false
    for t in _touches.values():
        if t["role"] == "left":
            left_vec = _stick(t)
        elif t["role"] == "right":
            right_vec = _stick(t)
        elif t["role"] == "jump":
            jump_held = true
    _canvas.queue_redraw()

# ---------- drawing ----------
func _round(r: Rect2, c: Color, rad: int) -> void:
    var sb := StyleBoxFlat.new()
    sb.bg_color = c
    sb.set_corner_radius_all(rad)
    _canvas.draw_style_box(sb, r)

func _on_draw() -> void:
    var size := get_viewport().get_visible_rect().size
    var font := ThemeDB.fallback_font
    var ring := Color(1, 1, 1, 0.35)
    var knob := Color(1, 1, 1, 0.6)
    var active := {"left": false, "right": false}

    for t in _touches.values():
        if t["role"] == "look" or t["role"] == "jump":
            continue
        active[t["role"]] = true
        _canvas.draw_arc(t["origin"], _radius(), 0, TAU, 48, ring, 4.0)
        var k: Vector2 = t["origin"] + (t["pos"] - t["origin"]).limit_length(_radius())
        _canvas.draw_circle(k, 40.0, knob)

    # Idle hints
    if not active["left"]:
        var c := Vector2(size.x * 0.14, size.y * 0.75)
        _canvas.draw_arc(c, _radius(), 0, TAU, 48, Color(1, 1, 1, 0.15), 3.0)
        _canvas.draw_string(font, c + Vector2(-10, 10), "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(1, 1, 1, 0.3))
    if easy_run:
        var jc := _jump_center(size)
        _canvas.draw_circle(jc, JUMP_R, Color(1, 1, 1, 0.5 if jump_held else 0.22))
        _canvas.draw_arc(jc, JUMP_R, 0, TAU, 48, Color(1, 1, 1, 0.5), 4.0)
        _canvas.draw_string(font, jc + Vector2(-38, 10), "JUMP", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(1, 1, 1, 0.85))
    elif not active["right"]:
        var c2 := Vector2(size.x * 0.86, size.y * 0.75)
        _canvas.draw_arc(c2, _radius(), 0, TAU, 48, Color(1, 1, 1, 0.15), 3.0)
        _canvas.draw_string(font, c2 + Vector2(-10, 10), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(1, 1, 1, 0.3))

    # Grab toggle (monster only)
    if monster != "":
        var gc := _grab_center(size)
        _canvas.draw_circle(gc, GRAB_R, Color(1, 0.3, 0.25, 0.6) if grab_on else Color(1, 1, 1, 0.2))
        _canvas.draw_arc(gc, GRAB_R, 0, TAU, 48, Color(1, 1, 1, 0.6), 4.0)
        _canvas.draw_string(font, gc + Vector2(-34, 6), "GRAB", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
        if grab_on:
            _canvas.draw_string(font, gc + Vector2(-13, 30), "ON", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)

    # Settings button (three bars)
    var g := _gear_rect(size)
    _round(g, Color(0, 0, 0, 0.35), 14)
    for i in 3:
        _round(Rect2(g.position + Vector2(18, 20 + i * 14), Vector2(40, 6)), Color(1, 1, 1, 0.75), 3)

    # Be The Monster button + small menu
    var mr := _monster_rect(size)
    _round(mr, Color(0.6, 0.12, 0.12, 0.8) if monster != "" else Color(0, 0, 0, 0.35), 14)
    _canvas.draw_string(font, mr.position + Vector2(18, 46), "Be The Monster", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
    if menu_open:
        _round(_menu_rect(size), Color(0.1, 0.1, 0.12, 0.95), 14)
        var names := ["Monkey", "Grinner"]
        for i in 2:
            var row := _menu_row(size, i)
            var selected: bool = (monster == "" and i == 0) or (monster == "Grinner" and i == 1)
            if selected:
                _round(row, Color(1, 1, 1, 0.15), 10)
            _canvas.draw_string(font, row.position + Vector2(16, 34), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)

    # Settings panel
    if panel_open:
        _canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
        var p := _panel_rect(size)
        _round(p, Color(0.12, 0.13, 0.16, 0.97), 24)
        _canvas.draw_string(font, p.position + Vector2(28, 66), "Settings", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
        var cl := _close_rect(size)
        _canvas.draw_line(cl.position + Vector2(20, 20), cl.position + Vector2(52, 52), Color.WHITE, 5.0)
        _canvas.draw_line(cl.position + Vector2(52, 20), cl.position + Vector2(20, 52), Color.WHITE, 5.0)
        var row2 := _row_rect(size)
        _round(row2, Color(1, 1, 1, 0.07), 16)
        _canvas.draw_string(font, row2.position + Vector2(24, 44), "Easy run", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color.WHITE)
        _canvas.draw_string(font, row2.position + Vector2(24, 80), "One joystick to run + jump button", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.6))
        var sw := Rect2(row2.end.x - 130, row2.position.y + 26, 100, 48)
        _round(sw, Color(0.25, 0.7, 0.35) if easy_run else Color(0.4, 0.4, 0.45), 24)
        var kx := sw.position.x + (76.0 if easy_run else 24.0)
        _canvas.draw_circle(Vector2(kx, sw.position.y + 24), 18.0, Color.WHITE)
        _stepper(font, _row3_rect(size), "Camera height", cam_height)
        _stepper(font, _row4_rect(size), "Camera forward", cam_forward)
        _stepper(font, _row5_rect(size), "Controller sensitivity", sensitivity, "x%.2f" % sensitivity)

    # Event message (top center)
    if _msg != "":
        var w := font.get_string_size(_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
        var mp := Vector2((size.x - w) / 2.0, size.y * 0.2)
        _canvas.draw_string(font, mp + Vector2(2, 2), _msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0, 0, 0, 0.8))
        _canvas.draw_string(font, mp, _msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 0.35, 0.3))
