extends RefCounted

# Own only the local two-player input stream. Never persist speech, tokens or model state.
const Tape := preload("res://scripts/replay/tape.gd")
const Controls := preload("res://scripts/partner_input.gd")
const MODES := ["pair","luna","athena","watch"]
const LABELS := ["ふたり","ルナ","アテナ","観戦"]
const SPEEDS := [1.0, 2.0, 0.5]
const PAGE_SIZE := 5
var directory := Tape.DIRECTORY
var tape := Tape.new()
var enabled := true
var recording := false
var playing := false
var ended := false
var matches := false
var failed := false
var saved_id := ""
var frames := 0
var page := 0
var rows: Array[Dictionary] = []
var chosen := -1
var speed := 0

func refresh() -> void:
	rows = Tape.list_saved(directory)
	page = clampi(page,0,last_page())

func last_page() -> int:
	return maxi(0, (rows.size()-1) / PAGE_SIZE)

func start(stage: int, mode: int, testing: bool, signal_seed := 0, journey := false) -> void:
	frames = 0
	ended = false
	matches = false
	failed = false
	saved_id = ""
	recording = false
	if playing:
		tape.rewind()
		return
	if mode == 3 or not enabled or (testing and directory == Tape.DIRECTORY):
		return
	tape = Tape.new(directory)
	recording = tape.begin(stage,MODES[mode],signal_seed,journey) == OK
	failed = not recording

func keep(i: int, action: Dictionary) -> void:
	if recording and tape.record_input(i,action) != OK:
		failed = true
		recording = false

func read(i: int) -> Dictionary:
	var action := tape.next_input(i)
	if action.is_empty():
		failed = true
		return Controls.NOTHING
	if i == 1:
		frames += 1
	return action

func _summary(room: Node) -> Dictionary:
	return {"cleared":room.cleared,"falls":room.attempts,"seconds":room.play_time,"shard":room.signal_found}

func finish(room: Node) -> void:
	if playing:
		ended = true
		matches = not failed and tape.matches_result(_summary(room))
		_set_speed(0)
	elif recording:
		recording = false
		saved_id = tape.save(_summary(room))
		failed = saved_id.is_empty()

func load_row(index: int) -> bool:
	if index < 0 or index >= rows.size():
		return false
	var candidate := Tape.new(directory)
	if candidate.load_saved(rows[index].id) != OK:
		return false
	chosen = index
	tape = candidate
	playing = true
	return true

func remove_chosen() -> bool:
	if chosen < 0 or chosen >= rows.size():
		return false
	return Tape.delete_saved(rows[chosen].id,directory) == OK

func faster() -> void:
	if playing and not ended:
		_set_speed((speed+1)%SPEEDS.size())

func _set_speed(index: int) -> void:
	# Scale both clocks together so every physics step still advances exactly 1/60 s.
	speed = index
	Engine.physics_ticks_per_second = roundi(Tape.TICKS_PER_SECOND*SPEEDS[index])
	Engine.time_scale = SPEEDS[index]

func stop() -> void:
	if playing:
		_set_speed(0)
	playing = false
	recording = false
	ended = false
	tape = Tape.new(directory)
