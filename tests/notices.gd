extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var bundle := args[0] if not args.is_empty() else "Windows"
	if not bundle.begins_with("Windows") or not bundle.is_valid_filename():
		quit(2)
		return
	var f := FileAccess.open("res://build/%s/THIRD-PARTY.txt"%bundle,FileAccess.WRITE)
	if f == null:
		quit(1)
		return
	f.store_line("Labyrinth of Pandora   /   Powered by Godot Engine\n")
	f.store_line(Engine.get_license_text())
	f.store_line("\nThird-party components\n")
	for entry in Engine.get_copyright_info():
		f.store_line(entry.name)
		for part in entry.parts:
			for holder in part.copyright:
				f.store_line("  "+holder)
			f.store_line("  License: "+part.license)
		f.store_line("")
	var licenses := Engine.get_license_info()
	for license in licenses:
		f.store_line("\n"+license+"\n")
		f.store_line(licenses[license])
	f.close()
	quit()