extends Node
class_name UiChanger

	
#Dictionary[Button,Array[ Ui , DO HIDE OLD]
@export var selected_ui : Dictionary[Button,Array] 
@export var current_ui : Control
@export var vertex_painter : VertexPainter
@export var paint_collision_detector : PaintCollisionDetector
@export var animation_tree : AnimationTree

func _ready() -> void:
	for btn : Button in selected_ui.keys():
		var control : Control = get_node(selected_ui[btn][0])
		control.visible = false
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.pressed.connect(_change_ui.bind(control,selected_ui[btn].get(1)))
	_change_ui(current_ui,false)


func change_ui(ui_name : StringName):
	for _array : Array in selected_ui.values():
		var ui : Control = get_node(_array[0])
		if ui.name == ui_name:
			var do_hide = _array.get(1)
			_change_ui(ui,do_hide)
			break
			
func _change_ui(ui : Control, do_hide : bool):
	match ui.name:
			"PaintUi":
				animation_tree.active = false
				paint_collision_detector.setup_collision()
				vertex_painter.setup_mesh()
	match current_ui.name:
			"PaintUi":
				animation_tree.active = true
				paint_collision_detector.clear_collision()
	
	current_ui.visible = !do_hide
	current_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.visible = true
	ui.mouse_filter = Control.MOUSE_FILTER_STOP
	current_ui = ui
