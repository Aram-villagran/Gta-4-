extends RefCounted
## Tabla de calidad gráfica y su persistencia en user://graphics.cfg.
## "alta" reproduce exactamente los valores de district_01.tscn: es el aspecto
## de siempre. "media" y "baja" conservan todo el contenido visible y recortan
## resolución interna, niebla volumétrica y calidad de sombras.

const PATH := "user://graphics.cfg"
const DEFAULT := "alta"
const IDS: Array[String] = ["baja", "media", "alta"]

## scale = resolución interna; fxaa = suavizado barato que compensa el escalado;
## lod = umbral de malla; shadow_mode = reparto de sombras direccionales.
const PRESETS := {
	"baja": {
		"scale": 0.70, "fxaa": true, "lod": 1.75, "volumetric": false,
		"fog": true, "glow": true, "ssao": false, "shadow_mode": 0,
		"shadow_distance": 50.0, "far": 240.0,
	},
	"media": {
		"scale": 0.85, "fxaa": true, "lod": 1.25, "volumetric": true,
		"fog": true, "glow": true, "ssao": false, "shadow_mode": 1,
		"shadow_distance": 70.0, "far": 320.0,
	},
	"alta": {
		"scale": 1.0, "fxaa": false, "lod": 1.0, "volumetric": true,
		"fog": true, "glow": true, "ssao": false, "shadow_mode": 2,
		"shadow_distance": 100.0, "far": 400.0,
	},
}


static func load_id() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return DEFAULT
	var id := str(cfg.get_value("graphics", "preset", DEFAULT))
	return id if PRESETS.has(id) else DEFAULT


static func save_id(id: String) -> void:
	if not PRESETS.has(id):
		return
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("graphics", "preset", id)
	cfg.save(PATH)


## Aplica el preset en caliente. Todo es opcional: si falta la escena, el
## entorno o la cámara (herramientas, arranques raros), se omite esa parte.
## No toca SSR (lo gobierna WetLook), ni densidades de niebla ni luces
## (las reescribe DayNight cada frame).
static func apply(tree: SceneTree, viewport: Viewport, id: String) -> void:
	var preset: Dictionary = PRESETS.get(id, PRESETS[DEFAULT])
	if viewport != null:
		viewport.scaling_3d_scale = preset.scale
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if preset.fxaa \
			else Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.mesh_lod_threshold = preset.lod
		var camera := viewport.get_camera_3d()
		if camera != null:
			camera.far = preset.far
	if tree == null:
		return
	var world := tree.get_first_node_in_group("world_environment") as WorldEnvironment
	if world != null and world.environment != null:
		var env: Environment = world.environment
		env.volumetric_fog_enabled = preset.volumetric
		env.fog_enabled = preset.fog
		env.glow_enabled = preset.glow
		env.ssao_enabled = preset.ssao
	for group in ["sun", "moon"]:
		var light := tree.get_first_node_in_group(group) as DirectionalLight3D
		if light != null:
			light.directional_shadow_mode = preset.shadow_mode
			light.directional_shadow_max_distance = preset.shadow_distance
