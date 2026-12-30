extends SceneTree

const RUNTIME_PATHS := [
	"project\\.binary",
	"\\.godot/(global_script_class_cache\\.cfg|uid_cache\\.bin)",
	"\\.godot/exported/[0-9]+/export-[0-9a-f]{32}-[a-zA-Z0-9_-]+\\.scn",
	"\\.godot/imported/[a-zA-Z0-9_-]+\\.(png|svg|ogg|wav)-[0-9a-f]{32}\\.(ctex|oggvorbisstr|sample)",
	"art/([a-zA-Z0-9_-]+\\.png\\.import|atlas\\.svg(\\.import)?|hall\\.gdshader)",
	"audio/([a-zA-Z0-9_-]+\\.ogg|sfx/[a-zA-Z0-9_-]+\\.wav)\\.import",
	"docs/concepts/stage-08/stage-08-wide\\.png\\.import",
	"scenes/[a-zA-Z0-9_-]+\\.tscn\\.remap",
	"scripts/puzzles/crew/(crew|team_one|team_two)\\.png\\.import",
	"scripts/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+\\.(gdshader|gd\\.remap|gdc)",
]

var _valid := true

func _initialize() -> void:
	var runtime_path := RegEx.create_from_string("^res://(" + "|".join(RUNTIME_PATHS) + ")$")
	var packed_files := _list_packed_files("res://")
	for path in packed_files:
		if runtime_path.search(path) == null:
			_fail("Unexpected file in game pack: " + path)
	if not packed_files.has("res://scenes/campaign.tscn.remap"):
		_fail("The main scene is missing from the game pack.")
	var campaign_script := load("res://scripts/campaign.gd") as GDScript
	if campaign_script == null or not campaign_script.can_instantiate():
		_fail("The main scene script could not be loaded from the game pack.")

	# Headless gameplay skips audio, so exercise the dynamic loads here.
	var audio_script := load("res://scripts/stage_audio.gd") as GDScript
	if audio_script == null:
		_fail("The audio player script is missing from the game pack.")
	else:
		var constants := audio_script.get_script_constant_map()
		var tracks := {}
		for key: String in constants["TRACKS"]:
			tracks[key] = true
		for key: String in tracks:
			_check_audio("res://audio/%s.ogg" % key, packed_files)
		for key: String in constants["CUES"] + ["current"]:
			_check_audio("res://audio/sfx/%s.wav" % key, packed_files)

	if _valid:
		print("Verified %d packed game resources and all audio streams." % packed_files.size())
	quit(0 if _valid else 1)

func _list_packed_files(path: String) -> PackedStringArray:
	var result := PackedStringArray()
	var folder := DirAccess.open(path)
	if folder == null:
		_fail("Cannot read game pack directory: " + path)
		return result
	folder.include_hidden = true
	for file in folder.get_files():
		result.append(path.path_join(file))
	for dir in folder.get_directories():
		result.append_array(_list_packed_files(path.path_join(dir)))
	return result

func _check_audio(path: String, packed_files: PackedStringArray) -> void:
	if not packed_files.has(path + ".import") or not load(path) is AudioStream:
		_fail("Audio resource missing from game pack: " + path)

func _fail(message: String) -> void:
	_valid = false
	push_error(message)
