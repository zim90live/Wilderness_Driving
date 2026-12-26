extends SceneTree
## Package generated numeric data. These binary intermediates are disposable.
func _initialize()->void:
	const N:=1441
	for channel:String in ["elevation","slope"]:
		var data:=FileAccess.get_file_as_bytes("res://tools/divide-"+channel+".bin")
		var geometry:=channel=="elevation"
		if data.size()!=N*N*(2 if geometry else 4):
			printerr("Run tools/divide.py to rebuild ",channel)
			quit(1)
			return
		var field:=Image.create_from_data(N,N,false,Image.FORMAT_RH if geometry else Image.FORMAT_RGBA8,data)
		if not geometry:field.generate_mipmaps()
		var err:=ResourceSaver.save(field,"res://assets/valley/divide_"+channel+".res",ResourceSaver.FLAG_COMPRESS)
		print(channel," ",error_string(err))
		if err!=OK:
			quit(err)
			return
	quit()
