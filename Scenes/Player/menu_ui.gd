extends Control


@export var _quit_btn : Button


func _ready() -> void:
	_quit_btn.pressed.connect(_on_quit_btn)



func _on_quit_btn():
	GameManager.quit_game()
