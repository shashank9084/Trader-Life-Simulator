extends Node

const SETTING_DATA_PATN = "res://GameData/setting_data.json"
const DEVICE_ID_PATH = "res://GameData/device_id.bin"

var player_setting_data := {
	"name": "Newbie"
}

var device_id := ""


var game_players_device_id : Dictionary[int,String]

func _ready() -> void:
	device_id = _get_device_id()
	_load_player_internal_data()
	

func set_player_internal_data(data_name : String,value ):
	player_setting_data[data_name] = value
	_save_player_internal_data()
	
func get_player_internal_data(data_name : String) -> Variant:
	await _load_player_internal_data()
	return player_setting_data.get(data_name)


func _save_player_internal_data():
	var json := JSON.stringify(player_setting_data)
	var file := FileAccess.open(SETTING_DATA_PATN,FileAccess.WRITE)
	file.store_string(json)
	file.close()
	
func _load_player_internal_data():
	if !FileAccess.file_exists(SETTING_DATA_PATN):
		_save_player_internal_data()
		return
	var file := FileAccess.open(SETTING_DATA_PATN,FileAccess.READ)
	player_setting_data = JSON.parse_string(file.get_as_text())
	
	
func _get_device_id() -> String:
	if FileAccess.file_exists(DEVICE_ID_PATH):
		var _file := FileAccess.open(DEVICE_ID_PATH,FileAccess.READ)
		return _file.get_as_text()
	var file := FileAccess.open(DEVICE_ID_PATH,FileAccess.WRITE)
	var _device_id := Crypto.new().generate_random_bytes(32).hex_encode()
	file.store_string(_device_id)
	return _device_id
		


func sync_players_device_id(players : Array[int]):
	game_players_device_id.clear()
	for id in players:
		if id == 1:
			game_players_device_id[id] = device_id
		else:
			game_players_device_id[id] = ""
			_request_device_id.rpc_id(id)
	
@rpc("authority","call_remote","reliable")
func _request_device_id():
	if device_id.is_empty():
		device_id = _get_device_id()
	_send_device_id.rpc_id(1,device_id)
	

@rpc("any_peer","call_remote","reliable")
func _send_device_id(_device_id : String):
	var sender_id := multiplayer.get_remote_sender_id()
	if game_players_device_id.has(sender_id):
		game_players_device_id[sender_id] = device_id
