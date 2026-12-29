extends Node3D



@export var _player_scene : PackedScene
@export var multiplayer_spawer : MultiplayerSpawner

@export var lobby : Node3D
@export var map_conatiner : Node3D
@export var player_container : Node3D


@export var bullet_range := 60.0
@export_flags_3d_physics var bullet_collision_mask := 64


var players : Dictionary[int,Dictionary]


func _ready() -> void:
	GameManager.map_changed.connect(_on_map_changed)
	GameManager.main_game_started.connect(_start)
	GameManager.update_player_position_mode.connect(_on_update_player_position_mode)
	GameManager.bullet_casted.connect(_on_bullet_casted)
	GameManager.remove_player.connect(_remove_player)
	multiplayer_spawer.spawn_function = _spawn_player
	
	
func _start(_players : Dictionary[int,Dictionary]):
	for id in _players.keys():
		_add_player(id,_players[id])
	
func _spawn_player(_data : Dictionary) -> Node:
	var id : int = _data["id"]
	var player : Node3D = _player_scene.instantiate()
	player.set_multiplayer_authority(id)
	player.name = str(id)
	player.position = Vector3(randi_range(-5,5),0,randi_range(-5,5))
	player.position.y = 3000
	player.set_meta("id",id)
	player.set_meta("roll","nun")
	players[id] = _data
	
	if get_player_node(id):
		_remove_player(id)
	
	return player


func _on_map_changed(_node : Node3D):
	var spawn_point_marker := _node.get_node_or_null("SpawnPoint")
	if spawn_point_marker:
		pass
	map_conatiner.add_child(_node)
	
	
func _get_spawn_point():
	pass
	

func _add_player(id : int, data : Dictionary):
	data["id"] = id
	multiplayer_spawer.spawn(data)

func _remove_player(id : int):
	var player := player_container.get_node_or_null(str(id))
	if player:
		player.queue_free()


func get_seekers() -> Array[int]:
	return lobby.get_seekers()


func _on_update_player_position_mode(id: int,data : Dictionary) -> void:
	if !multiplayer.is_server():
		return
	if !players.has(id):
		return
	
	players[id] = data

	if !data.has("pos_mode"):
		data["pos_mode"] = "lobby"
	if !data.has("roll"):
		data["roll"] = "nun"
	else:
		get_player_node(id).set_meta("roll",data["roll"])
	var mode: String = data["pos_mode"]
	
	var pos := Vector3(randi_range(-5, 5), 3000 if mode == "lobby" else 0, randi_range(-5, 5))
	var scl := Vector3.ONE * (0.7 if data["roll"] == "Hider" and mode == "game" else 1.0)
	if id == 1:
		_set_player_transform(id ,pos ,scl )
	else:
		_set_player_transform.rpc_id( id, 1, pos, scl)


@rpc("authority", "call_remote", "reliable")
func _set_player_transform(id:int ,pos: Vector3, scl: Vector3) -> void:
	var player := get_player_node(id if multiplayer.is_server() else multiplayer.get_unique_id())
	if is_instance_valid(player):
		player.position = pos
		player.scale = scl
		
		
func get_player_node(id) -> Node:
	for node in player_container.get_children():
		if node.has_meta("id"):
			if id == node.get_meta("id"):
				return node
	return null
	
	
@rpc("authority","call_local","reliable")
func free_lobby():
	lobby.queue_free()


func _on_bullet_casted(origin : Vector3, direction : Vector3):
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * bullet_range)
	query.collision_mask = bullet_collision_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var result : Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if !result:
		return
	var player : CharacterBody3D = result["collider"] as CharacterBody3D
	if !player:
		return
	if player.has_meta("id"):
		var id : int = player.get_meta("id")
		var roll: String = "nun"
		if player.has_meta("roll"):
			roll = player.get_meta("roll")
		else:
			roll = GameManager.get_roll(id)
		if roll == "Hider":
			if GameManager.is_player_playing(id):
				GameManager.kill_hider(id)
			else:
				print("player not in game")
				player.queue_free()
			printt("killed -",id)
	printt(player,player.get_meta_list(),result)
	
	
