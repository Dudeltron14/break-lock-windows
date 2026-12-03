shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 delta = uv - vec2(0.5);
	float dist = length(delta);
	float edge_mask = smoothstep(0.24, 0.72, dist) * intensity;
	if (edge_mask <= 0.002) {
		COLOR = vec4(0.0);
	} else {
		vec2 dir = delta * (0.022 * edge_mask);
		vec3 c = texture(screen_tex, uv).rgb * 0.28;
		c += texture(screen_tex, uv - dir * 0.35).rgb * 0.24;
		c += texture(screen_tex, uv - dir * 0.70).rgb * 0.20;
		c += texture(screen_tex, uv - dir * 1.10).rgb * 0.16;
		c += texture(screen_tex, uv - dir * 1.55).rgb * 0.12;
		COLOR = vec4(c, clamp(edge_mask * 0.92, 0.0, 0.92));
	}
}
