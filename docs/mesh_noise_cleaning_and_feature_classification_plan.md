# 3D Mesh Noise Cleaning & Feature Classification Plan
## Low-Altitude Urban Photogrammetry Conditioning, Feature Segmentation & De-Lighting

**Target Game**: *Urban Air Superiority* (Skyline Rally)  
**Document Classification**: Engineering & Graphics Architecture Specification  
**Scope**: Mesh Noise Removal, Sliver Collapse, Taubin Volume-Preserving Smoothing, Chromatic Feature Classification (Trees vs. Buildings/Roads), and Retinex Shadow De-Lighting.

---

## 1. Executive Summary & Objective

In *Urban Air Superiority*, player aircraft and AI bots fly at high velocities (Mach 0.3–0.8 scaled) through 1:1 scale photogrammetry urban canyons (New York, Tokyo, Chicago). Raw photogrammetry meshes reconstructed from oblique satellite and aerial captures (e.g., Google Earth / Aleph datasets) suffer from acute structural deficiencies:

1. **Needle-Thin Sliver Triangles & Non-Manifold Spikes**: High-frequency reconstruction noise produces non-manifold vertex spikes and degenerate sliver triangles. These create phantom collision barriers that snare aircraft colliders during low-altitude roof skimming and alley runs.
2. **Road Surface Undulation**: Street surfaces contain high-frequency noise and corrugated bumps that catch ventral aircraft hitboxes and landing gear.
3. **Baked Shadows & Diffuse Skylight**: Sunlight and deep skyscraper canyon shadows are baked directly into the photogrammetry reference photography. Applying dynamic in-engine lighting (`DirectionalLight3D`) on top causes severe "double-shadowing" and pitch-black urban canyons.
4. **Monolithic Mesh Materiality**: Raw photogrammetric scans do not segment foliage, road asphalt, masonry, concrete, or glass; all surfaces share identical photogrammetry diffuse textures.

This specification defines the rigorous algorithms and geometric pipelines required to clean collision noise, classify terrain features (foliage vs. architecture), and de-light surface textures to enable dynamic PBR rendering.

---

## 2. 3D Mesh Noise Cleaning & Collision Smoothing Pipeline

```
Raw GLB Chunk 
     │
     ▼
[ Step 1: Sliver Triangle Collapse & Aspect Ratio Culling ]
  - Filter: 2 · Area / (l_max)² < 0.01 (preserving AABB boundary vertices)
     │
     ▼
[ Step 2: 1-Ring Adjacency & Centroid Spike Projection ]
  - Base footprint radius: R_i = (1 / |N_i|) · Σ ||v_j - c_i||
  - Aspect ratio test: |h_i| / R_i > 2.0 and ||d_i|| / R_i > 1.5 (excluding boundary vertices)
  - Project protruding spike tips back to 1-ring mean plane
     │
     ▼
[ Step 3: Road Bed Constrained Taubin Volume-Preserving Smoothing ]
  - Filter: N_y >= 0.85, p_y <= y_ground + 12m, and v_i not on topological boundary
  - Taubin dual-step (λ = +0.50, μ = -0.53, K = 4)
     │
     ▼
Cleaned High-Speed Collision Mesh
```

### 2.1 Sliver Triangle Removal & Collapse

#### 2.1.1 Problem Statement
Photogrammetry Poisson surface reconstruction and Delaunay tetrahedrization generate narrow, elongated "needle" triangles (slivers). Slivers have near-zero area but large perimeter, causing numerical instability in raycast intersection algorithms and physics engines (GJK / EPA), leading to false-positive aircraft collision snagging.

#### 2.1.2 Mathematical Formulation
Let a triangle $T = \{v_0, v_1, v_2\} \subset \mathbb{R}^3$ have edge vectors:
$$\mathbf{e}_0 = v_1 - v_0, \quad \mathbf{e}_1 = v_2 - v_1, \quad \mathbf{e}_2 = v_0 - v_2$$

The squared edge lengths are:
$$l_{01}^2 = \|\mathbf{e}_0\|^2, \quad l_{12}^2 = \|\mathbf{e}_1\|^2, \quad l_{20}^2 = \|\mathbf{e}_2\|^2$$
$$l_{max}^2 = \max\left(l_{01}^2, l_{12}^2, l_{20}^2\right)$$

The cross-product vector perpendicular to the triangle plane is:
$$\mathbf{A}_\times = \mathbf{e}_0 \times (-\mathbf{e}_2) = (v_1 - v_0) \times (v_2 - v_0)$$
$$\text{Area}(T) = \frac{1}{2} \|\mathbf{A}_\times\|$$

The dimensionless compactness ratio (normalized aspect ratio) $C(T)$ is defined as:
$$C(T) = \frac{2 \cdot \text{Area}(T)}{l_{max}^2} = \frac{\|\mathbf{A}_\times\|}{l_{max}^2}$$

For an equilateral triangle, $C = \frac{\sqrt{3}}{2} \approx 0.866$. For an acute or obtuse needle sliver, $C \to 0$.

#### 2.1.3 Culling Criteria & Bounds Preservation
Any triangle satisfying:
$$C(T) < 0.01 \quad \lor \quad l_{max}^2 < 10^{-12}$$
is classified as a candidate degenerate sliver. To guarantee that chunk alignment and tile boundaries are not disrupted:
1. Vertices defining chunk coordinate bounding box extrema are identified before culling.
2. If culling a sliver triangle would leave an AABB boundary vertex with zero incident faces (causing it to be evicted and shrinking the chunk bounding box), that triangle is preserved.
3. Interior sliver triangles with no boundary dependencies are safely excised from the index buffer, dangling interior vertices are pruned, and the vertex index buffer is re-indexed.

---

### 2.2 Statistical Outlier Detection & 1-Ring Centroid Spike Projection

#### 2.2.1 1-Ring Neighborhood Structure
For each vertex $v_i \in \mathcal{V}$, let its 1-ring topological neighborhood be:
$$\mathcal{N}(i) = \{ j \in \mathcal{V} \mid (i, j) \in \mathcal{E} \}$$

The local 1-ring neighbor centroid $\bar{c}_i$ is computed across its adjacent neighbors:
$$\bar{c}_i = \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} v_j$$

The base footprint radius $R_i$ measures the lateral dispersion of the 1-ring base ring relative to its centroid:
$$R_i = \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} \|v_j - \bar{c}_i\|$$

The local area-weighted surface normal $\mathbf{n}_i$ is:
$$\mathbf{n}_i = \frac{\sum_{T \in \mathcal{T}(i)} \mathbf{A}_\times(T)}{\|\sum_{T \in \mathcal{T}(i)} \mathbf{A}_\times(T)\|}$$
where $\mathcal{T}(i)$ is the set of triangles incident to vertex $i$.

#### 2.2.2 Spike Metric & Outlier Classification
The displacement vector between vertex $v_i$ and its neighbor base centroid is:
$$\mathbf{d}_i = v_i - \bar{c}_i$$

The normal projection height (spike protrusion distance) is:
$$h_i = \mathbf{d}_i \cdot \mathbf{n}_i$$

**Mathematical Note on Incident Edge Length vs. Base Radius**:
By the Triangle Inequality and Cauchy-Schwarz inequality in Euclidean normed space:
$$\|\mathbf{d}_i\| = \left\| \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} (v_i - v_j) \right\| \le \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} \|v_i - v_j\| = \bar{l}_i$$
$$|h_i| = |\mathbf{d}_i \cdot \mathbf{n}_i| \le \|\mathbf{d}_i\| \le \bar{l}_i$$
Therefore, conditions requiring $|h_i| > 2.0 \cdot \bar{l}_i$ or $\|\mathbf{d}_i\| > 1.5 \cdot \bar{l}_i$ are mathematically impossible ($\cos \theta \le 1.0$).

In contrast, the base footprint radius $R_i = \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} \|v_j - \bar{c}_i\|$ is defined strictly on the base neighbors $\{v_j\}$ and does not scale with the apex height of $v_i$. As an apex noise spike protrudes, $h_i \to \infty$ while $R_i$ remains constant.

Thus, a vertex is flagged as an aberrant reconstruction spike if it is not on the topological boundary ($v_i \notin \partial\mathcal{M}$) and satisfies:
$$\frac{|h_i|}{R_i} > 2.0 \quad \land \quad \frac{\|\mathbf{d}_i\|}{R_i} > 1.5$$

#### 2.2.3 Projection & Culling
Flagged spike vertices are projected back toward their local 1-ring centroid plane to restore topological manifold smoothness without creating mesh holes:
$$v_i' = \bar{c}_i + \text{clamp}(h_i, -R_i, R_i) \cdot \mathbf{n}_i$$

This clamps protruding spike heights to within one base footprint radius of the local surface, eliminating collision snagging while retaining surface continuity.

---

### 2.3 Taubin Volume-Preserving Smoothing on Road Beds

#### 2.3.1 Limitation of Standard Laplacian Smoothing
Standard Gaussian/Laplacian smoothing updates vertex positions via:
$$v^{(k+1)} = v^{(k)} + \lambda \Delta v^{(k)}$$
where $\Delta v_i = \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} (v_j - v_i)$ is the discrete uniform Laplacian operator.

When $\lambda > 0$, repeated iterations act as a low-pass spatial filter but introduce severe **volume shrinkage**. Skyscraper corners lose sharp rectilinear geometry, buildings shrink inwards, and roof parapets blur into spherical blobs.

#### 2.3.2 Taubin Bipartite Filtering Formulation
Taubin smoothing eliminates volume shrinkage by alternating between an inward shrinkage step with scale factor $\lambda > 0$ and an outward expansion step with scale factor $\mu < 0$:

$$\text{Step 1 (Shrink):} \quad v_i^{(k+1/2)} = v_i^{(k)} + \lambda \Delta v_i^{(k)}$$
$$\text{Step 2 (Expand):} \quad v_i^{(k+1)} = v_i^{(k+1/2)} + \mu \Delta v_i^{(k+1/2)}$$

To guarantee volume preservation and monotonic attenuation of high spatial frequencies, the transfer function $f(k) = (1 - \lambda k)(1 - \mu k)$ requires:
$$0 < \lambda < -\mu$$
Because $\lambda > 0$ and $\mu < 0$, their product $\lambda \mu < 0$ is strictly negative. Dividing the inequality $\lambda + \mu < 0$ by the negative denominator $\lambda \mu$ flips the inequality sign:
$$\frac{\lambda + \mu}{\lambda \mu} > 0 \iff \frac{1}{\lambda} + \frac{1}{\mu} > 0$$

#### 2.3.3 Parameter Selection & Road Mask
We select the optimal Taubin coefficients for urban photogrammetry:
$$\lambda = +0.50, \quad \mu = -0.53, \quad K = 4 \text{ iterations}$$
$$\frac{1}{0.50} + \frac{1}{-0.53} = 2.0 - 1.8868 = +0.1132 > 0$$

To protect vertical building facades, architectural spires, and window cornices from softening, while strictly locking chunk seams and boundaries against tears, Taubin smoothing is constrained to **interior road/ground vertices** via:
$$\mathcal{M}_{road}(v_i) = \begin{cases} 
\text{True} & \text{if } (\mathbf{n}_i)_y \ge 0.85 \quad \land \quad (v_i)_y \le y_{ground} + 12.0\text{m} \quad \land \quad v_i \notin \partial\mathcal{M} \\
\text{False} & \text{otherwise}
\end{cases}$$

Here, $\partial\mathcal{M}$ represents topological boundary vertices (vertices belonging to undirected edges appearing exactly once across all faces). Locking $\partial\mathcal{M}$ ensures tile borders and courtyard holes remain fixed, while interior road vertices are smoothly filtered to eliminate corrugations.

---

## 3. Chromaticity & Geometric Feature Classification

```
Raw Photogrammetry Texel (R, G, B) & Mesh Geometry (Normal, Height)
     │
     ├── 1. Excess Green Index: ExG = (2G - R - B) / (R + G + B)
     ├── 2. Excess Green minus Red: ExGR = (3G - 2.4R - B) / (R + G + B)
     ├── 3. HSV Color Space Conversion:
     │      - Foliage Hue: H ∈ [65°, 165°]
     │      - Saturation: S >= 0.18
     ├── 4. Surface Normal Orientation: N_y ∈ [0.25, 0.85] (Canopy Dome)
     ├── 5. Local Normal Variance: σ_n² > 0.18 (Foliage Roughness)
     └── 6. Elevation Gating: 0.5m <= (y - y_ground) <= 45.0m
     │
     ▼
Foliage Classification Mask (Trees & Vegetation vs. Buildings/Roads)
```

### 3.1 Color Space Metrics

Raw photogrammetric textures capture real-world street trees, park canopies, and highway dividers. However, seasonal foliage variations, atmospheric haze, and asphalt weathering make simple RGB thresholding brittle. We apply multi-spectral index transformations:

#### 3.1.1 Excess Green Index (ExG)
Normalized RGB coordinates:
$$r = \frac{R}{R+G+B}, \quad g = \frac{G}{R+G+B}, \quad b = \frac{B}{R+G+B}$$
$$\text{ExG} = 2g - r - b = \frac{2G - R - B}{R + G + B}$$
- Healthy chlorophyll canopy: $\text{ExG} \in [0.12, 0.45]$.
- Concrete, granite, and weathered asphalt: $\text{ExG} \in [-0.08, 0.04]$.
- Red brick and terracotta: $\text{ExG} < -0.15$.

#### 3.1.2 Excess Green minus Excess Red (ExGR)
To differentiate green foliage from brownish-red architectural facades (common in Midtown Manhattan brownstones and Chicago brick towers), we evaluate:
$$\text{ExR} = 1.4r - g = \frac{1.4R - G}{R + G + B}$$
$$\text{ExGR} = \text{ExG} - \text{ExR} = \frac{3G - 2.4R - B}{R + G + B}$$
A texel qualifies as vegetation candidate if $\text{ExGR} > 0.05$.

#### 3.1.3 HSV Foliage Cone Filter
Transform linear RGB to Hue-Saturation-Value:
$$V = \max(R, G, B), \quad \Delta = V - \min(R, G, B), \quad S = \begin{cases} 0 & \text{if } V = 0 \\ \frac{\Delta}{V} & \text{otherwise} \end{cases}$$
$$H = 60^\circ \times \begin{cases} 
\text{undefined} & \text{if } \Delta = 0 \\
\left(\frac{G - B}{\Delta} \bmod 6\right) & \text{if } V = R \\
\left(\frac{B - R}{\Delta} + 2\right) & \text{if } V = G \\
\left(\frac{R - G}{\Delta} + 4\right) & \text{if } V = B
\end{cases}$$

Foliage criteria:
$$H \in [65^\circ, 165^\circ] \quad \land \quad S \ge 0.18 \quad \land \quad V \ge 0.12$$
This window rejects steel/glass blue reflections ($H \in [190^\circ, 240^\circ]$) and desaturated sidewalk concrete ($S < 0.10$).

---

### 3.2 Geometric Feature Discrimination

Color metrics alone can occasionally trigger false positives on green oxidized copper roofs (e.g., Statue of Liberty or historic NYC domes) or green highway signs. Geometric rules resolve ambiguities:

#### 3.2.1 Surface Normal Orientation
- **Roads / Flat Ground**: Vertical normals, $\mathbf{n}_y \ge 0.88$.
- **Building Facades**: Sheer vertical walls, $\mathbf{n}_y \le 0.20$ ($\mathbf{n}_{xz} \ge 0.98$).
- **Tree Canopies**: Spherical/ellipsoidal foliage crowns exhibit multi-directional normals with moderate vertical incline:
$$0.25 \le \mathbf{n}_y \le 0.85$$

#### 3.2.2 Local Normal Variance $\sigma_n^2$
Architecture consists of planar surfaces where neighboring normals are collinear ($\sigma_n^2 \approx 0$). Tree foliage exhibits high local angular dispersion due to leaf clusters and branches:
$$\bar{\mathbf{n}}_i = \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} \mathbf{n}_j$$
$$\sigma_n^2(i) = \frac{1}{|\mathcal{N}(i)|} \sum_{j \in \mathcal{N}(i)} \|\mathbf{n}_j - \bar{\mathbf{n}}_i\|^2$$

Threshold for natural organic vegetation:
$$\sigma_n^2 > 0.18$$

#### 3.2.3 Relative Ground Elevation Gating ($h_{rel}$)
Let $h_{rel} = y - y_{ground}$. Urban street trees and park foliage are bounded by biological heights:
$$0.5\text{m} \le h_{rel} \le 45.0\text{m}$$
This eliminates copper roofs on 200m skyscraper spires and eliminates deep subterranean sewer geometry.

#### 3.2.4 Unified Foliage Classification Function
$$\mathcal{F}(p, \mathbf{n}, \mathbf{c}) = \text{ExG}(\mathbf{c}) > 0.08 \ \land \ H(\mathbf{c}) \in [65^\circ, 165^\circ] \ \land \ S(\mathbf{c}) \ge 0.18 \ \land \ 0.25 \le \mathbf{n}_y \le 0.85 \ \land \ 0.5\text{m} \le (p_y - y_{ground}) \le 45.0\text{m}$$

---

## 4. Retinex Bilateral De-Lighting & Shadow Normalization

```
Captured Radiance I(x, y) = R(x, y) · L(x, y)
     │
     ├── 1. Luminance Separation: Y = 0.299R + 0.587G + 0.114B
     ├── 2. Bilateral Illumination Estimation: L_est = BilateralFilter(Y, σ_s, σ_r)
     ├── 3. Shadow Lifting Transfer Function:
     │      L_lifted = 155 · (L / 155)^0.55   (for L < 155)
     ├── 4. Blue Skylight Chrominance Neutralization in Canyon Shadows
     └── 5. Dynamic Lighting Coupling:
            PBR Albedo = R_delit  ==>  Godot DirectionalLight3D + diffuse_burley
```

### 4.1 Photometric Model
A photographic pixel intensity $I(x, y)$ represents the product of surface reflectance (albedo) $R(x, y)$ and incident irradiance $L(x, y)$:
$$I(x, y) = R(x, y) \cdot L(x, y)$$

In aerial photogrammetry:
$$L(x, y) = L_{sun} \cdot \cos(\theta_{sun}) \cdot V_{sun}(x, y) + L_{sky} \cdot F_{sky}(x, y)$$
where $V_{sun}(x, y) \in \{0, 1\}$ is the binary sun visibility (shadow caster).

In street canyons where $V_{sun} = 0$, $L(x, y)$ drops to the diffuse blue skylight term $L_{sky} \cdot F_{sky}$, causing:
1. Severe luminance loss ($L \approx 0.15 \cdot L_{sun}$).
2. Color temperature shift towards cool blue/cyan ($450\text{nm}$ Rayleigh scattering).

---

### 4.2 Edge-Preserving Bilateral Filtering
In the logarithmic domain:
$$\log I(x, y) = \log R(x, y) + \log L(x, y)$$

Illumination variations $L(x, y)$ are predominantly low-frequency except at sharp shadow penumbra boundaries. A standard Gaussian blur would cause halos around building edges. We employ an edge-preserving bilateral filter on luminance $Y(p)$:
$$L_{est}(p) = \frac{1}{W_p} \sum_{q \in \Omega} Y(q) \cdot G_{\sigma_s}(\|p - q\|) \cdot G_{\sigma_r}(|Y(p) - Y(q)|)$$
where:
$$G_{\sigma_s}(d) = \exp\left(-\frac{d^2}{2\sigma_s^2}\right), \quad G_{\sigma_r}(\delta) = \exp\left(-\frac{\delta^2}{2\sigma_r^2}\right)$$
$$\sigma_s = 16.0 \text{ pixels}, \quad \sigma_r = 0.22 \text{ luminance}$$

---

### 4.3 Shadow Lifting Transfer Function
To compress the dynamic range of baked shadows and recover true canyon albedo:

For texels with luminance $L < L_{threshold}$ (where $L_{threshold} = 155$ on $[0, 255]$ scale, or $0.608$ in $[0, 1]$):
$$L_{lifted} = 155 \cdot \left(\frac{L}{155}\right)^{0.55}$$

The derivative of this lifting function is:
$$\frac{d L_{lifted}}{d L} = 0.55 \cdot \left(\frac{L}{155}\right)^{-0.45} > 1 \quad \text{for } L < 155$$
This gently elevates deep shadow regions ($L = 30 \to L_{lifted} \approx 62.5$) while smoothly joining the unaltered highlight curve at $L = 155$ with $C^0$ continuity.

The lifted RGB vector is:
$$\mathbf{C}_{lifted} = \mathbf{C} \cdot \left(\frac{L_{lifted}}{\max(L, 10^{-4})}\right)$$

---

### 4.4 Blue Skylight Cast Neutralization
In shadowed urban canyons, diffuse atmospheric Rayleigh scattering imparts a cold blue-cyan cast ($B > R$). To recover neutral building concrete and asphalt albedo:

1. Compute blue excess:
$$\Delta B = \max(0, \mathbf{C}_{lifted}^B - \mathbf{C}_{lifted}^R)$$
2. Compute shadow depth weighting:
$$w_{shadow} = \text{clamp}\left(\frac{155 - L}{155}, 0.0, 1.0\right)$$
3. Neutralize toward achromatic lifted luminance:
$$\mathbf{C}_{delit} = \text{mix}\left(\mathbf{C}_{lifted}, \begin{bmatrix} L_{lifted} \\ L_{lifted} \\ L_{lifted} \end{bmatrix}, 0.45 \cdot w_{shadow} \cdot \Delta B\right)$$

---

### 4.5 Integration with Godot Real-Time PBR Lighting

By supplying de-lighted albedo $\mathbf{C}_{delit}$ to the spatial shader's `ALBEDO` input under Godot's `diffuse_burley` shading model:
1. Dynamic `DirectionalLight3D` can sweep across the city (e.g., sunrise, noon, dusk, night) and project true real-time shadows from skyscrapers onto streets.
2. Aircraft casting shadow cascades onto rooftops and streets will not interact pathologically with baked photographic shadows.
3. Contrast between sunlit facades and shaded streets is governed strictly by the game's dynamic lighting and ambient environment parameters.

---

## 5. Offline & Runtime Architecture

| Component | Execution Stage | Implementation File | Key Operation |
| :--- | :--- | :--- | :--- |
| **Mesh Cleaner** | Offline Tooling | `city-source/clean_aleph_mesh.py` | Sliver culling ($C < 0.01$ with bounds preservation), 1-ring base-radius spike culling ($|h_i|/R_i > 2.0$), and Taubin road smoothing ($\lambda = 0.50, \mu = -0.53, v \notin \partial\mathcal{M}$). |
| **Palette Generator** | Asset Build Step | `game/textures/stylized_city/build_palettes.py` | Shadow lifting ($L^{0.55}$), ExG / HSV foliage extraction, outputs `palettes.json` & `palettes.gd`. |
| **Map Loader** | Engine Runtime | `game/city_maps.gd` | Chunk shader duplication, photogrammetry reference texture binding (`photo_tex`), vegetation palette binding. |
| **Stylized Shader** | GPU Vertex/Fragment | `game/shaders/city_stylized.gdshader` | Real-time ExG + HSV foliage classification, Retinex shadow lifting, PBR `diffuse_burley` dynamic lighting. |

---

## 6. Verification Criteria & Acceptance Tests

1. **Sliver Culling**: No non-boundary triangles in the processed mesh satisfy $2 \cdot \text{Area} / l_{max}^2 < 0.01$; bounding box vertices are preserved identically.
2. **Spike Artifacts**: Zero 1-ring centroid spike outliers with aspect ratio $|h_i| / R_i > 2.0$ remain along flight corridors.
3. **Volume Preservation**: Mesh chunk exterior horizontal bounding boxes are strictly preserved ($\Delta \text{bbox}_{xz} < 10^{-5}$), ensuring seamless inter-chunk alignment without seam gaps.
4. **Foliage Discrimination**: Parks and roadside trees are classified with $>90\%$ visual congruence against raw satellite imagery; zero skyscraper roofs or vertical glass facades are falsely colored green.
5. **Dynamic Shadows**: `DirectionalLight3D` cast shadows are crisp and legible across street trenches without muddy double-shadow artifacts.
