class_name Deck
extends RefCounted
## 32-card Skat deck. Pass a seeded RNG for deterministic shuffles.

var _cards: Array[Card] = []


func _init() -> void:
	reset()


func reset() -> void:
	_cards.clear()
	for id in Card.CARD_COUNT:
		_cards.append(Card.from_id(id))


func shuffle(rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	# Fisher-Yates, so the result depends only on the RNG sequence.
	for i in range(_cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := _cards[i]
		_cards[i] = _cards[j]
		_cards[j] = tmp


func draw() -> Card:
	assert(not _cards.is_empty(), "Deck is empty")
	return _cards.pop_back()


func size() -> int:
	return _cards.size()
