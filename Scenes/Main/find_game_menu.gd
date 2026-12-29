extends Control

@export var join_server_btn : Button 
@export var join_session_btn : Button 
@export var _server_ip_address_input : LineEdit

@export var main_menu : Control


var _server_ip_address : String = "127.0.0.1"


func _ready() -> void:
	_server_ip_address_input.text_submitted.connect(_on_server_ip_address_text_submitted)
	join_server_btn.pressed.connect(_on_join_server_btn_pressed)
	join_session_btn.pressed.connect(_on_join_session_btn_pressed)
	NetworkManager.joined_server.connect(_on_joined_server)
	NetworkManager.failed_to_join_server.connect(_on_failed_to_join_server)
	
	
	
func _on_server_ip_address_text_submitted(_text : String):
	_text = _text.strip_edges()
	if _text.is_empty():
		_text = "127.0.0.1"
	_server_ip_address = _text
	
	
func _on_join_server_btn_pressed():
	join_server_btn.disabled = true
	NetworkManager.join_server(_server_ip_address)

func _on_join_session_btn_pressed():
	join_session_btn.disabled = true
	NetworkManager.join_session(_server_ip_address)

func _on_joined_server():
	main_menu.switch_to_lobby()
	join_server_btn.disabled = false
	join_session_btn.disabled = false
	
func _on_failed_to_join_server():
	join_server_btn.disabled = false
	join_session_btn.disabled = false
	
