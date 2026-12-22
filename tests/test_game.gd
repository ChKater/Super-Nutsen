extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_game.gd

var _failures: int = 0


func _init() -> void:
	_test_card_sequences()
	_test_bid_restriction()
	_test_trick_and_penalties()
	_test_elimination_and_skipping()
	_test_simultaneous_elimination()
	_test_random_games()
	if _failures == 0:
		print("test_game: OK")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _card(rank: Card.Rank, suit: Card.Suit) -> Card:
	return Card.create(rank, suit)


## Plays the current round with the first allowed bid and the first card in hand.
func _autoplay_round(game: Game) -> void:
	var round_number := game.round_number
	while game.round_number == round_number and game.phase != Game.Phase.GAME_OVER:
		if game.phase == Game.Phase.BIDDING:
			game.place_bid(game.turn, game.allowed_bids(game.turn)[0])
		elif game.phase == Game.Phase.PLAYING:
			game.play_card(game.turn, game.players[game.turn].hand[0].id)
		else:
			return


func _card_sequence(up_first: bool, rounds: int) -> Array[int]:
	var game := Game.new(3, _rng(1))
	for player in game.players:
		player.lives = 999
	var counts: Array[int] = []
	for i in rounds:
		counts.append(game.card_count)
		_autoplay_round(game)
		if game.phase == Game.Phase.CHOOSING_DIRECTION:
			game.choose_direction(game.dealer, up_first)
	return counts


func _test_card_sequences() -> void:
	# max cards for 3 players is 4
	var up := _card_sequence(true, 9)
	_check(up == [3, 4, 3, 2, 1, 2, 3, 4, 3], "sequence up first: %s" % [up])
	var down := _card_sequence(false, 9)
	_check(down == [3, 2, 1, 2, 3, 4, 3, 2, 1], "sequence down first: %s" % [down])
	_check(Rules.max_cards(3) == 4 and Rules.max_cards(6) == 4, "max cards")


func _test_bid_restriction() -> void:
	var game := Game.new(3, _rng(2), 0)
	_check(game.turn == 2, "first bidder is next to the dealer, seats descend")
	_check(game.place_bid(0, 1) == Game.Result.NOT_YOUR_TURN, "wrong seat")
	_check(game.place_bid(2, 4) == Game.Result.INVALID_BID, "bid above card count")
	_check(game.place_bid(2, 1) == Game.Result.OK, "bid 1")
	_check(game.place_bid(1, 1) == Game.Result.OK, "bid 1")
	_check(game.allowed_bids(0) == [0, 2, 3], "dealer cannot make sum equal card count: %s" % [game.allowed_bids(0)])
	_check(game.place_bid(0, 1) == Game.Result.FORBIDDEN_BID, "forbidden dealer bid")
	_check(game.place_bid(0, 2) == Game.Result.OK, "allowed dealer bid")
	_check(game.phase == Game.Phase.PLAYING and game.turn == 2, "playing starts next to the dealer")


func _rig(game: Game, hands: Array) -> void:
	for seat in hands.size():
		game.players[seat].hand.assign(hands[seat])


func _test_trick_and_penalties() -> void:
	var game := Game.new(3, _rng(3), 0)
	_rig(game, [
		[_card(Card.Rank.SEVEN, Card.Suit.DIAMONDS), _card(Card.Rank.EIGHT, Card.Suit.DIAMONDS), _card(Card.Rank.NINE, Card.Suit.DIAMONDS)],
		[_card(Card.Rank.ACE, Card.Suit.CLUBS), _card(Card.Rank.SEVEN, Card.Suit.HEARTS), _card(Card.Rank.EIGHT, Card.Suit.HEARTS)],
		[_card(Card.Rank.JACK, Card.Suit.CLUBS), _card(Card.Rank.TEN, Card.Suit.HEARTS), _card(Card.Rank.NINE, Card.Suit.HEARTS)],
	])
	game.place_bid(2, 1)
	game.place_bid(1, 1)
	game.place_bid(0, 0)
	# Order is 2, 1, 0. Seat 1 takes Kreuz Ass, then leads Herz 7 against Herz 10 -> seat 2.
	game.play_card(2, _card(Card.Rank.JACK, Card.Suit.CLUBS).id)
	game.play_card(1, _card(Card.Rank.ACE, Card.Suit.CLUBS).id)
	game.play_card(0, _card(Card.Rank.SEVEN, Card.Suit.DIAMONDS).id)
	_check(game.players[1].tricks == 1 and game.turn == 1, "trick winner leads next")
	_check(game.play_card(1, _card(Card.Rank.NINE, Card.Suit.SPADES).id) == Game.Result.CARD_NOT_IN_HAND, "card not in hand")
	game.play_card(1, _card(Card.Rank.SEVEN, Card.Suit.HEARTS).id)
	game.play_card(0, _card(Card.Rank.EIGHT, Card.Suit.DIAMONDS).id)
	game.play_card(2, _card(Card.Rank.TEN, Card.Suit.HEARTS).id)
	_check(game.players[2].tricks == 1 and game.turn == 2, "seat 2 wins second trick")
	game.play_card(2, _card(Card.Rank.NINE, Card.Suit.HEARTS).id)
	game.play_card(1, _card(Card.Rank.EIGHT, Card.Suit.HEARTS).id)
	game.play_card(0, _card(Card.Rank.NINE, Card.Suit.DIAMONDS).id)
	# Tricks: seat0 0, seat1 1, seat2 2 vs bids 0, 1, 1
	_check(game.players[0].lives == 3 and game.players[1].lives == 3 and game.players[2].lives == 2, "only wrong bidder loses a life")
	_check(game.phase == Game.Phase.CHOOSING_DIRECTION and game.dealer == 2, "dealer moves on, chooses direction")
	_check(game.choose_direction(0, true) == Game.Result.NOT_YOUR_TURN, "only dealer chooses direction")


func _test_elimination_and_skipping() -> void:
	var game := Game.new(4, _rng(4), 0)
	for player in game.players:
		player.lives = 999
	game.players[3].lives = 0
	_check(game.players[3].is_swimming(), "player with 0 lives swims")
	game.place_bid(3, 2)
	game.place_bid(2, 0)
	game.place_bid(1, 0)
	game.place_bid(0, 0)
	# Seat 0 holds the strongest cards and takes every trick.
	_rig(game, [
		[_card(Card.Rank.ACE, Card.Suit.CLUBS), _card(Card.Rank.KING, Card.Suit.CLUBS), _card(Card.Rank.QUEEN, Card.Suit.CLUBS)],
		[_card(Card.Rank.SEVEN, Card.Suit.DIAMONDS), _card(Card.Rank.EIGHT, Card.Suit.DIAMONDS), _card(Card.Rank.NINE, Card.Suit.DIAMONDS)],
		[_card(Card.Rank.SEVEN, Card.Suit.HEARTS), _card(Card.Rank.EIGHT, Card.Suit.HEARTS), _card(Card.Rank.NINE, Card.Suit.HEARTS)],
		[_card(Card.Rank.SEVEN, Card.Suit.SPADES), _card(Card.Rank.EIGHT, Card.Suit.SPADES), _card(Card.Rank.NINE, Card.Suit.SPADES)],
	])
	while game.phase == Game.Phase.PLAYING:
		game.play_card(game.turn, game.players[game.turn].hand[0].id)
	_check(game.players[3].eliminated, "swimming player with wrong bid is out")
	_check(game.players[0].lives == 998, "other wrong bidder only loses a life")
	_check(game.dealer == 2, "dealer skips the eliminated seat: %d" % game.dealer)
	game.choose_direction(2, true)
	_check(game.players[3].hand.is_empty(), "eliminated player gets no cards")
	_check(game.turn == 1, "bidding starts next to the dealer: %d" % game.turn)
	for seat in [0, 1, 2]:
		_check(game.players[seat].hand.size() == game.card_count, "seat %d has a full hand" % seat)


func _test_simultaneous_elimination() -> void:
	var hands := [
		[_card(Card.Rank.ACE, Card.Suit.CLUBS), _card(Card.Rank.KING, Card.Suit.CLUBS), _card(Card.Rank.QUEEN, Card.Suit.CLUBS)],
		[_card(Card.Rank.SEVEN, Card.Suit.DIAMONDS), _card(Card.Rank.EIGHT, Card.Suit.DIAMONDS), _card(Card.Rank.NINE, Card.Suit.DIAMONDS)],
		[_card(Card.Rank.SEVEN, Card.Suit.HEARTS), _card(Card.Rank.EIGHT, Card.Suit.HEARTS), _card(Card.Rank.NINE, Card.Suit.HEARTS)],
	]
	# Seat 0 takes all three tricks. Bids (seat 0, 1, 2): 0, 1, 1 -> all wrong.
	var game := Game.new(3, _rng(5), 0)
	for player in game.players:
		player.lives = 0
	game.place_bid(2, 1)
	game.place_bid(1, 1)
	game.place_bid(0, 0)
	_rig(game, hands)
	while game.phase == Game.Phase.PLAYING:
		game.play_card(game.turn, game.players[game.turn].hand[0].id)
	_check(game.phase == Game.Phase.GAME_OVER and game.winners == [0, 1, 2], "simultaneous elimination shares the win: %s" % [game.winners])

	# Bids 3, 1, 1 for seats 0, 1, 2: only seat 0 is right and survives.
	game = Game.new(3, _rng(6), 0)
	for player in game.players:
		player.lives = 0
	game.place_bid(2, 1)
	game.place_bid(1, 1)
	game.place_bid(0, 3)
	_rig(game, hands)
	while game.phase == Game.Phase.PLAYING:
		game.play_card(game.turn, game.players[game.turn].hand[0].id)
	_check(game.phase == Game.Phase.GAME_OVER and game.winners == [0], "last survivor wins: %s" % [game.winners])


func _test_random_games() -> void:
	for seed_value in 200:
		var rng := _rng(seed_value)
		var game := Game.new(rng.randi_range(Rules.MIN_PLAYERS, Rules.MAX_PLAYERS), rng)
		var steps := 0
		while game.phase != Game.Phase.GAME_OVER and steps < 20000:
			steps += 1
			match game.phase:
				Game.Phase.CHOOSING_DIRECTION:
					game.choose_direction(game.dealer, rng.randf() < 0.5)
				Game.Phase.BIDDING:
					var bids := game.allowed_bids(game.turn)
					game.place_bid(game.turn, bids[rng.randi_range(0, bids.size() - 1)])
				Game.Phase.PLAYING:
					var hand := game.players[game.turn].hand
					game.play_card(game.turn, hand[rng.randi_range(0, hand.size() - 1)].id)
		_check(game.phase == Game.Phase.GAME_OVER, "random game %d terminates" % seed_value)
		_check(game.winners.size() >= 1, "random game %d has a winner" % seed_value)
