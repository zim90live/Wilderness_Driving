extends SceneTree
func _initialize() -> void:
	var path:="res://build/Sable.iconset/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	for n in [16,32,128,256,512]:
		for scale in [1,2]:
			var image:=Image.new()
			var err:=image.load_svg_from_string(FileAccess.get_file_as_string("res://assets/badge.svg"),n*scale/512.)
			assert(err==OK)
			var file:=path+"icon_%dx%d%s.png"%[n,n,"@2x" if scale==2 else ""]
			image.save_png(file)
	quit()
