extends SceneTree


func frame_digest(image: PackedByteArray) -> int:
    if image.size() != 256 * 384 * 4:
        return -1
    var digest := 2166136261
    for offset in range(0, 256 * 192 * 4, 4):
        digest = ((digest ^ image.decode_u32(offset)) * 16777619) & 0xffffffff
    return digest


func check() -> bool:
    var preview := VDMobileCourse.new()
    var second := ClassDB.instantiate("VDMobileCourse") as RefCounted
    if not preview or not second or not preview.image().is_empty() or preview.draw_map(0, 0):
        return false
    var data := FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])
    if preview.open_course(PackedByteArray([1, 2, 3]), 0, -1, 4, true):
        return false
    if preview.open_course(data, 1 << 32, -1, 4, true) or preview.open_course(data, 0, 127, 4, true):
        return false
    if not preview.open_course(data, 0, -1, 4, true):
        return false
    if second.open_course(data, 1, -1, 2, false) or not second.image().is_empty():
        return false
    second.stop()
    var info: Dictionary = preview.course_info()
    if info.world != 1 or info.area != 1 or info.seconds != 400 or info.placements != 869:
        return false
    if info.objects != 92 or info.pages != 60 or info.layers != 10 or info.starts.size() != 4:
        return false
    for i in range(4):
        if info.starts[i].x != [240, 224, 232, 220][i] or info.starts[i].y != 480:
            return false
    var saved := data
    data = PackedByteArray()
    if not preview.image().is_empty() or preview.draw_map(-1, 0) or preview.draw_map(1 << 32, 320):
        return false
    if not preview.draw_map(112, 320):
        return false
    var first: PackedByteArray = preview.image()
    if not preview.draw_map(119, 323) or frame_digest(preview.image()) != 0x13db52f9:
        return false
    preview.stop()
    preview.stop()
    if not preview.image().is_empty() or not preview.course_info().is_empty() or frame_digest(first) != 0xe54b3e23:
        return false
    if not second.open_course(saved, 1, -1, 2, false) or second.course_info().area != 2:
        return false
    second = null
    if not preview.open_course(saved, 0, 0, 1, false):
        return false
    saved.clear()
    return preview.draw_map(112, 320) and frame_digest(preview.image()) == 0x1958af77


func _initialize() -> void:
    if check():
        print("VDMobileCourse passed native Godot registration, ownership, starts, transitions and 3 image checksums")
        quit(0)
    else:
        push_error("VDMobileCourse preview check failed")
        quit(1)
