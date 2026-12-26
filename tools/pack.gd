extends SceneTree
## Pack deterministic floating-point heights so exports need no Python or loose binaries.
func _initialize() -> void:
	var data := FileAccess.get_file_as_bytes("res://tools/heights.bin")
	assert(data.size() == 1281*1281*4)
	var map := Image.create_from_data(1281,1281,false,Image.FORMAT_RF,data)
	var err := ResourceSaver.save(map,"res://assets/valley/height.res",ResourceSaver.FLAG_COMPRESS)
	print("heightmap ",error_string(err))
	quit(err)
