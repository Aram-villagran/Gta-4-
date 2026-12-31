extends RefCounted
## Frase corta que suelta un vecino según el barrio, el vehículo del jugador y lo
## que acaba de pasar. Tablas constantes y elección O(1) sin azar: el turno
## recorre las frases del barrio y las del vehículo, y nunca repite la última.

enum Event { CRASH, FAST_CAR, CHASE, NIGHT, RAIN, GREETING }
enum Ride { FOOT, SEDAN, SUV, SPORT, CARGO }

## vehicle_class de los coches del juego -> tipo que reconoce la gente.
const RIDES := {
	"suv": Ride.SUV, "suv_family": Ride.SUV,
	"sports": Ride.SPORT, "aston_gt": Ride.SPORT, "super_exotic": Ride.SPORT,
	"truck": Ride.CARGO, "tow": Ride.CARGO, "van_cargo": Ride.CARGO,
}
const BY_DISTRICT := {
	Event.CRASH: {
		&"centro": ["¡Uy, eso sonó caro!", "Ya se armó el embotellamiento, ni modo."],
		&"residencial": ["¡Ay, qué susto me pegó!", "¡Cuidado, que aquí viven familias!"],
		&"industrial": ["Eso lo endereza el maestro en una tarde.", "¡Se oyó hasta la nave!"],
		&"puerto": ["¡Sonó como contenedor cayendo!", "¡Órale, qué trancazo!"]},
	Event.FAST_CAR: {
		&"centro": ["¡Bájele, que hay gente cruzando!", "¿Cuál es la prisa, joven?"],
		&"residencial": ["¡Despacio, que andan niños jugando!", "¡Esta calle no es pista!"],
		&"industrial": ["¡Aguas, que salen camiones!", "¡Con calma, compa, la chamba no se va!"],
		&"puerto": ["¡Frénele, que ahí está el muelle!", "¡Se nos va a ir al agua!"]},
	Event.CHASE: {
		&"centro": ["¡Ahí viene la patrulla, háganse a un lado!", "Otra vez las sirenas, qué día."],
		&"residencial": ["¡Métanse a la casa, ya!", "¿Y ahora a quién buscan?"],
		&"industrial": ["¡Cierren el portón, viene la patrulla!", "Yo mejor ni me asomo."],
		&"puerto": ["¡Ya cerraron la salida del muelle!", "Eso va para largo, compadre."]},
	Event.NIGHT: {
		&"centro": ["Ya se prendieron las luces, qué bonito.", "Se hizo tarde, ahí viene el último camión."],
		&"residencial": ["Ya es hora de cenar, ¿no?", "Qué fresca se puso la noche."],
		&"industrial": ["Nos tocó el turno de noche.", "Un cafecito y seguimos."],
		&"puerto": ["De noche huele más a mar.", "Qué tranquila se ve la bahía."]},
	Event.RAIN: {
		&"centro": ["¡Se soltó el aguacero!", "Y yo sin paraguas, claro."],
		&"residencial": ["¡Corran por la ropa del tendedero!", "Con esta agua se antoja un chocolatito."],
		&"industrial": ["¡Tapen las piezas, que se mojan!", "Con el piso así, ni quién frene."],
		&"puerto": ["Ya se picó el mar, ni salgan.", "Esta lluvia trae norte."]},
	Event.GREETING: {
		&"centro": ["¿Qué tal, cómo le va?", "Pásele, aquí hay lugar."],
		&"residencial": ["Buenas, ¿cómo están en su casa?", "¿Qué hay? Por aquí todo tranquilo."],
		&"industrial": ["¿Qué onda? Aquí, dándole.", "Si su coche suena raro, tráigalo."],
		&"puerto": ["¿Qué hay? Llegó carga nueva.", "Buenas. ¿Viene por el pescado?"]},
}
## Frases sobre el vehículo. A pie, o si el suceso no va con él, solo cuenta el barrio.
const BY_RIDE := {
	Event.CRASH: {
		Ride.SEDAN: ["Pobre carrito, venía bien cuidado."],
		Ride.SUV: ["Tamaña camioneta y ni así la libró."],
		Ride.SPORT: ["Tan bonito el deportivo y mírelo ahora."],
		Ride.CARGO: ["¡Aguas con la carga!"]},
	Event.FAST_CAR: {
		Ride.SEDAN: ["¡Ese carrito trae prisa!"],
		Ride.SUV: ["¡Esa camioneta no es de carreras!"],
		Ride.SPORT: ["¡Mira nomás cómo suena ese motor!"],
		Ride.CARGO: ["¡Así no llega entera la carga!"]},
	Event.CHASE: {
		Ride.SEDAN: ["¿Todo eso por un carrito?"],
		Ride.SUV: ["¡Van siguiendo a esa camioneta!"],
		Ride.SPORT: ["A ese no lo alcanzan ni de bajada."],
		Ride.CARGO: ["¿Adónde cree que va con esa carga?"]},
}


## Tipo de vehículo que lleva el jugador, con null a pie.
static func ride_of(vehicle: Node) -> int:
	if vehicle == null:
		return Ride.FOOT
	return RIDES.get(str(vehicle.get(&"vehicle_class")), Ride.SEDAN)


static func pick(district: StringName, ride: int, event: int, turn: int, last: String) -> String:
	# Una zona sin frases propias (la carretera) usa las de residencial.
	var lines: Dictionary = BY_DISTRICT[event]
	var local: Array = lines.get(district, lines[&"residencial"])
	var about: Array = BY_RIDE.get(event, {}).get(ride, [])
	var count := local.size() + about.size()
	var line := _line(local, about, posmod(turn, count))
	return line if line != last else _line(local, about, posmod(turn + 1, count))


static func _line(local: Array, about: Array, index: int) -> String:
	return local[index] if index < local.size() else about[index - local.size()]
