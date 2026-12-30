extends SceneTree
const Ledger = preload("res://scripts/archive.gd")
class Host extends RefCounted:
	var shards := {}
	var memory_slot := 1
class Screen extends "res://scripts/menus.gd":
	func _process(_dt): pass
	func _draw():
		regions.clear()
		Archive.draw(self)
func _initialize():
	call_deferred("run")
func run():
	if "--verify" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	var wrapper = Node.new()
	root.add_child(wrapper)
	var screen = Screen.new()
	wrapper.add_child(screen)
	var host = Host.new()
	screen.host = host
	screen.size = Vector2(1672,940)
	screen.queue_redraw()
	await process_frame
	await process_frame
	assert(screen.regions.size() == 16)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	root.get_texture().get_image().save_png("res://build/Archive-locked.png")
	for id in Ledger.IDS:
		assert(screen.regions.has("memory_%d" % id))
		host.shards[str(id)] = true
		host.memory_slot = id
		screen.queue_redraw()
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	root.get_texture().get_image().save_png("res://build/Archive.png")
	DisplayServer.window_set_size(Vector2i(1672,940))
	await process_frame
	await process_frame
	screen.queue_redraw()
	await process_frame
	root.get_texture().get_image().save_png("res://build/Archive-large.png")
	print("ARCHIVE VERIFY OK: 15 entries and back")
	quit()
