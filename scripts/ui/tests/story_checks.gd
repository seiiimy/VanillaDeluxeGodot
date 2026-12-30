extends Node
## Run as res://scenes/ui/story_checks.tscn with --headless and dummy audio.
## Never reads or writes a player profile.
var checks := 0
var failures := 0

func verify(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL  ", message)


func _ready() -> void:
	SaveVault.folder = "user://test_saves/story_" + StoryProgress.run_id()
	var d := SaveVault.empty_file()
	d[4] = 1
	d[0x20] = 1
	d[0x0c] = 39
	d[0x14] = 91
	var personal := SaveVault.blank()
	SaveVault.put_block(personal, 2, d)
	SaveVault.put_block(personal, 12, d)
	var net := SaveVault.blank()
	net.encode_u32(StoryProgress.BASE, StoryProgress.NETWORK)
	net[StoryProgress.BASE + 4] = 1
	for i in StoryProgress.COURSES: net[StoryProgress.BASE + 8 + i] = 0
	d[0x20] = 5
	d[0x0c] = 18
	d[0x14] = 48
	d[0x70 + 36] = 0xd7
	for i in d.size(): net[StoryProgress.SNAP + i] = d[i]
	var w6 := 5 * 25 + 7
	net[StoryProgress.BASE + 8 + w6] = 16 | 5
	var clean := personal.duplicate()
	for mode in ["vanilla", "deluxe", "newer_ds"]:
		verify(SaveVault.store(mode, personal), "write fixture")
		var story := StoryProgress.new(mode, StoryProgress.run_id(), 0)
		verify(story.receive(net), "valid event")
		var saved := SaveVault.load_save(mode)
		var file := SaveVault.block(saved, 2, 584)
		verify(file[0x20] == 1 and file[0x0c] == 39 and file[0x14] == 91, "preserve guest world, lives and score")
		verify(file[0x70 + 36] == 0, "unrelated host unlock excluded")
		verify(file[0x70 + w6] == 5 and file.decode_u32(0x18) == 2, "only replayed star coins")
		verify(saved[StoryProgress.BASE + 8 + w6] == 21, "secret exit is waiting, no premature route")
		verify(file.slice(0x138, 0x228) == SaveVault.empty_file().slice(0x138, 0x228), "no intervening route opened")
		verify(SaveVault.block(saved, 12, 584) == SaveVault.block(clean, 12, 584), "third file unchanged")
		verify(story.receive(net) and SaveVault.load_save(mode) == saved, "idempotent replay")
		var copy := SaveVault._read(story.path)
		verify(SaveVault.block(copy, 2, 584) == d, "accurate independent snapshot")
		verify(StoryProgress.history(mode).size() == 1 and SaveVault.encode_story(copy, 0) != "", "reopen to host")
		verify(StoryProgress.preference(mode) == 0, "credit enabled by default")
		verify(StoryProgress.set_preference(mode, -1) and StoryProgress.preference(mode) == -1, "remember off")
		var off := StoryProgress.new(mode, "../a bad folder", -1)
		verify(off.path.get_base_dir() == StoryProgress.directory(mode), "peer text cannot name files")
		verify(off.receive(net) and SaveVault.load_save(mode) == saved and SaveVault._read(off.path) == copy, "off saves only run")
		verify(SaveVault.copy_file(mode, 0, 1), "copy file")
		verify(SaveVault.load_save(mode)[StoryProgress.BASE + StoryProgress.STRIDE + 8 + w6] == 21, "pending credit follows copy")
		verify(SaveVault.erase_file(mode, 1) and SaveVault.load_save(mode)[StoryProgress.BASE + StoryProgress.STRIDE] == 255, "no stale unlock after erase")
		verify(SaveVault.undo(mode) == "save.undone" and SaveVault.load_save(mode)[StoryProgress.BASE + StoryProgress.STRIDE + 8 + w6] == 21, "undo restores credit")
		var bad := saved.duplicate()
		bad[StoryProgress.BASE + 9] ^= 3
		verify(StoryProgress.credited(bad, 0, net.slice(StoryProgress.BASE + 8, StoryProgress.BASE + 208)).is_empty(), "refuse damaged journal")
		var empty := StoryProgress.new(mode, StoryProgress.run_id(), 2)
		verify(empty.receive(SaveVault.blank()) and not FileAccess.file_exists(empty.path), "ignore unconfirmed chip")
		var duplicate := StoryProgress.new(mode, story.path.get_file().get_basename(), 0)
		verify(duplicate.path != story.path, "a new branch preserves the previous story")
	var invalid := PackedByteArray()
	invalid.resize(StoryProgress.COURSES)
	invalid.fill(255)
	verify(StoryProgress.credited(personal, 0, invalid).is_empty(), "invalid bytes are never progress")
	verify(personal == clean, "no mutation of source")
	test_pack()
	var fixture := OS.get_environment("VD_CONFIRMED")
	if not fixture.is_empty(): test_native(fixture)
	print("Story checks: ", checks, " checks, ", failures, " failed")
	get_tree().quit(1 if failures else 0)


## Optional round trip with the real 1-1 result produced by coop_test --story-out.
func test_native(path: String) -> void:
	var chip := SaveVault._read(path)
	if chip.size() != SaveVault.SIZE:
		verify(false, "missing native chip")
		return
	verify(chip.decode_u32(StoryProgress.BASE) == StoryProgress.NETWORK, "native story header")
	verify(chip[StoryProgress.BASE + 9] == 8, "native normal exit")
	var story := StoryProgress.new("real", StoryProgress.run_id(), 0)
	verify(story.receive(chip), "read real completed course")
	var mine := SaveVault.load_save("real")
	if mine.size() != SaveVault.SIZE:
		verify(false, "personal file missing after course")
		return
	var file := SaveVault.block(mine, 2, 584)
	verify((file[0x71] & 0xc0) == 0 and (file[0x139] & 0xc0) == 0, "new personal file still at start")
	verify(mine[StoryProgress.BASE + 9] == 8, "first normal exit waits for arrival")
	var shared := SaveVault._read(story.path)
	verify(not SaveVault.encode_story(shared, 0).is_empty(), "real story ready to host")
	verify((SaveVault.block(shared, 2, 584)[0x71] & 0x80) != 0, "shared story includes native result")
	verify(SaveVault._write(path + ".personal.sav", mine), "personal fixture for native map")
	verify(SaveVault._write(path + ".shared.sav", shared), "shared fixture for rehosting")
	var w6 := PackedByteArray()
	w6.resize(StoryProgress.COURSES)
	w6[5 * 25 + 1] = 8
	var waiting := StoryProgress.credited(SaveVault.blank(), 0, w6)
	verify(not waiting.is_empty() and SaveVault.block(waiting, 2, 584)[0x20] == 0, "earning in World 6 leaves a beginner in World 1")
	if waiting.is_empty(): return
	verify(SaveVault._write(path + ".beginner.sav", waiting), "beginner fixture")
	# Advance only the position in a second fixture, simulating later arrival at World 6.
	var late := SaveVault.block(waiting, 2, 584)
	late[0x20] = 5
	SaveVault.put_block(waiting, 2, late)
	verify(SaveVault._write(path + ".later.sav", waiting), "World 6 fixture")
	var secret := PackedByteArray()
	secret.resize(StoryProgress.COURSES)
	secret[2] = 16
	var separate := StoryProgress.credited(SaveVault.blank(), 0, secret)
	var stage := SaveVault.block(separate, 2, 584)
	stage[0x28] = 2
	stage[0x71] = 0xd0
	stage[0x139] = 0xc0
	SaveVault.put_block(separate, 2, stage)
	verify(SaveVault._write(path + ".secret.sav", separate), "fixture for a secret exit alone")


## A minimal data-only fixture for table bounds and separate installation.
## It has no level contents, executable code, or game art.
func test_pack() -> void:
	var root := SaveVault.folder.path_join("pack")
	CampaignPack.folder = root.path_join("store")
	RomCheck.keep_path = root.path_join("base.nds")
	var original := PackedByteArray([27, 2, 19, 95])
	verify(SaveVault._write(RomCheck.keep_path, original), "base game marker")
	var sample := PackedByteArray()
	sample.resize(4096)
	sample.encode_u16(0x15c, 0xcf56)
	sample.encode_u32(0x20, 0x200)
	sample.encode_u32(0x2c, 32)
	sample.encode_u32(0x40, 0x300)
	sample.encode_u32(0x44, 32)
	sample.encode_u32(0x48, 0x340)
	sample.encode_u32(0x4c, 16)
	sample.encode_u32(0x50, 0x380)
	sample.encode_u32(0x54, 32)
	sample.encode_u32(0x68, 0x400)
	sample.encode_u32(0x300, 8)
	sample.encode_u16(0x304, 1)
	sample.encode_u16(0x306, 1)
	sample[0x308] = 9
	for i in 9: sample[0x309 + i] = "A01_1.bin".unicode_at(i)
	sample.encode_u32(0x340, 0x200)
	sample.encode_u32(0x344, 0x220)
	sample.encode_u32(0x348, 0x220)
	sample.encode_u32(0x34c, 0x224)
	var file := root.path_join("inbox/Newer.nds")
	verify(SaveVault._write(file, sample) and not CampaignPack.stage(file).ok and not CampaignPack.staged(), "do not trust a filename")
	for i in 5: sample.encode_u16(0x740 + i * 2, "Newer".unicode_at(i))
	verify(RomCheck.check_bytes(sample, "unknown.nds").key == "rom.campaign", "cannot install campaign over original")
	verify(SaveVault._write(file, sample) and not CampaignPack.stage(file).ok, "a title alone is not a campaign")
	verify(not CampaignPack.staged() and SaveVault._read(RomCheck.keep_path) == original, "failed installation preserves base")
	verify(CampaignPack._read(file.get_base_dir()).data == sample, "read folder")
	verify(SaveVault._write(root.path_join("inbox/game.srl"), sample) and not CampaignPack.stage(file.get_base_dir()).ok, "ambiguous folder")
	verify(CampaignPack._read(root.path_join("inbox/game.srl")).data == sample, "read srl")
	var archive := root.path_join("campaign.zip")
	var zip := ZIPPacker.new()
	zip.open(archive)
	zip.start_file("nested/game.nds")
	zip.write_file(sample)
	zip.close_file()
	zip.close()
	verify(CampaignPack._read(archive).data == sample and not CampaignPack.stage(archive).ok, "ZIP does not bypass checks")
	for pos in [0x20, 0x40, 0x44, 0x48, 0x4c, 0x50, 0x54, 0x300, 0x34c, 0x398]:
		var bad := sample.duplicate()
		bad.encode_u32(pos, 0xffffffff)
		verify(CampaignPack.inventory(bad).is_empty(), "reject bad DS range %x" % pos)
	verify(SaveVault._write(file, original) and not CampaignPack.stage(file).ok and not CampaignPack.staged(), "malformed update stays inactive")
	var base := OS.get_environment("VD_ROM")
	if not base.is_empty():
		var info := CampaignPack.inventory(SaveVault._read(base))
		verify(info.get("areas", 0) >= 80 and info.get("overlays", 0) == 131, "base DS file tables")
		verify(not CampaignPack.stage(base).ok and not CampaignPack.staged(), "original never stored as campaign")
