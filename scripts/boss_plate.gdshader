shader_type canvas_item;
render_mode unshaded;

uniform float corrosion : hint_range(0.0, 1.0);
uniform float shutdown : hint_range(0.0, 1.0);
uniform float flash;
uniform vec2 impact;

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.001);
	float light = dot(p, vec2(-0.56, -0.83));
	float slope = p.x + 0.60 * p.y;
	float grain = hash(floor(p * vec2(26.0, 300.0)));
	// Satin metal with a wide reflected strip and a narrow machined lip.
	vec3 steel = mix(vec3(0.14, 0.22, 0.30), vec3(0.48, 0.61, 0.69), 0.55 + 0.45 * light);
	steel += 0.095 * (1.0 - smoothstep(0.10, 0.29, abs(slope + 0.40)));
	steel += 0.043 * (1.0 - smoothstep(0.02, 0.07, abs(slope + 0.03)));
	steel += (grain - 0.5) * 0.023;
	steel *= 1.0 - 0.37 * smoothstep(0.74, 0.995, r);
	steel += smoothstep(0.95, 0.97, r) * (0.20 + 0.26 * light);

	// Fixed grain in plate coordinates keeps each oxide patch growing in place.
	if (corrosion > 0.0) {
		float pits = noise(p * 4.5) * 0.51 + noise(p * 12.0) * 0.28
			+ noise(p * 30.0) * 0.14 + noise(p * 76.0) * 0.07;
		float grit = hash(floor(p * 114.0));
		float edge = pits + 0.32 * r + 0.04 * grit + corrosion * 0.68 + shutdown * 0.38 - 1.19;
		vec3 oxide = mix(vec3(0.30, 0.115, 0.064), vec3(0.77, 0.399, 0.175),
			smoothstep(0.23, 0.78, pits + (grit - 0.5) * 0.13));
		oxide *= 0.91 + 0.23 * light;
		oxide *= 1.0 - 0.4 * smoothstep(0.82, 1.0, r);
		steel = mix(steel, oxide, smoothstep(-0.05, 0.01, edge));
		steel += vec3(0.20, 0.12, 0.055) * (1.0 - smoothstep(0.0, 0.045, abs(edge)));
	}
	steel += vec3(0.48, 0.86, 1.0) * flash * (1.0 - smoothstep(0.0, 0.86, distance(p, impact)));
	COLOR = vec4(steel, 1.0 - smoothstep(1.0 - aa, 1.0, r));
}
