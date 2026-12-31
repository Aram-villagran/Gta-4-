shader_type spatial;
render_mode cull_disabled;
// Toda la ropa de un personaje en una llamada. UV y UV2.x llevan la posición en
// reposo (m, frente en +Z) y UV2.y la pieza: costuras, botones y bolsillos se
// pintan aquí, nítidos aunque la malla sea gruesa. Colores por instancia.

instance uniform vec3 c_top : source_color = vec3(0.2, 0.25, 0.3);
instance uniform vec3 c_inner : source_color = vec3(0.7, 0.69, 0.66);
instance uniform vec3 c_pants : source_color = vec3(0.1, 0.14, 0.24);
instance uniform vec3 c_shoes : source_color = vec3(0.1, 0.09, 0.09);
instance uniform vec3 c_hair : source_color = vec3(0.05, 0.04, 0.035);
instance uniform vec3 c_extra : source_color = vec3(0.12, 0.08, 0.05);
uniform sampler2D letrero : filter_linear_mipmap, repeat_disable;

varying vec3 rest;
varying flat int part;

void vertex() {
	rest = vec3(UV, UV2.x);
	part = int(UV2.y + 0.5);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Línea de ancho w (m) centrada en d = 0, suavizada con el tamaño del píxel.
float line(float d, float w) {
	float e = fwidth(d) + 0.0004;
	return 1.0 - smoothstep(w, w + e, abs(d));
}

float box(vec2 p, vec2 half_size) {
	vec2 q = abs(p) - half_size;
	return max(q.x, q.y);
}

float inside(float d) {
	return 1.0 - smoothstep(0.0, fwidth(d) + 0.0004, d);
}

float star(vec2 p, float r) {
	float s = abs(mod(atan(p.x, p.y) + PI / 5.0, TAU / 5.0) - PI / 5.0);
	vec2 q = length(p) * vec2(cos(s), sin(s)) - vec2(r, 0.0);
	// Arista de la punta al valle (el valle queda a 0.45 r).
	vec2 edge = 0.45 * r * vec2(cos(PI / 5.0), sin(PI / 5.0)) - vec2(r, 0.0);
	return dot(q, normalize(vec2(edge.y, -edge.x)));
}

// Pliegues: arrugas en codo, rodilla, cintura y tobillo más ondulación general.
float creases(float along, float around, float joint) {
	float crease = noise(vec2(along * 42.0 + around * 9.0, around * 11.0));
	return (crease - 0.5) * joint * 0.009 + noise(vec2(along * 9.0, around * 12.0) + 7.0) * 0.007;
}

float folds(vec3 p) {
	float x = abs(p.x);
	float arm = exp(-pow((x - 0.46) * 9.0, 2.0)) + exp(-pow((x - 0.66) * 14.0, 2.0));
	float trunk = exp(-pow((p.y - 0.52) * 9.0, 2.0)) + exp(-pow((p.y - 0.14) * 11.0, 2.0))
		+ 0.7 * exp(-pow((p.y - 1.05) * 9.0, 2.0)) + 0.5 * exp(-pow((p.y - 0.86) * 14.0, 2.0));
	// Se funden en el hombro: un salto de altura se vería como una raya.
	return mix(creases(p.y, p.x + p.z * 0.7, trunk), creases(x, p.y + p.z, arm), smoothstep(0.22, 0.32, x));
}

vec3 paint_top(vec3 col, vec3 p, float front, inout float rough, inout float metal) {
	float sleeve = step(0.24, abs(p.x));
	float torso = step(abs(p.x), 0.213);
	float neck = 1.488 - 0.3 * (p.z + 0.04) + 0.25 * abs(p.x) + 1.5 * max(abs(p.x) - 0.07, 0.0);
	float seam = line(abs(p.x) - 0.215, 0.0012);
	seam = max(seam, line(p.y - 1.385, 0.0012) * torso * float(part == 2 || part == 10));
	seam = max(seam, line(p.y - neck + (part == 0 ? 0.02 : 0.002), 0.0012) * torso);
	if (part == 0) {
		seam = max(seam, line(abs(p.x) - 0.355, 0.001));
		seam = max(seam, line(p.y - 0.955, 0.001) * torso);
	} else {
		// Puño y cinturilla con costura doble.
		seam = max(seam, line(abs(p.x) - 0.655, 0.0012));
		seam = max(seam, line(p.y - (part == 2 ? 0.945 : 0.93), 0.0012) * torso);
	}
	if (part == 2) {
		float edge = 0.034 + 0.05 * smoothstep(0.9, 1.45, p.y);
		float zip = line(abs(p.x) - edge - 0.006, 0.0035) * front * torso;
		col = mix(col, vec3(0.45, 0.44, 0.42), zip * 0.8);
		metal = zip * 0.6;
		vec2 pocket = vec2(abs(p.x) - 0.125 + (p.y - 1.05) * 0.35, p.y - 1.05);
		seam = max(seam, inside(box(pocket, vec2(0.004, 0.065))) * front * torso);
		float rib = step(p.y, 0.945) * torso + step(0.655, abs(p.x));
		col *= mix(1.0, 0.72 + 0.12 * sin((p.y * sleeve + p.x * torso + p.z) * 900.0), min(rib, 1.0));
	} else if (part == 1 || part == 10) {
		seam = max(seam, line(abs(p.x) - 0.017, 0.001) * front * torso);
		float button = inside(length(vec2(p.x, mod(p.y, 0.085) - 0.042)) - 0.0045) * front * torso;
		col = mix(col, vec3(0.4, 0.38, 0.34), button);
		vec2 q = vec2(abs(p.x) - 0.088, p.y - 1.29);
		float pocket = box(q, vec2(0.042, 0.05));
		seam = max(seam, line(pocket, 0.001) * front * torso);
		seam = max(seam, line(q.y - 0.024, 0.001) * inside(pocket) * front);
	}
	rough = 0.92;
	return col * (1.0 - 0.55 * seam);
}

vec3 paint_uniform(vec3 col, vec3 p, float front, inout float rough, inout float metal) {
	// Hombreras, parche de brazo y placa.
	float strap = inside(box(vec2(abs(p.x) - 0.15, p.z + 0.05), vec2(0.045, 0.02))) * step(1.45, p.y);
	col = mix(col, col * 0.6, strap);
	float patch_d = length(vec2((abs(p.x) - 0.31) * 0.9, p.z + 0.07)) - 0.034;
	float patch_on = inside(patch_d) * step(1.45, p.y);
	col = mix(col, mix(vec3(0.75, 0.56, 0.16), c_extra, step(patch_d, -0.007)), patch_on);
	float badge = inside(star(vec2(p.x - 0.088, p.y - 1.375), 0.026)) * front;
	col = mix(col, vec3(0.83, 0.66, 0.28), badge);
	rough = mix(rough, 0.35, badge);
	metal = max(metal, badge * 0.8);
	return col;
}

vec3 paint_pants(vec3 col, vec3 p, float front, inout float rough, inout float metal) {
	float lx = abs(p.x);
	float seam = line(p.z + 0.045, 0.0013) * step(p.y, 0.95);
	seam = max(seam, line(p.y - 0.045, 0.0012));
	seam = max(seam, line(p.y - 0.985, 0.0012));
	vec2 q = vec2(lx - 0.1, p.y - 0.95);
	seam = max(seam, line(length(q - vec2(0.05, 0.035)) - 0.075, 0.0012) * front * step(p.y, 0.985));
	seam = max(seam, line(p.x, 0.0014) * step(0.86, p.y));
	float back_pocket = box(vec2(lx - 0.09, p.y - 0.885), vec2(0.045, 0.05));
	seam = max(seam, line(back_pocket, 0.0013) * (1.0 - front));
	// Mezclilla gastada en muslo y rodilla.
	float worn = smoothstep(0.075, 0.0, abs(lx - 0.114)) * front
		* (smoothstep(0.35, 0.55, p.y) * smoothstep(0.85, 0.65, p.y));
	col *= 1.0 + 0.45 * worn * (0.7 + 0.6 * noise(p.xy * vec2(30.0, 9.0)));
	col *= 0.93 + 0.14 * noise(vec2(p.x + p.z, p.y) * 260.0);
	col = mix(col, col * 0.5 + vec3(0.03, 0.022, 0.01), seam);
	// Cinturón con hebilla.
	float belt = step(0.988, p.y) * step(p.y, 1.024);
	col = mix(col, vec3(0.05, 0.032, 0.022), belt);
	float buckle = inside(abs(box(vec2(p.x, p.y - 1.006), vec2(0.017, 0.012))) - 0.003) * front;
	col = mix(col, vec3(0.7, 0.68, 0.62), buckle);
	metal = buckle * 0.9;
	rough = mix(mix(0.95, 0.5, belt), 0.3, buckle);
	return col;
}

vec3 paint_shoes(vec3 col, vec3 p, inout float rough) {
	float lx = abs(p.x) - 0.114;
	vec3 rubber = mix(vec3(0.62, 0.6, 0.56), col * 0.6, step(dot(c_shoes, vec3(1.0)), 0.12));
	float sole = step(p.y, 0.022);
	float toe = inside(length(vec2(lx, p.z - 0.15)) - 0.062) * step(p.y, 0.075);
	col = mix(col, col * 0.72, toe);
	float lace_zone = inside(abs(lx) - 0.022) * step(0.0, p.z) * step(p.z, 0.085);
	float lace = line(mod(p.z, 0.017) - 0.0085, 0.003) * lace_zone;
	col = mix(col, col * 0.55, lace_zone);
	col = mix(col, rubber * 1.15, lace);
	float side = line(p.y - 0.045 - 0.25 * (p.z + 0.03), 0.0055) * step(0.028, abs(lx))
		* step(-0.08, p.z) * step(p.z, 0.07);
	col = mix(col, rubber, side * 0.8);
	col = mix(col, rubber * (0.8 + 0.2 * step(0.5, fract(p.z * 90.0)) * step(p.y, 0.006)), sole);
	rough = mix(0.7, 0.85, sole);
	return col;
}

vec3 paint_vest(vec3 col, vec3 p, float front) {
	float webbing = line(mod(p.y, 0.034) - 0.017, 0.005) * step(p.y, 1.23);
	float stitch = webbing * step(mod(p.x + 0.4, 0.04), 0.0025);
	col = mix(col, col * 1.6, webbing);
	col = mix(col, col * 0.4, stitch);
	float dir = front > 0.5 ? 1.0 : -1.0;
	vec2 uv = vec2(0.5 + dir * p.x / 0.26, (1.352 - p.y) / 0.056);
	if (abs(uv.x - 0.5) < 0.5 && abs(uv.y - 0.5) < 0.5) {
		col = mix(col, vec3(0.82), textureLod(letrero, uv, 0.0).r);
	}
	return col;
}

void fragment() {
	vec3 col = c_top;
	float rough = 0.9;
	float metal = 0.0;
	float height = 0.0;
	float front = step(-0.03, rest.z);
	if (part <= 2 || part == 10) {
		col = paint_top(c_top, rest, front, rough, metal);
		if (part == 10) {
			col = paint_uniform(col, rest, front, rough, metal);
		}
		height = folds(rest);
	} else if (part == 3) {
		col = c_inner;
		height = folds(rest);
	} else if (part == 4) {
		col = paint_pants(c_pants, rest, front, rough, metal);
		height = folds(rest);
	} else if (part == 5) {
		col = paint_shoes(c_shoes, rest, rough);
	} else if (part == 6) {
		// Mechones: vetas finas que bajan desde la coronilla.
		float a = atan(rest.x, rest.z + 0.02);
		float strand = noise(vec2(a * 34.0, rest.y * 16.0)) * 0.6 + noise(vec2(a * 90.0, rest.y * 30.0)) * 0.4;
		col = c_hair * (0.55 + 0.95 * strand);
		height = strand * 0.007;
		rough = 0.62;
	} else if (part == 7) {
		col = c_shoes * 0.45;
		rough = 0.5;
	} else if (part == 8) {
		col = vec3(0.7, 0.6, 0.35);
		metal = 0.8;
		rough = 0.35;
	} else if (part == 9) {
		col = paint_vest(c_extra * 0.55, rest, front);
		height = folds(rest) * 0.4;
	} else {
		col = c_extra * (0.9 + 0.2 * noise(rest.xz * 120.0));
		rough = 0.95;
	}
	// Manda la normal suave y no la cara: un pliegue vuelto del revés no se
	// ve negro y solo se oscurece el interior de verdad (bajos, cuello, puños).
	vec3 outward = FRONT_FACING ? NORMAL : -NORMAL;
	bool inside_out = dot(outward, VIEW) < -0.25;
	NORMAL = inside_out ? -outward : outward;
	if (inside_out) {
		col *= 0.45;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
	// Relieve por derivadas; de lejos no se nota y se omite.
	if (VERTEX.z > -14.0) {
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
		NORMAL = normalize(max(abs(det), 0.3 * length(dx) * length(dy)) * NORMAL - grad);
	}
}
