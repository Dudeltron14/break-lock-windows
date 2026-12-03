

// Library code below is bundled from shader-skills (MIT): https://github.com/gokayfem/shader-skills
// ---- shader-skills library: common ----
// Godot already defines TAU.
mat2 rot2(float a) {
    vec2 cs = normalize(vec2(cos(a), sin(a)));
    return mat2(cs, vec2(-cs.y, cs.x));
}

// ---- shader-skills library: hash ----
uint pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}
float uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }
vec2 uintToUnit(uvec2 h) { return vec2(h >> 8u) * (1.0 / 16777216.0); }
vec3 uintToUnit(uvec3 h) { return vec3(h >> 8u) * (1.0 / 16777216.0); }
vec4 uintToUnit(uvec4 h) { return vec4(h >> 8u) * (1.0 / 16777216.0); }
float hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return uintToUnit(pcgHash(q.x + pcgHash(q.y)));
}

// ---- shader-skills library: noise ----
vec2 latticeGradient(vec2 cell) {
    float a = TAU * hash12(cell);
    return vec2(cos(a), sin(a));
}
vec3 simplexNoiseD(vec2 p, float rotation) {
    const float SKEW = 0.36602540378;     // (sqrt(3) - 1) / 2: square lattice -> triangle lattice
    const float UNSKEW = 0.21132486541;   // (3 - sqrt(3)) / 6
    vec2 cell = floor(p + (p.x + p.y) * SKEW);
    vec2 d0 = p - cell + (cell.x + cell.y) * UNSKEW;
    vec2 o = (d0.x > d0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);   // which of the cell's two triangles holds p
    vec2 corners[3] = vec2[3](cell, cell + o, cell + 1.0);
    vec2 offsets[3] = vec2[3](d0, d0 - o + UNSKEW, d0 - 1.0 + 2.0 * UNSKEW);
    mat2 spin = rot2(rotation);
    vec3 sum = vec3(0.0);
    for (int k = 0; k < 3; k++) {
        vec2 d = offsets[k];
        float t = max(0.5 - dot(d, d), 0.0);
        vec2 g = spin * latticeGradient(corners[k]);
        float gd = dot(g, d);
        float t3 = t * t * t;
        // value t^4 (g.d); gradient t^4 g - 8 t^3 (g.d) d
        sum += vec3(t3 * t * gd, t3 * t * g - 8.0 * t3 * gd * d);
    }
    return 99.2 * sum;   // 1 / max over the simplex of sum t^4 |d|
}
vec3 simplexNoiseD(vec2 p) { return simplexNoiseD(p, 0.0); }

// ---- shader ----
// Original field. Bundle with shader-art-coding/scripts/glsl_tools.py.
vec4 voidField(vec2 plate, vec2 depth_shift, float phase) {
    vec3 eddy = simplexNoiseD(plate * .42 + vec2(7.1, 3.4), phase);
    vec2 q = plate + .36 * vec2(eddy.z, -eddy.y);
    // ponytail: three sampling depths under the coat, not a volumetric raymarch.
    float pool = simplexNoiseD((q + depth_shift) * vec2(.79, 1.03), -phase).x;
    float folded = simplexNoiseD(rot2(.58) * (q + .22 * depth_shift) * vec2(1.7, .82) + vec2(3.8, 1.1), 2.0 * phase).x;
    float grain = simplexNoiseD((q + .58 * depth_shift) * 4.3 + vec2(-2.1, 6.3), phase).x;
    float density = .70 * pool + .24 * folded + .19 * grain;
    float pocket = smoothstep(-.54, .38, density);
    // Broad irregular color patches underneath the bright filaments, not a contour map.
    float ribbon = smoothstep(-.20, .42, .56 * folded + .34 * pool + .26 * grain);
    // Broken, bright threads within broad glassy folds; fade the finest ones at subpixel scale.
    float ridge = folded + .45 * grain + .26 * pool - .13;
    float width = fwidth(ridge);
    float wire = (1.0 - smoothstep(.018, .048 + .52 * width, abs(ridge)))
        * (1.0 - smoothstep(.11, .40, width)) * smoothstep(-.02, .49, pool + .35 * grain);
    return vec4(pocket, ribbon, wire, grain);
}

vec2 voidSpecks(vec2 plate, float phase) {
    // ponytail: one screen-space cell per fleck; no particles or extra render pass.
    vec2 p = plate * 11.0 + .72 * vec2(sin(phase), -cos(phase));
    vec2 id = floor(p);
    float h = hash12(id);
    vec2 center = .26 + .48 * vec2(hash12(id + vec2(19.0, 7.0)), hash12(id + vec2(-9.0, 41.0)));
    // Separate timing from color so all warm flecks don't blink together.
    float blink = .28 + .72 * smoothstep(-.46, .72, sin(2.0 * phase + TAU * hash12(id + vec2(47.0, -13.0))));
    float radius = length((fract(p) - center) * vec2(.86, 1.30));
    float pixel = length(fwidth(p));
    float dot_mask = (1.0 - smoothstep(.09, .21 + .29 * pixel, radius)) * (1.0 - smoothstep(.53, .99, pixel));
    return dot_mask * blink * vec2(step(.51, h), step(.86, h));
}
