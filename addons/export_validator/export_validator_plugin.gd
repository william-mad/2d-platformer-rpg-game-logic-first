@tool
extends EditorExportPlugin

const SKIP_TOP_DIRS := {
	".git": true,
	".godot": true,
	"addons": true,
	"art": true,
	"docs": true,
	"test": true,
	"tests": true,
	"tools": true,
}

const MAX_WEBGL_TEXTURE_DIM := 4096

var _is_web: bool = false
var _disk_files_exact: Dictionary = {}
var _disk_files_lower: Dictionary = {}
var _exported_files: Dictionary = {}
var _scene_refs: Dictionary = {} # ref_path -> Array[String] of referencing scenes
var _errors: Array[String] = []
var _warnings: Array[String] = []
var _ext_res_regex: RegEx = null


func _get_name() -> String:
	return "ExportValidator"


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_is_web = features.has("web")
	_disk_files_exact.clear()
	_disk_files_lower.clear()
	_exported_files.clear()
	_scene_refs.clear()
	_errors.clear()
	_warnings.clear()

	if _ext_res_regex == null:
		_ext_res_regex = RegEx.new()
		_ext_res_regex.compile('path="(res://[^"]+)"')

	_index_project_files("res://", true)
	_check_orphan_imports()


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	_exported_files[path] = true

	var lower_ext := path.get_extension().to_lower()
	if lower_ext == "tscn" or lower_ext == "tres":
		_scan_text_resource(path)
	elif _is_web and lower_ext == "png":
		_check_png_webgl_dimensions(path)


func _export_end() -> void:
	for ref_path in _scene_refs.keys():
		var owners: Array = _scene_refs[ref_path]
		var owner_label := ", ".join(owners.slice(0, 3))
		if not _disk_files_exact.has(ref_path):
			var lower_ref := String(ref_path).to_lower()
			if _disk_files_lower.has(lower_ref):
				_errors.append("Case mismatch: %s (disk has %s) <- %s" % [
					ref_path, _disk_files_lower[lower_ref], owner_label
				])
			else:
				_errors.append("Missing source file: %s <- %s" % [ref_path, owner_label])
		elif not _exported_files.has(ref_path):
			_errors.append("Excluded from export (check export_presets.cfg exclude_filter): %s <- %s" % [
				ref_path, owner_label
			])

	for warning in _warnings:
		push_warning("[ExportValidator] " + warning)

	if _errors.is_empty():
		print("[ExportValidator] Export passed cleanly (%d exported files checked, 0 missing/broken asset references, %d WebGL warnings)." % [
			_exported_files.size(), _warnings.size()
		])
		return

	push_error("[ExportValidator] FOUND %d EXPORT ERROR(S) — DO NOT UPLOAD THIS BUILD:" % _errors.size())
	for err in _errors:
		push_error("[ExportValidator]   - " + err)

	_show_editor_alert()


func _index_project_files(dir_path: String, is_root: bool) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full_path := dir_path.path_join(entry) if dir_path != "res://" else "res://" + entry
			if dir.current_is_dir():
				if not (is_root and SKIP_TOP_DIRS.has(entry)):
					_index_project_files(full_path, false)
			else:
				_disk_files_exact[full_path] = true
				_disk_files_lower[full_path.to_lower()] = full_path
		entry = dir.get_next()
	dir.list_dir_end()


func _check_orphan_imports() -> void:
	for file_path in _disk_files_exact.keys():
		var path_str := String(file_path)
		if not path_str.ends_with(".import"):
			continue
		var source_path := path_str.substr(0, path_str.length() - 7)
		if not _disk_files_exact.has(source_path):
			_errors.append("Orphan .import file (source missing on disk): %s" % source_path)


func _scan_text_resource(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()

	for m in _ext_res_regex.search_all(text):
		var ref_path := m.get_string(1)
		if ref_path.is_empty() or ref_path.ends_with("/"):
			continue
		if not _scene_refs.has(ref_path):
			_scene_refs[ref_path] = []
		var owners: Array = _scene_refs[ref_path]
		if not owners.has(path):
			owners.append(path)


func _check_png_webgl_dimensions(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var header := file.get_buffer(24)
	file.close()
	if header.size() < 24:
		return
	# PNG signature: 89 50 4E 47 0D 0A 1A 0A, IHDR width/height big-endian at bytes 16..23
	if header[0] != 0x89 or header[1] != 0x50 or header[2] != 0x4E or header[3] != 0x47:
		return
	var width := (header[16] << 24) | (header[17] << 16) | (header[18] << 8) | header[19]
	var height := (header[20] << 24) | (header[21] << 16) | (header[22] << 8) | header[23]
	if width > MAX_WEBGL_TEXTURE_DIM or height > MAX_WEBGL_TEXTURE_DIM:
		_warnings.append("WebGL2 risk: %s is %dx%d (> %dpx may render blank on mobile/older GPUs)" % [
			path, width, height, MAX_WEBGL_TEXTURE_DIM
		])


func _show_editor_alert() -> void:
	if not Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	var base := EditorInterface.get_base_control()
	if base == null:
		return
	var dialog := AcceptDialog.new()
	dialog.title = "Export Validator: Missing / Broken Assets Detected!"
	var lines: Array[String] = [
		"The export finished with %d broken asset reference(s)." % _errors.size(),
		"Do NOT upload this build until these are fixed:\n",
	]
	var preview_limit := mini(_errors.size(), 15)
	for i in range(preview_limit):
		lines.append("- " + _errors[i])
	if _errors.size() > preview_limit:
		lines.append("...and %d more (see Output panel)." % (_errors.size() - preview_limit))
	dialog.dialog_text = "\n".join(lines)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	base.add_child(dialog)
	dialog.popup_centered(Vector2i(720, 360))
