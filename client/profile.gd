class_name ClientProfile
extends RefCounted
## The player's local settings, kept in user://profile.cfg.

const PATH := "user://profile.cfg"

## Cached so that settings also survive the current session where user:// is not writable.
static var _config: ConfigFile


static func player_name() -> String:
	return str(_load().get_value("player", "name", ""))


static func set_player_name(value: String) -> void:
	_save("player", "name", value)


## Off: Pixel Plebes pixel art cards. On: classic Kenney playing cards.
static func classic_cards() -> bool:
	return bool(_load().get_value("cards", "classic", false))


static func set_classic_cards(value: bool) -> void:
	_save("cards", "classic", value)


static func _load() -> ConfigFile:
	if _config == null:
		_config = ConfigFile.new()
		_config.load(PATH)
	return _config


static func _save(section: String, key: String, value: Variant) -> void:
	_load().set_value(section, key, value)
	_config.save(PATH)
