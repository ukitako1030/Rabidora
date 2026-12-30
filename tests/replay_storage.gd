extends SceneTree

const Tape := preload("res://scripts/replay/tape.gd")
const NO_INPUT := preload("res://scripts/partner_input.gd").NOTHING
const RESULT := {"cleared": true, "falls": 1, "seconds": 1.0 / 60.0, "shard": true}

var failures := 0
var checks := 0
var directory := OS.get_temp_dir().path_join("labydra-replay-test-" + Crypto.new().generate_random_bytes(8).hex_encode())


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_round_trip()
	_invalid_inputs()
	_invalid_files()
	_retention()
	_frame_limit()
	print("Replay storage: %d/%d passed" % [checks - failures, checks])
	var dir := DirAccess.open(directory)
	if dir != null:
		for filename in dir.get_files():
			dir.remove(filename)
		DirAccess.remove_absolute(directory)
	quit(int(failures > 0))


func _round_trip() -> void:
	var tape := Tape.new(directory)
	_check(tape.begin(16, "athena") == OK, "EX stage can be recorded")
	var luna := {"axis": -0.012345678901234, "vertical": 0.876543210987654, "jump": true, "use": false, "form": true}
	var athena := {"axis": 1.0, "vertical": -1.0, "jump": false, "use": true, "form": false}
	_check(tape.record_input(0, luna) == OK, "Record Luna")
	_check(tape.frame_count == 0 and tape.save(RESULT).is_empty(), "Do not persist half a frame")
	_check(tape.record_input(1, athena) == OK, "Record Athena")
	var result := RESULT.duplicate()
	result.dialogue = "private"
	var id := tape.save(result)
	_check(not id.is_empty(), "Saved replay")
	var saved := Tape.list_saved(directory)
	_check(saved.size() == 1, "List isolated replay")
	if saved.size() == 1:
		var info: Dictionary = saved[0]
		_check(info.id == id and info.stage == 16 and info.mode == "athena" and info.frame_count == 1,
			"Metadata includes scene stage, mode, and frame count")
		_check(info.created_at > 0 and info.summary == RESULT, "Only approved fields are stored")
	var player := Tape.new(directory)
	_check(player.load_saved(id) == OK, "Load from disk")
	_check(player.has_next_frame() and player.next_input(1).is_empty(), "Read requires Luna first")
	_check(not player.matches_result(RESULT), "Require complete consumption before matching")
	_check(player.next_input(0) == luna and player.next_input(1) == athena, "Exact analog values and action flags round-trip")
	_check(not player.has_next_frame() and player.next_input(0).is_empty(), "End of input")
	_check(player.matches_result(RESULT), "Verify the saved outcome")
	var mismatched := RESULT.duplicate()
	mismatched.shard = false
	_check(not player.matches_result(mismatched), "Reject a different outcome")
	player.rewind()
	_check(player.next_input(0) == luna and player.next_input(1) == athena, "Rewind to the first frame")
	_check(Tape.delete_saved(id, directory) == OK and Tape.list_saved(directory).is_empty(), "Delete saved replay")
	_check(player.load_saved(id) != OK and not player.has_next_frame(), "A failed load clears old playback")


func _invalid_inputs() -> void:
	var tape := Tape.new(directory)
	_check(tape.begin(0, "luna") == ERR_INVALID_PARAMETER, "Reject invalid stage")
	_check(tape.begin(1, "unknown") == ERR_INVALID_PARAMETER, "Reject invalid mode")
	_check(tape.begin(11, "pair") == OK and tape.record_input(1, NO_INPUT) == ERR_INVALID_PARAMETER,
		"Reject reversed input order")
	_check(tape.save(RESULT).is_empty(), "Reversed input order invalidates recording")
	for axis in [INF, NAN, 1.001, "0"]:
		tape.begin(12, "watch")
		var invalid := NO_INPUT.duplicate()
		invalid.axis = axis
		_check(tape.record_input(0, invalid) == ERR_INVALID_DATA and tape.save(RESULT).is_empty(),
			"Reject invalid axis %s" % [axis])
	tape.begin(12, "watch")
	_check(tape.record_input(0, {"axis": 0, "jump": false, "use": false}) == OK,
		"Defaults for older inputs without form and vertical")
	_check(tape.record_input(1, NO_INPUT) == OK, "Complete input frame")
	var impossible := RESULT.duplicate()
	impossible.seconds = 1.0
	_check(tape.save(impossible).is_empty(), "Reject impossible duration")
	var partial := RESULT.duplicate()
	partial.cleared = false
	var id := tape.save(partial)
	_check(not id.is_empty() and tape.load_saved(id) == OK and not tape.summary.cleared,
		"Optional incomplete run loads as incomplete")
	_check(Tape.delete_saved(id, directory) == OK, "Delete optional run")
	_check(Tape.delete_saved("../progress.cfg", directory) == ERR_INVALID_PARAMETER, "Reject paths instead of IDs")


func _invalid_files() -> void:
	var tape := Tape.new(directory)
	var id := _save_neutral(tape)
	if id.is_empty():
		_check(false, "Create corrupt-file fixture")
		return
	var path := directory.path_join(id + ".ldrp")
	var bytes := FileAccess.get_file_as_bytes(path)
	var original := bytes.duplicate()
	bytes[bytes.size() - 1] ^= 1
	_write(path, bytes)
	_check(tape.load_saved(id) == ERR_FILE_CORRUPT and not tape.has_next_frame(), "Reject altered compressed body")
	bytes = original.duplicate()
	bytes.encode_u32(24, Tape.MAX_FRAMES + 1)
	_write(path, bytes)
	_check(Tape.list_saved(directory).is_empty() and tape.load_saved(id) == ERR_FILE_CORRUPT, "Reject oversized frame count")
	bytes = original.duplicate()
	bytes.encode_u64(16, 1)
	_write(path, bytes)
	_check(tape.load_saved(id) == ERR_FILE_CORRUPT, "Reject altered metadata")
	bytes = original.duplicate()
	bytes.encode_u16(6, 2)
	_write(path, bytes)
	_check(tape.load_saved(id) == ERR_FILE_UNRECOGNIZED, "Reject incompatible rules revision")
	_write(path, original.slice(0, original.size() - 1))
	_check(Tape.list_saved(directory).is_empty() and tape.load_saved(id) == ERR_FILE_CORRUPT, "Reject truncated file")
	_check(Tape.delete_saved(id, directory) == OK, "Corrupt replay can be deleted by ID")


func _retention() -> void:
	var tape := Tape.new(directory)
	var ids := PackedStringArray()
	for index in range(Tape.RETAINED + 3):
		ids.append(_save_neutral(tape))
	ids.sort()
	ids.reverse()
	var saved := Tape.list_saved(directory)
	var actual := PackedStringArray()
	for info in saved:
		actual.append(info.id)
	_check(actual == ids.slice(0, Tape.RETAINED), "Keep the newest fifteen runs")


func _frame_limit() -> void:
	var tape := Tape.new(directory)
	tape.begin(6, "luna")
	for index in range(Tape.MAX_FRAMES):
		if tape.record_input(0, NO_INPUT) != OK or tape.record_input(1, NO_INPUT) != OK:
			_check(false, "Recording stopped before the frame limit at %d" % index)
			return
	_check(tape.frame_count == Tape.MAX_FRAMES, "Accept exactly one hour of physical frames")
	var id := tape.save(RESULT)
	_check(not id.is_empty(), "Save at the frame limit")
	if not id.is_empty():
		var bytes := FileAccess.get_file_as_bytes(directory.path_join(id + ".ldrp"))
		_check(bytes.size() < 8192, "Repeated idle frames compress to a small file")
		Tape.delete_saved(id, directory)
	_check(tape.record_input(0, NO_INPUT) != OK and tape.save(RESULT).is_empty(),
		"Prevent silently saving a truncated run")


func _save_neutral(tape: RefCounted) -> String:
	tape.begin(1, "luna")
	tape.record_input(0, NO_INPUT)
	tape.record_input(1, NO_INPUT)
	return tape.save(RESULT)


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _check(value: bool, why: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(why)
