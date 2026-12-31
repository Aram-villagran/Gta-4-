extends RefCounted
## Barrios de Chihuahua. La posición del predio decide a cuál pertenece y cada uno sortea
## sus propios edificios: Centro Histórico, Paseo Bolívar, colonia popular, corredor
## comercial, Periférico de la Juventud y parque industrial de la salida norte.

const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const Centro := preload("res://scripts/corridor/lots/chihuahua.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Orilla := preload("res://scripts/corridor/lots/orilla.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Retirados := preload("res://scripts/corridor/lots/chih_retirados.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")
const Vidrio := preload("res://scripts/corridor/lots/chih_vidrio.gd")

const VIVOS: Array[Color] = [Color(0.95, 0.72, 0.2), Color(0.86, 0.36, 0.26), Color(0.26, 0.6, 0.68), Color(0.52, 0.72, 0.36),
	Color(0.9, 0.52, 0.6), Color(0.58, 0.44, 0.7), Color(0.94, 0.9, 0.8), Color(0.9, 0.56, 0.24), Color(0.36, 0.52, 0.8)]


static func barrio(p: Vector3) -> StringName:
	if p.z < 4100.0:
		return &"industrial"
	if p.z < 4850.0:
		return &"moderno" if p.x < -199.0 else &"comercial"
	if p.z < 5650.0:
		return &"popular" if p.x > 449.0 or p.x < -479.0 else (&"comercial" if p.x < -209.0 else &"centro")
	if p.x > 199.0 and p.x < 451.0 and p.z < 6105.0:
		return &"bolivar"
	return &"centro" if absf(p.x) < 199.0 and p.z < 5805.0 else &"popular"


## Frente buscado de cada predio: casas angostas, naves anchas.
static func frente(p: Vector3) -> float:
	match barrio(p):
		&"industrial":
			return 36.0
		&"moderno":
			return 30.0
		&"popular":
			return 17.0
	return 27.0


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var donde := barrio(l["xf"].origin)
	var esquina: bool = l["esq_izq"] or l["esq_der"]
	var suerte := rng.randf()
	match donde:
		&"industrial":
			if l["avenida"] and suerte < 0.3:
				Centro.edificio(l, rng, 0.75)
			elif suerte < 0.62 and not esquina:
				Retirados.planea(l, rng, &"maquila")
			else:
				Orilla.edificio(l, rng, 0.9 if suerte < 0.85 else 0.7)
		&"moderno":
			if suerte < (0.55 if l["avenida"] else 0.3):
				Vidrio.planea(l, rng)
			elif suerte < 0.72 and not esquina:
				Retirados.planea(l, rng, &"plaza")
			else:
				Centro.edificio(l, rng, 0.0 if suerte < 0.88 else 0.8)
		&"comercial":
			if suerte < 0.16 and not esquina and l["avenida"]:
				Retirados.planea(l, rng, &"plaza")
			else:
				Centro.edificio(l, rng, 0.0 if suerte > 0.84 else (0.4 if suerte > 0.74 else 0.8))
		&"bolivar":
			# Las quintas con jardín dan al paseo, las calles laterales llevan casonas a paño.
			if absf(l["xf"].origin.x - 320.0) < 32.0:
				Retirados.planea(l, rng, &"quinta")
			else:
				Centro.edificio(l, rng, rng.randf_range(0.2, 0.7))
		&"popular":
			_popular(l, rng, suerte)
		_:
			Centro.edificio(l, rng, rng.randf_range(0.08, 1.0))


static func _popular(l: Dictionary, rng: RandomNumberGenerator, suerte: float) -> void:
	if l["avenida"] and suerte < 0.6:
		Centro.edificio(l, rng, 0.8)
		return
	if suerte < 0.2 and not (l["esq_izq"] or l["esq_der"]):
		Orilla.edificio(l, rng, 0.3)
		return
	var color := VIVOS[rng.randi() % VIVOS.size()]
	var otro := VIVOS[rng.randi() % VIVOS.size()]
	l["fondo"] = minf(l["fondo"], 20.0)
	l.merge({"tipo": &"vecina", "niveles": 1 + int(rng.randf() < 0.45), "pb": 3.4, "alto": 2.9})
	l["h"] = l["pb"] + (l["niveles"] - 1) * l["alto"] + rng.randf_range(1.0, 1.6)
	l["e"] = Fachada.estilo([F.Layer.STUCCO, color], [F.Layer.STUCCO, Color(0.95, 0.93, 0.88)], Color(0.9, 0.9, 0.88), otro.darkened(0.45),
		{"zocalo": [F.Layer.STUCCO, otro.darkened(0.25)]})


static func construye(f: F, l: Dictionary) -> void:
	match l.get("tipo", &"baldio"):
		&"torre":
			Vidrio.construye(f, l)
		&"maquila", &"plaza", &"quinta":
			Retirados.construye(f, l)
		&"casa", &"taller", &"nave":
			Orilla.construye(f, l)
		&"vecina":
			_vecina(f, l)
		_:
			Centro.construye(f, l)


## Casa a paño de banqueta: puerta, ventana enrejada, cortina del changarro y las
## varillas que esperan el segundo piso.
static func _vecina(f: F, l: Dictionary) -> void:
	var rng := Casco.dado(l)
	for cara: Array in Casco.calles(l):
		f.xf = cara[0]
		var ancho: float = cara[1]
		var n := maxi(2, roundi(ancho / (4.2 if cara[2] else 7.0)))
		var huecos := []
		for i in n:
			var x := (i + 0.5) * ancho / n
			var tipo: String = ["reja", "puerta", "cortina", "reja"][(i + l["semilla"]) % 4] if cara[2] else "ventana"
			var medio: float = {"puerta": 0.55, "cortina": 1.35}.get(tipo, 0.75)
			huecos.append([x - medio, x + medio, tipo])
		Vanos.planta(f, l["e"], rng, ancho, 0.0, l["pb"], 2.35, huecos)
		Casco.alzado(f, l, rng, cara, {"crujia": 4.2, "vano": 1.5, "antepecho": 0.95, "dintel": 2.2, "hoja": "corrediza", "repison": 0.08}, Remates.CORDON)
	Casco.cierra(f, l, rng)
	if rng.randf() < 0.5:
		f.xf = l["xf"]
		f.paint(F.Layer.SMOOTH, Color(0.32, 0.17, 0.1))
		for x: float in [0.4, l["ancho"] * 0.5, l["ancho"] - 0.4]:
			for z: float in [-0.5, -5.0]:
				f.tri(Vector3(x - 0.06, l["h"] - 0.5, z), Vector3(x + 0.06, l["h"] - 0.5, z), Vector3(x, l["h"] + 0.9, z))
				f.tri(Vector3(x + 0.06, l["h"] - 0.5, z), Vector3(x - 0.06, l["h"] - 0.5, z), Vector3(x, l["h"] + 0.9, z))
	f.xf = Transform3D.IDENTITY
