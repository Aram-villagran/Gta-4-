// Material único del corredor Chihuahua - Juárez - El Paso. Toda la arquitectura, las
// vialidades y el terreno lo comparten, así que cada celda es un solo draw call.
// Por vértice (ver mesh_forge.gd): COLOR.rgb = tinte sRGB, COLOR.a = oclusión horneada,
// UV en metros, CUSTOM0 * 255 = (capa, modo, parámetro A, parámetro B).

uniform sampler2DArray albedo_rough : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_ao : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float dust : hint_range(0.0, 1.0) = 0.35;

const int ROAD = 1;
const int PAINT = 2;
const int GLASS = 3;
const int LAMP = 4;
const int NEON = 5;
const int METAL = 6;
const int FACADE = 7;
const int TERRAIN = 8;

// Repeticiones por metro de cada capa (mismo orden que bake_world_textures.gd).
const float TILING[15] = float[](
	0.25, 0.42, 0.33, 0.3, 0.3, 0.09, 0.45, 0.4, 0.6, 0.55, 0.55, 0.8, 0.7, 0.045, 0.4);
// Promedio lineal del verde de cada capa: ahorra leer el último mip en cada píxel.
const float MEAN[15] = float[](
	0.106, 0.177, 0.093, 0.159, 0.114, 0.1435, 0.286, 0.364, 0.046, 0.205, 0.229, 0.448, 0.085, 0.091, 0.261);
// Rugosidad media de cada capa (su desviación no pasa de 0.06). Al no depender de la textura,
// la prepasada de normales que pide el SSAO se ahorra leer el color.
const float ROUGH[15] = float[](
	0.768, 0.861, 0.540, 0.787, 0.526, 0.816, 0.506, 0.917, 0.797, 0.694, 0.630, 0.702, 0.913, 0.860, 0.620);
const vec3 SAND_DUST = vec3(0.50, 0.38, 0.26);
const vec3 LAMP_WARM = vec3(1.0, 0.72, 0.42);
// Centro del charco de una luminaria y promedio de la calle: ganan a la luna sin quemar.
const float LAMP_POOL = 1.1;
const float LAMP_MEAN = 0.35;
const vec3 LAMP_COOL = vec3(0.86, 0.93, 1.0);

varying flat ivec4 v_kind;
varying vec3 v_tangent;
varying vec3 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_kind = ivec4(CUSTOM0 * 255.0 + 0.5);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 t = abs(NORMAL.y) > 0.7 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	v_tangent = (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * t, 0.0)).xyz;
#ifdef SKYLINE
	// Lote lejano: UV2 trae el centro de su celda. Las celdas que ya dibuja el streamer
	// se colapsan a un punto y no llegan a rasterizarse.
	vec2 away = max(abs(CAMERA_POSITION_WORLD.xz - UV2) - 125.0, 0.0);
	if (dot(away, away) < 1150.0 * 1150.0) {
		VERTEX = vec3(0.0);
	}
#endif
}

// Franja de ancho `w` centrada en `c`, suavizada con el tamaño del píxel.
float stripe(float x, float c, float w, float px) {
	return 1.0 - smoothstep(w * 0.5 - px * 0.5, w * 0.5 + px, abs(x - c));
}

// Pintura vial: a = carriles por sentido, b = 1 doble sentido, 2 un solo sentido,
// 3 autopista con acotamiento. Devuelve rgb = color y a = cobertura.
vec4 road_marks(vec2 uv, int lanes, int kind, float worn) {
	float px = fwidth(uv.x);
	float width = 3.5;
	float edge = float(lanes) * width;
	float dash = step(fract(uv.y / 12.0), 0.42);
	float white = 0.0;
	float yellow = 0.0;
	if (kind == 1) {
		yellow = max(stripe(abs(uv.x), 0.14, 0.12, px), 0.0);
		float lane = mod(abs(uv.x), width);
		float inside = step(width * 0.5, abs(uv.x)) * step(abs(uv.x), edge - width * 0.5);
		white = max(stripe(min(lane, width - lane), 0.0, 0.12, px) * dash * inside, stripe(abs(uv.x), edge, 0.13, px));
	} else if (kind >= 2) {
		float half_w = edge * 0.5;
		float lane = mod(uv.x + half_w, width);
		float inside = step(abs(uv.x), half_w - width * 0.5);
		white = max(stripe(min(lane, width - lane), 0.0, 0.13, px) * dash * inside, stripe(uv.x, half_w, 0.16, px));
		yellow = stripe(uv.x, -half_w, 0.16, px);
	}
	float keep = smoothstep(0.12, 0.45, worn);
	return vec4(mix(vec3(0.72, 0.71, 0.67), vec3(0.80, 0.52, 0.09), yellow), max(white, yellow) * keep);
}

// 1 donde hay alumbrado público. En la carretera solo la caseta y el parador.
float street_lit(vec3 p, out float open) {
	open = step(-2190.0, p.z) * step(p.z, 3190.0);
	float booth = 1.0 - smoothstep(45.0, 95.0, abs(p.z - 2000.0));
	float rest = 1.0 - smoothstep(75.0, 130.0, distance(p.xz, vec2(70.0, 600.0)));
	return mix(1.0, max(booth, rest), open);
}

void fragment() {
	int layer = v_kind.x;
	int mode = v_kind.y;
	float a = float(v_kind.z);
	float b = float(v_kind.w);
	vec3 tint = COLOR.rgb;
	float ao = COLOR.a;
	vec3 light = vec3(0.0);
	METALLIC = 0.0;
	SPECULAR = 0.45;

	if (mode == LAMP || mode == NEON) {
		// De día el neón es casi solo color de tubo, para que no salga lavado.
		float power = mode == NEON ? mix(0.10, 0.55, night) : night;
		ALBEDO = tint * 0.75;
		ROUGHNESS = 0.4;
		EMISSION = tint * power * b * 0.06;
	} else if (mode == GLASS) {
		// a = semilla de la ventana, b = probabilidad de estar encendida.
		float lit = step(hash21(vec2(a, floor(v_world.y / 3.0) + 7.0)), b / 255.0);
		vec3 lamp = mix(LAMP_WARM, LAMP_COOL, step(0.6, fract(a * 0.371)));
		ALBEDO = tint * 0.10;
		ROUGHNESS = 0.07;
		SPECULAR = 0.9;
		EMISSION = lamp * lit * night * 0.9;
	} else {
		vec2 uv = UV * TILING[layer];
		vec4 base = texture(albedo_rough, vec3(uv, float(layer)));
		// A más de 50 m el relieve ya es menor que un píxel: se ahorra la lectura.
		vec3 packed = vec3(0.5, 0.5, 0.9);
		float close = 1.0 - smoothstep(35.0, 50.0, -VERTEX.z);
		if (close > 0.0) {
			packed = mix(packed, texture(normal_ao, vec3(uv, float(layer))).rgb, close);
		}
		float macro = textureLod(albedo_rough, vec3(uv * 0.09 + 0.37, float(layer)), 4.0).g;
		vec3 color = base.rgb * tint;
		float rough = ROUGH[layer];
		if (mode == TERRAIN) {
			// b mezcla la arena del valle con la roca de la sierra.
			vec3 rock = texture(albedo_rough, vec3(v_world.xz * 0.02 + v_world.y * 0.013, 13.0)).rgb;
			color = mix(color, rock * tint, b / 255.0);
		}
		color *= mix(1.0, clamp(macro / MEAN[layer], 0.6, 1.5), 0.45);
		if (mode == ROAD) {
			vec4 mark = road_marks(UV, int(a), int(b), base.g * 3.0 + macro * 2.0);
			// Rodadas pulidas y más oscuras donde pasan las llantas.
			float track = abs(abs(mod(UV.x + 1.75, 3.5) - 1.75) - 0.85);
			color *= mix(0.80, 1.0, smoothstep(0.0, 0.45, track));
			color = mix(color, mark.rgb * (0.75 + 0.25 * base.g), mark.a * 0.9);
			// Charcos de luz de las luminarias, una cada 40 m a cada lado. Anchos
			// para empatar con el asfalto liso de los cruceros, que solo lleva el promedio.
			vec2 pool = vec2(abs(UV.x) - 6.0, mod(UV.y, 40.0) - 20.0);
			float open;
			float lit = street_lit(v_world, open);
			light = LAMP_WARM * color * night * lit * mix(LAMP_POOL * exp(-dot(pool, pool) / 80.0), LAMP_MEAN, open);
		} else if (mode == 0 && layer == 0) {
			// Cruceros y explanadas: el promedio de los charcos, para que la calle no se corte.
			float flat_up = step(0.9, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
			float open;
			light = LAMP_WARM * color * night * LAMP_MEAN * flat_up * street_lit(v_world, open);
		} else if (mode == PAINT) {
			color = mix(color, tint * (0.7 + 0.6 * base.g), 0.85);
			rough = 0.55;
			float open;
			light = LAMP_WARM * color * night * LAMP_MEAN * float(layer == 0) * street_lit(v_world, open);
		} else if (mode == METAL) {
			color = mix(color, tint, 0.8);
			METALLIC = a / 255.0;
			rough = b / 255.0;
		} else if (mode == FACADE) {
			// Fachada lejana: vanos analíticos cada `a` decímetros por piso de 3.4 m.
			vec2 cell = vec2(UV.x / (a * 0.1), -UV.y / 3.4);
			vec2 f = fract(cell);
			// De lejos los vanos se funden con su promedio: menores que un píxel centellean.
			vec2 px = clamp(fwidth(cell), 0.001, 1.0);
			vec2 hole = smoothstep(vec2(0.24) - px * 0.5, vec2(0.24) + px * 0.5, f)
				* (1.0 - smoothstep(vec2(0.76, 0.80) - px * 0.5, vec2(0.76, 0.80) + px * 0.5, f));
			float blur = smoothstep(0.25, 0.7, max(px.x, px.y));
			float open = mix(hole.x * hole.y, 0.29, blur);
			// Azoteas y losas comparten el modo, pero solo los muros llevan vanos.
			open *= step(abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), 0.5);
			float id = hash21(floor(cell) + 3.0);
			color = mix(color, vec3(0.03, 0.045, 0.06), open);
			rough = mix(rough, 0.12, open);
			light = mix(LAMP_WARM, LAMP_COOL, step(0.7, id)) * open * mix(step(id, b / 255.0), b / 255.0, blur) * night * 0.8;
		}
		// Polvo del desierto en lo que mira al cielo y zócalos.
		float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.0, 1.0);
		color = mix(color, SAND_DUST * (0.5 + macro), dust * up * 0.22 * float(mode != TERRAIN));
		vec3 n = vec3(packed.rg * 2.0 - 1.0, 0.0);
		n.z = sqrt(max(1.0 - dot(n.xy, n.xy), 0.0));
		vec3 t = normalize(v_tangent - NORMAL * dot(NORMAL, v_tangent));
		NORMAL = normalize(t * n.x + cross(NORMAL, t) * n.y + NORMAL * n.z);
		ALBEDO = mix(color, color * 0.55, wetness * up);
		ROUGHNESS = mix(rough, 0.12, wetness * up);
		ao *= packed.b;
		EMISSION = light;
	}
	// La oclusión horneada también apaga un poco la luz directa: contacto visible
	// aunque el perfil de laptop no use SSAO de pantalla.
	ALBEDO *= mix(0.62, 1.0, COLOR.a);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
}
