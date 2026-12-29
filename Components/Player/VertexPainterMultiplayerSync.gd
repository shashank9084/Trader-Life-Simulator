extends Node
class_name VertexPainterMultiplayerSync

@export var vertex_painter : VertexPainter


var previour_colors : PackedColorArray


func _ready() -> void:
	vertex_painter.colors_applied.connect(_on_colors_applied)


func _on_colors_applied(_colors :PackedColorArray):
	var index := 0
	var _changed_colors : Dictionary[int,Color] = {}
	if previour_colors.size() == _colors.size():
		for color in _colors:
			if previour_colors.get(index) != _colors.get(index):
				_changed_colors[index] = color
			index += 1
		var packed := ColorDictionaryCompressor.compress(_changed_colors)
		_rpc_colors_dictionary.rpc(packed)
	previour_colors = _colors.duplicate()
	
@rpc("any_peer","call_remote","reliable")
func _rpc_colors_dictionary(data : PackedByteArray):
	var restored := ColorDictionaryCompressor.decompress(data)
	if !restored.is_empty():
		vertex_painter._over_apply_to_mesh(restored)
	

func get_array_size_mb(data: Variant) -> float:
	var bytes_per_element := 0

	match typeof(data):
		TYPE_PACKED_BYTE_ARRAY:
			bytes_per_element = 1
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
			bytes_per_element = 4
		TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			bytes_per_element = 8
		TYPE_PACKED_VECTOR2_ARRAY:
			bytes_per_element = 8
		TYPE_PACKED_VECTOR3_ARRAY:
			bytes_per_element = 12
		TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			bytes_per_element = 16
		TYPE_PACKED_STRING_ARRAY:
			return -1.0
		_:
			return -1.0

	return ((data.size() * bytes_per_element) / 1048576.0 ) * 1000

	
	
	
	
func compress_array_colors(_colors: PackedColorArray) -> PackedByteArray:
	var raw := _colors.to_byte_array()
	return raw.compress(FileAccess.COMPRESSION_ZSTD)
			
			
func decompress_array_colors(compressed: PackedByteArray, original_size: int) -> PackedColorArray:
	var raw := compressed.decompress(original_size, FileAccess.COMPRESSION_ZSTD)
	var _colors := PackedColorArray()
	_colors = raw.to_color_array()
	return _colors
