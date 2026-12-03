"""
generate_interceptor_glb.py
Pure-Python standalone glTF 2.0 binary (.glb) generator for AIR-JET-001 Interceptor.
No external dependencies required (uses only standard library: struct, json, math).
Adheres strictly to the AIR-JET-001 dimensional drawing specification:
- Half-scale dimensions: 5.80m span, 7.40m length, 1.88m height
- Godot coordinate system: +X right, +Y up, -Z forward (nose at -3.70, tail at +3.70)
- Low-poly count: < 500 triangles
- Chined forebody, swept trapezoidal wings, canted twin vertical stabilizers, twin exhaust nozzles
"""

import json
import math
import struct
from pathlib import Path


def create_interceptor_geometry():
    """Constructs vertices, normals, and triangle indices grouped by material."""
    # Target bounds:
    # Span (X): [-2.90, +2.90] -> 5.80 m
    # Height (Y): [-0.38, +1.50] -> 1.88 m
    # Length (Z): [-3.70, +3.70] -> 7.40 m

    # Materials:
    # 0: Gunmetal stealth fuselage (Base)
    # 1: Dark intake / chine facet (Chine)
    # 2: Tactical cyan accent (Accent)
    # 3: Titanium / graphite exhaust (Nozzles)
    # 4: Gold electro-tint canopy (Glass)

    primitives = {0: [], 1: [], 2: [], 3: [], 4: []}

    def add_quad(mat_id, v0, v1, v2, v3):
        # Two triangles: (v0, v1, v2) and (v0, v2, v3)
        add_tri(mat_id, v0, v1, v2)
        add_tri(mat_id, v0, v2, v3)

    def add_tri(mat_id, v0, v1, v2):
        # Compute face normal
        ax, ay, az = v1[0] - v0[0], v1[1] - v0[1], v1[2] - v0[2]
        bx, by, bz = v2[0] - v0[0], v2[1] - v0[1], v2[2] - v0[2]
        nx = ay * bz - az * by
        ny = az * bx - ax * bz
        nz = ax * by - ay * bx
        length = math.sqrt(nx * nx + ny * ny + nz * nz)
        if length > 1e-6:
            nx, ny, nz = nx / length, ny / length, nz / length
        else:
            nx, ny, nz = 0.0, 1.0, 0.0
        n = (nx, ny, nz)
        primitives[mat_id].append(((v0, n), (v1, n), (v2, n)))

    # 1. Chined Fuselage (faceted rings, 8 vertices per ring: Top, Top-Right, Chine-Right, Bottom-Right, Bottom, Bottom-Left, Chine-Left, Top-Left)
    # Angles: 90, 45, 0, 315, 270, 225, 180, 135
    rings = [
        # (Z, rx, ry_top, ry_bot, cy)
        (-3.70, 0.02, 0.02, 0.02, -0.05),   # 0: Radome tip
        (-3.00, 0.18, 0.10, 0.10, -0.04),   # 1: Forebody radome transition
        (-2.10, 0.36, 0.18, 0.16, -0.03),   # 2: Cockpit forward
        (-1.40, 0.43, 0.22, 0.20, -0.03),   # 3: Station L1 (Intake apex / chine blend)
        ( 0.00, 0.45, 0.24, 0.22, -0.03),   # 4: Midbody wing root
        (+1.20, 0.45, 0.22, 0.22, -0.03),   # 5: Midbody aft
        (+1.95, 0.44, 0.20, 0.22, -0.03),   # 6: Station L2 (Wing trailing edge / afterbody start)
        (+2.85, 0.40, 0.18, 0.20, -0.04),   # 7: Afterbody nacelles
        (+3.42, 0.38, 0.15, 0.18, -0.05),   # 8: Nozzle boattail
    ]

    ring_verts = []
    for z, rx, ry_t, ry_b, cy in rings:
        rv = [
            (0.0, cy + ry_t, z),                      # 0: Top
            (rx * 0.707, cy + ry_t * 0.707, z),       # 1: Top-Right
            (rx, cy, z),                              # 2: Chine-Right
            (rx * 0.707, cy - ry_b * 0.707, z),       # 3: Bottom-Right
            (0.0, cy - ry_b, z),                      # 4: Bottom
            (-rx * 0.707, cy - ry_b * 0.707, z),      # 5: Bottom-Left
            (-rx, cy, z),                             # 6: Chine-Left
            (-rx * 0.707, cy + ry_t * 0.707, z),      # 7: Top-Left
        ]
        ring_verts.append(rv)

    # Nose cap (ring 0)
    for i in range(8):
        ni = (i + 1) % 8
        add_tri(0, (0.0, -0.05, -3.70), ring_verts[0][ni], ring_verts[0][i])

    # Connect fuselage rings
    for r in range(len(rings) - 1):
        v_curr = ring_verts[r]
        v_next = ring_verts[r + 1]
        for i in range(8):
            ni = (i + 1) % 8
            # Dark chine on lateral facets (i=1, 2, 5, 6), stealth base on upper/lower
            mat_id = 1 if i in [1, 2, 5, 6] else 0
            add_quad(mat_id, v_curr[i], v_curr[ni], v_next[ni], v_next[i])

    # Aft boattail cap between nozzles
    v_aft = ring_verts[-1]
    add_quad(0, v_aft[7], v_aft[1], v_aft[3], v_aft[5])

    # 2. Caret Intakes (Left & Right)
    # Standoff from fuselage X=0.43 to X=0.73 (intake span W3=1.46m)
    for s in (-1, 1):
        # Caret intake cowl (Z from -1.40 to +1.80)
        cowl_front_out = (s * 0.73, -0.08, -1.30)
        cowl_front_in  = (s * 0.43, -0.04, -1.40)
        cowl_front_bot = (s * 0.68, -0.32, -1.25)
        cowl_front_kin = (s * 0.43, -0.28, -1.35)

        cowl_aft_out = (s * 0.73, -0.06, 1.80)
        cowl_aft_in  = (s * 0.44, -0.03, 1.80)
        cowl_aft_bot = (s * 0.68, -0.30, 1.80)
        cowl_aft_kin = (s * 0.44, -0.26, 1.80)

        # Intake front opening (dark interior)
        if s == 1:
            add_quad(1, cowl_front_in, cowl_front_out, cowl_front_bot, cowl_front_kin)
            # Outer cheek
            add_quad(0, cowl_front_out, cowl_aft_out, cowl_aft_bot, cowl_front_bot)
            # Underside ramp
            add_quad(0, cowl_front_bot, cowl_aft_bot, cowl_aft_kin, cowl_front_kin)
            # Top ramp
            add_quad(0, cowl_front_in, cowl_aft_in, cowl_aft_out, cowl_front_out)
        else:
            add_quad(1, cowl_front_out, cowl_front_in, cowl_front_kin, cowl_front_bot)
            # Outer cheek
            add_quad(0, cowl_aft_out, cowl_front_out, cowl_front_bot, cowl_aft_bot)
            # Underside ramp
            add_quad(0, cowl_aft_bot, cowl_front_bot, cowl_front_kin, cowl_aft_kin)
            # Top ramp
            add_quad(0, cowl_aft_in, cowl_front_in, cowl_front_out, cowl_aft_out)

    # 3. Swept Trapezoidal Wings (Span 5.80m, tip X=2.90, thickness 0.08m)
    for s in (-1, 1):
        # Root points (fuselage junction)
        w_root_le = (s * 0.43, -0.03, -0.97)
        w_root_te = (s * 0.44, -0.03,  1.01)
        # Tip points (outer wingtip at X=2.90)
        w_tip_le  = (s * 2.90, -0.05,  0.70)
        w_tip_te  = (s * 2.74, -0.05,  1.28)
        # Mid chord break for subtle camber
        w_mid_le  = (s * 1.66, -0.04, -0.13)
        w_mid_te  = (s * 1.59, -0.04,  1.14)

        # Thickness offsets
        t = 0.04
        def top(pt): return (pt[0], pt[1] + t, pt[2])
        def bot(pt): return (pt[0], pt[1] - t, pt[2])

        # Upper surface
        if s == 1:
            add_quad(0, top(w_root_le), top(w_mid_le), top(w_mid_te), top(w_root_te))
            add_quad(0, top(w_mid_le), top(w_tip_le), top(w_tip_te), top(w_mid_te))
            # Lower surface
            add_quad(0, bot(w_root_te), bot(w_mid_te), bot(w_mid_le), bot(w_root_le))
            add_quad(0, bot(w_mid_te), bot(w_tip_te), bot(w_tip_le), bot(w_mid_le))
            # Leading edge
            add_quad(1, top(w_root_le), top(w_tip_le), bot(w_tip_le), bot(w_root_le))
            # Trailing edge
            add_quad(0, top(w_tip_te), top(w_root_te), bot(w_root_te), bot(w_tip_te))
            # Wingtip cap
            add_quad(2, top(w_tip_le), top(w_tip_te), bot(w_tip_te), bot(w_tip_le))
        else:
            add_quad(0, top(w_mid_le), top(w_root_le), top(w_root_te), top(w_mid_te))
            add_quad(0, top(w_tip_le), top(w_mid_le), top(w_mid_te), top(w_tip_te))
            # Lower surface
            add_quad(0, bot(w_mid_le), bot(w_mid_te), bot(w_root_te), bot(w_root_le))
            add_quad(0, bot(w_tip_le), bot(w_tip_te), bot(w_mid_te), bot(w_mid_le))
            # Leading edge
            add_quad(1, top(w_tip_le), top(w_root_le), bot(w_root_le), bot(w_tip_le))
            # Trailing edge
            add_quad(0, top(w_root_te), top(w_tip_te), bot(w_tip_te), bot(w_root_te))
            # Wingtip cap
            add_quad(2, top(w_tip_te), top(w_tip_le), bot(w_tip_le), bot(w_tip_te))

    # 4. Horizontal Tailerons (Aft pitch control surfaces)
    for s in (-1, 1):
        t_root_le = (s * 0.40, -0.04, 2.15)
        t_root_te = (s * 0.38, -0.04, 3.35)
        t_tip_le  = (s * 1.50, -0.05, 3.20)
        t_tip_te  = (s * 1.35, -0.05, 3.55)

        t = 0.025
        def top_t(pt): return (pt[0], pt[1] + t, pt[2])
        def bot_t(pt): return (pt[0], pt[1] - t, pt[2])

        if s == 1:
            add_quad(0, top_t(t_root_le), top_t(t_tip_le), top_t(t_tip_te), top_t(t_root_te))
            add_quad(0, bot_t(t_root_te), bot_t(t_tip_te), bot_t(t_tip_le), bot_t(t_root_le))
            add_quad(1, top_t(t_root_le), top_t(t_tip_le), bot_t(t_tip_le), bot_t(t_root_le))
            add_quad(0, top_t(t_tip_te), top_t(t_root_te), bot_t(t_root_te), bot_t(t_tip_te))
            add_quad(2, top_t(t_tip_le), top_t(t_tip_te), bot_t(t_tip_te), bot_t(t_tip_le))
        else:
            add_quad(0, top_t(t_tip_le), top_t(t_root_le), top_t(t_root_te), top_t(t_tip_te))
            add_quad(0, bot_t(t_tip_le), bot_t(t_tip_te), bot_t(t_root_te), bot_t(t_root_le))
            add_quad(1, top_t(t_tip_le), top_t(t_root_le), bot_t(t_root_le), bot_t(t_tip_le))
            add_quad(0, top_t(t_root_te), top_t(t_tip_te), bot_t(t_tip_te), bot_t(t_root_te))
            add_quad(2, top_t(t_tip_te), top_t(t_tip_le), bot_t(t_tip_le), bot_t(t_tip_te))

    # 5. Canted Twin Vertical Stabilizers (Fins)
    # Span W4 = 1.80m (tip X = +-0.90), Total height H = 1.88m (tip Y = +1.56, keel Y = -0.32)
    for s in (-1, 1):
        # Root on fuselage spine
        f_root_le = (s * 0.50, 0.16, 1.95)
        f_root_te = (s * 0.44, 0.14, 3.42)
        # Tip canted outward to X = 0.90, Y = 1.56 (gives exact 1.88m overall height: 1.56 - (-0.32))
        f_tip_le  = (s * 0.90, 1.56, 2.55)
        f_tip_te  = (s * 0.82, 1.56, 3.38)

        # Thickness normal
        thick = 0.035
        tx = s * thick

        def f_in(pt):  return (pt[0] - tx, pt[1], pt[2])
        def f_out(pt): return (pt[0] + tx, pt[1], pt[2])

        if s == 1:
            # Outer surface
            add_quad(0, f_out(f_root_le), f_out(f_tip_le), f_out(f_tip_te), f_out(f_root_te))
            # Inner surface
            add_quad(0, f_in(f_root_te), f_in(f_tip_te), f_in(f_tip_le), f_in(f_root_le))
            # Leading edge
            add_quad(1, f_in(f_root_le), f_in(f_tip_le), f_out(f_tip_le), f_out(f_root_le))
            # Trailing edge
            add_quad(0, f_out(f_root_te), f_out(f_tip_te), f_in(f_tip_te), f_in(f_root_te))
            # Tip edge
            add_quad(2, f_out(f_tip_le), f_in(f_tip_le), f_in(f_tip_te), f_out(f_tip_te))
        else:
            add_quad(0, f_in(f_root_le), f_in(f_tip_le), f_in(f_tip_te), f_in(f_root_le))
            add_quad(0, f_out(f_root_te), f_out(f_tip_te), f_out(f_tip_le), f_out(f_root_le))
            add_quad(1, f_out(f_root_le), f_out(f_tip_le), f_in(f_tip_le), f_in(f_root_le))
            add_quad(0, f_in(f_root_te), f_in(f_tip_te), f_out(f_tip_te), f_out(f_root_te))
            add_quad(2, f_in(f_tip_le), f_out(f_tip_le), f_out(f_tip_te), f_in(f_tip_te))

    # 6. Twin Convergent-Divergent Exhaust Nozzles (Centers X = +-0.23, Y = -0.05, Z: 3.42 to 3.70)
    # Outer radius R2 = 0.19m, throat R3 = 0.14m
    for cx in (-0.23, 0.23):
        cy = -0.05
        z_start = 3.42
        z_end = 3.70
        sides = 8
        r_outer = 0.19
        r_inner = 0.14

        verts_base = [(cx + r_outer * math.cos(i * math.pi * 2 / sides),
                       cy + r_outer * math.sin(i * math.pi * 2 / sides),
                       z_start) for i in range(sides)]
        verts_exit = [(cx + r_inner * math.cos(i * math.pi * 2 / sides),
                       cy + r_inner * math.sin(i * math.pi * 2 / sides),
                       z_end) for i in range(sides)]

        for i in range(sides):
            ni = (i + 1) % sides
            # Nozzle shroud (exterior titanium)
            add_quad(3, verts_base[i], verts_base[ni], verts_exit[ni], verts_exit[i])
            # Interior dark flame holder disk
            add_tri(1, (cx, cy, z_end), verts_exit[i], verts_exit[ni])

    # 7. Canopy Glazing & Canopy Bow Frame (Z: -2.25 to -0.65, Y: 0.18 to 0.52)
    canopy_rings = [
        # (Z, rx, ry, cy)
        (-2.25, 0.10, 0.08, 0.18),
        (-1.75, 0.22, 0.24, 0.24),
        (-1.20, 0.24, 0.28, 0.24),
        (-0.65, 0.18, 0.14, 0.20),
    ]
    c_ring_verts = []
    for z, rx, ry, cy in canopy_rings:
        pts = []
        for i in range(5):  # Half circle arc: 0 to pi (from left chine to top to right chine)
            ang = math.pi * i / 4.0
            x = rx * math.cos(ang)
            y = cy + ry * math.sin(ang)
            pts.append((x, y, z))
        c_ring_verts.append(pts)

    # Front canopy taper
    for i in range(4):
        add_tri(4, (0.0, 0.18, -2.40), c_ring_verts[0][i], c_ring_verts[0][i + 1])

    # Canopy segments
    for r in range(len(canopy_rings) - 1):
        v0 = c_ring_verts[r]
        v1 = c_ring_verts[r + 1]
        mat_id = 1 if r == 1 else 4  # Mid canopy arch is bow frame (mat 1), rest glass (mat 4)
        for i in range(4):
            add_quad(mat_id, v0[i], v0[i + 1], v1[i + 1], v1[i])

    # Aft canopy taper
    for i in range(4):
        add_tri(4, (0.0, 0.18, -0.45), c_ring_verts[-1][i + 1], c_ring_verts[-1][i])

    return primitives


def build_glb(output_path):
    """Encodes geometry and PBR materials directly into a glTF 2.0 binary (.glb) file."""
    primitives_data = create_interceptor_geometry()

    # Materials definition
    materials = [
        {
            "name": "StealthGunmetal",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.22, 0.24, 0.27, 1.0],
                "metallicFactor": 0.40,
                "roughnessFactor": 0.56,
            },
        },
        {
            "name": "ChineFacetDark",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.08, 0.09, 0.11, 1.0],
                "metallicFactor": 0.20,
                "roughnessFactor": 0.65,
            },
        },
        {
            "name": "TacticalCyanAccent",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.08, 0.72, 0.85, 1.0],
                "metallicFactor": 0.15,
                "roughnessFactor": 0.35,
            },
        },
        {
            "name": "TitaniumNozzle",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.15, 0.15, 0.16, 1.0],
                "metallicFactor": 0.78,
                "roughnessFactor": 0.45,
            },
        },
        {
            "name": "GoldElectroCanopy",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.16, 0.28, 0.30, 0.85],
                "metallicFactor": 0.30,
                "roughnessFactor": 0.25,
            },
            "alphaMode": "BLEND",
        },
    ]

    bin_data = bytearray()
    gltf_primitives = []
    accessors = []
    buffer_views = []

    all_positions = []
    total_tris = 0

    for mat_id, tri_list in primitives_data.items():
        if not tri_list:
            continue
        total_tris += len(tri_list)

        # De-duplicate or directly write indexed triangles
        pos_bytes = bytearray()
        norm_bytes = bytearray()
        idx_bytes = bytearray()

        min_pos = [float("inf")] * 3
        max_pos = [float("-inf")] * 3

        vert_map = {}
        indices = []

        for v0, v1, v2 in tri_list:
            for pt, nm in (v0, v1, v2):
                key = (round(pt[0], 5), round(pt[1], 5), round(pt[2], 5),
                       round(nm[0], 4), round(nm[1], 4), round(nm[2], 4))
                if key not in vert_map:
                    idx = len(vert_map)
                    vert_map[key] = idx
                    pos_bytes.extend(struct.pack("<3f", pt[0], pt[1], pt[2]))
                    norm_bytes.extend(struct.pack("<3f", nm[0], nm[1], nm[2]))
                    all_positions.append(pt)
                    for k in range(3):
                        min_pos[k] = min(min_pos[k], pt[k])
                        max_pos[k] = max(max_pos[k], pt[k])
                indices.append(vert_map[key])

        vert_count = len(vert_map)
        for idx in indices:
            idx_bytes.extend(struct.pack("<H", idx))

        # Align pos_bytes to 4 bytes
        while len(pos_bytes) % 4 != 0:
            pos_bytes.append(0)
        while len(norm_bytes) % 4 != 0:
            norm_bytes.append(0)
        while len(idx_bytes) % 4 != 0:
            idx_bytes.append(0)

        # BufferView 0: Positions
        pos_offset = len(bin_data)
        bin_data.extend(pos_bytes)
        buffer_views.append({
            "buffer": 0,
            "byteOffset": pos_offset,
            "byteLength": len(pos_bytes),
            "target": 34962,  # ARRAY_BUFFER
        })
        pos_bv_idx = len(buffer_views) - 1

        # BufferView 1: Normals
        norm_offset = len(bin_data)
        bin_data.extend(norm_bytes)
        buffer_views.append({
            "buffer": 0,
            "byteOffset": norm_offset,
            "byteLength": len(norm_bytes),
            "target": 34962,  # ARRAY_BUFFER
        })
        norm_bv_idx = len(buffer_views) - 1

        # BufferView 2: Indices
        idx_offset = len(bin_data)
        bin_data.extend(idx_bytes)
        buffer_views.append({
            "buffer": 0,
            "byteOffset": idx_offset,
            "byteLength": len(idx_bytes),
            "target": 34963,  # ELEMENT_ARRAY_BUFFER
        })
        idx_bv_idx = len(buffer_views) - 1

        # Accessor: Positions
        accessors.append({
            "bufferView": pos_bv_idx,
            "byteOffset": 0,
            "componentType": 5126,  # FLOAT
            "count": vert_count,
            "type": "VEC3",
            "min": [round(x, 4) for x in min_pos],
            "max": [round(x, 4) for x in max_pos],
        })
        pos_acc_idx = len(accessors) - 1

        # Accessor: Normals
        accessors.append({
            "bufferView": norm_bv_idx,
            "byteOffset": 0,
            "componentType": 5126,  # FLOAT
            "count": vert_count,
            "type": "VEC3",
        })
        norm_acc_idx = len(accessors) - 1

        # Accessor: Indices
        accessors.append({
            "bufferView": idx_bv_idx,
            "byteOffset": 0,
            "componentType": 5123,  # UNSIGNED_SHORT
            "count": len(indices),
            "type": "SCALAR",
        })
        idx_acc_idx = len(accessors) - 1

        gltf_primitives.append({
            "attributes": {
                "POSITION": pos_acc_idx,
                "NORMAL": norm_acc_idx,
            },
            "indices": idx_acc_idx,
            "material": mat_id,
            "mode": 4,  # TRIANGLES
        })

    # Overall bounding box check
    min_x = min(p[0] for p in all_positions)
    max_x = max(p[0] for p in all_positions)
    min_y = min(p[1] for p in all_positions)
    max_y = max(p[1] for p in all_positions)
    min_z = min(p[2] for p in all_positions)
    max_z = max(p[2] for p in all_positions)

    span = round(max_x - min_x, 3)
    height = round(max_y - min_y, 3)
    length = round(max_z - min_z, 3)

    gltf_doc = {
        "asset": {
            "version": "2.0",
            "generator": "AIR-JET-001 Standalone Pure-Python GLB Generator",
        },
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "AIR-JET-001_Interceptor", "mesh": 0}],
        "meshes": [{"name": "Interceptor_Mesh", "primitives": gltf_primitives}],
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_data)}],
    }

    json_str = json.dumps(gltf_doc, separators=(",", ":"))
    json_bytes = json_str.encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    while len(bin_data) % 4 != 0:
        bin_data.append(0)

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_data)

    out_file = Path(output_path)
    out_file.parent.mkdir(parents=True, exist_ok=True)
    with open(out_file, "wb") as f:
        # Header (12 bytes)
        f.write(struct.pack("<4sII", b"glTF", 2, total_len))
        # Chunk 0: JSON (8 bytes + payload)
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        # Chunk 1: BIN (8 bytes + payload)
        f.write(struct.pack("<II", len(bin_data), 0x004E4942))
        f.write(bin_data)

    print(f"GENERATED: {out_file} ({total_len} bytes)")
    print(f"VERIFIED BOUNDS: span={span}m (target 5.80m), height={height}m (target 1.88m), length={length}m (target 7.40m)")
    print(f"VERIFIED NOSE GODOT Z: {round(min_z, 3)}m (target -3.70m), tail Godot Z: {round(max_z, 3)}m (target +3.70m)")
    print(f"VERIFIED TRIANGLES: {total_tris} (budget < 500)")

    assert abs(span - 5.80) <= 0.05, f"Span mismatch: {span} != 5.80"
    assert abs(height - 1.88) <= 0.05, f"Height mismatch: {height} != 1.88"
    assert abs(length - 7.40) <= 0.05, f"Length mismatch: {length} != 7.40"
    assert abs(min_z - (-3.70)) <= 0.05, f"Nose position mismatch: {min_z} != -3.70"
    assert total_tris < 500, f"Triangle budget exceeded: {total_tris} >= 500"


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1:
        build_glb(sys.argv[1])
    else:
        repo_root = Path(__file__).resolve().parent.parent
        p1 = repo_root / "planes" / "interceptor.glb"
        p2 = repo_root / "game" / "planes" / "interceptor.glb"
        build_glb(str(p1))
        build_glb(str(p2))
        print("Generated interceptor.glb to planes/ and game/planes/.")
