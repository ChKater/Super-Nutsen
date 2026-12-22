class_name Rules
extends RefCounted
## Fixed game parameters.

const MIN_PLAYERS: int = 3
const MAX_PLAYERS: int = 6
const START_LIVES: int = 3
const FIRST_ROUND_CARDS: int = 3


## Highest card count of a game; fixed at game start from the starting player count.
static func max_cards(player_count: int) -> int:
	return maxi(player_count - 2, 4)
