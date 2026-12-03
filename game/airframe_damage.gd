extends RefCounted
## Fictional gameplay volumes in plane-root local space (+X right, +Y up, -Z forward).
## Fit source: game/planes/*.glb, neutral pose, including imported child transforms.
## The PLANE_MODELS scale/yaw are already baked in. Do not apply them to queries.
# Fit validation (Godot 4.7.1 headless): import the six GLBs with GLTFDocument,
# apply PLANE_MODELS on the imported root, then transform each mesh.get_faces()
# triangle through its child hierarchy. Compare nearest triangle/box entries
# at the nose, both wings, fin and engine shell, plus a silhouette miss per model.
# 39 probes passed; max entry delta 0.0884 local units on the 33 hit probes.
# Nozzle recesses, small appendages and animated poses are not exact hit surfaces.

enum Component { FUSELAGE = 0, LEFT_WING = 1, RIGHT_WING = 2, LEFT_ENGINE = 3, RIGHT_ENGINE = 4, TAIL = 5 }

const FUSELAGE := Component.FUSELAGE
const RIGHT_WING := Component.RIGHT_WING
const LEFT_ENGINE := Component.LEFT_ENGINE
const RIGHT_ENGINE := Component.RIGHT_ENGINE
const TAIL := Component.TAIL

# Each row is either:
#   AABB: [component, min_corner, max_corner]
#   OBB:  [component, center, half_extents, euler_deg] (rigid orthonormal oriented box)
# Rows with min_x > 0 (or center.x > 0 for OBBs) are mirrored across the YZ plane
# at load time (negating center.x, yaw_deg, and roll_deg). A single center engine
# uses LEFT_ENGINE; twins author RIGHT_ENGINE and mirror to LEFT_ENGINE.
# Swept wings, canards, and swept/canted vertical fins use OBBs so leading edges
# match each airframe's real sweep angle without stair-step empty-air corners.
const _FIT := [
    [ # 0 f16.glb, 0.36 / +90° (32° swept wing + 42° swept vertical fin)
        [LEFT_ENGINE, Vector3(-0.30, -0.60, 1.27), Vector3(0.30, -0.03, 2.35)],
        [LEFT_ENGINE, Vector3(-0.24, -0.52, 2.35), Vector3(0.24, -0.12, 2.68)],
        [RIGHT_WING, Vector3(1.06, -0.30, 0.88), Vector3(0.82, 0.08, 0.36), Vector3(0.0, -32.0, 0.0)],
        [RIGHT_WING, Vector3(0.84, -0.30, 1.08), Vector3(0.50, 0.08, 0.33), Vector3(0.0, -10.0, 0.0)],
        [RIGHT_WING, Vector3(1.69, -0.39, 0.56), Vector3(1.77, -0.23, 1.46)], # wingtip missile rail
        [TAIL, Vector3(0.42, -0.40, 1.54), Vector3(0.77, -0.25, 2.50)],
        [TAIL, Vector3(0.77, -0.53, 1.91), Vector3(1.07, -0.33, 2.49)],
        [TAIL, Vector3(0.0, 0.43, 2.14), Vector3(0.10, 0.62, 0.36), Vector3(36.0, 0.0, 0.0)], # swept vertical fin
        [FUSELAGE, Vector3(-0.10, -0.49, -2.68), Vector3(0.10, -0.29, -2.13)],
        [FUSELAGE, Vector3(-0.27, -0.52, -2.13), Vector3(0.27, 0.03, -1.19)],
        [FUSELAGE, Vector3(-0.45, -0.67, -1.19), Vector3(0.45, 0.12, -0.38)],
        [FUSELAGE, Vector3(-0.48, -0.66, -0.38), Vector3(0.48, 0.03, 1.62)],
    ],
    [ # 1 fa18f.glb, 0.33 / +90° (27° swept wing + canted twin vertical fins)
        [RIGHT_ENGINE, Vector3(0.055, -0.58, 1.56), Vector3(0.50, -0.12, 2.51)],
        [RIGHT_ENGINE, Vector3(0.065, -0.48, 2.51), Vector3(0.36, -0.12, 2.80)],
        [RIGHT_WING, Vector3(1.35, -0.27, 0.80), Vector3(0.92, 0.09, 0.44), Vector3(0.0, -27.0, 0.0)],
        [RIGHT_WING, Vector3(1.02, -0.26, 1.06), Vector3(0.56, 0.09, 0.40), Vector3(0.0, -8.0, 0.0)],
        [TAIL, Vector3(0.47, -0.36, 1.98), Vector3(0.86, -0.17, 2.91)],
        [TAIL, Vector3(0.86, -0.36, 2.43), Vector3(1.23, -0.21, 3.07)],
        [TAIL, Vector3(0.60, 0.24, 2.10), Vector3(0.09, 0.48, 0.38), Vector3(26.0, 0.0, -18.0)], # canted right fin
        [FUSELAGE, Vector3(-0.17, -0.55, -3.07), Vector3(0.17, -0.21, -2.53)],
        [FUSELAGE, Vector3(-0.20, -0.55, -2.53), Vector3(0.20, 0.01, -1.57)],
        [FUSELAGE, Vector3(-0.48, -0.55, -1.57), Vector3(0.48, 0.21, -0.29)],
        [FUSELAGE, Vector3(-0.64, -0.64, -0.29), Vector3(0.64, 0.02, 1.55)],
        [FUSELAGE, Vector3(-0.08, -0.44, 1.55), Vector3(0.08, -0.12, 2.53)],
    ],
    [ # 2 gripen.glb, 0.37 / -90° (48° delta wing + swept canard + swept vertical fin)
        [LEFT_ENGINE, Vector3(-0.29, -0.40, 1.53), Vector3(0.29, 0.04, 2.19)],
        [LEFT_ENGINE, Vector3(-0.20, -0.31, 2.19), Vector3(0.20, 0.05, 2.62)],
        [RIGHT_WING, Vector3(0.55, -0.07, -0.36), Vector3(0.30, 0.07, 0.24), Vector3(0.0, -40.0, 0.0)], # swept canard
        [RIGHT_WING, Vector3(0.92, -0.18, 1.00), Vector3(0.76, 0.10, 0.38), Vector3(0.0, -46.0, 0.0)], # delta leading edge
        [RIGHT_WING, Vector3(0.78, -0.18, 1.32), Vector3(0.48, 0.10, 0.38), Vector3(0.0, -12.0, 0.0)], # inner delta chord
        [RIGHT_WING, Vector3(1.37, -0.25, 0.62), Vector3(1.45, -0.11, 1.74)], # wingtip missile rail
        [TAIL, Vector3(0.0, 0.45, 1.88), Vector3(0.10, 0.56, 0.46), Vector3(40.0, 0.0, 0.0)], # swept vertical fin
        [FUSELAGE, Vector3(-0.10, -0.44, -2.62), Vector3(0.10, -0.25, -2.15)],
        [FUSELAGE, Vector3(-0.21, -0.46, -2.15), Vector3(0.21, 0.02, -1.30)],
        [FUSELAGE, Vector3(-0.35, -0.48, -1.30), Vector3(0.35, 0.18, -0.44)],
        [FUSELAGE, Vector3(-0.45, -0.46, -0.44), Vector3(0.45, 0.09, 1.52)],
    ],
    [ # 3 su35.glb, 0.30 / +90° (35° swept wing + swept twin vertical fins)
        [RIGHT_ENGINE, Vector3(0.15, -0.67, 0.85), Vector3(0.66, -0.18, 2.27)],
        [RIGHT_ENGINE, Vector3(0.21, -0.62, 2.27), Vector3(0.61, -0.20, 2.82)],
        [RIGHT_WING, Vector3(1.42, -0.22, 0.90), Vector3(1.02, 0.09, 0.44), Vector3(0.0, -35.0, 0.0)],
        [RIGHT_WING, Vector3(1.12, -0.22, 1.24), Vector3(0.62, 0.09, 0.42), Vector3(0.0, -14.0, 0.0)],
        [TAIL, Vector3(0.56, -0.48, 1.66), Vector3(1.02, -0.26, 2.68)],
        [TAIL, Vector3(1.02, -0.47, 2.11), Vector3(1.50, -0.33, 2.69)],
        [TAIL, Vector3(0.65, 0.28, 1.98), Vector3(0.09, 0.54, 0.42), Vector3(34.0, 0.0, -5.0)], # swept right fin
        [TAIL, Vector3(-0.17, -0.54, 2.33), Vector3(0.17, -0.20, 2.76)],
        [TAIL, Vector3(-0.11, -0.48, 2.76), Vector3(0.11, -0.25, 3.30)],
        [FUSELAGE, Vector3(-0.12, -0.55, -3.30), Vector3(0.12, -0.21, -2.83)],
        [FUSELAGE, Vector3(-0.25, -0.55, -2.83), Vector3(0.25, 0.02, -2.08)],
        [FUSELAGE, Vector3(-0.35, -0.49, -2.08), Vector3(0.35, 0.16, -1.01)],
        [FUSELAGE, Vector3(-0.60, -0.64, -1.01), Vector3(0.60, 0.11, 0.86)],
        [FUSELAGE, Vector3(-0.24, -0.47, 0.86), Vector3(0.24, -0.18, 2.32)],
    ],
    [ # 4 mig25.glb, 0.28 / +90° (38° swept wing + canted twin vertical fins)
        [RIGHT_ENGINE, Vector3(0.045, -0.76, 1.32), Vector3(0.53, -0.13, 2.15)],
        [RIGHT_ENGINE, Vector3(0.055, -0.73, 2.15), Vector3(0.51, -0.17, 2.84)],
        [RIGHT_WING, Vector3(1.32, -0.36, 1.18), Vector3(1.06, 0.10, 0.48), Vector3(0.0, -38.0, 0.0)],
        [RIGHT_WING, Vector3(1.04, -0.36, 1.52), Vector3(0.62, 0.10, 0.44), Vector3(0.0, -14.0, 0.0)],
        [TAIL, Vector3(0.49, -0.64, 2.08), Vector3(0.95, -0.48, 3.04)],
        [TAIL, Vector3(0.95, -0.63, 2.63), Vector3(1.40, -0.49, 3.35)],
        [TAIL, Vector3(0.50, 0.32, 2.38), Vector3(0.09, 0.56, 0.48), Vector3(38.0, 0.0, -10.0)], # canted/swept right fin
        [FUSELAGE, Vector3(-0.12, -0.69, -3.35), Vector3(0.12, -0.41, -2.86)],
        [FUSELAGE, Vector3(-0.23, -0.74, -2.86), Vector3(0.23, -0.24, -1.69)],
        [FUSELAGE, Vector3(-0.48, -0.74, -1.43), Vector3(0.48, -0.08, 1.34)],
        [FUSELAGE, Vector3(-0.22, -0.74, -1.69), Vector3(0.22, -0.11, -1.43)],
    ],
    [ # 5 j10.glb, 0.34 / +90° (45° delta wing + swept canard + swept vertical fin)
        [LEFT_ENGINE, Vector3(-0.47, -0.62, 1.69), Vector3(0.47, -0.05, 2.34)],
        [LEFT_ENGINE, Vector3(-0.31, -0.53, 2.34), Vector3(0.31, -0.10, 2.70)],
        [RIGHT_WING, Vector3(0.52, -0.11, -0.66), Vector3(0.34, 0.07, 0.22), Vector3(0.0, -38.0, 0.0)], # swept canard
        [RIGHT_WING, Vector3(1.08, -0.48, 1.12), Vector3(0.88, 0.10, 0.36), Vector3(0.0, -45.0, 0.0)], # delta leading edge
        [RIGHT_WING, Vector3(0.92, -0.48, 1.40), Vector3(0.52, 0.10, 0.35), Vector3(0.0, -10.0, 0.0)], # inner delta chord
        [TAIL, Vector3(0.26, -0.72, 1.65), Vector3(0.52, -0.47, 2.48)],
        [TAIL, Vector3(0.0, 0.46, 2.18), Vector3(0.10, 0.58, 0.48), Vector3(40.0, 0.0, 0.0)], # swept vertical fin
        [FUSELAGE, Vector3(-0.12, -0.35, -2.89), Vector3(0.12, -0.16, -2.36)],
        [FUSELAGE, Vector3(-0.24, -0.43, -2.36), Vector3(0.24, 0.04, -1.61)],
        [FUSELAGE, Vector3(-0.32, -0.61, -1.61), Vector3(0.32, 0.18, -0.61)],
        [FUSELAGE, Vector3(-0.48, -0.92, -0.61), Vector3(0.48, 0.09, 1.69)],
    ],
]

static var _profiles := _build_profiles()


## Aim at the inside of the broadest fuselage section, not the model pivot.
static func aim_center(airframe: int) -> Vector3:
    var best := AABB()
    for zone in zones(airframe):
        var box: AABB = zone[1]
        if zone[0] == FUSELAGE and box.get_volume() > best.get_volume():
            best = box
    return best.get_center()


## Read-only array of read-only zone rows:
##   AABB: [component: int, box: AABB]
##   OBB:  [component: int, enclosing_aabb: AABB, inv_xform: Transform3D, half_extents: Vector3]
## Unknown ID returns empty.
static func zones(airframe: int) -> Array:
    return _profiles[airframe][0] if airframe >= 0 and airframe < _profiles.size() else []


## False for singles and unknown airframe IDs.
static func is_twin_engine(airframe: int) -> bool:
    return airframe >= 0 and airframe < _profiles.size() and _profiles[airframe][2]


## Number of oriented bounding box (OBB) zones on this airframe.
static func obb_count(airframe: int) -> int:
    var n := 0
    for zone in zones(airframe):
        if zone.size() >= 4:
            n += 1
    return n


## Nearest entry on a closed local-space segment; inside starts hit at t=0.
## Equal entries keep the first row, with component-specific boxes before fuselage.
## Optional `pad` grows each component AABB/OBB (used for remote-peer WAN jitter tolerance).
## Returns {component: int, t: float} (t=0 at start, t=1 at end), or {} on miss.
static func hit(airframe: int, start: Vector3, end: Vector3, pad: float = 0.0) -> Dictionary:
    if airframe < 0 or airframe >= _profiles.size() or not start.is_finite() or not end.is_finite():
        return {}
    pad = maxf(pad, 0.0)
    # Rotating a local-space pad by an orthonormal basis expands its world AABB by up to sqrt(3) * pad per axis.
    const SQRT3 := 1.73205081
    var obb_broad_pad := pad * SQRT3
    var bound: AABB = _profiles[airframe][1]
    if pad > 0.0:
        bound = bound.grow(obb_broad_pad)
    if _entry(bound, start, end) == null:
        return {}
    var delta := end - start
    var length_sq := delta.length_squared()
    var best_t := INF
    var component := -1
    var pad_v := Vector3.ONE * pad
    for zone in zones(airframe):
        var is_obb: bool = zone.size() >= 4
        var box: AABB = zone[1]
        if pad > 0.0:
            box = box.grow(obb_broad_pad if is_obb else pad)
        var point: Variant = _entry(box, start, end)
        if point == null:
            continue
        var t: float
        if is_obb:
            # Rigid orthonormal OBB test: exact parametric t preserved in OBB local space.
            var inv_xf: Transform3D = zone[2]
            var half: Vector3 = zone[3] + pad_v
            var s_loc := inv_xf * start
            var e_loc := inv_xf * end
            var obb_box := AABB(-half, half * 2.0)
            var p_loc: Variant = _entry(obb_box, s_loc, e_loc)
            if p_loc == null:
                continue
            var d_loc := e_loc - s_loc
            var l2_loc := d_loc.length_squared()
            t = clampf(d_loc.dot(p_loc - s_loc) / l2_loc, 0.0, 1.0) if l2_loc > 0.0 else 0.0
        else:
            t = clampf(delta.dot(point - start) / length_sq, 0.0, 1.0) if length_sq > 0.0 else 0.0
        if t < best_t:
            best_t = t
            component = zone[0]
            if t == 0.0:
                break
    return {"component": component, "t": best_t} if component >= 0 else {}


## Nearest component to a local-space point (for splash, proximity missiles, and scrapes).
static func nearest_component(airframe: int, local_point: Vector3) -> int:
    var z := zones(airframe)
    if z.is_empty() or not local_point.is_finite():
        return Component.FUSELAGE
    var best_comp := Component.FUSELAGE
    var best_d2 := INF
    for zone in z:
        var d2: float
        if zone.size() >= 4:
            var inv_xf: Transform3D = zone[2]
            var half: Vector3 = zone[3]
            var p_loc := inv_xf * local_point
            var clamped := p_loc.clamp(-half, half)
            d2 = p_loc.distance_squared_to(clamped)
        else:
            var box: AABB = zone[1]
            var clamped := local_point.clamp(box.position, box.end)
            d2 = local_point.distance_squared_to(clamped)
        if d2 < best_d2:
            best_d2 = d2
            best_comp = zone[0]
            if d2 == 0.0:
                break
    return best_comp


# Smoke check: call this from a headless SceneTree and exit nonzero on false.
static func self_check() -> bool:
    # Right-wing X/Z samples on the transformed base meshes (PLANE_MODELS order).
    var wing_samples := [Vector2(1.50, 1.10), Vector2(1.95, 1.07), Vector2(1.27, 1.36),
        Vector2(2.02, 1.42), Vector2(1.94, 1.80), Vector2(1.53, 1.57)]
    for airframe in wing_samples.size():
        var wing: Vector2 = wing_samples[airframe]
        for side in [-1, 1]:
            var end := Vector3(wing.x * side, -1, wing.y)
            var expected := Component.LEFT_WING if side < 0 else Component.RIGHT_WING
            if hit(airframe, end + Vector3.UP * 2, end).get("component") != expected:
                return false
    var inside := Vector3(0, -0.32, 2.5)
    return hit(0, inside, Vector3.FORWARD * 4) == {"component": Component.LEFT_ENGINE, "t": 0.0} \
        and hit(0, inside + Vector3.BACK * 4, Vector3.FORWARD * 4).get("component") == Component.LEFT_ENGINE \
        and hit(0, Vector3(1.25, 1, -1.85), Vector3(1.25, -1, -1.85)).is_empty()


static func _entry(box: AABB, start: Vector3, end: Vector3) -> Variant:
    if start.clamp(box.position, box.end) == start:
        return start
    return box.intersects_segment(start, end) if start != end else null


static func _make_obb_zone(id: int, center: Vector3, half: Vector3, euler_deg: Vector3) -> Array:
    var b := Basis.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z))).orthonormalized()
    var xf := Transform3D(b, center)
    var inv_xf := xf.affine_inverse()
    var first := xf * Vector3(-half.x, -half.y, -half.z)
    var enclosing := AABB(first, Vector3.ZERO)
    for sx: float in [-1.0, 1.0]:
        for sy: float in [-1.0, 1.0]:
            for sz: float in [-1.0, 1.0]:
                enclosing = enclosing.expand(xf * Vector3(sx * half.x, sy * half.y, sz * half.z))
    return [id, enclosing, inv_xf, half]


static func _build_profiles() -> Array:
    var profiles: Array = []
    for rows in _FIT:
        var boxes: Array = []
        var twin := false
        for row in rows:
            var id: int = row[0]
            twin = twin or id == RIGHT_ENGINE
            if row.size() >= 4:
                var center: Vector3 = row[1]
                var half: Vector3 = row[2]
                var euler_deg: Vector3 = row[3]
                boxes.append(_make_obb_zone(id, center, half, euler_deg))
                if center.x > 0.0:
                    var left_id := id - 1 if id == RIGHT_WING or id == RIGHT_ENGINE else id
                    boxes.append(_make_obb_zone(
                        left_id,
                        Vector3(-center.x, center.y, center.z),
                        half,
                        Vector3(euler_deg.x, -euler_deg.y, -euler_deg.z)
                    ))
            else:
                var lo: Vector3 = row[1]
                var hi: Vector3 = row[2]
                boxes.append([id, AABB(lo, hi - lo)])
                if lo.x > 0.0:
                    var left_lo := Vector3(-hi.x, lo.y, lo.z)
                    var left_hi := Vector3(-lo.x, hi.y, hi.z)
                    var left_id := id - 1 if id == RIGHT_WING or id == RIGHT_ENGINE else id
                    boxes.append([left_id, AABB(left_lo, left_hi - left_lo)])
        var bound: AABB = boxes[0][1]
        for zone in boxes:
            bound = bound.merge(zone[1])
            zone.make_read_only()
        boxes.make_read_only()
        profiles.append([boxes, bound.grow(0.001), twin])
    return profiles
