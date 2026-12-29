extends RefCounted
## Wii U NSMBU particle bank v0x28. Read only RP_Cmn_Fireball's core image.
## The engine's field layout is documented by open-ead/NW4F-Eft (nsmbu branch,
## eft_ResData.h and eft_Resource.cpp). No Wii U shaders or other effects run here.
const GX2 := preload("gx2_texture.gd")
const EFFECT := "RP_Cmn_Fireball"
const BANK := "CAFE/effect/Eset_Cafe.ptcl"

static func _u(d: PackedByteArray, p: int) -> int:
	return d[p] << 24 | d[p+1] << 16 | d[p+2] << 8 | d[p+3]

static func _name(d: PackedByteArray, start: int, limit: int) -> String:
	if start < 0 or start >= limit: return ""
	var end := start
	while end < limit and end-start <= 100 and d[end]: end += 1
	if end >= limit or end-start > 100: return ""
	return d.slice(start,end).get_string_from_ascii()

static func image(d: PackedByteArray) -> Image:
	if d.size() < 64 or d.slice(0,4).get_string_from_ascii() != "SPBD" or _u(d,4) != 0x28: return null
	var count := _u(d,8)
	var names := _u(d,0x10)
	var tex := _u(d,0x14)
	var tex_size := _u(d,0x18)
	var shader := _u(d,0x1c)
	if count <= 0 or count > 4096 or names < 64+count*28 or names >= shader or shader > d.size(): return null
	if tex < 64+count*28 or tex_size <= 0 or tex+tex_size > names: return null
	for i in count:
		var o := 64+i*28
		if _name(d,names+_u(d,o+8),shader) != EFFECT: continue
		var emitters := _u(d,o+16)
		var refs := _u(d,o+20)
		if emitters <= 0 or emitters > 128 or refs < 64+count*28 or refs+emitters*8 > tex: return null
		for e in emitters:
			var a := _u(d,refs+8*e)
			if a < 64+count*28 or a+0x6f4 > tex: return null
			if _name(d,names+_u(d,a+0x38),shader) != "core_front": continue
			var t := a+0x40
			var w := d[t]<<8 | d[t+1]
			var h := d[t+2]<<8 | d[t+3]
			var fmt := _u(d,t+0x68)
			var size := _u(d,t+0x6c)
			var at := _u(d,t+0x70)
			var mode := _u(d,t+4)
			var pitch := _u(d,t+0x10)
			if w != 128 or h != 128 or fmt != 7 or mode != 4 or pitch < 32 or pitch > 256 or size < 16384 or at+size > tex_size: return null
			# Format 7 here means BC3 UNORM, not a GX2 enum. The compSel bytes
			# are the channels used by the original texture (RGBA).
			var comp := d.slice(t+0x1c,t+0x20)
			for c in comp:
				if c > 5: return null
			return GX2.decode(d,tex+at,w,h,pitch,GX2.BC3,mode,_u(d,t+8),comp)
		return null
	return null
