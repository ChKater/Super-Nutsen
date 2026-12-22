extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_names.gd

var _failures: int = 0


func _init() -> void:
	_test_bot_names()
	_test_exclusion()
	_test_validation()
	if _failures == 0:
		print("test_names: OK")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _test_bot_names() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value in 200:
		rng.seed = seed_value
		var count := seed_value % (BotNames.NAMES.size() + 1)
		var names := BotNames.pick(count, rng)
		_check(names.size() == count, "seed %d: %d names requested, got %d" % [seed_value, count, names.size()])
		var seen := {}
		for name in names:
			_check(name in BotNames.NAMES, "'%s' is not from the list" % name)
			_check(not seen.has(name), "seed %d: duplicate name '%s'" % [seed_value, name])
			seen[name] = true
	rng.seed = 7
	var first := BotNames.pick(5, rng)
	rng.seed = 7
	_check(first == BotNames.pick(5, rng), "same seed gives the same names")
	var varied := {}
	for seed_value in 50:
		rng.seed = seed_value
		varied[",".join(BotNames.pick(5, rng))] = true
	_check(varied.size() > 10, "names vary between seeds")


func _test_exclusion() -> void:
	var rng := RandomNumberGenerator.new()
	var exclude: Array[String] = ["vex", "TARIN", "Anna"]
	for seed_value in 100:
		rng.seed = seed_value
		var names := BotNames.pick(5, rng, exclude)
		_check(not ("Vex" in names) and not ("Tarin" in names), "seed %d picked an excluded name" % seed_value)
	rng.seed = 1
	_check(BotNames.pick(BotNames.NAMES.size() - 2, rng, exclude).size() == BotNames.NAMES.size() - 2, "all remaining names can be used")


func _validate(names: Array[String]) -> Dictionary:
	return PlayerNames.validate(names)


func _test_validation() -> void:
	_check(PlayerNames.normalize("  Anna   Lena ") == "Anna Lena", "normalize trims and collapses spaces")
	_check(_validate(["Anna", "Ben"]).is_empty(), "two good names")
	_check(_validate(["Anna", "   "]) == {"index": 1, "problem": PlayerNames.Problem.EMPTY}, "empty name")
	_check(_validate(["Anna", "anna"]) == {"index": 1, "problem": PlayerNames.Problem.DUPLICATE}, "duplicate ignores case")
	_check(_validate(["Anna", " Anna "]) == {"index": 1, "problem": PlayerNames.Problem.DUPLICATE}, "duplicate ignores spaces")
	_check(_validate(["Annabellaxx"]) == {"index": 0, "problem": PlayerNames.Problem.TOO_LONG}, "too long")
	_check(_validate(["Annabella"]).is_empty(), "exactly the maximum length is fine")
