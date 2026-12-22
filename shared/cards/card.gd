class_name Card
extends RefCounted
## Immutable Skat card. The id (0..31) equals the strength: rank dominates suit.

enum Suit { DIAMONDS, HEARTS, SPADES, CLUBS }
enum Rank { SEVEN, EIGHT, NINE, TEN, JACK, QUEEN, KING, ACE }

const SUIT_COUNT: int = 4
const RANK_COUNT: int = 8
const CARD_COUNT: int = SUIT_COUNT * RANK_COUNT

const SUIT_NAMES: Array[String] = ["Karo", "Herz", "Pik", "Kreuz"]
const RANK_NAMES: Array[String] = ["7", "8", "9", "10", "Bube", "Dame", "König", "Ass"]

var suit: Suit
var rank: Rank
var id: int:
	get:
		return rank * SUIT_COUNT + suit


static func create(p_rank: Rank, p_suit: Suit) -> Card:
	var card := Card.new()
	card.rank = p_rank
	card.suit = p_suit
	return card


static func from_id(p_id: int) -> Card:
	assert(p_id >= 0 and p_id < CARD_COUNT, "Invalid card id: %d" % p_id)
	return create((p_id / SUIT_COUNT) as Rank, (p_id % SUIT_COUNT) as Suit)


func beats(other: Card) -> bool:
	return id > other.id


func _to_string() -> String:
	return "%s %s" % [SUIT_NAMES[suit], RANK_NAMES[rank]]
