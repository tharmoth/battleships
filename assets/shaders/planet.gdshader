// A distant world on a quad: banded gas giant or cratered rock, lit from one side,
// with optional rings that pass in front of and behind the planet and catch its shadow.
shader_type canvas_item;
render_mode unshaded;

uniform vec3 col_a : source_color = vec3(0.62, 0.52, 0.38);
uniform vec3 col_b : source_color = vec3(0.38, 0.29, 0.21);
uniform vec3 col_c : source_color = vec3(0.78, 0.7, 0.55);
uniform vec3 ring_col : source_color = vec3(0.72, 0.64, 0.5);
uniform float bands = 11.0;
uniform float turbulence = 0.35;
uniform float rocky = 0.0;
uniform float rings = 0.0;
uniform float tilt = -0.35;
uniform float ring_open = 0.3;
uniform float planet_frac = 0.42;
uniform float seed = 0.0;
uniform float storm = 0.0;
uniform float brightness = 0.8;
uniform vec3 light = vec3(-0.62, -0.62, 0.48);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21) + seed);
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	// Planet radius is 1 in q-space; q is aligned with the planet's equator.
	vec2 p = (UV - 0.5) * 2.0 / planet_frac;
	vec2 q = rot(p, -tilt);
	vec3 L = normalize(vec3(rot(light.xy, -tilt), light.z));
	float d = length(q);
	vec4 planet = vec4(0.0);
	if (d < 1.03) {
		float z = sqrt(max(0.0, 1.0 - d * d));
		vec3 n = vec3(q, z);
		float lit = clamp(dot(n, L), 0.0, 1.0);
		float lon = atan(n.x, n.z + 1e-4);
		vec3 c;
		if (rocky > 0.5) {
			float m = fbm(n.xy * 3.5 + vec2(lon, 0.0));
			float cr = smoothstep(0.62, 0.7, fbm(n.xy * 7.0 + 3.0));
			c = mix(col_b, col_a, m);
			c = mix(c, col_b * 0.6, cr * 0.7);
		} else {
			float lat = n.y;
			float warp = turbulence * (fbm(vec2(lon * 2.2, lat * 9.0)) - 0.5);
			float b = sin((lat + warp * 0.35) * bands * 3.14159);
			float fine = sin((lat + warp * 0.2) * bands * 9.7);
			c = mix(col_b, col_a, smoothstep(-0.6, 0.6, b));
			c = mix(c, col_c, smoothstep(0.55, 1.0, fine) * 0.35);
			if (storm > 0.0) {
				vec2 sp = vec2(n.x - 0.32, (n.y - 0.28) * 1.9);
				float s = (1.0 - smoothstep(0.05, 0.17, length(sp)));
				c = mix(c, col_c * vec3(1.15, 0.85, 0.7), s * storm);
			}
		}
		// Limb darkening, a hard terminator and a thin lit atmosphere at the edge.
		c *= mix(0.55, 1.0, pow(z, 0.5));
		vec3 shade = c * (0.025 + 1.15 * pow(lit, 0.8));
		shade += col_c * pow(1.0 - z, 4.0) * lit * 0.6;
		// Rings cast a thin shadow band across the lit face.
		if (rings > 0.5) {
			float ci = sqrt(1.0 - ring_open * ring_open);
			vec3 N = vec3(0.0, ci, -ring_open);
			float dn = dot(L, N);
			float t = -dot(n, N) / (abs(dn) < 0.001 ? 0.001 : dn);
			vec3 H = n + L * t;
			float hr = length(vec2(H.x, dot(H, vec3(0.0, ring_open, ci))));
			if (t > 0.0 && hr > 1.3 && hr < 2.2) {
				shade *= 0.5;
			}
		}
		planet = vec4(shade, (1.0 - smoothstep(0.99, 1.03, d)));
	}
	vec4 outc = planet;
	if (rings > 0.5) {
		// Point on the ring plane seen at this pixel: the plane is opened by ring_open.
		float b = q.y / ring_open;
		float r = length(vec2(q.x, b));
		float depth = b * sqrt(1.0 - ring_open * ring_open);
		float dens = 0.0;
		if (r > 1.28 && r < 2.25) {
			float k = (r - 1.28) / 0.97;
			dens = 0.55 + 0.45 * sin(k * 46.0 + seed) * sin(k * 13.0);
			dens *= smoothstep(0.0, 0.06, k) * (1.0 - smoothstep(0.9, 1.0, k));
			dens *= 1.0 - smoothstep(0.58, 0.6, k) * (1.0 - smoothstep(0.64, 0.66, k)); // the gap
			dens = clamp(dens, 0.0, 1.0) * 0.8;
		}
		if (dens > 0.0) {
			vec3 P = vec3(q.x, q.y, depth);
			float t = -dot(P, L);
			float cd = dot(P, P) - t * t;
			float shadow = (t > 0.0 && cd < 1.0) ? 0.12 : 1.0;
			vec4 ring = vec4(ring_col * (0.25 + 0.75 * shadow) * shadow, dens);
			bool front = depth > 0.0;
			if (front || planet.a < 0.01) {
				outc = vec4(mix(outc.rgb, ring.rgb, ring.a), max(outc.a, ring.a));
				if (planet.a < 0.01) {
					outc = ring;
				}
			}
		}
	}
	COLOR = vec4(outc.rgb * brightness, outc.a);
}
