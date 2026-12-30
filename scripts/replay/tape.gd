extends RefCounted

const Data := preload("res://scripts/chapters.gd")
const DIRECTORY := "user://replays"
const RETAINED := 15
const TICKS_PER_SECOND := 60
const MAX_FRAMES := TICKS_PER_SECOND * 60 * 60

const _MAGIC := 0x5052444c # LDRP in little-endian order.
const _FORMAT_VERSION := 1
const _RELAY_FORMAT_VERSION := 2
const _RULES_VERSION := 1
# Separate rules family. Small revisions remain reserved for the original rooms.
const _JOURNEY_PREVIEW := 0x1001
const _JOURNEY_V16 := 0x1002
const _JOURNEY_V17 := 0x1003
const _JOURNEY_V18 := 0x1004
const _JOURNEY_RULES := 0x1005
const _SUPPORTED_RULES := [_RULES_VERSION,_JOURNEY_PREVIEW,_JOURNEY_V16,_JOURNEY_V17,_JOURNEY_V18,_JOURNEY_RULES]
const Route := preload("res://scripts/journey/route.gd")
const _METADATA_SIZE := 44
const _RELAY_METADATA_SIZE := _METADATA_SIZE + 8
const _CHECKSUM_SIZE := 32
const _PLAYER_BYTES := 17
const _FRAME_BYTES := 2 * _PLAYER_BYTES
const _MAX_COMPRESSED_SIZE := MAX_FRAMES * _FRAME_BYTES + 65536
const _MODES := ["pair", "luna", "athena", "watch"]
const _EXTENSION := ".ldrp"

var stage: int:
	get: return _stage
var journey := false
var preview_rules := false
var previous_journey := false
var before_puzzles := false
var before_hold := false
var mode: String:
	get: return _mode
var signal_seed: int:
	get: return _signal_seed
var frame_count: int:
	get: return _frame_count
var summary: Dictionary:
	get: return _summary.duplicate()

var _directory: String
var _stage := 0
var _mode := ""
var _signal_seed := 0
var _frame_count := 0
var _summary := {}
var _frames := PackedByteArray()
var _recording := false
var _playing := false
var _cursor := 0
var _next_player := 0

func _init(directory := DIRECTORY) -> void:
	_directory = directory


func begin(scene_stage: int, play_mode: String, seed_value := 0, in_journey := false) -> Error:
	_reset()
	if scene_stage < 1 or scene_stage > (Route.LAST_ROOM if in_journey else Data.FINAL_FOUNDRY) or play_mode not in _MODES:
		return ERR_INVALID_PARAMETER
	if Engine.physics_ticks_per_second != TICKS_PER_SECOND:
		return ERR_UNAVAILABLE
	_stage = scene_stage
	journey = in_journey
	_mode = play_mode
	if _stage >= Data.FIRST_RELAY:
		_signal_seed = seed_value
	_recording = true
	return OK


func record_input(player_index: int, input: Dictionary) -> Error:
	if not _recording:
		return ERR_UNCONFIGURED
	if player_index != _next_player:
		_recording = false
		return ERR_INVALID_PARAMETER
	if _frame_count >= MAX_FRAMES:
		_recording = false
		return ERR_OUT_OF_MEMORY
	var axis: Variant = input.get("axis")
	var vertical: Variant = input.get("vertical", 0.0)
	var jump: Variant = input.get("jump")
	var use: Variant = input.get("use")
	var form: Variant = input.get("form", false)
	if not (_valid_axis(axis) and _valid_axis(vertical) and jump is bool and use is bool and form is bool):
		_recording = false
		return ERR_INVALID_DATA
	var buttons := int(jump) | (int(use) << 1) | (int(form) << 2)
	var offset := _frame_count * _FRAME_BYTES
	if player_index == 0:
		var error := _frames.resize(offset + _FRAME_BYTES)
		if error != OK:
			_recording = false
			return error
	_write_player(_frames, offset + player_index * _PLAYER_BYTES, float(axis), float(vertical), buttons)
	_frame_count += player_index
	_next_player = 1 - player_index
	return OK


func save(result: Dictionary) -> String:
	if not _recording or _next_player != 0 or _frame_count == 0 or not _valid_result(result, _frame_count):
		return ""
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory)) != OK:
		return ""
	var now := Time.get_unix_time_from_system()
	var id := "%013d-%s" % [int(now * 1000.0), Crypto.new().generate_random_bytes(8).hex_encode()]
	if not _valid_id(id):
		return ""
	var data := _frames.compress(FileAccess.COMPRESSION_DEFLATE)
	if data.is_empty() or data.size() > _MAX_COMPRESSED_SIZE:
		return ""
	var metadata := _encode_metadata(result, int(now), data.size())
	var path := _directory.path_join(id + _EXTENSION)
	var temporary := path + ".tmp"
	if FileAccess.file_exists(path) or FileAccess.file_exists(temporary):
		return ""
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_buffer(metadata)
	file.store_buffer(_checksum(metadata, data))
	file.store_buffer(data)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return ""
	_summary = _copy_result(result)
	var saved := list_saved(_directory)
	for index in range(RETAINED, saved.size()):
		delete_saved(saved[index].id, _directory)
	return id


static func list_saved(directory := DIRECTORY) -> Array[Dictionary]:
	var saved: Array[Dictionary] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return saved
	var names := dir.get_files()
	names.reverse()
	for filename in names:
		if not filename.ends_with(_EXTENSION):
			continue
		var id := filename.trim_suffix(_EXTENSION)
		if not _valid_id(id) or dir.is_link(filename):
			continue
		var file := FileAccess.open(directory.path_join(filename), FileAccess.READ)
		if file == null:
			continue
		var info := _decode_metadata(_read_metadata(file), file.get_length())
		file.close()
		if not info.is_empty():
			info.id = id
			saved.append(info)
	return saved


static func delete_saved(id: String, directory := DIRECTORY) -> Error:
	if not _valid_id(id):
		return ERR_INVALID_PARAMETER
	return DirAccess.remove_absolute(directory.path_join(id + _EXTENSION))


func load_saved(id: String) -> Error:
	_reset()
	if not _valid_id(id):
		return ERR_INVALID_PARAMETER
	if Engine.physics_ticks_per_second != TICKS_PER_SECOND:
		return ERR_UNAVAILABLE
	var filename := id + _EXTENSION
	var dir := DirAccess.open(_directory)
	if dir == null or dir.is_link(filename):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(_directory.path_join(filename), FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var metadata := _read_metadata(file)
	if metadata.size() >= _METADATA_SIZE and metadata.decode_u32(0) == _MAGIC:
		if metadata.decode_u16(4) not in [_FORMAT_VERSION,_RELAY_FORMAT_VERSION] or metadata.decode_u16(6) not in _SUPPORTED_RULES:
			return ERR_FILE_UNRECOGNIZED
	var info := _decode_metadata(metadata, file.get_length())
	if info.is_empty():
		return ERR_FILE_CORRUPT
	var expected_checksum := file.get_buffer(_CHECKSUM_SIZE)
	var data := file.get_buffer(metadata.decode_u32(40))
	file.close()
	if data.size() != metadata.decode_u32(40) or expected_checksum != _checksum(metadata, data):
		return ERR_FILE_CORRUPT
	var expected_bytes: int = info.frame_count * _FRAME_BYTES
	var decoded := data.decompress(expected_bytes, FileAccess.COMPRESSION_DEFLATE)
	if decoded.size() != expected_bytes:
		return ERR_FILE_CORRUPT
	for offset in range(0, decoded.size(), _PLAYER_BYTES):
		if decoded[offset + 16] > 7 or not _valid_axis(decoded.decode_double(offset)) or not _valid_axis(decoded.decode_double(offset + 8)):
			return ERR_FILE_CORRUPT
	_stage = info.stage
	journey = info.get("journey",false)
	preview_rules = metadata.decode_u16(6)==_JOURNEY_PREVIEW
	previous_journey = metadata.decode_u16(6) in [_JOURNEY_PREVIEW,_JOURNEY_V16]
	before_puzzles = journey and metadata.decode_u16(6) not in [_JOURNEY_V18,_JOURNEY_RULES]
	before_hold = journey and metadata.decode_u16(6) != _JOURNEY_RULES
	_mode = info.mode
	_signal_seed = info.get("signal_seed",0)
	_frame_count = info.frame_count
	_summary = info.summary
	_frames = decoded
	_playing = true
	return OK


func has_next_frame() -> bool:
	return _playing and _cursor < _frame_count



func next_input(player_index: int) -> Dictionary:
	if not has_next_frame() or player_index != _next_player:
		return {}
	var offset := _cursor * _FRAME_BYTES + player_index * _PLAYER_BYTES
	var buttons := _frames[offset + 16]
	_next_player = 1 - player_index
	_cursor += player_index
	return {
		"axis": _frames.decode_double(offset),
		"vertical": _frames.decode_double(offset + 8),
		"jump": bool(buttons & 1),
		"use": bool(buttons & 2),
		"form": bool(buttons & 4),
	}


func rewind() -> void:
	if _playing:
		_cursor = 0
		_next_player = 0


func matches_result(actual: Dictionary) -> bool:
	if not _playing or has_next_frame() or not _valid_result(actual, _frame_count):
		return false
	return actual.cleared == _summary.cleared and actual.falls == _summary.falls \
		and actual.shard == _summary.shard and absf(float(actual.seconds) - _summary.seconds) <= 0.000001


func _reset() -> void:
	_stage = 0
	journey = false
	preview_rules = false
	previous_journey = false
	before_puzzles = false
	before_hold = false
	_mode = ""
	_signal_seed = 0
	_frame_count = 0
	_summary.clear()
	_frames.clear()
	_recording = false
	_playing = false
	_cursor = 0
	_next_player = 0


func _encode_metadata(result: Dictionary, created_at: int, compressed_size: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	var relay := _stage >= Data.FIRST_RELAY
	bytes.resize(_RELAY_METADATA_SIZE if relay else _METADATA_SIZE)
	bytes.fill(0)
	bytes.encode_u32(0, _MAGIC)
	bytes.encode_u16(4, _RELAY_FORMAT_VERSION if relay else _FORMAT_VERSION)
	bytes.encode_u16(6, _JOURNEY_RULES if journey else _RULES_VERSION)
	bytes.encode_u16(8, TICKS_PER_SECOND)
	bytes[10] = _stage
	bytes[11] = _MODES.find(_mode)
	bytes[12] = int(result.cleared) | (int(result.shard) << 1)
	bytes.encode_u64(16, created_at)
	bytes.encode_u32(24, _frame_count)
	bytes.encode_u32(28, result.falls)
	bytes.encode_double(32, result.seconds)
	bytes.encode_u32(40, compressed_size)
	if relay:
		bytes.encode_s64(_METADATA_SIZE,_signal_seed)
	return bytes


static func _read_metadata(file: FileAccess) -> PackedByteArray:
	var bytes := file.get_buffer(_METADATA_SIZE)
	if bytes.size() == _METADATA_SIZE and bytes.decode_u16(4) == _RELAY_FORMAT_VERSION:
		bytes.append_array(file.get_buffer(_RELAY_METADATA_SIZE-_METADATA_SIZE))
	return bytes


static func _decode_metadata(bytes: PackedByteArray, file_size: int) -> Dictionary:
	if bytes.size() < _METADATA_SIZE or bytes.decode_u32(0) != _MAGIC:
		return {}
	var stage_number := bytes[10]
	var relay := stage_number >= Data.FIRST_RELAY
	if bytes.size() != (_RELAY_METADATA_SIZE if relay else _METADATA_SIZE) \
		or bytes.decode_u16(4) != (_RELAY_FORMAT_VERSION if relay else _FORMAT_VERSION) \
		or bytes.decode_u16(6) not in _SUPPORTED_RULES \
		or bytes.decode_u16(8) != TICKS_PER_SECOND:
		return {}
	var mode_index := bytes[11]
	var flags := bytes[12]
	var max_stage := Route.LAST_ROOM if bytes.decode_u16(6) in [_JOURNEY_RULES,_JOURNEY_V18,_JOURNEY_V17,_JOURNEY_V16] else Data.FINAL_FOUNDRY
	if stage_number < 1 or stage_number > max_stage or mode_index >= _MODES.size() or flags > 3:
		return {}
	if bytes[13] != 0 or bytes[14] != 0 or bytes[15] != 0:
		return {}
	var created_at := bytes.decode_u64(16)
	var num_frames := bytes.decode_u32(24)
	var compressed_size := bytes.decode_u32(40)
	if created_at <= 0 or created_at > 9999999999 or num_frames <= 0 or num_frames > MAX_FRAMES:
		return {}
	if compressed_size <= 0 or compressed_size > _MAX_COMPRESSED_SIZE or file_size != bytes.size() + _CHECKSUM_SIZE + compressed_size:
		return {}
	var result := {
		"cleared": bool(flags & 1), "shard": bool(flags & 2),
		"falls": bytes.decode_u32(28), "seconds": bytes.decode_double(32),
	}
	if not _valid_result(result, num_frames):
		return {}
	var info := {
		"stage": stage_number, "mode": _MODES[mode_index], "frame_count": num_frames,
		"created_at": created_at, "summary": result,
	}
	if bytes.decode_u16(6) in [_JOURNEY_RULES,_JOURNEY_V18,_JOURNEY_V17,_JOURNEY_V16,_JOURNEY_PREVIEW]:
		info.journey = true
	if relay:
		info.signal_seed = bytes.decode_s64(_METADATA_SIZE)
	return info


static func _valid_id(id: String) -> bool:
	if id.length() != 30 or id[13] != "-":
		return false
	for index in range(13):
		if id[index] not in "0123456789":
			return false
	for index in range(14, 30):
		if id[index] not in "0123456789abcdef":
			return false
	return true


static func _valid_axis(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and absf(float(value)) <= 1.0


static func _valid_result(result: Dictionary, num_frames: int) -> bool:
	var seconds: Variant = result.get("seconds")
	var falls: Variant = result.get("falls")
	return result.get("cleared") is bool and result.get("shard") is bool \
		and falls is int and falls >= 0 and falls <= num_frames * 2 \
		and (seconds is int or seconds is float) and is_finite(float(seconds)) \
		and seconds >= 0.0 and seconds <= float(num_frames) / TICKS_PER_SECOND + 0.000001


static func _copy_result(result: Dictionary) -> Dictionary:
	return {"cleared": result.cleared, "shard": result.shard, "falls": result.falls, "seconds": float(result.seconds)}


static func _write_player(bytes: PackedByteArray, offset: int, axis: float, vertical: float, buttons: int) -> void:
	bytes.encode_double(offset, axis)
	bytes.encode_double(offset + 8, vertical)
	bytes[offset + 16] = buttons


static func _checksum(metadata: PackedByteArray, data: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(metadata)
	hashing.update(data)
	return hashing.finish()
