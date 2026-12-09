@tool
extends EditorExportPlugin

# Adds res://build_stamp.json (code hash and git commit, worked out from the sources) to every
# export. See scripts/build_info.gd.


func _get_name() -> String:
	return "BuildStamp"


func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	var stamp := BuildInfo.from_sources()
	stamp.exported = Time.get_datetime_string_from_system(false, true)
	add_file(BuildInfo.STAMP, JSON.stringify(stamp).to_utf8_buffer(), false)
	print("Build stamp: ", stamp)
