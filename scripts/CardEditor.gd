extends Control

const NameFace = preload("res://scripts/CardNameFace.gd")

@onready var card_name = $VBoxContainer/NameInput
@onready var atk_check = $VBoxContainer/StatRow/ATKCheck
@onready var atk_spin = $VBoxContainer/StatRow/ATKSpin
@onready var def_check = $VBoxContainer/StatRow/DEFCheck
@onready var def_spin = $VBoxContainer/StatRow/DEFSpin
@onready var stat_add_btn = $VBoxContainer/StatRow/StatAddBtn
@onready var custom_stats_container = $VBoxContainer/CustomStatsContainer

@onready var tag_add_btn = $VBoxContainer/TagsRow/TagAddBtn
@onready var custom_tags_container = $VBoxContainer/CustomTagsContainer

@onready var preview_image = $VBoxContainer/BottomSection/ExamplePanel/PreviewImage
@onready var preview_label = $VBoxContainer/BottomSection/ExamplePanel/Label

@onready var save_btn = $VBoxContainer/BottomSection/ActionHBox/SaveBtn
@onready var delete_btn = $VBoxContainer/BottomSection/ActionHBox/DeleteBtn

@onready var save_confirm = $SaveConfirmDialog
@onready var overwrite_dialog = $OverwriteDialog
@onready var delete_confirm = $DeleteConfirmDialog
@onready var error_dialog = $ErrorDialog

var file_dialog: FileDialog
var card_save_file_dialog: FileDialog
var current_image_path: String = ""
var has_unsaved_changes: bool = false
var unsaved_dialog: ConfirmationDialog

@onready var fullscreen_viewer = $FullscreenViewer
@onready var zoom_container = $FullscreenViewer/ZoomContainer
@onready var zoom_image = $FullscreenViewer/ZoomContainer/ZoomImage
@onready var viewer_close_btn = $FullscreenViewer/ViewerCloseBtn

var dragging_zoom: bool = false

var card_width_input: SpinBox
var card_height_input: SpinBox

func _ready():
	var dimensions = HBoxContainer.new()
	dimensions.name = "CardDimensions"
	for label_text in ["กว้าง", "สูง"]:
		var label = Label.new()
		label.text = label_text
		dimensions.add_child(label)
		var input = SpinBox.new()
		input.min_value = 1
		input.max_value = 2000
		input.value = 150 if label_text == "กว้าง" else 210
		input.custom_minimum_size.x = 160
		input.value_changed.connect(_mark_unsaved)
		input.value_changed.connect(_refresh_name_face)
		dimensions.add_child(input)
		if label_text == "กว้าง": card_width_input = input
		else: card_height_input = input
	$VBoxContainer.add_child(dimensions)
	$VBoxContainer.move_child(dimensions, 1)
	call_deferred("_apply_platform_style")
	$Header/BackBtn.pressed.connect(_on_back_pressed)
	save_btn.pressed.connect(_on_save_button_pressed)
	delete_btn.pressed.connect(_on_delete_pressed)
	$VBoxContainer/BottomSection/CardPictureBtn.pressed.connect(_on_upload_pressed)
	$VBoxContainer/BottomSection/CardPictureBtn.text = "Import picture (PNG / JPG / WebP)"
	
	atk_spin.editable = atk_check.button_pressed
	def_spin.editable = def_check.button_pressed
	
	atk_check.toggled.connect(func(toggled_on): atk_spin.editable = toggled_on)
	def_check.toggled.connect(func(toggled_on): def_spin.editable = toggled_on)
	
	stat_add_btn.pressed.connect(func(): _add_custom_stat("", 0))
	tag_add_btn.pressed.connect(func(): _add_custom_tag(""))
	
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Supported Images"])
	file_dialog.file_selected.connect(_on_file_selected)
	file_dialog.size = Vector2(600, 400)
	file_dialog.use_native_dialog = true
	add_child(file_dialog)
	
	card_save_file_dialog = FileDialog.new()
	card_save_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	card_save_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	card_save_file_dialog.filters = PackedStringArray(["*.json ; Card Files"])
	card_save_file_dialog.file_selected.connect(_save_card_to_file)
	card_save_file_dialog.size = Vector2(600, 400)
	card_save_file_dialog.use_native_dialog = true
	add_child(card_save_file_dialog)
	
	unsaved_dialog = ConfirmationDialog.new()
	unsaved_dialog.title = "Unsaved Changes"
	unsaved_dialog.dialog_text = "You have unsaved changes. Are you sure you want to go back without saving?"
	unsaved_dialog.confirmed.connect(func(): Global.switch_scene("res://scenes/CardSelector.tscn"))
	add_child(unsaved_dialog)
	
	card_name.text_changed.connect(_mark_unsaved)
	card_name.text_changed.connect(_refresh_name_face)
	atk_check.toggled.connect(_mark_unsaved)
	atk_spin.value_changed.connect(_mark_unsaved)
	def_check.toggled.connect(_mark_unsaved)
	def_spin.value_changed.connect(_mark_unsaved)
	
	save_confirm.confirmed.connect(_do_save_card)
	overwrite_dialog.confirmed.connect(_do_save_card)
	delete_confirm.confirmed.connect(_do_delete_card)
	
	if not Global.current_card_data.is_empty():
		_load_existing_card()
		if not Global.current_card_data.has("id") or not AccountSession.signed_in() or Global.current_card_data.get("owner_id", "") != AccountSession.user_id():
			delete_btn.hide()
	else:
		delete_btn.hide()
		
	viewer_close_btn.pressed.connect(hide_fullscreen)
	preview_image.gui_input.connect(_on_preview_image_gui_input)
	zoom_container.gui_input.connect(_on_zoom_container_gui_input)
	fullscreen_viewer.hide()
	_refresh_name_face()

func _text_card_data() -> Dictionary:
	return {"name": card_name.text, "stats": {"card_width": card_width_input.value, "card_height": card_height_input.value}}

func _refresh_name_face(_value = null):
	if not is_instance_valid(card_width_input) or not is_instance_valid(card_height_input): return
	if current_image_path.is_empty():
		preview_label.hide()
		NameFace.show_on(preview_image, _text_card_data())
	else:
		NameFace.clear(preview_image)

func _on_preview_image_gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if preview_image.texture != null or NameFace.active(preview_image):
			show_fullscreen()

func show_fullscreen():
	zoom_image.texture = preview_image.texture
	NameFace.clear(zoom_image)
	if NameFace.active(preview_image): NameFace.show_on(zoom_image, _text_card_data())
	zoom_image.scale = Vector2(1, 1)
	zoom_image.position = Vector2(0, 0)
	fullscreen_viewer.modulate.a = 0.0
	fullscreen_viewer.show()
	var t = create_tween()
	t.tween_property(fullscreen_viewer, "modulate:a", 1.0, 0.2)

func hide_fullscreen():
	var t = create_tween()
	t.tween_property(fullscreen_viewer, "modulate:a", 0.0, 0.2)
	t.tween_callback(func(): fullscreen_viewer.hide())

func _on_zoom_container_gui_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_apply_zoom(1.15, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_apply_zoom(0.85, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			dragging_zoom = event.pressed
	elif event is InputEventMouseMotion and dragging_zoom:
		zoom_image.position += event.relative

func _apply_zoom(factor: float, mouse_pos: Vector2):
	var min_zoom = 0.5
	var max_zoom = 5.0
	
	var old_scale = zoom_image.scale
	var new_scale = old_scale * factor
	new_scale.x = clamp(new_scale.x, min_zoom, max_zoom)
	new_scale.y = clamp(new_scale.y, min_zoom, max_zoom)
	
	if new_scale == old_scale: return
	
	var actual_factor = new_scale.x / old_scale.x
	zoom_image.position = mouse_pos + (zoom_image.position - mouse_pos) * actual_factor
	zoom_image.scale = new_scale

func _mark_unsaved(_discard = null):
	has_unsaved_changes = true

func _reset_unsaved():
	has_unsaved_changes = false

func _load_existing_card():
	var data = Global.current_card_data
	if data.is_empty():
		return
		
	# Normalize stats for both local JSON layout and Supabase structure
	var stats_data = {}
	if data.has("stats") and typeof(data["stats"]) == TYPE_DICTIONARY:
		stats_data = data["stats"]
	else:
		stats_data = data
		
	card_name.text = data.get("name", "")
	
	if stats_data.has("atk"):
		atk_check.button_pressed = true
		atk_spin.value = stats_data["atk"]
	
	if stats_data.has("def"):
		def_check.button_pressed = true
		def_spin.value = stats_data["def"]
	
	var image_src = NameFace.image_path(data)
		
	if image_src != "":
		current_image_path = image_src
		if image_src.begins_with("http"):
			preview_label.text = "Downloading..."
			preview_label.show()
			SupabaseService.get_texture_or_load(image_src, func(tex):
				if tex and is_instance_valid(preview_image):
					preview_image.texture = tex
					preview_label.hide()
					current_image_path = image_src
			, self)
		else:
			_on_file_selected(image_src)
		
	card_width_input.value = float(stats_data.get("card_width", 150))
	card_height_input.value = float(stats_data.get("card_height", 210))
	if stats_data.has("custom_stats"):
		for stat in stats_data["custom_stats"]:
			_add_custom_stat(stat, stats_data["custom_stats"][stat])
			
	if stats_data.has("tags"):
		for tag in stats_data["tags"]:
			_add_custom_tag(tag)
	
	_reset_unsaved()

func _add_custom_stat(stat_name: String, stat_val: int):
	var hb = HBoxContainer.new()
	
	var name_input = LineEdit.new()
	name_input.placeholder_text = "Stat Name"
	name_input.text = stat_name
	name_input.custom_minimum_size = Vector2(100, 0)
	
	var val_spin = SpinBox.new()
	val_spin.allow_greater = true
	val_spin.allow_lesser = true
	val_spin.value = stat_val
	
	var del_btn = Button.new()
	del_btn.text = "X"
	del_btn.pressed.connect(func():
		_mark_unsaved()
		hb.queue_free()
	)
	
	name_input.text_changed.connect(_mark_unsaved)
	val_spin.value_changed.connect(_mark_unsaved)
	_mark_unsaved()
	
	hb.add_child(name_input)
	hb.add_child(val_spin)
	hb.add_child(del_btn)
	custom_stats_container.add_child(hb)

func _add_custom_tag(tag_str: String):
	var hb = HBoxContainer.new()
	
	var tag_input = LineEdit.new()
	tag_input.placeholder_text = "Tag"
	tag_input.text = tag_str
	tag_input.custom_minimum_size = Vector2(80, 0)
	
	var del_btn = Button.new()
	del_btn.text = "X"
	del_btn.pressed.connect(func(): 
		_mark_unsaved()
		hb.queue_free()
	)
	
	tag_input.text_changed.connect(_mark_unsaved)
	_mark_unsaved()
	
	hb.add_child(tag_input)
	hb.add_child(del_btn)
	custom_tags_container.add_child(hb)

func _on_upload_pressed():
	if OS.has_feature("web"):
		BrowserFiles.pick_image(self, func(path, error):
			if error != "":
				BrowserFiles.show_error(self, error)
			elif path != "":
				_on_file_selected(path)
		)
		return
	file_dialog.popup_centered()

func _on_file_selected(path: String):
	var image = Image.new()
	var err = image.load(path)
	if err == OK:
		var tex = ImageTexture.create_from_image(image)
		preview_image.texture = tex
		preview_label.hide()
		current_image_path = path
		_refresh_name_face()
		_mark_unsaved()
	else:
		print("Failed to load image at: ", path)

func _on_save_button_pressed():
	var on_local = func(): 
		if OS.has_feature("web"):
			DirAccess.make_dir_recursive_absolute("user://cards")
			var local_path = Global.current_card_data.get("_local_path", "")
			if local_path == "":
				local_path = "user://cards/card_%s_%s.json" % [Time.get_ticks_usec(), randi()]
			_save_card_to_file(local_path)
			return
		var card_name_str = card_name.text.strip_edges()
		if card_name_str == "":
			card_name_str = "UntitledCard"
		card_save_file_dialog.current_file = card_name_str + ".json"
		card_save_file_dialog.popup_centered()
	var on_online = func():
		save_confirm.popup_centered()
	_show_save_destination_dialog(on_local, on_online)

func _show_save_destination_dialog(on_local: Callable, on_online: Callable):
	var dialog = ConfirmationDialog.new()
	dialog.title = "Choose Save Destination"
	dialog.size = Vector2(320, 160)
	
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.08, 0.1, 0.85) # Dark semi-transparent glass
	panel_style.set_border_width_all(1)
	panel_style.border_color = Color(1.0, 1.0, 1.0, 0.18)
	panel_style.set_corner_radius_all(12)
	panel_style.shadow_color = Color(0.25, 0.60, 1.0, 0.2)
	panel_style.shadow_size = 12
	dialog.add_theme_stylebox_override("panel", panel_style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var lbl = Label.new()
	lbl.text = "Select save destination:"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	vbox.add_child(lbl)
	
	var hbox = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 15)
	
	var btn_normal = StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.12, 0.12, 0.16, 0.6)
	btn_normal.set_border_width_all(1)
	btn_normal.border_color = Color(1.0, 1.0, 1.0, 0.1)
	btn_normal.set_corner_radius_all(6)
	btn_normal.content_margin_left = 12
	btn_normal.content_margin_right = 12
	
	var btn_hover = StyleBoxFlat.new()
	btn_hover.bg_color = Color(0.16, 0.16, 0.22, 0.8)
	btn_hover.set_border_width_all(1)
	btn_hover.border_color = Color(0.45, 0.81, 1.0, 0.8)
	btn_hover.set_corner_radius_all(6)
	btn_hover.content_margin_left = 12
	btn_hover.content_margin_right = 12
	btn_hover.shadow_color = Color(0.25, 0.60, 1.0, 0.15)
	btn_hover.shadow_size = 4
	
	var local_btn = Button.new()
	local_btn.text = "Save Local (File)"
	if OS.has_feature("web"):
		local_btn.text = "Save in this browser"
	local_btn.focus_mode = Control.FOCUS_NONE
	local_btn.add_theme_stylebox_override("normal", btn_normal)
	local_btn.add_theme_stylebox_override("hover", btn_hover)
	local_btn.pressed.connect(func():
		dialog.hide()
		dialog.queue_free()
		on_local.call()
	)
	hbox.add_child(local_btn)
	
	var online_style_normal = StyleBoxFlat.new()
	online_style_normal.bg_color = Color(0.22, 0.30, 0.62, 0.90)
	online_style_normal.set_corner_radius_all(6)
	online_style_normal.set_border_width_all(1)
	online_style_normal.border_color = Color(1.0, 1.0, 1.0, 0.15)
	online_style_normal.content_margin_left = 12
	online_style_normal.content_margin_right = 12
	
	var online_style_hover = StyleBoxFlat.new()
	online_style_hover.bg_color = Color(0.24, 0.33, 0.68, 0.95)
	online_style_hover.set_corner_radius_all(6)
	online_style_hover.set_border_width_all(1)
	online_style_hover.border_color = Color(1.0, 1.0, 1.0, 0.3)
	online_style_hover.content_margin_left = 12
	online_style_hover.content_margin_right = 12
	online_style_hover.shadow_color = Color(0.25, 0.60, 1.0, 0.3)
	online_style_hover.shadow_size = 8

	var online_btn = Button.new()
	online_btn.text = "Save Online (Database)"
	online_btn.focus_mode = Control.FOCUS_NONE
	online_btn.add_theme_stylebox_override("normal", online_style_normal)
	online_btn.add_theme_stylebox_override("hover", online_style_hover)
	online_btn.pressed.connect(func():
		dialog.hide()
		dialog.queue_free()
		on_online.call()
	)
	hbox.add_child(online_btn)
	
	vbox.add_child(hbox)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.add_theme_stylebox_override("normal", btn_normal)
	cancel_btn.add_theme_stylebox_override("hover", btn_hover)
	cancel_btn.pressed.connect(func():
		dialog.queue_free()
	)
	vbox.add_child(cancel_btn)
	
	dialog.add_child(vbox)
	dialog.get_ok_button().hide()
	dialog.get_cancel_button().hide()
	
	add_child(dialog)
	dialog.popup_centered()

func _save_card_to_file(path: String):
	var stats = {
		"custom_stats": {},
		"tags": []
	}
	
	stats["card_width"] = card_width_input.value
	stats["card_height"] = card_height_input.value
	if preview_image.texture != null:
		var size = preview_image.texture.get_size()
		stats["image_size"] = {"x": size.x, "y": size.y}
	else:
		stats["image_size"] = {"x": 0, "y": 0}
		
	if atk_check.button_pressed:
		stats["atk"] = atk_spin.value
	if def_check.button_pressed:
		stats["def"] = def_spin.value
		
	for child in custom_stats_container.get_children():
		if child is HBoxContainer:
			var s_name = child.get_child(0).text
			var s_val = child.get_child(1).value
			if s_name != "":
				stats.custom_stats[s_name] = s_val
				
	for child in custom_tags_container.get_children():
		if child is HBoxContainer:
			var tag_name = child.get_child(0).text
			if tag_name != "":
				stats.tags.append(tag_name)
				
	var card_name_str = card_name.text.strip_edges()
	if card_name_str == "":
		card_name_str = "UntitledCard"
		
	var card_data = {
		"name": card_name_str,
		"image_path": current_image_path,
		"stats": stats
	}
	
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(card_data, "\t"))
		file.close()
		print("Card saved locally successfully to: ", path)
		_reset_unsaved()
		if OS.has_feature("web"):
			Global.current_card_data = card_data.duplicate(true)
			Global.current_card_data["_local_path"] = path
		
		var success_dialog = AcceptDialog.new()
		success_dialog.title = "Save Successful"
		success_dialog.dialog_text = "Card saved locally to: " + path.get_file()
		if OS.has_feature("web"):
			success_dialog.dialog_text = "Saved in this browser. Find it in your card list.\nClearing website data will remove local cards and images."
		add_child(success_dialog)
		success_dialog.popup_centered()
	else:
		error_dialog.dialog_text = "Failed to save card file locally."
		error_dialog.popup_centered()

func _do_save_card():
	if not preload("res://scripts/LocalLibrary.gd").require_account(self): return
	save_btn.disabled = true
	save_btn.text = "Saving..."
	
	var stats = {
		"custom_stats": {},
		"tags": []
	}
	
	stats["card_width"] = card_width_input.value
	stats["card_height"] = card_height_input.value
	if preview_image.texture != null:
		var size = preview_image.texture.get_size()
		stats["image_size"] = {"x": size.x, "y": size.y}
	else:
		stats["image_size"] = {"x": 0, "y": 0}
		
	if atk_check.button_pressed:
		stats["atk"] = atk_spin.value
	if def_check.button_pressed:
		stats["def"] = def_spin.value
		
	for child in custom_stats_container.get_children():
		if child is HBoxContainer:
			var s_name = child.get_child(0).text
			var s_val = child.get_child(1).value
			if s_name != "":
				stats.custom_stats[s_name] = s_val
				
	for child in custom_tags_container.get_children():
		if child is HBoxContainer:
			var tag_name = child.get_child(0).text
			if tag_name != "":
				stats.tags.append(tag_name)
				
	var card_name_str = card_name.text.strip_edges()
	if card_name_str == "":
		card_name_str = "UntitledCard"
		
	var on_db_save_complete = func(status_code, response_data):
		save_btn.disabled = false
		save_btn.text = "Save"
		if status_code == 200 or status_code == 201:
			print("Card saved to Supabase successfully!")
			_reset_unsaved()
			Global.switch_scene("res://scenes/CardSelector.tscn")
		else:
			print("Failed to save card: ", status_code, " ", response_data)
			error_dialog.dialog_text = "Failed to save card to database. (Status: " + str(status_code) + ")"
			error_dialog.popup_centered()

	if current_image_path.is_empty() or current_image_path.begins_with("http"):
		_save_card_data_to_db(card_name_str, current_image_path, stats, on_db_save_complete)
	else:
		if not FileAccess.file_exists(current_image_path):
			save_btn.disabled = false
			save_btn.text = "Save"
			error_dialog.dialog_text = "Local image file not found: " + current_image_path
			error_dialog.popup_centered()
			return
			
		var file_bytes = FileAccess.get_file_as_bytes(current_image_path)
		if file_bytes.size() == 0:
			save_btn.disabled = false
			save_btn.text = "Save"
			error_dialog.dialog_text = "Failed to read image file bytes."
			error_dialog.popup_centered()
			return
			
		SupabaseService.upload_card_image(current_image_path.get_file(), file_bytes, func(success, public_url):
			if success:
				_save_card_data_to_db(card_name_str, public_url, stats, on_db_save_complete)
			else:
				save_btn.disabled = false
				save_btn.text = "Save"
				error_dialog.dialog_text = "Failed to upload card image to storage."
				error_dialog.popup_centered()
		)

func _save_card_data_to_db(c_name: String, img_url: String, stats: Dictionary, callback: Callable):
	var is_edit = str(Global.current_card_data.get("id", "")) != "" and Global.current_card_data.get("owner_id", "") == AccountSession.user_id() and AccountSession.signed_in()
	if is_edit:
		var uuid = Global.current_card_data.get("id", "")
		SupabaseService.update_card(uuid, c_name, img_url, "custom", stats, callback)
	else:
		SupabaseService.insert_card(c_name, img_url, "custom", stats, callback)

func _on_delete_pressed():
	print("DEBUG: Prompting delete confirmation.")
	delete_confirm.popup_centered()

func _do_delete_card():
	if Global.current_card_data.get("owner_id", "") != AccountSession.user_id() or not AccountSession.signed_in():
		BrowserFiles.show_error(self, "ลบได้เฉพาะการ์ดในบัญชีของคุณ")
		return
	if not Global.current_card_data.is_empty():
		var uuid = Global.current_card_data.get("id", "")
		delete_btn.disabled = true
		SupabaseService.delete_card(uuid, func(status, data):
			delete_btn.disabled = false
			if status == 200 or status == 204:
				print("Deleted card from Supabase successfully")
				Global.current_card_data = {}
				Global.switch_scene("res://scenes/CardSelector.tscn")
			else:
				error_dialog.dialog_text = "Failed to delete card from database."
				error_dialog.popup_centered()
		)

func _on_back_pressed():
	if has_unsaved_changes:
		unsaved_dialog.popup_centered()
	else:
		Global.switch_scene("res://scenes/CardSelector.tscn")

func _apply_platform_style():
	preload("res://scripts/PlatformStyle.gd").apply(self)
