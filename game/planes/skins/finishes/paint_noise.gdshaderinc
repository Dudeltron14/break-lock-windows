// Adapted from shader-art-coding/glsl/hash.glsl (MIT), PCG-style integer hash.
uint pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return float(pcgHash(q.x + pcgHash(q.y)) >> 8u) * (1.0 / 16777216.0);
}
