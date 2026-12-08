class_name VariantTable
extends RefCounted

const COLS := 6
const ROWS := 2

static func count() -> int:
	return COLS * ROWS

static func get_variant(index: int) -> Dictionary:
	var kind := 0 if index < COLS else 1
	var col := index % COLS
	var f := float(col) / float(COLS - 1)
	if kind == 0:
		var r := 0.100 + 0.018 * float(col)
		return {"kind": kind, "r": r, "h": r * (0.66 + 0.12 * f), "n": 1.30 + 0.08 * float(col), "c": 0.06 + 0.02 * float(col)}
	var r2 := 0.130 + 0.012 * float(col)
	return {"kind": kind, "r": r2, "h": r2 * (0.95 + 0.20 * f), "n": 2.10 + 0.12 * float(col), "c": 0.08 + 0.02 * float(col)}
