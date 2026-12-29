extends Node3D


@export var seeker_stage_area : Area3D

var seeker_stage_players : Array[int]

func _ready() -> void:
	seeker_stage_area.body_entered.connect(_on_seeker_stage_area_body_entered)
	seeker_stage_area.body_exited.connect(_on_seeker_stage_area_body_exited)

func get_seekers() -> Array[int]:
	var players := GameManager.main_game_peers.keys() if seeker_stage_players.is_empty() else seeker_stage_players
	var index = randi_range(0,players.size() - 1)
	return [players.get(index)]


func _on_seeker_stage_area_body_entered(body: Node3D) -> void:
	if body.has_meta("id"):
		var id : int = body.get_meta("id")
		seeker_stage_players.append(id)


func _on_seeker_stage_area_body_exited(body: Node3D) -> void:
	if body.has_meta("id"):
		var id : int = body.get_meta("id")
		seeker_stage_players.erase(id)
