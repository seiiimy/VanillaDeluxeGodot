extends Node
## Optional asset integration test: use an isolated Godot user profile and set
## FB_FOLDER to a locally imported Wii U folder; no Wii U data is bundled.
## godot --headless res://tools/package/tests/hybrid_fireballs.tscn
var bad := 0
var n := 0
func ck(test: bool, title: String) -> void:
	n += 1
	if not test: bad+=1; printerr(title)
func _ready() -> void: call_deferred("_test")
func _test() -> void:
	var folder := OS.get_environment("FB_FOLDER")
	var im := WiiUFiles.fireball_image(folder)
	ck(im != null and im.get_size() == Vector2i(128,128),"existing local import authentic texture")
	if im:
		ck(im.get_pixel(64,64).a > 0.99 and im.get_pixel(0,0).a < 0.01,"valid central glow and clear corners")
	var w := ["fireball",0,0,-1,Color.WHITE,16,16,"red"]
	const F := HdSprites.Flag
	ck(HybridView.is_player_fireball(F.PLAYER_FIRE,w),"player projectile")
	for flag in [0,F.SCREEN,F.WINDOW,F.SCREEN|F.PLAYER_FIRE,F.WINDOW|F.PLAYER_FIRE]:
		ck(not HybridView.is_player_fireball(flag,w),"fallback for enemy, old, screen, mask")
	ck(not HybridView.is_player_fireball(F.PLAYER_FIRE,["fireball",4]),"no transient impact effect")
	ck(not HybridView.is_player_fireball(F.PLAYER_FIRE,["item",0]),"no power-up sprite")
	var h := HybridView.new()
	h.fireball_texture=ImageTexture.create_from_image(im) if im else null
	var s := PackedInt32Array();s.resize(24)
	s[4]=F.PLAYER_FIRE;s[1]=299;s[5]=32*4096;s[6]=24*4096;s[9]=16;s[10]=16;s[11]=16;s[12]=16;s[13]=0
	var block:=PackedByteArray();block.resize(352);block.encode_u32(36,1);block.encode_u32(40,256)
	block.encode_u32(256+84,299);block.encode_u32(256+16,32*4096);block.encode_u32(256+20,24*4096);block.encode_u32(256+32,16);block.encode_u32(256+36,16);block.encode_u32(256+8,16);block.encode_u32(256+12,16)
	block.encode_float(256+80,1.0)
	ck(h._fireball(block,s,0,w),"genuine tagged projectile draw path")
	ck(h.fireball_count==1 and block.decode_float(256+80)==0.0,"only exact DS quad removed")
	h.tiles_node.free();h.models.free();h.camera.free();h.stage.free();h.actors.small.scenery.free();h.actors.small.free();h.actors.players.free();h.actors.frozen.free();h.actors.free();h.light.free();h.display.free();h.free()
	print("HYBRID_FIREBALL_TEST ",n-bad," passed; ",bad," failed")
	get_tree().quit(1 if bad else 0)
