extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_cards.gd

var _failures: int = 0


func _init() -> void:
	_test_examples()
	_test_total_order()
	_test_deck()
	if _failures == 0:
		print("test_cards: OK")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _card(rank: Card.Rank, suit: Card.Suit) -> Card:
	return Card.create(rank, suit)


func _test_examples() -> void:
	var clubs_ace := _card(Card.Rank.ACE, Card.Suit.CLUBS)
	for id in Card.CARD_COUNT:
		var other := Card.from_id(id)
		if other.id != clubs_ace.id:
			_check(clubs_ace.beats(other), "Kreuz Ass sticht %s" % other)
	_check(_card(Card.Rank.TEN, Card.Suit.HEARTS).beats(_card(Card.Rank.TEN, Card.Suit.DIAMONDS)), "Herz 10 sticht Karo 10")
	_check(_card(Card.Rank.QUEEN, Card.Suit.DIAMONDS).beats(_card(Card.Rank.JACK, Card.Suit.CLUBS)), "Karo Dame sticht Kreuz Bube")
	_check(_card(Card.Rank.JACK, Card.Suit.CLUBS).beats(_card(Card.Rank.SEVEN, Card.Suit.HEARTS)), "Kreuz Bube sticht Herz 7")
	_check(not _card(Card.Rank.SEVEN, Card.Suit.DIAMONDS).beats(_card(Card.Rank.SEVEN, Card.Suit.HEARTS)), "Karo 7 sticht Herz 7 nicht")


func _test_total_order() -> void:
	var seen := {}
	for id in Card.CARD_COUNT:
		var card := Card.from_id(id)
		_check(card.id == id, "id roundtrip %d" % id)
		_check(not seen.has(card.to_string()), "unique card %s" % card)
		seen[card.to_string()] = true


func _test_deck() -> void:
	var deck := Deck.new()
	_check(deck.size() == 32, "deck has 32 cards")
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 42
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 42
	var deck_b := Deck.new()
	deck.shuffle(rng_a)
	deck_b.shuffle(rng_b)
	var ids: Dictionary = {}
	var same := true
	while deck.size() > 0:
		var a := deck.draw()
		var b := deck_b.draw()
		ids[a.id] = true
		same = same and a.id == b.id
	_check(ids.size() == 32, "shuffle keeps all 32 distinct cards")
	_check(same, "same seed gives same order")
