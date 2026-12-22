extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_bot.gd

var _failures: int = 0


func _init() -> void:
	for seed_value in 100:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var game := Game.new(rng.randi_range(Rules.MIN_PLAYERS, Rules.MAX_PLAYERS), rng)
		var steps := 0
		while game.phase != Game.Phase.GAME_OVER and steps < 20000:
			steps += 1
			var result: Game.Result
			match game.phase:
				Game.Phase.CHOOSING_DIRECTION:
					result = game.choose_direction(game.dealer, Bot.choose_direction(rng))
				Game.Phase.BIDDING:
					result = game.place_bid(game.turn, Bot.choose_bid(game, game.turn))
				_:
					result = game.play_card(game.turn, Bot.choose_card(game, game.turn))
			if result != Game.Result.OK:
				_failures += 1
				printerr("FAIL: seed %d, phase %d, result %d" % [seed_value, game.phase, result])
				break
		if game.phase != Game.Phase.GAME_OVER:
			_failures += 1
			printerr("FAIL: seed %d did not finish" % seed_value)
	if _failures == 0:
		print("test_bot: OK")
	quit(1 if _failures > 0 else 0)
