@tool
class_name BuildInfo
extends RefCounted

# Which version of the code this copy of the game is. Running from the project folder it is worked
# out from the scripts themselves; an exported build (web, server, desktop) carries a stamp that
# the build_stamp editor plugin writes at export time. Host and clients compare the code hash, so
# a page exported from different code is caught however small the difference.

const STAMP := "res://build_stamp.json"

static var _cached := {}


static func info() -> Dictionary:
	if _cached.is_empty():
		_cached = from_sources()
		if _cached.code == "" and FileAccess.file_exists(STAMP):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(STAMP))
			if parsed is Dictionary:
				_cached = parsed
	return _cached


static func code_hash() -> String:
	return str(info().get("code", ""))


static func commit() -> String:
	return str(info().get("commit", ""))


# Short label for a corner of the screen, like "build 3fa9c1 · ffc37a8".
static func label() -> String:
	var c := code_hash()
	var parts: Array[String] = ["build " + (c.substr(0, 6) if c != "" else "?")]
	if commit() != "":
		parts.append(commit().substr(0, 7))
	return " · ".join(parts)


# Hash of every script's text, plus the git commit if the project is a git checkout.
static func from_sources() -> Dictionary:
	var dir := DirAccess.open("res://scripts")
	if dir == null:
		return {"code": "", "commit": ""}
	var files: Array = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			files.append(f)
	if files.is_empty():
		return {"code": "", "commit": ""}
	files.sort()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for f in files:
		var text := FileAccess.get_file_as_string("res://scripts/" + f)
		if text == "":
			# An export keeps compiled scripts only; no readable source means no hash from here.
			return {"code": "", "commit": ""}
		ctx.update(f.to_utf8_buffer())
		# Same hash whether git checked the files out with Windows or Unix line endings.
		ctx.update(text.replace("\r\n", "\n").to_utf8_buffer())
	return {"code": ctx.finish().hex_encode().substr(0, 12), "commit": _git_commit()}


static func _git_commit() -> String:
	var git := ProjectSettings.globalize_path("res://.git")
	if FileAccess.file_exists(git):
		# A worktree: .git is a file pointing at the real folder.
		var pointer := FileAccess.get_file_as_string(git).strip_edges()
		if pointer.begins_with("gitdir:"):
			git = pointer.trim_prefix("gitdir:").strip_edges()
	var head := FileAccess.get_file_as_string(git.path_join("HEAD")).strip_edges()
	if not head.begins_with("ref:"):
		return head
	var ref := head.trim_prefix("ref:").strip_edges()
	var sha := FileAccess.get_file_as_string(git.path_join(ref)).strip_edges()
	if sha == "":
		var common := FileAccess.get_file_as_string(git.path_join("commondir")).strip_edges()
		if common != "":
			var base := git.path_join(common).simplify_path()
			sha = FileAccess.get_file_as_string(base.path_join(ref)).strip_edges()
			if sha == "":
				sha = _packed_ref(base, ref)
		else:
			sha = _packed_ref(git, ref)
	return sha


static func _packed_ref(git: String, ref: String) -> String:
	for line in FileAccess.get_file_as_string(git.path_join("packed-refs")).split("\n"):
		if line.ends_with(" " + ref):
			return line.get_slice(" ", 0)
	return ""


# A small grey version label in the bottom-right corner, to spot mismatched copies at a glance.
static func add_build_label(parent: Control) -> Label:
	var l := Label.new()
	l.text = BuildInfo.label()
	l.add_theme_font_size_override("font_size", 13)
	l.modulate = Color(1, 1, 1, 0.45)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return l
