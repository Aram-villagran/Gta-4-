shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// Lámina de agua de la presa y del río: opaca y turbia, con rizo analítico de cuatro
// ondas. El reflejo sale del cielo del entorno, sin SSR ni lectura de pantalla.

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ripple(vec2 p, vec2 dir, float len, float speed) {
	return dir * cos(dot(p, dir) * 6.2832 / len + TIME * speed);
}

void fragment() {
	vec2 p = v_world.xz;
	vec2 slope = ripple(p, vec2(0.80, 0.60), 3.1, 1.3) + ripple(p, vec2(-0.45, 0.89), 1.9, 1.8)
		+ ripple(p, vec2(0.97, -0.24), 1.1, 2.3) + ripple(p, vec2(-0.71, -0.70), 0.63, 3.1);
	// A lo lejos el rizo es menor que un píxel: se aplana para no centellear.
	slope *= 0.028 * exp(length(v_world - CAMERA_POSITION_WORLD) * -0.012);
	NORMAL = normalize((VIEW_MATRIX * vec4(-slope.x, 1.0, -slope.y, 0.0)).xyz);
	ALBEDO = vec3(0.045, 0.062, 0.050);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
}
