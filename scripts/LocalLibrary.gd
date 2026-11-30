extends RefCounted

static func records(kind: String) -> Array:
	var rows: Array = []
	var folder = "user://" + kind
	var directory = DirAccess.open(folder)
	if not directory: return rows
	for filename in directory.get_files():
		if filename.get_extension() != "json": continue
		var path = folder.path_join(filename)
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary: continue
		var row: Dictionary
		match kind:
			"cards":
				row = data.duplicate(true)
				row.id = path
				row.image_url = data.get("image_path", "")
			"decks":
				row = {"id": "", "name": data.get("deck_name", filename.get_basename()), "cards_data": data.get("deck_data", data)}
			"fields":
				row = {"id": "", "name": data.get("canvas", {}).get("field_name", filename.get_basename()),
					"canvas_settings": data.get("canvas_settings", data.get("canvas", {})),
					"components_layout": data.get("components_layout", data.get("components", []))}
			_: continue
		row["_local_path"] = path
		rows.append(row)
	return rows

static func configure_dialog(dialog: FileDialog, kind: String):
	var saving = dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE
	dialog.title = "Save " + kind if saving else "Open " + kind
	dialog.get_ok_button().text = "Save" if saving else "Open"
	if not OS.has_feature("web"): return
	var folder = "user://" + kind
	DirAccess.make_dir_recursive_absolute(folder)
	dialog.use_native_dialog = false
	dialog.access = FileDialog.ACCESS_USERDATA
	dialog.current_dir = folder

static func require_account(owner: Node) -> bool:
	if AccountSession.signed_in(): return true
	BrowserFiles.show_error(owner, "กรุณาเข้าสู่ระบบจากเมนู LOG IN เพื่อบันทึกออนไลน์\nงานในเครื่องยังบันทึกและเปิดเล่นได้")
	return false
