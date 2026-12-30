shader_type sky;
// Funde tres panoramas HDR (día, ocaso, noche) según la hora. Los pasos los marca
// corridor_sky.gd: cada cambio de uniforme obliga a rehacer la radiancia.

uniform sampler2D day_map : source_color, filter_linear, repeat_enable, hint_default_black;
uniform sampler2D dusk_map : source_color, filter_linear, repeat_enable, hint_default_black;
uniform sampler2D night_map : source_color, filter_linear, repeat_enable, hint_default_black;
// Giro (en vueltas) que lleva el sol de cada foto al rumbo de la luz del juego.
uniform float day_turn = 0.0;
uniform float dusk_turn = 0.0;
uniform float dusk = 0.0;
uniform float night = 0.0;
uniform float overcast = 0.0;
uniform float day_gain = 1.0;
uniform float dusk_gain = 1.0;
uniform float night_gain = 1.0;
// Rumbo del sol en planta (yaw 0.7): fijo, para no rehacer el cielo con cada paso de luz.
const vec2 SUN_AZIMUTH = vec2(0.644, 0.765);
const vec3 DUSK_WARM = vec3(1.0, 0.42, 0.14);
const vec3 NIGHT_BLUE = vec3(0.012, 0.02, 0.045);
const vec3 CITY_GLOW = vec3(0.055, 0.034, 0.02);
uniform vec3 haze : source_color = vec3(0.78, 0.74, 0.68);

vec3 panorama(sampler2D map, vec2 uv, float turn) {
	// Tope: el disco solar (15 000 nits) llenaría de chispas la radiancia y el resplandor.
	return min(textureLod(map, vec2(uv.x + turn, uv.y), 0.0).rgb, vec3(24.0));
}

void sky() {
	vec3 color = vec3(0.0);
	float day = clamp(1.0 - dusk - night, 0.0, 1.0);
	if (day > 0.001) {
		color += panorama(day_map, SKY_COORDS, day_turn) * day * day_gain;
	}
	if (dusk > 0.001) {
		vec3 base = panorama(dusk_map, SKY_COORDS, dusk_turn) * vec3(1.05, 0.9, 0.82);
		float facing = 0.5 + 0.5 * dot(normalize(EYEDIR.xz + vec2(1e-5)), SUN_AZIMUTH);
		float band = exp(-abs(EYEDIR.y) * 5.5);
		color += (base * dusk_gain + DUSK_WARM * band * (0.12 + 0.75 * facing * facing * facing)) * dusk;
	}
	if (night > 0.001) {
		vec3 stars = panorama(night_map, SKY_COORDS, 0.0) * night_gain * smoothstep(0.08, 0.6, EYEDIR.y);
		color += (stars + NIGHT_BLUE + CITY_GLOW * exp(-abs(EYEDIR.y) * 7.0)) * night;
	}
	// Polvo del desierto pegado al horizonte: funde el cielo con la niebla de distancia.
	float low = exp(-abs(EYEDIR.y) * 14.0);
	float light = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color = mix(color, haze * light * 1.05, low * 0.45 * (1.0 - night) * (1.0 - 0.7 * dusk));
	color = mix(color, vec3(light) * 0.75, overcast);
	COLOR = color;
}
