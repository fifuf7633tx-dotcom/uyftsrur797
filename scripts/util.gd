extends RefCounted
# Static helpers: materials, primitives, GLB model fitting, UI building.

static var _mats := {}

static func mat(c: Color, unshaded := false) -> StandardMaterial3D:
    var k := "%s_%s" % [c.to_html(true), unshaded]
    if _mats.has(k): return _mats[k]
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _mats[k] = m
    return m

# Box with collision. pos = centre. Returns the StaticBody3D (or MeshInstance3D if no collision).
static func box(parent: Node, pos: Vector3, size: Vector3, c: Color, yaw := 0.0, collide := true, nm := "Box") -> Node3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.material_override = mat(c)
    var root: Node3D = mi
    if collide:
        var sb := StaticBody3D.new()
        var cs := CollisionShape3D.new()
        var sh := BoxShape3D.new()
        sh.size = size
        cs.shape = sh
        sb.add_child(cs)
        sb.add_child(mi)
        root = sb
    root.name = nm
    parent.add_child(root)
    root.position = pos
    root.rotation.y = deg_to_rad(yaw)
    return root

static func shape(parent: Node, mesh: Mesh, pos: Vector3, c: Color, unshaded := false) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat(c, unshaded)
    parent.add_child(mi)
    mi.position = pos
    return mi

static func _bounds(n: Node, xf: Transform3D, acc: Array) -> void:
    var t := xf
    if n is Node3D: t = xf * n.transform
    if n is MeshInstance3D and n.mesh != null:
        var a: AABB = t * n.mesh.get_aabb()
        acc[0] = a if acc[0] == null else acc[0].merge(a)
    for c in n.get_children(): _bounds(c, t, acc)

static func _get_bounds(n: Node) -> AABB:
    var acc := [null]
    _bounds(n, Transform3D.IDENTITY, acc)
    return acc[0] if acc[0] != null else AABB(Vector3.ZERO, Vector3.ONE)

# Loads res://models/<id>.glb, fixes orientation/scale/pivot.
# Characters: feet at origin, height = size. Weapons: centred, longest axis along Z (barrel = -Z), length = size.
static func model(id: String, size: float, weapon: bool, flip := false, skin := "default") -> Node3D:
    var root := Node3D.new()
    var path := "res://models/%s.glb" % id
    var ps = load(path) if ResourceLoader.exists(path) else null
    if ps == null:
        push_error("Missing model: " + path)
        var mi := MeshInstance3D.new()
        mi.mesh = BoxMesh.new() if weapon else CapsuleMesh.new()
        mi.material_override = mat(Color.MAGENTA)
        root.add_child(mi)
        return root
    var m: Node3D = ps.instantiate()
    root.add_child(m)
    if not weapon: m.transform.basis = Basis(Vector3.UP, PI) * m.transform.basis   # glTF models face +Z, Godot faces -Z
    var bb := _get_bounds(m)
    var s := bb.size
    if weapon:
        if s.x >= s.y and s.x >= s.z: m.transform.basis = Basis(Vector3.UP, PI / 2.0) * m.transform.basis
        elif s.y >= s.x and s.y >= s.z: m.transform.basis = Basis(Vector3.RIGHT, PI / 2.0) * m.transform.basis
        if flip: m.transform.basis = Basis(Vector3.UP, PI) * m.transform.basis
    elif s.y < maxf(s.x, s.z) * 0.8:
        if s.z >= s.x: m.transform.basis = Basis(Vector3.RIGHT, -PI / 2.0) * m.transform.basis
        else: m.transform.basis = Basis(Vector3.BACK, PI / 2.0) * m.transform.basis
    bb = _get_bounds(root)
    var dim := maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) if weapon else bb.size.y
    if dim < 0.0001: dim = 1.0
    var k := size / dim
    m.transform = Transform3D(m.transform.basis.scaled(Vector3.ONE * k), m.transform.origin * k)
    bb = _get_bounds(root)
    var anchor := bb.get_center() if weapon else Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
    m.transform.origin -= anchor
    if skin != "default": apply_skin(root, skin)
    return root

static func apply_skin(n: Node, skin: String) -> void:
    var i := DB.SKIN_IDS.find(skin)
    if i <= 0: return
    for c in n.find_children("*", "MeshInstance3D", true, false):
        var mi: MeshInstance3D = c
        if mi.mesh == null: continue
        for s in mi.mesh.get_surface_count():
            var base = mi.get_active_material(s)
            if base is BaseMaterial3D:
                var d: BaseMaterial3D = base.duplicate()
                d.albedo_color = d.albedo_color * DB.SKIN_COLORS[i]
                mi.set_surface_override_material(s, d)

# ---------------- UI ----------------
# Places a control by corner anchor: off is the distance inward from that corner.
static func place(c: Control, anchor: Vector2, off: Vector2, size: Vector2) -> void:
    c.anchor_left = anchor.x
    c.anchor_right = anchor.x
    c.anchor_top = anchor.y
    c.anchor_bottom = anchor.y
    var l := off.x if anchor.x < 0.25 else (-off.x - size.x if anchor.x > 0.75 else off.x - size.x * 0.5)
    var t := off.y if anchor.y < 0.25 else (-off.y - size.y if anchor.y > 0.75 else off.y - size.y * 0.5)
    c.offset_left = l
    c.offset_right = l + size.x
    c.offset_top = t
    c.offset_bottom = t + size.y

static func fill(c: Control) -> void:
    c.set_anchors_preset(Control.PRESET_FULL_RECT)
    c.offset_left = 0
    c.offset_right = 0
    c.offset_top = 0
    c.offset_bottom = 0

static func rect(parent: Node, c: Color) -> ColorRect:
    var r := ColorRect.new()
    r.color = c
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(r)
    return r

static func lbl(parent: Node, text: String, fs: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", fs)
    l.add_theme_color_override("font_color", col)
    l.horizontal_alignment = align
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(l)
    return l

static func style(c: Color) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = c
    s.set_corner_radius_all(6)
    s.content_margin_left = 12
    s.content_margin_right = 12
    return s

static func btn(parent: Node, text: String, cb: Callable, fs := 30, col := Color(0.15, 0.2, 0.13, 0.95), align := HORIZONTAL_ALIGNMENT_CENTER) -> Button:
    var b := Button.new()
    b.text = text
    b.add_theme_font_size_override("font_size", fs)
    b.add_theme_stylebox_override("normal", style(col))
    b.add_theme_stylebox_override("hover", style(col.lightened(0.15)))
    b.add_theme_stylebox_override("pressed", style(col.darkened(0.25)))
    b.add_theme_stylebox_override("focus", style(col))
    b.alignment = align
    b.pressed.connect(func():
        Sfx.play("ui")
        cb.call())
    parent.add_child(b)
    return b

static func set_btn_color(b: Button, col: Color) -> void:
    b.add_theme_stylebox_override("normal", style(col))
    b.add_theme_stylebox_override("hover", style(col.lightened(0.15)))
    b.add_theme_stylebox_override("pressed", style(col.darkened(0.25)))

static func clear(n: Node) -> void:
    for c in n.get_children():
        n.remove_child(c)
        c.queue_free()
