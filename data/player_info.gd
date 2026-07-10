class_name PlayerInfo
extends RefCounted

## Data container for a connected player's information.
## Designed for easy serialization across RPC calls.

var peer_id: int = 0
var player_name: String = ""
var login_time: int = 0  # Unix timestamp


func to_dict() -> Dictionary:
	return {
		"peer_id": peer_id,
		"player_name": player_name,
		"login_time": login_time,
	}


static func from_dict(data: Dictionary) -> PlayerInfo:
	var info := PlayerInfo.new()
	info.peer_id = data.get("peer_id", 0)
	info.player_name = data.get("player_name", "")
	info.login_time = data.get("login_time", 0)
	return info
