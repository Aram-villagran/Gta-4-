extends Node
## Autoload para el dinero del jugador (cash recogido en la calle).
## Autoload: Project Settings → Autoload → GlobalMoney

signal money_changed(total: int)

var money: int = 100


func _ready() -> void:
	GlobalSignals.player_money_pickup.connect(_on_pickup)


func _on_pickup(_position: Vector3, amount: int) -> void:
	add(amount)


func add(amount: int) -> void:
	money += amount
	emit_signal("money_changed", money)


func spend(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	emit_signal("money_changed", money)
	return true


func can_afford(amount: int) -> bool:
	return money >= amount