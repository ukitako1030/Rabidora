extends SceneTree
## Collect only the game-ready audio. Use the listening room's names and order.
const Room := preload("res://scripts/sound_room.gd")
const Sound := preload("res://scripts/stage_audio.gd")

func _initialize() -> void:
	var zip := ZIPPacker.new()
	if zip.open("res://build/Rabidora-Audio.zip") != OK:
		quit(1)
		return
	var songs := PackedStringArray(["#EXTM3U"])
	var lines := PackedStringArray(["ラビドラ　Labyrinth of Pandora", "Project Pandora", "", "BGM　全%d曲　Ogg Vorbis / ステレオ"%Room.ALBUM.size(), ""])
	for i in Room.ALBUM.size():
		var row: Array = Room.ALBUM[i]
		var source := "res://audio/%s.ogg" % Sound.TRACKS[row[0]]
		var name := "BGM/%02d %s.ogg"%[i+1,row[1]]
		if not add(zip,name,FileAccess.get_file_as_bytes(source)):
			quit(1)
			return
		songs.append(name)
		lines.append("%02d　%s　　%s"%[i+1,row[1],row[2]])
	lines.append_array(["","効果音　全%d種類　WAV / 48 kHz / 16 bit / ステレオ"%Room.EFFECTS.size(), ""])
	for i in Room.EFFECTS.size():
		var row: Array = Room.EFFECTS[i]
		var source := "res://audio/sfx/%s.wav" % row[0]
		if not add(zip,"SE/%02d %s.wav"%[i+1,row[1]],FileAccess.get_file_as_bytes(source)):
			quit(1)
			return
		lines.append("%02d　%s"%[i+1,row[1]])
	lines.append_array(["","BGM はゲーム用のループ音源です。SE 03「送電中」は3秒で一周します。",""])
	var ok := add(zip,"Tracks.m3u8", ("\n".join(songs)+"\n").to_utf8_buffer())
	ok = add(zip,"曲目.txt","\r\n".join(lines).to_utf8_buffer()) and ok
	ok = zip.close()==OK and ok
	print("Audio pack: ",Room.ALBUM.size()," BGM, ",Room.EFFECTS.size()," effects, success = ",ok)
	quit(int(not ok))

func add(zip: ZIPPacker, path: String, data: PackedByteArray) -> bool:
	return not data.is_empty() and zip.start_file(path)==OK and zip.write_file(data)==OK and zip.close_file()==OK
