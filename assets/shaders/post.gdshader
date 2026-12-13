// Screen grade over the world: a little chromatic fringe at the edges, a cold-shadow
// warm-highlight grade, a vignette and moving film grain.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float grain = 0.045;
uniform float vignette = 0.42;
uniform float fringe = 0.0009;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 off = c * fringe * (1.0 + r2 * 6.0);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;
	// Grade: shadows pulled toward steel blue-green, highlights toward amber.
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l), 0.12);
	col += vec3(-0.004, 0.006, 0.012) * (1.0 - l);
	col *= mix(vec3(1.0), vec3(1.05, 1.0, 0.92), smoothstep(0.35, 1.0, l));
	// Vignette.
	col *= 1.0 - vignette * smoothstep(0.08, 0.55, r2);
	// Grain, stronger in the shadows.
	float g = hash(FRAGCOORD.xy + fract(TIME * 7.3) * 431.0) - 0.5;
	col += g * grain * (1.2 - l);
	COLOR = vec4(col, 1.0);
}
