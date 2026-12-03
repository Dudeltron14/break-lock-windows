// Midnight Circuit: energize the colored inlays, not the decals or clearcoat.
vec3 animated_livery(vec2 uv, float time, vec3 paint, vec3 detail) {
    float chroma = max(paint.b, paint.g) - min(paint.r, paint.g);
    float trace = smoothstep(0.12, 0.33, chroma) * (1.0 - max(detail.r, detail.g));
    float phase = fract(dot(uv, vec2(0.56, 1.4)) - time * 0.48);
    float sweep = (1.0 - smoothstep(0.08, 0.30, abs(phase - 0.5))) * trace;
    return paint * (1.15 * sweep);
}
