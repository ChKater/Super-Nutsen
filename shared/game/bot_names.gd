class_name BotNames
extends RefCounted
## Names for computer players. Every name is used at most once per game.

const NAMES: Array[String] = [
	"Tarin", "Seraia", "Tharok", "Kaelen", "Lyraia", "Aurelius",
	"Vex", "Morwen", "Malakor", "Fynn", "Sylvara", "Eldrin",
]


## Returns `count` different random names. Names in `exclude` (the humans' names, compared
## case-insensitively) are never picked. Pass a seeded RNG for reproducible results.
static func pick(count: int, rng: RandomNumberGenerator, exclude: Array[String] = []) -> Array[String]:
	var blocked := {}
	for name in exclude:
		blocked[name.to_lower()] = true
	var pool: Array[String] = []
	for name in NAMES:
		if not blocked.has(name.to_lower()):
			pool.append(name)
	assert(count >= 0 and count <= pool.size(), "Not enough bot names for %d bots" % count)
	# partial Fisher-Yates shuffle: the first `count` entries are the picks
	for i in count:
		var j := rng.randi_range(i, pool.size() - 1)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, count)
