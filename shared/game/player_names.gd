class_name PlayerNames
extends RefCounted
## Rules for the names that human players choose at the start of a game.

enum Problem { EMPTY, TOO_LONG, DUPLICATE }

const MAX_LENGTH: int = 9


## Trims the name and collapses repeated spaces.
static func normalize(raw: String) -> String:
	return " ".join(raw.strip_edges().split(" ", false))


## Returns the first problem as {"index": int, "problem": Problem}, or an empty dictionary if all names are fine.
## Names are compared case-insensitively, so "Anna" and "anna" clash.
static func validate(names: Array[String]) -> Dictionary:
	var seen := {}
	for i in names.size():
		var name := normalize(names[i])
		if name.is_empty():
			return {"index": i, "problem": Problem.EMPTY}
		if name.length() > MAX_LENGTH:
			return {"index": i, "problem": Problem.TOO_LONG}
		var key := name.to_lower()
		if seen.has(key):
			return {"index": i, "problem": Problem.DUPLICATE}
		seen[key] = true
	return {}
