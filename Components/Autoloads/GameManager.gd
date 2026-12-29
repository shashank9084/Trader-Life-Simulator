
extends Node

signal map_changed(map: Node3D)
signal main_game_started(players: Dictionary[int, Dictionary])
signal remove_player(id : int)
signal update_player_position_mode(id : int, data : Dictionary[int, Dictionary])
signal game_ended
signal bullet_casted(start_position : Vector3 , direction : Vector3)

enum PLAYER_POSITION_MODE { MAP, LOBBY }

enum GAME_PHASE {
	IDLE,
	LOBBY,
	MAIN_GAME,
	SEEKERS_RELEASED
}

const MAIN_GAME_SCENE: PackedScene = preload("res://Scenes/Main/Main.scn")
const MAIN_MENU_SCENE: PackedScene = preload("res://Scenes/Main/MainMenu.tscn")

const MAPS := {
	"testing_map": preload("res://Scenes/Map/TestingMap.scn")
}


var current_map_index := 0

var lobby_game_start_time := 10.0
var lobby_seekers_wait_time := 10.0

var lobby_timer: Timer
var lobby_seekers_wait_timer: Timer

var player_seekers: Dictionary[int, Dictionary] = {}
var player_hiders: Dictionary[int, Dictionary] = {}

var main_game_peers: Dictionary[int, Dictionary] = {}

var main_scn: Node
var main_menu_scn: Node

var game_phase := GAME_PHASE.IDLE

var is_game_playing := false

func _ready() -> void:
	lobby_timer = Timer.new()
	lobby_timer.one_shot = true
	lobby_timer.timeout.connect(_on_lobby_timer_timeout)
	add_child(lobby_timer)

	lobby_seekers_wait_timer = Timer.new()
	lobby_seekers_wait_timer.one_shot = true
	lobby_seekers_wait_timer.timeout.connect(_on_lobby_seeker_wait_timer_timeout)
	add_child(lobby_seekers_wait_timer)

	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func start_game() -> void:
	if not multiplayer.is_server():
		return
	if game_phase != GAME_PHASE.IDLE:
		return
	if NetworkManager.players.is_empty():
		return
	_reset_game_data()
	_start_main_scn()



func _reset_game_data() -> void:
	lobby_timer.stop()
	lobby_seekers_wait_timer.stop()

	player_seekers.clear()
	player_hiders.clear()
	main_game_peers.clear()

	game_phase = GAME_PHASE.IDLE


func _setup_rough_data():
	for id in main_game_peers.keys():
		main_game_peers[id]["pos_mode"] = "lobby"
		main_game_peers[id]["roll"] = "nun"
		main_game_peers[id]["online"] = true
		main_game_peers[id]["alive"] = true


func _on_lobby_timer_timeout() -> void:
	if not multiplayer.is_server():
		return

	if game_phase != GAME_PHASE.LOBBY:
		return
		
	game_phase = GAME_PHASE.MAIN_GAME
	
	
	_assign_roll(main_game_peers , main_scn.get_seekers())
	_update_player_position_mode()
	
	lobby_seekers_wait_timer.start(lobby_seekers_wait_time)
	
	
func _update_player_position_mode():
	for id in main_game_peers.keys():
		if player_hiders.has(id):
			if game_phase != GAME_PHASE.LOBBY:
				if player_hiders[id].get("pos_mode") != "game":
					player_hiders[id]["pos_mode"] = "game"
					main_game_peers[id] = player_hiders[id]
					update_player_position_mode.emit(id,player_hiders[id])
			else:
				if player_hiders[id].get("pos_mode") != "lobby":
					player_hiders[id]["pos_mode"] = "lobby"
					main_game_peers[id] = player_hiders[id]
					update_player_position_mode.emit(id,player_hiders[id])
				
			
		if player_seekers.has(id):
			if game_phase == GAME_PHASE.SEEKERS_RELEASED:
				if player_seekers[id].get("pos_mode") != "game":
					player_seekers[id]["pos_mode"] = "game"
					main_game_peers[id] = player_seekers[id]
					update_player_position_mode.emit(id,player_seekers[id])
			else:
				if player_seekers[id].get("pos_mode") != "lobby":
					player_seekers[id]["pos_mode"] = "lobby"
					main_game_peers[id] = player_seekers[id]
					update_player_position_mode.emit(id,player_seekers[id])
					

func _assign_roll(
	players: Dictionary[int, Dictionary],
	seekers: Array[int]
  ) -> void:

	player_seekers.clear()
	player_hiders.clear()

	for id in players.keys():
		var data: Dictionary = players[id].duplicate(true)

		if seekers.has(id):
			data["roll"] = "Seeker"
			player_seekers[id] = data
		else:
			data["roll"] = "Hider"
			player_hiders[id] = data

func _start_main_scn() -> void:
	if not multiplayer.is_server():
		return
		
	get_tree().change_scene_to_packed(MAIN_GAME_SCENE)
	await get_tree().scene_changed
	main_scn = get_tree().current_scene

	if game_phase != GAME_PHASE.IDLE:
		return
		
	game_phase = GAME_PHASE.LOBBY
	lobby_timer.stop()

	var players := _get_connected_players()
	
	main_game_peers.clear()
	main_game_peers = players

	_add_map_to_local_scene(current_map_index)
	_setup_rough_data()
	
	DataManeger.sync_players_device_id(main_game_peers.keys())
	
	for id in main_game_peers.keys():
		if id != 1:
			_rpc_enter_main_game.rpc_id(id, current_map_index)

	lobby_timer.start(lobby_game_start_time)
	
	main_game_started.emit(players)
	
	is_game_playing = true


func _finish_game():
	_reset_game_data()
	_rpc_enter_main_menu()
	_rpc_enter_main_menu.rpc()
	
	

@rpc("authority", "call_remote", "reliable")
func _rpc_enter_main_game(map_index: int) -> void:

	var error := get_tree().change_scene_to_packed(MAIN_GAME_SCENE)

	if error != OK:
		push_error("Failed to load main game scene: %s" % error)
		return

	await get_tree().scene_changed

	main_menu_scn = null
	main_scn = get_tree().current_scene


	_add_map_to_local_scene(map_index)
	
	
@rpc("authority", "call_remote", "reliable")
func _rpc_enter_main_menu() -> void:
	var error := get_tree().change_scene_to_packed(MAIN_MENU_SCENE)

	if error != OK:
		push_error("Failed to load main game scene: %s" % error)
		return

	await get_tree().scene_changed
	
	main_scn = null
	main_menu_scn = get_tree().current_scene
	
	main_menu_scn.rebuild_lobby()


func _add_map_to_local_scene(index: int) -> void:
	var map_keys := MAPS.keys()

	if index < 0 or index >= map_keys.size():
		push_error("Invalid map index: %s" % index)
		return

	var map_scene: PackedScene = MAPS[map_keys[index]]

	if map_scene == null:
		push_error("Map scene is missing.")
		return

	map_changed.emit(map_scene.instantiate())


func _on_lobby_seeker_wait_timer_timeout() -> void:
	if not multiplayer.is_server():
		return

	if game_phase != GAME_PHASE.MAIN_GAME:
		return

	lobby_seekers_wait_timer.stop()

	game_phase = GAME_PHASE.SEEKERS_RELEASED
	await get_tree().process_frame
	_update_player_position_mode()
	
	main_scn.free_lobby.rpc()
	
	await  get_tree().create_timer(60).timeout
	print("timeout")
	_update_game_status()
	



func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return


func _get_connected_players() -> Dictionary[int, Dictionary]:
	return NetworkManager.players.duplicate(true)


func force_start_main_scn() -> void:
	if not multiplayer.is_server():
		return

	if game_phase != GAME_PHASE.LOBBY:
		return

	lobby_timer.stop()

	_assign_roll(main_game_peers , main_scn.get_seekers())
	_update_player_position_mode()
	
	lobby_seekers_wait_timer.start(lobby_seekers_wait_time)
	
func cast_bullet(st_pos : Vector3, dir : Vector3):
	if multiplayer.is_server():
		_request_cast_bullet(st_pos,dir)
	else:
		_request_cast_bullet.rpc_id(1,st_pos,dir)

@rpc("any_peer","call_remote","reliable")
func _request_cast_bullet(st_pos : Vector3, dir : Vector3):
	if !multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if ! player_seekers.has(sender_id):
		return
	if player_hiders.has(sender_id):
		return
	bullet_casted.emit(st_pos,dir)
	
	
	
func kill_hider(id):
	if player_hiders.has(id):
		if player_hiders[id]["alive"] == true:
			remove_player.emit(id)
			player_hiders[id]["alive"] = false
			main_game_peers[id]["alive"] = false
			_update_game_status()


func _update_game_status():
	var _dead_count := 0
	for id in player_hiders.keys():
		if player_hiders[id]["alive"] == false:
			_dead_count += 1
	if _dead_count == player_hiders.size():
		_finish_game()



func quit_game():
	if multiplayer.is_server():
		_finish_game()
	else:
		_rpc_enter_main_menu()


func get_roll(id:int) -> String:
	if main_game_peers.has(id):
		return main_game_peers[id]["roll"]
	return "nun"


func is_player_playing(id : int) -> bool:
	if main_game_peers.has(id):
		return true
	return false
	
