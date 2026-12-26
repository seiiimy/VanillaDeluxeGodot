"""Build a separate local QA APK. Stage fixture.nds in its private files directory using adb run-as."""
import sys
from pathlib import Path
import campaign as app
from export import pkg, engine, HERE, WORK

app.STAGE=WORK/"android-qa"
app.stage("")
stage=app.STAGE
preset=stage/"export_presets.cfg"
preset.write_text(preset.read_text().replace("org.vanilladeluxe.campaign","org.vanilladeluxe.testing"))
test=(HERE/"player_smoke.gd").read_text()
test=test.replace("extends SceneTree","extends Node").replace("_initialize()", "_ready()")
test=test.replace("root.add_child(scene)","add_child(scene)").replace("await process_frame","await get_tree().process_frame")
test=test.replace("OS.get_cmdline_user_args()[0]",'"user://fixture.nds"')
test=test.replace("scene.active_file=rom",'scene._select(rom)\n\tassert(scene.active_file==scene.CARTRIDGE)')
test=test.replace("if i%120==0:","if i%12==0:")
test=test.replace('print("PLAYER PASS")','print("ANDROID PLAYER PASS ", info.players[0].x, " ",info.time)')
test=test.replace("\tquit()",'\tget_tree().quit()')
(stage/"qa.gd").write_text(test)
(stage/"qa.tscn").write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://qa.gd" id="1"]\n[node name="Test" type="Node"]\nscript=ExtResource("1")\n')
cfg=stage/"project.godot"
cfg.write_text(cfg.read_text().replace("res://main.tscn","res://qa.tscn"))
editor=Path(sys.argv[1])
# An import in a new editor profile may have to discover the extension first.
pkg.engine(editor,"--path",stage,"--import")
engine(editor,"--import")
engine(editor,"--export-debug","android",WORK / "VD-QA.apk")
