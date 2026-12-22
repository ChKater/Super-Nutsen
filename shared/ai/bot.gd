class_name Bot
extends RefCounted
## Simple heuristic player. Works on the public Game API only.


static func choose_direction(rng: RandomNumberGenerator) -> bool:
	return rng.randf() < 0.5


## Bids the allowed value closest to the expected number of tricks.
static func choose_bid(game: Game, seat: int) -> int:
	var opponents := game.alive_count() - 1
	var expected := 0.0
	for card in game.players[seat].hand:
		# Chance that this card beats one random opponent card, once per opponent.
		expected += pow(card.id / float(Card.CARD_COUNT - 1), opponents)
	var best := -1
	for bid in game.allowed_bids(seat):
		if best < 0 or absf(bid - expected) < absf(best - expected):
			best = bid
	return best


## Returns the id of the card to play.
static func choose_card(game: Game, seat: int) -> int:
	var player := game.players[seat]
	var hand: Array[Card] = player.hand.duplicate()
	hand.sort_custom(func(a: Card, b: Card) -> bool: return a.id < b.id)
	var want_more := player.tricks < player.bid
	if game.current_trick.is_empty():
		return hand[-1].id if want_more else hand[0].id
	var table_best: Card = game.current_trick[0]["card"]
	for entry in game.current_trick:
		if (entry["card"] as Card).beats(table_best):
			table_best = entry["card"]
	var winning: Array[Card] = []
	var losing: Array[Card] = []
	for card in hand:
		if card.beats(table_best):
			winning.append(card)
		else:
			losing.append(card)
	if want_more:
		return winning[0].id if not winning.is_empty() else hand[0].id
	return losing[-1].id if not losing.is_empty() else hand[0].id
