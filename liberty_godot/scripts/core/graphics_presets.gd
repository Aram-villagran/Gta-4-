extends RefCounted
## Tabla de calidad gráfica y su persistencia en user://graphics.cfg.
## "alta" reproduce los valores de project.godot y district_01.tscn (FSR 1.0 al
## 75 % + SMAA, sol en 2 cortes a 55 m con filtro suave muy bajo). Objetivo: 75
## FPS estables en iGPU AMD integrada sin perder legibilidad de carriles ni
## vehículos. "media" y "baja" conservan todo el contenido visible y recortan
## resolución interna, niebla volumétrica y sombras.
## Medido en iGPU Ryzen 7730U a 720p: FSR 2.2 al 80 % cuesta ~6 ms de GPU más
## que FSR 1.0 (19 frente a 13 ms), así que FSR 2.2 queda fuera de los presets.

const PATH := "user://graphics.cfg"
const DEFAULT := "media"
const IDS: Array[String] = ["baja", "media", "alta"]

## scale = resolución interna que FSR 1.0 reescala; smaa = antialias de pantalla
## (FSR 1.0 no lo trae); lod = umbral de malla; shadow_mode = cortes del sol/luna;
## shadow_filter = filtro suave direccional (0 duro, 1 muy bajo). Sombras a 55 m y
## filtro 1 ahorran ~0.9 y ~0.8 ms de GPU (A/B intercalado en la 7730U).
## sun_angle = tamaño angular del sol/luna: mayor que 0 activa PCSS (más muestras de
## sombra por píxel) y anula shadow_filter; 0 la desactiva y quita el disco solar.
## A/B a 1920x1055: quitar SMAA -1.49 ms, scale 0.75->0.67 (píxeles x0.798)
## -1.24 ms y niebla volumétrica 48³ -0.62 ms; juntos -3.32 ms -> p50 13.31 ms.
## "media" pasa de 0.67 a 0.62 (píxeles x0.856) para acercar el p95 a 13.33 ms, y
## "baja" a 0.58 para seguir siendo la más ligera. Sin A/B todavía.
const PRESETS := {
	"baja": {
		"scale": 0.55, "lod": 1.75, "volumetric": false, "fog": true, "glow": true,
		"ssao": false, "ssil": false, "sdfgi": false, "fsr": false, "shadow_mode": 1,
		"shadow_distance": 90.0, "shadow_filter": 1, "sun_angle": 0.0, "far": 14000.0,
	},
	# Gráfica integrada (Radeon Graphics del Ryzen 7 7730U): 6.2 ms de GPU a 1080p.
	# SSIL (+2.5 ms) y SDFGI (+1.6 a +4 ms) no caben: los suplen la oclusión horneada
	# en vértices y la luz del cielo HDR.
	"media": {
		"scale": 0.67, "lod": 1.0, "volumetric": false, "fog": true, "glow": true,
		"ssao": true, "ssil": false, "sdfgi": false, "fsr": false, "shadow_mode": 2,
		"shadow_distance": 130.0, "shadow_filter": 1, "sun_angle": 0.0, "far": 14000.0,
	},
	# Gráfica dedicada: todos los efectos.
	"alta": {
		"scale": 1.0, "lod": 1.0, "volumetric": true, "fog": true, "glow": true,
		"ssao": true, "ssil": true, "sdfgi": true, "fsr": true, "shadow_mode": 2,
		"shadow_distance": 130.0, "shadow_filter": 3, "sun_angle": 0.5, "far": 14000.0,
	},
}


## Preset vigente, para quien recorta contenido en vez de resolución.
static var current := DEFAULT


static func load_id() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return automatic()
	var id := str(cfg.get_value("graphics", "preset", automatic()))
	return id if PRESETS.has(id) else automatic()


static func save_id(id: String) -> void:
	if not PRESETS.has(id):
		return
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("graphics", "preset", id)
	cfg.save(PATH)


## Aplica el preset en caliente. Todo es opcional: si falta la escena, el
## entorno o la cámara (herramientas, arranques raros), se omite esa parte.
## No toca densidades de niebla ni energía/sombra on-off de sol y luna:
## las escribe DayNight cuando cambia la hora.
static func apply(tree: SceneTree, viewport: Viewport, id: String) -> void:
	current = id if PRESETS.has(id) else DEFAULT
	var preset: Dictionary = PRESETS[current]
	if viewport != null:
		viewport.scaling_3d_scale = preset.scale
		viewport.scaling_3d_mode = (Viewport.SCALING_3D_MODE_FSR if preset.fsr
				else Viewport.SCALING_3D_MODE_BILINEAR)
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		viewport.use_taa = false
		viewport.mesh_lod_threshold = preset.lod
		var camera := viewport.get_camera_3d()
		if camera != null:
			camera.far = preset.far
	RenderingServer.directional_soft_shadow_filter_set_quality(preset.shadow_filter)
	if tree == null:
		return
	var world := tree.get_first_node_in_group("world_environment") as WorldEnvironment
	if world != null and world.environment != null:
		var env: Environment = world.environment
		env.volumetric_fog_enabled = preset.volumetric
		env.fog_enabled = preset.fog
		env.glow_enabled = preset.glow
		env.ssr_enabled = false
		_apply_indirect(env, preset)
	for group in ["sun", "moon"]:
		var light := tree.get_first_node_in_group(group) as DirectionalLight3D
		if light != null:
			light.directional_shadow_mode = preset.shadow_mode
			light.directional_shadow_max_distance = preset.shadow_distance
			light.light_angular_distance = preset.sun_angle


## Preset que corresponde a esta gráfica si nadie ha elegido otro en el menú.
static func automatic() -> String:
	var kind := RenderingServer.get_video_adapter_type()
	return "alta" if kind == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else "media"


static func _apply_indirect(env: Environment, preset: Dictionary) -> void:
	env.ssao_enabled = preset.ssao
	env.ssil_enabled = preset.ssil
	env.sdfgi_enabled = preset.sdfgi
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.4
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 0.4
	env.sdfgi_use_occlusion = true
	RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(
			RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 50.0, 300.0)
