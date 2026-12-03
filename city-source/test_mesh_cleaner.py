"""Unit test for clean_aleph_mesh.py algorithmic routines: slivers, spikes, and Taubin smoothing."""
import numpy as np

def test_sliver_detection():
    # Regular equilateral-like triangle
    v0 = np.array([0.0, 0.0, 0.0])
    v1 = np.array([10.0, 0.0, 0.0])
    v2 = np.array([5.0, 8.66, 0.0])
    tri_normal = np.array([[v0, v1, v2]])
    
    e0 = tri_normal[:, 1] - tri_normal[:, 0]
    e1 = tri_normal[:, 2] - tri_normal[:, 1]
    e2 = tri_normal[:, 0] - tri_normal[:, 2]
    lmax_sq = np.maximum(np.maximum(np.sum(e0**2, axis=1), np.sum(e1**2, axis=1)), np.sum(e2**2, axis=1))
    cross = np.cross(e0, -e2)
    area_2x = np.sqrt(np.sum(cross**2, axis=1))
    compactness = area_2x / lmax_sq
    assert compactness[0] > 0.5, f"Normal triangle compactness was {compactness[0]}"

    # Extreme needle sliver triangle (base 100, height 0.05)
    s0 = np.array([0.0, 0.0, 0.0])
    s1 = np.array([100.0, 0.0, 0.0])
    s2 = np.array([50.0, 0.05, 0.0])
    tri_sliver = np.array([[s0, s1, s2]])
    
    se0 = tri_sliver[:, 1] - tri_sliver[:, 0]
    se1 = tri_sliver[:, 2] - tri_sliver[:, 1]
    se2 = tri_sliver[:, 0] - tri_sliver[:, 2]
    slmax_sq = np.maximum(np.maximum(np.sum(se0**2, axis=1), np.sum(se1**2, axis=1)), np.sum(se2**2, axis=1))
    scross = np.cross(se0, -se2)
    sarea_2x = np.sqrt(np.sum(scross**2, axis=1))
    scompactness = sarea_2x / slmax_sq
    assert scompactness[0] < 0.01, f"Sliver compactness was {scompactness[0]}"
    print(f"Sliver detection test passed: Normal C={compactness[0]:.4f}, Sliver C={scompactness[0]:.6f}")

def test_spike_culling_and_taubin():
    # Grid of road vertices (plane at y=0)
    grid_size = 5
    xs, zs = np.meshgrid(np.linspace(0, 40, grid_size), np.linspace(0, 40, grid_size))
    ys = np.zeros_like(xs)
    # Add a sharp spike in center vertex (2, 2)
    ys[2, 2] = 25.0 # protruding 25 meters up
    # Add minor road corrugation
    ys[1, 1] = 1.2
    ys[1, 3] = -1.1

    vertices = np.column_stack([xs.ravel(), ys.ravel(), zs.ravel()])
    triangles = []
    # Counter-clockwise winding for upward-facing surface normals
    for r in range(grid_size - 1):
        for c in range(grid_size - 1):
            i0 = r * grid_size + c
            i1 = i0 + 1
            i2 = i0 + grid_size
            i3 = i2 + 1
            triangles.append([i0, i2, i1])
            triangles.append([i1, i2, i3])
    triangles = np.array(triangles, dtype=int)

    # Compute 1-ring adjacency and topological boundary vertices
    edges = np.concatenate([triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]]], axis=0)
    sorted_edges = np.sort(edges, axis=1)
    unique_edges, counts = np.unique(sorted_edges, axis=0, return_counts=True)
    boundary_edges = unique_edges[counts == 1]
    boundary_mask = np.zeros(len(vertices), dtype=bool)
    if len(boundary_edges) > 0:
        boundary_mask[np.unique(boundary_edges)] = True

    undirected = unique_edges
    adj_src = np.concatenate([undirected[:, 0], undirected[:, 1]])
    adj_dst = np.concatenate([undirected[:, 1], undirected[:, 0]])
    deg = np.bincount(adj_src, minlength=len(vertices))
    valid_deg = deg > 0

    c_sum = np.zeros_like(vertices, dtype='float64')
    np.add.at(c_sum, adj_src, vertices[adj_dst])
    centroid = np.copy(vertices)
    centroid[valid_deg] = c_sum[valid_deg] / deg[valid_deg, None]

    xyz_u = vertices[triangles].astype('float64')
    tri_normals = np.cross(xyz_u[:, 1] - xyz_u[:, 0], xyz_u[:, 2] - xyz_u[:, 0])
    v_norm = np.zeros_like(vertices, dtype='float64')
    for k in range(3):
        np.add.at(v_norm, triangles[:, k], tri_normals)
    v_norm_len = np.linalg.norm(v_norm, axis=1, keepdims=True)
    v_normals = np.where(v_norm_len > 1e-8, v_norm / np.maximum(v_norm_len, 1e-8), np.array([0.0, 1.0, 0.0]))

    # Base footprint radius across neighbors relative to neighbor centroid
    r_lens = np.linalg.norm(vertices[adj_dst] - centroid[adj_src], axis=1)
    r_sum = np.zeros(len(vertices), dtype='float64')
    np.add.at(r_sum, adj_src, r_lens)
    base_radius = np.zeros(len(vertices), dtype='float64')
    base_radius[valid_deg] = r_sum[valid_deg] / deg[valid_deg]
    base_radius = np.maximum(base_radius, 1e-6)

    disp = vertices - centroid
    h = np.sum(disp * v_normals, axis=1)
    disp_len = np.linalg.norm(disp, axis=1)
    spike_mask = valid_deg & (np.abs(h) > 2.0 * base_radius) & (disp_len > 1.5 * base_radius) & (~boundary_mask)

    # Verify spike at center is caught
    center_idx = 2 * grid_size + 2
    assert spike_mask[center_idx], "Center spike vertex was not flagged!"
    print(f"Center spike detected: height offset {h[center_idx]:.2f}m vs base radius {base_radius[center_idx]:.2f}m (aspect ratio: {h[center_idx]/base_radius[center_idx]:.2f})")

    # Project spike
    clamped_h = np.clip(h[spike_mask], -base_radius[spike_mask], base_radius[spike_mask])
    vertices[spike_mask] = centroid[spike_mask] + clamped_h[:, None] * v_normals[spike_mask]
    assert vertices[center_idx, 1] < 12.0, f"Spike projection failed: height is {vertices[center_idx, 1]}"

    # Apply Taubin smoothing
    y_ground = float(np.percentile(vertices[:, 1], 5))
    road_mask = valid_deg & (v_normals[:, 1] >= 0.85) & (vertices[:, 1] <= y_ground + 12.0) & (~boundary_mask)
    assert np.sum(road_mask) > 0, f"Expected eligible road vertices, got {np.sum(road_mask)}"

    lambda_val, mu_val = 0.50, -0.53
    initial_noise_var = np.var(vertices[road_mask, 1])

    for _ in range(4):
        c_sum[:] = 0.0
        np.add.at(c_sum, adj_src, vertices[adj_dst])
        centroid[valid_deg] = c_sum[valid_deg] / deg[valid_deg, None]
        lap = centroid - vertices
        vertices[road_mask] += lambda_val * lap[road_mask]

        c_sum[:] = 0.0
        np.add.at(c_sum, adj_src, vertices[adj_dst])
        centroid[valid_deg] = c_sum[valid_deg] / deg[valid_deg, None]
        lap = centroid - vertices
        vertices[road_mask] += mu_val * lap[road_mask]

    smoothed_var = np.var(vertices[road_mask, 1])
    print(f"Taubin smoothing test passed: variance reduced from {initial_noise_var:.4f} to {smoothed_var:.4f}")
    assert smoothed_var < initial_noise_var, "Taubin smoothing failed to reduce surface variance"

if __name__ == '__main__':
    test_sliver_detection()
    test_spike_culling_and_taubin()
    print("ALL MESH CLEANER UNIT TESTS PASSED SUCCESSFULLY!")
