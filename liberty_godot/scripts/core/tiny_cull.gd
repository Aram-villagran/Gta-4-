extends RefCounted
## Pone a cada pieza suelta la distancia a la que mide unos 8 píxeles a 1080p: de ahí en
## adelante el motor la descarta sin gastar script. Respeta los límites más cortos que ya haya.

const RATIO := 0.01
const LONGEST := 700.0


static func apply(branch: Node) -> int:
	var count := 0
	for item: GeometryInstance3D in branch.find_children("*", "GeometryInstance3D", true, false):
		var size := (item.global_basis * item.get_aabb().size).length()
		var reach := size / RATIO
		if size <= 0.0 or reach > LONGEST or item.visibility_range_begin > 0.0:
			continue
		if item.visibility_range_end <= 0.0 or item.visibility_range_end > reach:
			item.visibility_range_end = reach
			count += 1
	return count
