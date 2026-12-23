extends Node
class_name CourseCatalog
var courses: Array = []
func _ready() -> void:
 var file=FileAccess.open("res://data/course_catalog.json",FileAccess.READ)
 if file: courses=JSON.parse_string(file.get_as_text()).courses
func by_group(group:String)->Array:
 return courses.filter(func(c): return c.world_group==group)
