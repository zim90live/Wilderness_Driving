extends SceneTree
## Read the licensing metadata included with the installed engine.
func _initialize() -> void:
	var f:=FileAccess.open("res://docs/Godot-Licenses.txt",FileAccess.WRITE)
	if not f:
		quit(1)
		return
	f.store_line("Godot Engine "+Engine.get_version_info().string+"  |  https://godotengine.org/license/")
	f.store_line(Engine.get_license_text())
	f.store_line("\nTHIRD-PARTY NOTICES FROM THE GODOT ENGINE BUILD")
	for component in Engine.get_copyright_info():
		f.store_line("\n"+component.name)
		for part in component.parts:
			f.store_line("  "+", ".join(part.files))
			f.store_line("  "+"\n  ".join(part.copyright))
			f.store_line("  "+part.license)
	f.store_line("\nLICENSE TEXTS")
	var licenses:=Engine.get_license_info()
	for id in licenses:
		f.store_line("\n"+id+"\n"+licenses[id])
	f.close()
	quit()
