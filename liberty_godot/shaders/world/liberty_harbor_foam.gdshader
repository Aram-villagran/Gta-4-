shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 u_deep_water_color : source_color = vec4(0.03, 0.16, 0.24, 0.94);
uniform vec4 u_shallow_water_color : source_color = vec4(0.08, 0.34, 0.38, 0.90);
uniform vec4 u_foam_color : source_color = vec4(0.80, 0.85, 0.88, 0.98);
uniform float u_time_s = 0.0;
uniform float u_wave_amp = 0.24;
uniform float u_shore_x = 475.0;
uniform float u_foam_boost : hint_range(0.5, 3.0) = 1.65;

// Mismas ondas que HarborWaveSolver: el material recibe sus constantes y su reloj.
uniform vec4 wave_1; // amplitud, kx, kz, velocidad
uniform vec4 wave_2;
uniform vec4 wave_3;
uniform float blend_m = 8.0;
uniform vec2 half_size = vec2(70.0, 110.0);

varying vec3 v_world_pos;
varying float v_crest_factor;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 567.21));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float cell_foam(vec2 uv) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void add_wave(vec4 wave, vec2 at, inout float height, inout vec2 slope) {
	float phase = at.x * wave.y + at.y * wave.z - u_time_s * wave.w;
	height += sin(phase) * wave.x;
	slope += cos(phase) * wave.x * wave.yz;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float offshore = wp.x - u_shore_x;
	float strength = offshore <= 0.0 ? 0.0 : clamp(offshore / blend_m, 0.15, 1.0);
	// Los otros tres bordes de la lámina se quedan planos para no dejar huecos.
	float edge = min(half_size.x - VERTEX.x, half_size.y - abs(VERTEX.z));
	strength *= clamp(edge / blend_m, 0.0, 1.0);
	float height = 0.0;
	vec2 slope = vec2(0.0);
	add_wave(wave_1, wp.xz, height, slope);
	add_wave(wave_2, wp.xz, height, slope);
	add_wave(wave_3, wp.xz, height, slope);
	VERTEX.y += height * strength;
	NORMAL = normalize(vec3(-slope.x * strength, 1.0, -slope.y * strength));
	wp.y += height * strength;
	v_world_pos = wp.xyz;
	v_crest_factor = clamp(height * strength / u_wave_amp * 0.5 + 0.5, 0.0, 1.0);
}

void fragment() {
	float shore_dist = max(0.0, v_world_pos.x - u_shore_x);
	float shore_band = 1.0 - smoothstep(0.0, 14.0, shore_dist);
	float surf_wave = 0.5 + 0.5 * sin(shore_dist * 1.15 - u_time_s * 2.4);
	float n1 = cell_foam(v_world_pos.xz * 0.65 + vec2(u_time_s * 0.18, -u_time_s * 0.12));
	float n2 = cell_foam(v_world_pos.xz * 1.90 - vec2(u_time_s * 0.25, u_time_s * 0.20));
	float lace = clamp(n1 * 0.65 + n2 * 0.35, 0.0, 1.0);
	float crest_foam = smoothstep(0.56, 0.92, v_crest_factor) * smoothstep(0.36, 0.78, lace);
	// Umbral alto: con el refuerzo de espuma, uno bajo pinta la orilla de blanco macizo.
	float shore_foam = shore_band * smoothstep(0.66, 1.1, surf_wave * 0.6 + lace * 0.6);
	float foam_mask = clamp((crest_foam * 0.85 + shore_foam * 1.15) * u_foam_boost, 0.0, 1.0);
	vec3 base_water = mix(u_shallow_water_color.rgb, u_deep_water_color.rgb, smoothstep(0.0, 28.0, shore_dist));
	ALBEDO = mix(base_water, u_foam_color.rgb, foam_mask);
	ROUGHNESS = mix(0.14, 0.78, foam_mask);
	METALLIC = mix(0.18, 0.0, foam_mask);
	SPECULAR = mix(0.65, 0.25, foam_mask);
	ALPHA = mix(0.78, 0.99, foam_mask);
}
