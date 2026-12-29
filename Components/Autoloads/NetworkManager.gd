
extends Node

signal server_info_changed(data : Dictionary)
signal player_info_changed(info : String, value, id : int)
signal players_list_changed(players: Dictionary[int, Dictionary])
signal server_created
signal server_creation_failed
signal joined_server
signal failed_to_join_server

const PORT := 12345
const MAX_PLAYER := 6

@export var tube_context : TubeContext = preload("res://MultiplayerTubeContext.tres")

var tube_client : TubeClient

var players: Dictionary[int, Dictionary]
var local_data = {}


var max_sync_requests : Dictionary[int, int]
var _pending_server_name : String

var server_info := {
	"server_name" : "Not Set",
	"ip_address" : "Not Able To Detect"
}

func _ready() -> void:
	tube_client = TubeClient.new()
	tube_client.context = tube_context
	add_child(tube_client)
	
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	tube_client.error_raised.connect(_on_tube_client_error_raised)
	tube_client.session_created.connect(_on_session_created)
	tube_client.session_joined.connect(_on_session_joined)
	
	

func host_server(_server_name : String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYER)

	if err != OK:
		server_creation_failed.emit()
		return err
	local_data = _make_player_local_data_set()
	_update_player_local_data()
	multiplayer.multiplayer_peer = peer
	players[1] = local_data
	players_list_changed.emit(players)
	server_info["ip_address"] = get_local_ip()
	server_info["name"] = _server_name
	server_created.emit()
	server_info_changed.emit(server_info)
	
	return OK

func host_session(_server_name : String):
	_pending_server_name = _server_name
	tube_client.create_session()
	
func _on_session_created():
	local_data = _make_player_local_data_set()
	_update_player_local_data()
	players[1] = local_data
	players_list_changed.emit(players)
	server_info["ip_address"] = tube_client.session_id
	server_info["name"] = _pending_server_name
	server_created.emit()
	server_info_changed.emit(server_info)
	
	

func join_server(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)

	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	return OK


func join_session(ip: String):
	tube_client.join_session(ip)
	
func _on_session_joined():
	joined_server.emit()
	

func leave_server() -> void:
	var peer = multiplayer.multiplayer_peer
	if peer == null:
		return
		
	if tube_client.state != tube_client.State.IDLE:
		tube_client.leave_session()
	else:
		peer.close()
	multiplayer.multiplayer_peer = null
	players.clear()
	players_list_changed.emit(players)

func kick_player(id: int) -> void:
	if !multiplayer.is_server():
		return
	if players.has(id) and multiplayer.multiplayer_peer != null:
		if tube_client.is_server:
			tube_client.kick_peer(id)
		else:
			multiplayer.multiplayer_peer.disconnect_peer(id)
		
		
func _make_player_local_data_set() -> Dictionary: 
	return {
		"name" : "Not set"
	}


func _on_connection_failed() -> void:
	failed_to_join_server.emit()
	

func _on_peer_connected(id: int) -> void:
	players[id] = _make_player_local_data_set()
	if multiplayer.is_server():
		max_sync_requests[id] = 10

func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	players_list_changed.emit(players)
	if multiplayer.is_server():
		max_sync_requests.erase(id)

func _on_server_disconnected() -> void:
	players.clear()
	players_list_changed.emit(players)
	
func _on_connected_to_server() -> void:
	if multiplayer.is_server():
		return
	local_data = _make_player_local_data_set()
	await _update_player_local_data()
	sync_players_list.rpc_id(1,local_data)
	sync_server_info.rpc_id(1)
	joined_server.emit()
	
	
func _on_tube_client_error_raised(error: int, _message: String):
	match error:
		tube_client.SessionError.CREATE_SESSION_FAILED:
			server_creation_failed.emit()
		tube_client.SessionError.JOIN_SESSION_FAILED:
			failed_to_join_server.emit()
			
	printt(error,_message)

func _update_player_local_data():
	var _name : String = await DataManeger.get_player_internal_data("name")
	local_data["name"] = _name
	


@rpc("any_peer","call_remote","reliable")
func sync_players_list(_data : Dictionary):
	if !multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if !players.has(sender_id) or !max_sync_requests.has(sender_id):
		max_sync_requests[sender_id] = 9
	if max_sync_requests.has(sender_id) and max_sync_requests[sender_id] == 0:
		return
	players[sender_id] = _data
	set_sync_players_list.rpc(players)
	max_sync_requests[sender_id] = clamp(max_sync_requests[sender_id] -1,0,10)
	
	

@rpc("authority","call_local","reliable")
func set_sync_players_list(_players_list: Dictionary[int, Dictionary]):
	
	players = _players_list
	players_list_changed.emit(players)


func get_local_ip() -> String:
	var addresses := IP.get_local_addresses()

	for address in addresses:
		if _is_private_ipv4(address):
			return address

	for address in addresses:
		if _is_private_ipv6(address):
			return address

	return "127.0.0.1"


func _is_private_ipv4(address: String) -> bool:
	if address.contains(":"):
		return false
	var parts := address.split(".")
	if parts.size() != 4:
		return false
	var octets: Array[int] = []
	for part in parts:
		if !part.is_valid_int():
			return false
		var value := part.to_int()
		if value < 0 or value > 255:
			return false
		octets.append(value)

	if octets[0] == 10:
		return true
	if octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31:
		return true
	if octets[0] == 192 and octets[1] == 168:
		return true
	return false


func _is_private_ipv6(address: String) -> bool:
	if !address.contains(":"):
		return false
	# Strip any scope/zone ID such as "%eth0"
	var clean := address.split("%")[0].to_lower()
	# Unique local addresses: fc00::/7 (fc.. and fd..)
	return clean.begins_with("fc") or clean.begins_with("fd")

@rpc("any_peer","call_remote","reliable")
func sync_server_info():
	if !multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if !players.has(sender_id):
		return
	set_sync_server_info.rpc_id(sender_id,server_info)
	
	
@rpc("authority","call_remote","reliable")
func set_sync_server_info(_data : Dictionary):
	server_info = _data
	server_info_changed.emit(server_info)

@rpc("any_peer","call_remote","reliable")
func change_player_info(info : String, value):
	if !multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	set_change_player_info.rpc(info,value,sender_id)
	
@rpc("authority","call_local","reliable")
func set_change_player_info(info : String, value, id : int):
	if players.has(id) and players[id].has(info):
		players[id][info] = value
		player_info_changed.emit(info,value,id)
	
	
	
