class_name PlayerState
extends RefCounted

var seat: int
## Shown in the UI; bots get a random name, humans will choose their own.
var display_name: String = ""
var lives: int = Rules.START_LIVES
var hand: Array[Card] = []
var bid: int = -1
var tricks: int = 0
var eliminated: bool = false


func _init(p_seat: int) -> void:
	seat = p_seat


func is_alive() -> bool:
	return not eliminated


## Swimming: 0 lives left but still in the game; the next mistake eliminates.
func is_swimming() -> bool:
	return not eliminated and lives == 0


func lose_life() -> void:
	if lives > 0:
		lives -= 1
	else:
		eliminated = true
