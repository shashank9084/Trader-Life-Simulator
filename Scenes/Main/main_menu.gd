extends Control

@export var settings_btn : Button
@export var create_lobby_btn : Button
@export var find_lobby_btn : Button
@export var menu_tabs : TabContainer
@export var back_btns : Array[Button]
@export var quit_btn : Button

@export var start_tab = 0

@export var lobby_menu : Control

func _ready() -> void:
	for btn : Button in back_btns:
		btn.pressed.connect(_back_btn_pressed)
	create_lobby_btn.pressed.connect(_on_create_lobby_btn_pressed)
	find_lobby_btn.pressed.connect(_on_find_lobby_btn_pressed)
	quit_btn.pressed.connect(_on_quit_btn_pressed)
	settings_btn.pressed.connect(_on_settings_menu_pressed)
	
	menu_tabs.current_tab = start_tab
	
func _on_settings_menu_pressed():
	menu_tabs.current_tab = 4
	
func _on_quit_btn_pressed():
	get_tree().quit()
	
func _on_create_lobby_btn_pressed():
	menu_tabs.current_tab = 1
	
func _on_find_lobby_btn_pressed():
	menu_tabs.current_tab = 2
	
func _back_btn_pressed():
	menu_tabs.current_tab = 0

func switch_to_lobby():
	menu_tabs.current_tab = 3

func switch_to_main_menu():
	menu_tabs.current_tab = 0


func rebuild_lobby():
	menu_tabs.current_tab = 3
	lobby_menu.rebuild_lobby()
