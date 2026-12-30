extends Node
## godot --headless --audio-driver Dummy res://scenes/ui/save_recovery_checks.tscn
## No ROM, game scene, physical controller, or native simulation is needed.

class Chip:
	extends RefCounted
	var bytes := PackedByteArray()
	func get_save() -> PackedByteArray: return bytes
	func set_save(data: PackedByteArray) -> void: bytes = data


var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func put(p: String, data: PackedByteArray) -> void:
	check(SaveVault._write(p, data, ".fixture"), "prepare " + p)


func _ready() -> void:
	SaveVault.folder = "user://test_saves/recovery_" + StoryProgress.run_id()
	var initial := UiTestSaves.sample()
	var updated := initial.duplicate()
	var slot := SaveVault.block(initial, 2, 584)
	slot[0x20] = 4
	SaveVault.put_block(updated, 2, slot)
	for mode in ["vanilla", "deluxe", "newer_ds"]:
		var p := SaveVault.path(mode)
		put(p + ".new", initial)
		check(SaveVault.load_save(mode) == initial and SaveVault._read(p) == initial, "recover interrupted first commit")
		put(p + ".tmp", updated)
		check(SaveVault.load_save(mode) == initial, "valid primary wins")
		put(p, initial.slice(0, 100))
		put(p + ".new", updated.slice(0, 36))
		check(SaveVault.load_save(mode) == updated, "ignore short .new and recover .tmp")
		var preserved := false
		for file in DirAccess.get_files_at(p.get_base_dir()):
			if file.begins_with("nsmb.sav.corrupt-"):
				preserved = SaveVault._read(p.get_base_dir().path_join(file)) == initial.slice(0, 100)
		check(preserved, "damaged bytes kept")
		check(SaveVault.erase(mode) == "save.erased" and SaveVault.is_blank(SaveVault.load_save(mode)), "no resurrection after erase")
		check(SaveVault.undo(mode) == "save.undone" and SaveVault.load_save(mode) == updated, "undo after recovery")
		put(p + ".old", initial.slice(0, 512))
		check(SaveVault.undo(mode) == "save.broken" and SaveVault.load_save(mode) == updated, "damaged undo rejected")
		test_story(mode, initial, updated)
	test_offline(initial, updated)
	print("Save recovery: ", checks, " checks, ", failures, " failed")
	get_tree().quit(1 if failures else 0)


func test_story(mode: String, initial: PackedByteArray, updated: PackedByteArray) -> void:
	var id := StoryProgress.run_id()
	var p := StoryProgress.directory(mode).path_join(id + ".sav")
	put(p + ".new", initial)
	check(StoryProgress.new(mode, id, 0).path != p, "interrupted story reserves its name")
	var list := StoryProgress.history(mode)
	check(list.size() == 1 and list[0].path == p and SaveVault._read(p) == initial, "discover staged story")
	check(StoryProgress.history(mode).size() == 1, "deduplicate staged story")
	put(p + ".new", SaveVault.blank())
	put(p + ".bak", initial)
	put(p, updated.slice(0, 1))
	check(StoryProgress.history(mode).size() == 1 and SaveVault._read(p) == initial, "restore used story only")
	var net := SaveVault.blank()
	net.encode_u32(StoryProgress.BASE, StoryProgress.NETWORK)
	net[StoryProgress.BASE + 4] = 1
	for i in StoryProgress.COURSES: net[StoryProgress.BASE + 8 + i] = 0
	net[StoryProgress.BASE + 9] = 9
	var story := StoryProgress.new(mode, StoryProgress.run_id(), 0)
	for chip: PackedByteArray in [initial, updated]:
		var d := SaveVault.block(chip, 2, 584)
		for i in d.size(): net[StoryProgress.SNAP + i] = d[i]
		check(story.receive(net), "record shared adventure")
	var personal := SaveVault.load_save(mode)
	check(SaveVault.block(personal, 2, 584).decode_u32(0x18) == 22, "reward credited exactly once")
	var damaged := personal.duplicate()
	damaged[StoryProgress.BASE + 9] ^= 1
	var dest := SaveVault.path(mode)
	put(dest, damaged)
	put(dest + ".bak", initial)
	check(SaveVault.load_save(mode).is_empty() and SaveVault._read(dest) == damaged, "do not mix unrelated credits")
	put(dest + ".bak", personal)
	check(SaveVault.load_save(mode) == personal, "restore matching credit journal")
	check(story.receive(net) and SaveVault.load_save(mode) == personal, "replay after journal repair")
	put(story.path, PackedByteArray([7]))
	check(StoryProgress.history(mode).size() == 2, "restore previous snapshot")
	check(SaveVault.encode_story(SaveVault._read(story.path), 0) == SaveVault.encode_story(initial, 0), "rehost restored story")
	check(SaveVault.load_save(mode) == personal, "recovery never copies a story into a personal file")


func test_offline(initial: PackedByteArray, updated: PackedByteArray) -> void:
	var player := CorePlayer.new()
	var chip := Chip.new()
	player.core = chip
	var p := SaveVault.path("runner")
	CorePlayer.save_file = p
	var partial := updated.duplicate()
	for half in [0, SaveVault.HALF]: partial[half + 7 * 128 + 16] ^= 1
	put(p, partial)
	put(p + ".bak", initial)
	check(player._load_save() and chip.bytes == updated, "repair one slot without rolling back a sibling")
	check(SaveVault._read(p + ".bak") == updated, "session backup is the verified save")
	chip.bytes = initial
	player._write_save()
	check(SaveVault._read(p) == initial and SaveVault._read(p + ".bak") == updated, "offline write preserves session backup")
	chip.bytes = partial
	player._write_save()
	check(SaveVault._read(p) == initial and player._saved_hash == hash(initial), "invalid write leaves save and retry state intact")
	chip.bytes = updated
	check(DirAccess.make_dir_absolute(p + ".tmp") == OK, "block the staging path")
	player._write_save()
	check(SaveVault._read(p) == initial and player._saved_hash == hash(initial), "failed staging preserves save and retries")
	check(DirAccess.remove_absolute(p + ".tmp") == OK, "release staging path")
	player._write_save()
	check(SaveVault._read(p) == updated and player._saved_hash == hash(updated), "retry succeeds")
	put(p, updated.slice(0, SaveVault.HALF))
	put(p + ".bak", initial)
	check(player._load_save() and chip.bytes == updated, "intact newer first half takes priority over the session backup")
	check(SaveVault._read(p) == updated, "rebuild both copies on disk")
	var other := SaveVault.path("unknown")
	CorePlayer.save_file = other
	put(other, PackedByteArray([9]))
	check(not player._load_save() and SaveVault._read(other) == PackedByteArray([9]), "refuse unrecoverable data")
	check(not SaveVault.store("unknown", initial), "automatic update cannot overwrite bad data")
	put(other + ".old", initial)
	check(SaveVault.undo("unknown") == "save.undone" and SaveVault.load_save("unknown") == initial, "explicit undo still available")
	CorePlayer.save_file = SaveVault.path("first")
	put(CorePlayer.save_file + ".tmp", initial.slice(0, 128))
	check(player._load_save() and player._saved_hash == 0, "short first write cannot lock an unused profile")
	player._write_save()
	check(SaveVault.load_save("first") == updated, "fresh write after interruption")
	var vanilla := PackedByteArray()
	vanilla.resize(8192)
	vanilla[9] = 42
	put(CorePlayer.save_file, vanilla)
	check(player._load_save() and chip.bytes == vanilla, "preserve legacy raw test chip")
	player.free()
