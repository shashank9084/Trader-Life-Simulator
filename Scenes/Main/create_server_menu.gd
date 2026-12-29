extends Control


@export var create_server_btn : Button
@export var create_session_btn : Button
@export var main_menu : Control
@export var server_name_input : LineEdit

var server_name = "Basic Machha Mimic Server"

func _ready() -> void:
	create_server_btn.pressed.connect(_on_create_server_pressed)
	create_session_btn.pressed.connect(_on_create_session_pressed)
	server_name_input.text_submitted.connect(_on_server_name_input_submitted)
	NetworkManager.server_created.connect(_on_server_created)
	NetworkManager.server_creation_failed.connect(_on_server_creation_failed)
	
	
func _on_server_name_input_submitted(text : String):
	text = text.strip_edges()
	if text.is_empty():
		text = "Basic Machha Mimic Server"
	server_name = text

func _on_create_session_pressed():
	create_session_btn.disabled = true
	NetworkManager.host_session(server_name)

func _on_create_server_pressed():
	create_server_btn.disabled = true
	NetworkManager.host_server(server_name)
	
func _on_server_created():
	main_menu.switch_to_lobby()
	create_server_btn.disabled = false
	create_session_btn.disabled = false
	
func _on_server_creation_failed():
	create_server_btn.disabled = false
	create_session_btn.disabled = false
	
		
