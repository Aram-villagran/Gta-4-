shader_type spatial;
render_mode cull_disabled;

// Mismas ondas que HarborWaveSolver: el material recibe sus constantes y su reloj.
uniform vec4 wave_1; // amplitud, kx, kz, velocidad
uniform vec4 wave_2;
uniform vec4 wave_3;
uniform float wave_time = 0.0;
uniform float shore_x = 330.0;
uniform float blend_m = 8.0;
uniform vec2 half_size = vec2(70.0, 110.0);

void add_wave(vec4 wave, vec2 at, inout float height, inout vec2 slope) {
	float phase = at.x * wave.y + at.y * wave.z - wave_time * wave.w;
	height += sin(phase) * wave.x;
	slope += cos(phase) * wave.x * wave.yz;
}

void vertex() {
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float offshore = at.x - shore_x;
	float strength = offshore <= 0.0 ? 0.0 : clamp(offshore / blend_m, 0.15, 1.0);
	// Los otros tres bordes de la lámina se quedan planos para no dejar huecos.
	float edge = min(half_size.x - VERTEX.x, half_size.y - abs(VERTEX.z));
	strength *= clamp(edge / blend_m, 0.0, 1.0);
	float height = 0.0;
	vec2 slope = vec2(0.0);
	add_wave(wave_1, at, height, slope);
	add_wave(wave_2, at, height, slope);
	add_wave(wave_3, at, height, slope);
	VERTEX.y += height * strength;
	NORMAL = normalize(vec3(-slope.x * strength, 1.0, -slope.y * strength));
}

void fragment() {
	ALBEDO = vec3(0.05, 0.23, 0.36);
	ALPHA = 0.62;
	ROUGHNESS = 0.06;
	METALLIC = 0.15;
}
