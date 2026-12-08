extends Node
## Gestor del nivel de búsqueda policial (1-6 estrellas) y sistema de enfriamiento.
## Autoload: Project Settings → Autoload → WantedManager

const MAX_STARS := 6
const DECAY_TIME := 60.0  # segundos para bajar una estrella sin ser visto
const CRIME_VALUES := {
	"civilian_killed": 2,
	"shots_fired": 1,
	"vehicle_stolen": 1,
	"vehicle_destroyed": 2,
	"police_shot": 3
}

var stars: int = 0
var _decay_timer: float = 0.0
var _player_dead := false


func _ready() -> void:
	GlobalSignals.civilian_killed.connect(_on_civilian_killed)


func _process(delta: float) -> void:
	# Morir borra la búsqueda una sola vez: la reaparición es limpia.
	if GlobalSignals.is_player_dead:
		if not _player_dead:
			_player_dead = true
			clear_wanted()
		return
	_player_dead = false
	if stars <= 0:
		return
	_decay_timer += delta
	if _decay_timer >= DECAY_TIME:
		_decay_timer = 0.0
		_lower_star()


func add_crime(crime_type: String) -> void:
	if not CRIME_VALUES.has(crime_type):
		return
	var value: int = CRIME_VALUES[crime_type]
	set_stars(stars + value)


func set_stars(level: int) -> void:
	var new_level := clampi(level, 0, MAX_STARS)
	# Un cadáver no está buscado: ningún testigo tardío reabre el caso antes
	# de reaparecer. player_controller pone is_player_dead a true al morir.
	if GlobalSignals.is_player_dead:
		new_level = 0
	if new_level == stars:
		return
	stars = new_level
	_decay_timer = 0.0
	GlobalSignals.emit_wanted_level_changed(stars)


func _lower_star() -> void:
	if stars > 0:
		set_stars(stars - 1)


func _on_civilian_killed(_killer) -> void:
	add_crime("civilian_killed")


func clear_wanted() -> void:
	set_stars(0)


func get_stars() -> int:
	return stars