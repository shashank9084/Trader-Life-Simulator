extends Control



@export var name_line_edit : LineEdit




func _ready() -> void:
	name_line_edit.text_submitted.connect(_on_name_text_submitted)
	await get_tree().process_frame
	name_line_edit.text = DataManeger.player_setting_data["name"]
	
	
func _on_name_text_submitted(text : String):
	text = text.strip_edges()
	if text.is_empty():
		text = "Newbie"
	DataManeger.set_player_internal_data("name",text)
	
	
