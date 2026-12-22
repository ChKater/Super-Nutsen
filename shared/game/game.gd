class_name Game
extends RefCounted
## Authoritative game state machine. Seats are indices into `players`;
## "right" means the next higher seat, skipping eliminated players.

enum Phase { CHOOSING_DIRECTION, BIDDING, PLAYING, GAME_OVER }
enum Result { OK, WRONG_PHASE, NOT_YOUR_TURN, INVALID_BID, FORBIDDEN_BID, CARD_NOT_IN_HAND }

var players: Array[PlayerState] = []
var phase: Phase = Phase.BIDDING
var dealer: int = 0
var turn: int = 0
var round_number: int = 0
var card_count: int = 0
var max_cards: int = 0
## +1 = card count rising, -1 = falling
var direction: int = 1
## Entries: {seat: int, card: Card}
var current_trick: Array[Dictionary] = []
var last_trick: Array[Dictionary] = []
var last_trick_winner: int = -1
## Entries per player of the finished round: {seat, bid, tricks, lives_before, lives_after, eliminated}
var last_round: Array[Dictionary] = []
## Counts finished rounds, so observers can detect a round change reliably.
var rounds_finished: int = 0
var winners: Array[int] = []

var _rng: RandomNumberGenerator


func _init(player_count: int, rng: RandomNumberGenerator = null, first_dealer: int = -1) -> void:
	assert(player_count >= Rules.MIN_PLAYERS and player_count <= Rules.MAX_PLAYERS, "Invalid player count")
	_rng = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		_rng.randomize()
	for seat in player_count:
		players.append(PlayerState.new(seat))
	max_cards = Rules.max_cards(player_count)
	dealer = first_dealer if first_dealer >= 0 else _rng.randi_range(0, player_count - 1)
	_begin_round(Rules.FIRST_ROUND_CARDS)


func choose_direction(seat: int, up: bool) -> Result:
	if phase != Phase.CHOOSING_DIRECTION:
		return Result.WRONG_PHASE
	if seat != dealer:
		return Result.NOT_YOUR_TURN
	direction = 1 if up else -1
	_begin_round(card_count + direction)
	return Result.OK


func allowed_bids(seat: int) -> Array[int]:
	var bids: Array[int] = []
	if phase != Phase.BIDDING or seat != turn:
		return bids
	var sum := _bid_sum()
	for bid in card_count + 1:
		if seat == dealer and sum + bid == card_count:
			continue
		bids.append(bid)
	return bids


func place_bid(seat: int, bid: int) -> Result:
	if phase != Phase.BIDDING:
		return Result.WRONG_PHASE
	if seat != turn:
		return Result.NOT_YOUR_TURN
	if bid < 0 or bid > card_count:
		return Result.INVALID_BID
	if seat == dealer and _bid_sum() + bid == card_count:
		return Result.FORBIDDEN_BID
	players[seat].bid = bid
	if seat == dealer:
		phase = Phase.PLAYING
		turn = _next_alive(dealer)
	else:
		turn = _next_alive(seat)
	return Result.OK


func play_card(seat: int, card_id: int) -> Result:
	if phase != Phase.PLAYING:
		return Result.WRONG_PHASE
	if seat != turn:
		return Result.NOT_YOUR_TURN
	var player := players[seat]
	var index := -1
	for i in player.hand.size():
		if player.hand[i].id == card_id:
			index = i
			break
	if index < 0:
		return Result.CARD_NOT_IN_HAND
	var card := player.hand[index]
	player.hand.remove_at(index)
	current_trick.append({"seat": seat, "card": card})
	if current_trick.size() < alive_count():
		turn = _next_alive(seat)
		return Result.OK
	var winner := _resolve_trick()
	if player.hand.is_empty():
		_finish_round()
	else:
		turn = winner
	return Result.OK


func alive_count() -> int:
	var count := 0
	for player in players:
		if player.is_alive():
			count += 1
	return count


## The seat that has to act next (the dealer chooses the direction).
func actor() -> int:
	return dealer if phase == Phase.CHOOSING_DIRECTION else turn


func _bid_sum() -> int:
	var sum := 0
	for player in players:
		if player.is_alive() and player.bid >= 0:
			sum += player.bid
	return sum


## Play passes to the previous seat number, so the seats are walked in descending order.
func _next_alive(seat: int) -> int:
	for i in range(1, players.size() + 1):
		var candidate := posmod(seat - i, players.size())
		if players[candidate].is_alive():
			return candidate
	return seat


func _begin_round(count: int) -> void:
	round_number += 1
	card_count = count
	if card_count <= 1:
		direction = 1
	elif card_count >= max_cards:
		direction = -1
	var deck := Deck.new()
	deck.shuffle(_rng)
	for player in players:
		player.hand.clear()
		player.bid = -1
		player.tricks = 0
	var seat := _next_alive(dealer)
	for _i in card_count * alive_count():
		players[seat].hand.append(deck.draw())
		seat = _next_alive(seat)
	current_trick.clear()
	phase = Phase.BIDDING
	turn = _next_alive(dealer)


func _resolve_trick() -> int:
	var best: Dictionary = current_trick[0]
	for entry in current_trick:
		if (entry["card"] as Card).beats(best["card"]):
			best = entry
	var winner: int = best["seat"]
	players[winner].tricks += 1
	last_trick = current_trick.duplicate()
	last_trick_winner = winner
	current_trick.clear()
	return winner


func _finish_round() -> void:
	rounds_finished += 1
	last_round.clear()
	var eliminated_now: Array[int] = []
	for player in players:
		if not player.is_alive():
			continue
		var lives_before := player.lives
		if player.tricks != player.bid:
			player.lose_life()
		if player.eliminated:
			eliminated_now.append(player.seat)
		last_round.append({
			"seat": player.seat,
			"bid": player.bid,
			"tricks": player.tricks,
			"lives_before": lives_before,
			"lives_after": player.lives,
			"eliminated": player.eliminated,
		})
	var survivors := alive_count()
	if survivors <= 1:
		phase = Phase.GAME_OVER
		# Everyone eliminated in the same round shares the win.
		winners.assign([_only_alive_seat()] if survivors == 1 else eliminated_now)
		return
	dealer = _next_alive(dealer)
	if round_number == 1:
		phase = Phase.CHOOSING_DIRECTION
		turn = dealer
	else:
		_begin_round(card_count + direction)


func _only_alive_seat() -> int:
	for player in players:
		if player.is_alive():
			return player.seat
	return -1
