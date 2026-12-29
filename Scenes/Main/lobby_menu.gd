
extends Control

@export var players_list: VBoxContainer
@export var server_ip_label: Label
@export var server_name_label: Label
@export var leave_btn: Button
@export var start_btn: Button

@export var main_menu : Control

var players: Dictionary[int, Dictionary] = {}

var player_tab_label_settings := LabelSettings.new()


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.players_list_changed.connect(_on_player_list_changed)
	NetworkManager.server_created.connect(_on_server_created)
	NetworkManager.server_info_changed.connect(_on_server_info_changed)
	NetworkManager.player_info_changed.connect(_on_player_info_changed)
	leave_btn.pressed.connect(_on_leave_btn_pressed)
	start_btn.pressed.connect(_on_start_btn_pressed)
	
	player_tab_label_settings.outline_size = 7
	player_tab_label_settings.outline_color = Color.BLACK
	
	for _tab in players_list.get_children():
		_tab.queue_free()
	
	
		
	

func _on_start_btn_pressed():
	if !multiplayer.is_server():
		return
	GameManager.start_game()

func _on_leave_btn_pressed():
	NetworkManager.leave_server()
	main_menu.switch_to_main_menu()

func _on_connected_to_server() -> void:
	_update_server_buttons()
	
func _update_server_buttons():
	start_btn.visible = multiplayer.is_server()

func _on_server_disconnected():
	main_menu.switch_to_main_menu()

func _on_server_created():
	start_btn.visible = multiplayer.is_server()

func _on_server_info_changed(_info : Dictionary):
	server_ip_label.text = _info["ip_address"]
	server_name_label.text = _info["name"]

func _on_player_list_changed(_players: Dictionary[int, Dictionary]) -> void:
	for id in players.keys():
		if not _players.has(id):
			_remove_player(id)
			
	for id in _players.keys():
		if not players.has(id):
			_add_player(id,_players[id])
	players = _players.duplicate(true)

func _add_player(id: int, _data : Dictionary) -> void:
	
	var _container := PanelContainer.new()
	var _hboxcontainer := HBoxContainer.new()
	var _name_label := Label.new()
	var _kick_btn := Button.new()
	
	_name_label.set_h_size_flags(Control.SIZE_EXPAND)
	_name_label.text = _data["name"]
	_name_label.label_settings = player_tab_label_settings
	_kick_btn.text = "X"
	_container.theme_type_variation = "PlayerTab"
	_container.set_meta("peer_id",id)
	_name_label.name = "name"
	_hboxcontainer.name = "InfoNodesContainer"
	
	
	_kick_btn.pressed.connect(func(): NetworkManager.kick_player(id))
	
	
	_hboxcontainer.add_child(_name_label)
	_container.add_child(_hboxcontainer)
	players_list.add_child(_container)
	if multiplayer.is_server() && id != 1:
		_hboxcontainer.add_child(_kick_btn)
	
	

func _remove_player(id: int) -> void:
	for player_tab in players_list.get_children():
		if player_tab.has_meta("peer_id"):
			if id == player_tab.get_meta("peer_id"):
				player_tab.queue_free()
		else:
			player_tab.queue_free()

func _on_player_info_changed(info : String, value, id : int):
	for player_tab in players_list.get_children():
		if player_tab.has_meta("peer_id"):
			if id == player_tab.get_meta("peer_id"):
				var _info_node = player_tab.get_node_or_null("InfoNodesContainer/"+info)
				if _info_node:
					if info == "name":
						_info_node.text = value
	

func rebuild_lobby():
	var _players := NetworkManager.players.duplicate(true)
	_on_player_list_changed(_players)
	if multiplayer.is_server():
		_on_server_info_changed(NetworkManager.server_info.duplicate(true))
	else:
		NetworkManager.sync_server_info.rpc_id(1)
	_update_server_buttons()
