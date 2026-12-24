extends Node
func _ready() -> void:
	for d in ["res://scripts/", "res://scripts/apps/"]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var s = load(d + f)
				if s == null or not s.can_instantiate():
					print("BAD ", f)
	print("CHK done")
	get_tree().quit()
