extends SceneTree
## Compila una lista de scripts con los autoloads del proyecto ya registrados.
## Uso: godot --headless --path . -s res://tools/script_probe.gd -- ruta1.gd ...
## Los autoloads no existen al construir el SceneTree, así que la carga se pospone
## al primer fotograma. `--check-only` no sirve: compila antes de los autoloads.

var _checked := false


func _process(_delta: float) -> bool:
	if _checked:
		return false
	_checked = true
	var failed := 0
	for path in OS.get_cmdline_user_args():
		var script = load(path)
		if script == null or not script.can_instantiate():
			print("FALLO ", path)
			failed += 1
		else:
			print("OK ", path)
	quit(1 if failed > 0 else 0)
	return true
