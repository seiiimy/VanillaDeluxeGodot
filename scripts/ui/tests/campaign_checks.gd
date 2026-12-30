extends Node
## Run in a fresh profile with an explicit VD_ROM, VD_CAMPAIGN and VD_OUT.
var failed := 0
var count := 0


func check(condition: bool, label: String) -> bool:
	count += 1
	if not condition:
		failed += 1
		printerr("FAIL ", label)
	return condition


func _ready() -> void:
	var root := OS.get_environment("VD_OUT")
	var path := OS.get_environment("VD_CAMPAIGN")
	var base_path := OS.get_environment("VD_ROM")
	if root == "" or path == "" or base_path == "":
		get_tree().quit(2)
		return
	var scratch := root.path_join("check_" + StoryProgress.run_id())
	CampaignPack.folder = scratch.path_join("campaigns/newer_ds")
	SaveVault.folder = scratch.path_join("saves")
	UiSettings.path = scratch.path_join("settings.json")
	RomCheck.keep_path = base_path
	var base := SaveVault._read(base_path)
	var copy := SaveVault._read(path)
	var id := NativeCampaign.digest(copy)
	var info := NativeCampaign.inventory(copy)
	check(not CampaignPack.staged(), "empty profile")
	check(RomCheck.check_bytes(copy, "random.nds").key == "rom.campaign", "renamed campaign is never the base ROM")
	check(RomCheck.check_bytes(base, "Newer base.nds").ok, "correct base is accepted even if renamed")
	var result := CampaignPack.stage(path)
	if not check(result.ok, result.message):
		get_tree().quit(1)
		return
	check(CampaignPack.active_id() == id, "installation atomically activated")
	var archive_path := OS.get_environment("VD_ARCHIVE")
	if archive_path != "":
		var installed_zip := CampaignPack.stage(archive_path)
		check(installed_zip.ok and installed_zip.get("sha256") == id and id == CampaignPack.IMAGE_119, "official offline archive " + installed_zip.message)
		var damage := SaveVault._read(archive_path)
		damage[damage.size() / 2] ^= 4
		var corrupt := scratch.path_join("bad.7z")
		check(SaveVault._write(corrupt, damage) and not CampaignPack.stage(corrupt).ok and CampaignPack.active_id() == id, "bad archive keeps the previous version")
	var patch := OS.get_environment("VD_PATCH")
	if patch != "":
		var applied := CampaignPack.stage(patch)
		check(applied.ok and applied.get("sha256", "") == id, "native xdelta matches expected game " + applied.message)
		var broken := SaveVault._read(patch)
		broken[broken.size() - 1] ^= 1
		var bad_path := scratch.path_join("wrong.xdelta")
		check(SaveVault._write(bad_path, broken) and not CampaignPack.stage(bad_path).ok and CampaignPack.active_id() == id, "damaged patch leaves active version alone")
		var patches := scratch.path_join("patches.zip")
		var collection := ZIPPacker.new()
		collection.open(patches)
		for region in ["EU", "US", "JP"]:
			collection.start_file("patches/" + region + ".xdelta")
			collection.write_file(SaveVault._read(patch) if region == "US" else broken)
			collection.close_file()
		collection.close()
		check(CampaignPack.stage(patches).ok and CampaignPack.active_id() == id, "US patch selected in a multi-region ZIP")
	check(CampaignPack.stage(path).ok, "repeat doesn't remove installed content")
	check(not CampaignPack.stage(base_path).ok and CampaignPack.active_id() == id, "bad update preserves package")
	var mounted := CampaignPack.mounted(base, id)
	if not check(not mounted.is_empty(), "mounted"):
		get_tree().quit(1)
		return
	check(mounted.decode_u32(0x1ac) == NativeCampaign.MARK, "native selector")
	check(mounted.slice(0x1b0, 0x1f0).get_string_from_ascii() == id, "id in core image")
	var table := NativeCampaign.inventory(mounted)
	check(table.area_paths == info.area_paths, "area index preserved")
	for i: int in info.area_paths:
		check(NativeCampaign._file(mounted, i) == NativeCampaign._file(copy, i), "real campaign bytes " + str(i))
	for i in NativeCampaign.FIRST:
		check(NativeCampaign._file(mounted, i) == NativeCampaign._file(base, i), "base boot file " + str(i))
	check(mounted.slice(0x4000, 0x4000 + base.decode_u32(44)) == base.slice(0x4000, 0x4000 + base.decode_u32(44)), "base program resources")
	check(CampaignPack.mismatch({"mode": "coop", "newer": id}, id).is_empty(), "same fingerprint")
	check(CampaignPack.mismatch({"mode": "coop", "newer": id}, "") != "", "no install")
	check(CampaignPack.mismatch({"mode": "coop", "newer": id}, id.reverse()) != "", "different campaign")
	check(CampaignPack.mismatch({"mode": "coop"}, id) == "", "base room works with mod installed")
	check(CampaignPack.mismatch({"mode": "minigames", "newer": id}, id) != "", "mode isolation")
	var dir := scratch.path_join("inbox/Campaigns")
	var srl := dir.path_join("random.srl")
	var installed := CampaignPack.folder
	CampaignPack.folder = scratch.path_join("automatic")
	var inbox := dir.get_base_dir()
	check(SaveVault._write(dir.path_join("Read me.txt"), "instructions".to_ascii_buffer()) and CampaignPack.discover(inbox) == "", "ignore unrelated files")
	check(SaveVault._write(srl, copy) and CampaignPack.discover(inbox) == dir and CampaignPack.stage(dir).ok, "discover folder and srl")
	check(CampaignPack.active_id() == id and CampaignPack.discover(inbox) == "", "no repeat discovery")
	CampaignPack.folder = installed
	var archive := scratch.path_join("input.zip")
	var zip := ZIPPacker.new()
	zip.open(archive)
	zip.start_file("inside/random.nds")
	zip.write_file(copy)
	zip.close_file()
	zip.close()
	check(CampaignPack.stage(archive).ok, "zip")
	check(FileAccess.get_sha256(base_path) == NativeCampaign.US_SHA256, "the original ROM did not change")
	check(FileAccess.get_sha256(path) == id, "the input file did not change")
	if OS.get_environment("VD_LOCAL_MATRIX") == "1" and id == "85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6":
		check(info.areas == 176 and result.changed == 176 and info.files == 3149, "1.19 content verified")
		check(SaveVault._write(root.path_join("v119.mounted"), mounted), "local 1.19 test image")
	# Store synthetic probes only under an explicit test output path.
	if copy.slice(0, 8).get_string_from_ascii() == "VD-PROBE":
		check(SaveVault._write(root.path_join(path.get_file().get_basename() + ".mounted"), mounted), "write test-only image")
		check(NativeCampaign.inspect_area(NativeCampaign._file(copy, 822)).entrances > 0, "entry data")
		var bad := copy.duplicate()
		bad.encode_u32(bad.decode_u32(bad.decode_u32(0x48) + 822 * 8) + 4, 0xfffffff0)
		check(NativeCampaign.validate(bad, base, info) != "", "corrupt area range")
		bad = copy.duplicate()
		var fnt := bad.decode_u32(0x40)
		var p := fnt + bad.decode_u32(fnt)
		while (bad[p] & 0x80) == 0: p += bad[p] + 1
		bad.encode_u16(p + 1 + (bad[p] & 0x7f), 0xf000)
		check(NativeCampaign.inventory(bad).is_empty(), "directory cycle")
		print("SYNTHETIC MOUNT PROBE. No Newer DS content was tested.")
	print("Campaign checks ", count, " failed ", failed, " areas ", info.areas, " changed ", result.changed)
	get_tree().quit(1 if failed != 0 else 0)
