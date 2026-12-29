extends SceneTree
## Makes imported models the same in every build, so that an update carries only what really changed.
##
## Godot gives every node of an imported scene a random number (node_ids) each time it imports, so two builds of an unchanged
## model differ by a few bytes, and 750 MB of models looked new to every update. Nothing in the game reads those numbers (only
## scenes that inherit from an imported one would, and there are none). This gives node n the number n + 1 instead.
##
## Run after --import and before --export-release (native/build-windows.ps1 does):
##   godot --headless --path native/godot --script tools/steady-scenes.gd

const DIR := "res://.godot/imported/"
const TAIL := 6                        # blocks opened from the end at first; the numbers stand near the end of the file

func _initialize() -> void:
	var done := 0
	var same := 0
	var bad := 0
	for name in DirAccess.get_files_at(DIR):
		if not name.ends_with(".scn"): continue
		match _steady(DIR + name):
			1: done += 1
			0: same += 1
			_:
				bad += 1
				printerr("steady-scenes: left as it is: ", name)
	print("STEADY_SCENES %s: %d made steady, %d already were, %d not understood" % ["PASS" if bad == 0 else "PARTLY", done, same, bad])
	quit()

## 1 = changed, 0 = nothing to change, -1 = not understood (the file is untouched).
func _steady(path: String) -> int:
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.size() < 20 or raw.slice(0, 4).get_string_from_ascii() != "RSCC" or raw.decode_u32(4) != FileAccess.COMPRESSION_ZSTD: return -1
	var block := raw.decode_u32(8)
	var total := raw.decode_u32(12)
	var count := total / block + 1
	var sizes := PackedInt32Array()
	var starts := PackedInt32Array()
	var at := 16 + count * 4
	for i in count:
		sizes.append(raw.decode_u32(16 + i * 4))
		starts.append(at)
		at += sizes[i]
	var foot := raw.slice(at)          # the closing "RSCC"
	var from := maxi(0, count - TAIL)
	while true:
		var plain := PackedByteArray()
		for i in range(from, count):
			var want := block if i < count - 1 else total % block
			if want == 0: continue
			var part := raw.slice(starts[i], starts[i] + sizes[i]).decompress(want, FileAccess.COMPRESSION_ZSTD)
			if part.size() != want: return -1
			plain.append_array(part)
		var hit := _find(plain)
		if hit < 0:
			if from == 0: return -1
			from = maxi(0, from - TAIL * 8)
			continue
		var nodes := plain.decode_u32(hit)
		var last := hit + 4 + nodes * 4
		if last > plain.size(): return -1
		var changed := false
		for n in nodes:
			if plain.decode_u32(hit + 4 + n * 4) != n + 1:
				plain.encode_u32(hit + 4 + n * 4, n + 1)
				changed = true
		if not changed: return 0
		# Only the blocks that hold the numbers are packed again; the rest stay as they were, byte for byte.
		var out := raw.slice(0, 16 + count * 4)
		var body := PackedByteArray()
		for i in count:
			var part := raw.slice(starts[i], starts[i] + sizes[i])
			var a := (i - from) * block
			if i >= from and a < last and a + block > hit:
				part = plain.slice(a, mini(a + block, plain.size())).compress(FileAccess.COMPRESSION_ZSTD)
				out.encode_u32(16 + i * 4, part.size())
			body.append_array(part)
		out.append_array(body)
		out.append_array(foot)
		# Godot keeps the sum of the imported file beside it, and imports again when the two do not agree.
		var sums := path.get_basename() + ".md5"
		var note := FileAccess.get_file_as_string(sums)
		var old := FileAccess.get_md5(path)
		if not note.contains(old): return -1
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(out)
		f.close()
		f = FileAccess.open(sums, FileAccess.WRITE)
		f.store_string(note.replace(old, FileAccess.get_md5(path)))
		f.close()
		return 1
	return -1

## Where the count of the list "node_ids" stands: the key, its closing zero, and 32 (a list of whole numbers).
func _find(plain: PackedByteArray) -> int:
	var key := "node_ids".to_ascii_buffer()
	var i := plain.size() - 17
	while i >= 0:
		i = plain.rfind(key[0], i)
		if i < 0: return -1
		if plain.slice(i, i + 8) == key and plain[i + 8] == 0 and plain.decode_u32(i + 9) == 32: return i + 13
		i -= 1
	return -1
