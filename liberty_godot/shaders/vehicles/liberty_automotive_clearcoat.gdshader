shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Pintura: la comparten todos los coches del mismo color y acabado.
uniform vec4 u_base_color : source_color = vec4(0.72, 0.12, 0.10, 1.0);
uniform vec4 u_primer_color : source_color = vec4(0.46, 0.48, 0.50, 1.0);
uniform float u_metallic : hint_range(0.0, 1.0) = 0.62;
uniform float u_roughness : hint_range(0.04, 1.0) = 0.26;
uniform float u_clearcoat : hint_range(0.0, 1.0) = 0.88;
uniform float u_clearcoat_roughness : hint_range(0.02, 1.0) = 0.08;
uniform float u_flake_strength : hint_range(0.0, 0.25) = 0.06;
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;

// Estado de cada coche: va por instancia para no romper el material compartido.
// Zonas: x = izquierda, y = centro, z = derecha.
// El polvo por defecto es el del desierto de Chihuahua: ocre claro.
instance uniform vec4 u_dirt_color : source_color = vec4(0.62, 0.49, 0.35, 1.0);
instance uniform float u_dirt_amount : hint_range(0.0, 1.0) = 0.2;
instance uniform vec3 u_zone_damage_front = vec3(0.0);
instance uniform vec3 u_zone_damage_rear = vec3(0.0);
// Energía de pilotos: x = calavera, y = reversa, z = izquierda, w = derecha.
instance uniform vec4 u_lamps = vec4(0.25, 0.0, 0.0, 0.0);

// Piezas codificadas en COLOR.a * 20 (BodySink). 20 es chapa: una malla sin
// color de vértice se lee como blanco opaco y se pinta igual que siempre.
const int PART_PAINT = 20;
const int PART_GLOSS = 19;
const int PART_GRILLE = 17;
const int PART_METAL = 16;
const int PART_GLASS = 14;
const int PART_HEAD = 12;
const int PART_TAIL = 10;
const int PART_REVERSE = 8;
const int PART_LEFT = 6;
const int PART_RIGHT = 4;
const int PART_BEACON = 2;

const float FLAKE_CELLS = 90.0;

varying vec3 v_local_pos;
varying vec3 v_local_norm;
varying float v_flake_fade;
varying flat int v_part;
varying flat vec3 v_tint;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Manchas de polvo: ruido de valor barato, una sola octava.
float dust_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), f.x);
	float high = mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), f.x);
	return mix(low, high, f.y);
}

// smoothstep con los bordes invertidos no está definido en GLSL: el peso
// descendente se escribe siempre como 1 - smoothstep(menor, mayor, x).
float eval_zone_damage(vec3 p) {
	float front_w = 1.0 - smoothstep(-1.15, -0.25, p.z);
	float rear_w = smoothstep(0.25, 1.15, p.z);
	float mid_w = clamp(1.0 - front_w - rear_w, 0.0, 1.0);
	float left_w = 1.0 - smoothstep(-0.55, 0.15, p.x);
	float right_w = smoothstep(-0.15, 0.55, p.x);
	float center_w = clamp(1.0 - abs(p.x) * 1.4, 0.0, 1.0);
	vec3 f = u_zone_damage_front;
	vec3 r = u_zone_damage_rear;
	float d_front = mix(mix(f.x, f.z, right_w), f.y, center_w);
	float d_rear = mix(mix(r.x, r.z, right_w), r.y, center_w);
	float d_mid = mix(f.x + r.x, f.z + r.z, right_w) * 0.5;
	return clamp(d_front * front_w + d_rear * rear_w + d_mid * mid_w * (left_w + right_w), 0.0, 1.0);
}

// Plano de la cara dominante: sin esto los arañazos del morro y de la zaga
// degeneran en rayas continuas de lado a lado.
vec2 scratch_plane(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.y > max(a.x, a.z)) {
		return vec2(p.z * 0.85, p.x * 1.4);
	}
	return vec2((a.z > a.x ? p.x : p.z) * 0.85, p.y * 1.4);
}

float scratch_sdf_mask(vec2 uv_p, float dmg) {
	if (dmg <= 0.02) {
		return 0.0;
	}
	vec2 grid = uv_p * vec2(7.0, 16.0);
	vec2 cell = floor(grid);
	vec2 f = fract(grid) - 0.5;
	float rnd = hash21(cell);
	float angle = (rnd - 0.5) * 0.65;
	float s = sin(angle);
	float c = cos(angle);
	vec2 rf = vec2(f.x * c - f.y * s, f.x * s + f.y * c);
	float streak = (1.0 - smoothstep(0.015, 0.09, abs(rf.y))) * (1.0 - smoothstep(0.18, 0.46, abs(rf.x)));
	float active_cell = step(1.0 - dmg * 0.92, rnd);
	return clamp(streak * active_cell * (0.45 + dmg * 0.55), 0.0, 1.0);
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = NORMAL;
	v_part = int(round(COLOR.a * 20.0));
	v_tint = pow(COLOR.rgb, vec3(2.2));
	v_flake_fade = 1.0 - smoothstep(5.0, 16.0, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z);
}

void fragment() {
	vec3 norm = normalize(v_local_norm);
	float scratch = scratch_sdf_mask(scratch_plane(v_local_pos, norm), eval_zone_damage(v_local_pos));
	float lower_body = 1.0 - smoothstep(-0.5, 0.1, v_local_pos.y);
	float upward_dust = clamp(norm.y * 0.45, 0.0, 0.45);
	float dirt_level = clamp(u_dirt_amount + wear * 0.2, 0.0, 1.0) * (1.0 - 0.4 * wetness);
	float patches = 0.55 + 0.9 * dust_noise(scratch_plane(v_local_pos, norm) * 3.2);
	float dirt_mask = clamp(dirt_level * (0.35 + lower_body * 1.1 + upward_dust) * patches, 0.0, 0.88);

	vec3 flake_cell = floor(v_local_pos * FLAKE_CELLS);
	float flake = hash21(flake_cell.xy + flake_cell.z * vec2(0.37, 0.71)) - 0.5;
	vec3 paint_col = u_base_color.rgb * (1.0 + flake * u_flake_strength * v_flake_fade);
	paint_col = clamp(paint_col, vec3(0.0), vec3(1.0));
	paint_col = mix(paint_col, u_primer_color.rgb, scratch * 0.82);
	ALBEDO = mix(paint_col, u_dirt_color.rgb, dirt_mask);

	float surface_wear = clamp(max(scratch * 0.85, dirt_mask * 0.92), 0.0, 1.0);
	float rough = mix(u_roughness, 0.86, surface_wear);
	METALLIC = mix(u_metallic, 0.14, surface_wear);
	ROUGHNESS = clamp(mix(rough, rough * 0.5, wetness), 0.04, 1.0);
	// De noche el especular sube para recoger farolas y faros.
	SPECULAR = clamp(0.5 + 0.15 * wetness + 0.15 * night, 0.0, 1.0);
	CLEARCOAT = clamp(mix(u_clearcoat, 1.0, wetness * 0.6) * (1.0 - surface_wear * 0.95), 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(u_clearcoat_roughness, 0.68, surface_wear) * (1.0 - 0.4 * wetness);
	if (v_part < PART_PAINT) {
		// Todo lo que no es chapa: color fijo, sin escamas ni imprimación.
		vec3 tint = v_tint;
		bool shiny = v_part == PART_GLOSS || v_part == PART_GLASS || v_part <= PART_HEAD;
		float dust = dirt_mask * (v_part <= PART_GLASS ? 0.35 : 0.6);
		if (v_part == PART_GRILLE) {
			tint *= 0.25 + 1.1 * step(0.45, fract(v_local_pos.y * 24.0));
		}
		ALBEDO = mix(tint, u_dirt_color.rgb, dust);
		METALLIC = v_part == PART_METAL ? 0.85 * (1.0 - dust) : 0.0;
		ROUGHNESS = mix(shiny ? 0.06 : (v_part == PART_METAL ? 0.24 : 0.72), 0.9, dust);
		SPECULAR = v_part == PART_GLASS ? 0.9 : 0.5;
		CLEARCOAT = v_part == PART_GLOSS ? 0.7 * (1.0 - dust) : 0.0;
		float glow = 0.0;
		if (v_part == PART_HEAD) {
			glow = 0.35 + 2.4 * night;
		} else if (v_part == PART_TAIL) {
			glow = u_lamps.x;
		} else if (v_part == PART_REVERSE) {
			glow = u_lamps.y;
		} else if (v_part == PART_LEFT) {
			glow = u_lamps.z;
		} else if (v_part == PART_RIGHT) {
			glow = u_lamps.w;
		} else if (v_part == PART_BEACON) {
			// El destello lo hacen las luces del vehículo: aquí solo brilla la mica.
			glow = 0.6 + 1.5 * night;
		}
		// Costillas de la lente: apagada, un faro sigue leyéndose como faro.
		if (v_part <= PART_HEAD) {
			ALBEDO *= 0.72 + 0.28 * step(0.3, fract(v_local_pos.x * 28.0));
		}
		EMISSION = v_tint * glow;
	}
}
