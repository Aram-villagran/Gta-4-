extends RefCounted
## Cara delantera o trasera de la carrocería: una rejilla que respeta el borde
## de la última estación y reparte faros, parrilla, defensa y lunas según las
## letras de BodyShapes.

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const COLORS := {
	"P": BodySink.PAINT, "G": BodySink.GRILLE, "H": BodySink.HEAD, "T": BodySink.TAIL,
	"R": BodySink.REVERSE, "B": BodySink.TRIM, "W": BodySink.GLASS, "M": BodySink.METAL,
	"D": BodySink.DARK,
}
const BULGE := 0.07


static func color_of(letter: String, side: float) -> Color:
	if letter == "I":
		return BodySink.RIGHT if side > 0.0 else BodySink.LEFT
	return COLORS[letter]


static func append(sink: BodySink, profile: BezierBodyProfile, ring: PackedVector3Array,
		facing: float) -> void:
	var layout: Dictionary = profile.shape["front" if facing < 0.0 else "rear"]
	var levels := _levels(ring)
	var cols: Array = layout["cols"]
	for row in levels.size() - 1:
		var letters: String = layout["rows"][levels.size() - 2 - row]
		for col in cols.size() - 1:
			for side: float in [-1.0, 1.0]:
				var points := PackedVector3Array()
				var normals := PackedVector3Array()
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var x: float = cols[col + corner.x]
					points.append(_place(ring, levels[row + corner.y], x * side, facing, row + corner.y))
					normals.append(Vector3(x * side * 0.55, 0.0, facing).normalized())
				sink.quad(points, normals, color_of(letters.substr(col, 1), side))


## Alturas: valance, defensa, banda de faros, labio, luna trasera y techo.
static func _levels(ring: PackedVector3Array) -> PackedFloat32Array:
	var low := ring[0].y
	var lamp := ring[2].y
	var shoulder := ring[3].y
	var top := ring[7].y
	return PackedFloat32Array([low, lerpf(low, lamp, 0.42), lamp, shoulder,
		lerpf(shoulder, top, 0.22), lerpf(shoulder, top, 0.84), top])


static func _place(ring: PackedVector3Array, y: float, x: float, facing: float,
		level: int) -> Vector3:
	var width := ring[7].x
	for i in 7:
		if y <= ring[i + 1].y:
			var span := maxf(ring[i + 1].y - ring[i].y, 0.0001)
			width = lerpf(ring[i].x, ring[i + 1].x, clampf((y - ring[i].y) / span, 0.0, 1.0))
			break
	# La defensa sale más que el labio; en la esquina todo coincide con el costado.
	var out: float = [0.6, 1.0, 1.0, 0.6, 0.35, 0.1, 0.0][level]
	var crown := (ring[9].y - ring[7].y) * (1.0 - x * x) if level == 6 else 0.0
	return Vector3(width * x, y + crown, ring[0].z + facing * BULGE * out * (1.0 - x * x))
