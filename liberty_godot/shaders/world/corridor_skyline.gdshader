shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#define SKYLINE
#include "res://shaders/world/corridor_world.gdshaderinc"
