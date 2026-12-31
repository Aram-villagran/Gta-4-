shader_type canvas_item;
// Recorta el mapa en círculo sin copiar la pantalla: más barato que clip_children.

uniform vec2 center = vec2(0.0);
uniform float radius = 80.0;
varying vec2 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	COLOR.a *= 1.0 - smoothstep(radius - 1.0, radius, distance(spot, center));
}
