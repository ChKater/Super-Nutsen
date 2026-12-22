class_name ServerConfig
extends RefCounted
## Where the client finds the game server.

const LOCAL_URL := "ws://127.0.0.1:9080"
## Address of the public server used by all published builds (wss://...).
const PUBLIC_URL := "wss://shelter-charting-shower.ngrok-free.dev"


## Order: "?server=wss://host" in the page address (web) or "--server=wss://host" / SUPER_NUTSEN_SERVER (native),
## then PUBLIC_URL, then the local server if PUBLIC_URL is empty.
static func url() -> String:
	var override := _override()
	if override != "":
		return override
	return PUBLIC_URL if PUBLIC_URL != "" else LOCAL_URL


static func _override() -> String:
	var candidate := ""
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('server') || ''")
		candidate = query if query is String else ""
	else:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--server="):
				candidate = arg.trim_prefix("--server=")
		if candidate == "":
			candidate = OS.get_environment("SUPER_NUTSEN_SERVER")
	return candidate if candidate.begins_with("ws://") or candidate.begins_with("wss://") else ""
