class_name TableModel
extends RefCounted
## Client-side copy of the table, filled from the server's "game" snapshots.

## Own seat, or -1 when watching.
var my_seat: int = -1
var players: Array[PlayerState] = []
var dealer: int = 0
## Seat that has to act next (the dealer while the direction is chosen).
var turn: int = 0
var phase: Game.Phase = Game.Phase.BIDDING
var round_number: int = 0
var card_count: int = 0
var direction: int = 1
## Cards on the table: {seat: int, card: Card}. During a pause it is the trick that just ended.
var trick: Array[Dictionary] = []
## "", "trick" or "round": the server froze the table so everybody can see what happened.
var hold: String = ""
var winner: int = -1
## After a round: {seat, bid, tricks, from, to, out}.
var summary: Array[Dictionary] = []
var winners: Array[int] = []
var hand: Array[Card] = []
var allowed_bids: Array[int] = []


func apply(snapshot: Dictionary) -> void:
	my_seat = int(snapshot["you"])
	dealer = int(snapshot["dealer"])
	turn = int(snapshot["turn"])
	round_number = int(snapshot["round"])
	card_count = int(snapshot["cards"])
	direction = int(snapshot["dir"])
	hold = str(snapshot["hold"])
	winner = int(snapshot["winner"])
	phase = _phase_from(str(snapshot["phase"]))
	var seats: Array = snapshot["players"]
	if players.size() != seats.size():
		players.clear()
		for seat in seats.size():
			players.append(PlayerState.new(seat))
	for seat in seats.size():
		var data: Dictionary = seats[seat]
		var p := players[seat]
		p.display_name = str(data["name"])
		p.lives = int(data["lives"])
		p.bid = int(data["bid"])
		p.tricks = int(data["tricks"])
		p.eliminated = bool(data["out"])
	trick.clear()
	for entry in snapshot["trick"]:
		trick.append({"seat": int(entry["seat"]), "card": Card.from_id(int(entry["card"]))})
	summary.clear()
	for entry in snapshot["summary"]:
		summary.append({"seat": int(entry["seat"]), "bid": int(entry["bid"]), "tricks": int(entry["tricks"]), "from": int(entry["from"]), "to": int(entry["to"]), "out": bool(entry["out"])})
	winners.clear()
	for seat in snapshot["winners"]:
		winners.append(int(seat))
	hand.clear()
	for id in snapshot["hand"]:
		hand.append(Card.from_id(int(id)))
	allowed_bids.clear()
	for bid in snapshot["allowed"]:
		allowed_bids.append(int(bid))


func is_my_turn() -> bool:
	return my_seat >= 0 and hold == "" and phase != Game.Phase.GAME_OVER and turn == my_seat


func player_name(seat: int) -> String:
	return players[seat].display_name


static func _phase_from(name: String) -> Game.Phase:
	match name:
		"direction":
			return Game.Phase.CHOOSING_DIRECTION
		"bidding":
			return Game.Phase.BIDDING
		"playing":
			return Game.Phase.PLAYING
	return Game.Phase.GAME_OVER
