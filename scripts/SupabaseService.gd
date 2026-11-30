extends Node

const SUPABASE_URL = "https://oprwntnvhqxuhztuakdx.supabase.co"
const SUPABASE_KEY = "sb_publishable_tF_5v38zwfSWh3S0Dh1Nwg_KRgzF-ay"

# Texture downloading and cache
var texture_cache = {}
var pending_requests = {}
var card_cache = {}
const LocalLibrary = preload("res://scripts/LocalLibrary.gd")
const AssetBundle = preload("res://scripts/AssetBundle.gd")

signal texture_loaded(url: String, texture: Texture2D)

func _get_auth_headers(is_json: bool = true) -> PackedStringArray:
	var headers = PackedStringArray([
		"apikey: " + SUPABASE_KEY
	])
	if AccountSession.signed_in(): headers.append("Authorization: Bearer " + AccountSession.access_token)
	if is_json:
		headers.append("Content-Type: application/json")
	return headers

func _new_http_request() -> HTTPRequest:
	var request = HTTPRequest.new()
	# Browser Fetch delivers decoded bytes even when Content-Encoding is still visible.
	request.accept_gzip = not OS.has_feature("web")
	request.timeout = 20.0
	add_child(request)
	return request

# Generic request function
func request_supabase(path: String, method: HTTPClient.Method, body_data = null, headers_modifier: Callable = Callable(), callback: Callable = Callable()):
	await AccountSession.ensure_fresh()
	var resource_name = path.trim_prefix("/rest/v1/").get_slice("?", 0)
	if resource_name in ["cards", "decks", "fields"] and method != HTTPClient.METHOD_GET:
		if not AccountSession.signed_in():
			if callback.is_valid(): callback.call(401, {"message": "Sign in to save to your account"})
			return
		if method == HTTPClient.METHOD_POST and body_data is Dictionary:
			body_data = body_data.duplicate(true)
			body_data["owner_id"] = AccountSession.user_id()
	var generation = AccountSession.revision
	var http_request = _new_http_request()
	
	var url = SUPABASE_URL + path
	var is_json = true
	
	var headers = _get_auth_headers(is_json)
	if headers_modifier.is_valid():
		headers = headers_modifier.call(headers)
		
	var request_body = ""
	var is_raw = false
	var raw_data = PackedByteArray()
	
	if body_data != null:
		if typeof(body_data) == TYPE_PACKED_BYTE_ARRAY:
			is_raw = true
			raw_data = body_data
		elif typeof(body_data) == TYPE_STRING:
			request_body = body_data
		else:
			request_body = JSON.stringify(body_data)
			
	http_request.request_completed.connect(func(result, response_code, _response_headers, response_body):
		if generation != AccountSession.revision:
			if callback.is_valid(): callback.call(409, {"message": "Account changed during request"})
			http_request.queue_free()
			return
		if result != HTTPRequest.RESULT_SUCCESS:
			push_warning("Supabase request failed for %s (transport %d, HTTP %d)" % [path.get_slice("?", 0), result, response_code])
			if callback.is_valid():
				callback.call(0, null)
			http_request.queue_free()
			return
		var response_str = response_body.get_string_from_utf8()
		var json = JSON.new()
		var parsed_data = null
		if response_str != "" and json.parse(response_str) == OK:
			parsed_data = json.get_data()
		else:
			parsed_data = response_str
			
		if method == HTTPClient.METHOD_PATCH and parsed_data is Array and parsed_data.is_empty():
			response_code = 404
		if callback.is_valid():
			callback.call(response_code, parsed_data)
		http_request.queue_free()
	)
	
	var err = OK
	if is_raw:
		err = http_request.request_raw(url, headers, method, raw_data)
	else:
		err = http_request.request(url, headers, method, request_body)
		
	if err != OK:
		print("HTTPRequest error: ", err)
		if callback.is_valid():
			callback.call(0, null)
		http_request.queue_free()

# Texture Downloader with Cache
func get_texture_or_load(url: String, callback: Callable, callback_owner: Node = null) -> Texture2D:
	if url.begins_with(SUPABASE_URL + "/storage/v1/object/authenticated/") and not AccountSession.signed_in():
		callback.call(null)
		return null
	var request = {"callback": callback, "owner": weakref(callback_owner) if callback_owner else null}
	if url == "":
		callback.call(null)
		return null
		
	if texture_cache.has(url):
		callback.call(texture_cache[url])
		return texture_cache[url]
	
	if pending_requests.has(url):
		pending_requests[url].append(request)
		return null
		
	pending_requests[url] = [request]
	
	var http_request = _new_http_request()
	var generation = AccountSession.revision
	http_request.request_completed.connect(func(result, response_code, headers, body):
		var texture = null
		if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and generation == AccountSession.revision:
			var img = Image.new()
			var err = OK
			var ext = url.get_extension().to_lower()
			if ext == "png":
				err = img.load_png_from_buffer(body)
			elif ext == "jpg" or ext == "jpeg":
				err = img.load_jpg_from_buffer(body)
			elif ext == "webp":
				err = img.load_webp_from_buffer(body)
			else:
				# Fallback chain
				err = img.load_png_from_buffer(body)
				if err != OK:
					err = img.load_jpg_from_buffer(body)
				if err != OK:
					err = img.load_webp_from_buffer(body)
					
			if err == OK:
				texture = ImageTexture.create_from_image(img)
				texture_cache[url] = texture
				texture_loaded.emit(url, texture)
			else:
				print("Failed to parse downloaded image bytes from URL: ", url)
		else:
			print("Failed to download image: ", url, " status: ", response_code)
		
		var list = pending_requests.get(url, [])
		pending_requests.erase(url)
		for pending in list:
			if pending.owner != null and pending.owner.get_ref() == null: continue
			if pending.callback.is_valid(): pending.callback.call(texture)
				
		http_request.queue_free()
	)
	
	var image_headers = _get_auth_headers(false) if url.begins_with(SUPABASE_URL + "/storage/v1/object/authenticated/") else PackedStringArray()
	var err = http_request.request(url, image_headers)
	if err != OK:
		print("HTTPRequest error loading URL: ", url, " error: ", err)
		var list = pending_requests.get(url, [])
		pending_requests.erase(url)
		for pending in list:
			if pending.owner != null and pending.owner.get_ref() == null: continue
			if pending.callback.is_valid(): pending.callback.call(null)
		http_request.queue_free()
	
	return null

# Storage Upload
func upload_card_image(file_name: String, file_data: PackedByteArray, callback: Callable):
	if not AccountSession.signed_in():
		if callback.is_valid(): callback.call(false, "")
		return
	var ext = file_name.get_extension().to_lower()
	var mime_type = "image/png"
	if ext == "jpg" or ext == "jpeg":
		mime_type = "image/jpeg"
	elif ext == "webp":
		mime_type = "image/webp"
		
	# Clean and generate a unique file name to avoid overwrite conflicts
	var clean_name = file_name.get_file().replace(" ", "_")
	var unique_name = str(Time.get_unix_time_from_system()).replace(".", "_") + "_" + str(randi() % 100000) + "_" + clean_name
	var object_name = AccountSession.user_id() + "/" + unique_name.uri_encode()
	
	var path = "/storage/v1/object/private-card-images/" + object_name
	
	var modifier = func(headers: PackedStringArray) -> PackedStringArray:
		var new_headers = PackedStringArray()
		for h in headers:
			if not h.begins_with("Content-Type:"):
				new_headers.append(h)
		new_headers.append("Content-Type: " + mime_type)
		return new_headers
		
	request_supabase(path, HTTPClient.METHOD_POST, file_data, modifier, func(status, data):
		if not callback.is_valid():
			return
		if status == 200 or status == 201:
			var public_url = SUPABASE_URL + "/storage/v1/object/authenticated/private-card-images/" + object_name
			callback.call(true, public_url)
		else:
			print("Upload image failed, status=", status, " data=", data)
			callback.call(false, "")
	)

# --- CARDS CRUD ---
func insert_card(card_name: String, image_url: String, card_type: String, stats: Dictionary, callback: Callable):
	var body = {
		"name": card_name,
		"image_url": image_url,
		"card_type": card_type,
		"stats": stats
	}
	var modifier = func(headers: PackedStringArray) -> PackedStringArray:
		headers.append("Prefer: return=representation")
		return headers
	request_supabase("/rest/v1/cards", HTTPClient.METHOD_POST, body, modifier, func(status, data):
		if status == 200 or status == 201:
			if typeof(data) == TYPE_ARRAY and data.size() > 0:
				var row = data[0]
				if typeof(row) == TYPE_DICTIONARY and row.has("id"):
					card_cache[row["id"]] = row
			elif typeof(data) == TYPE_DICTIONARY and data.has("id"):
				card_cache[data["id"]] = data
		if callback.is_valid():
			callback.call(status, data)
	)

func update_card(uuid: String, card_name: String, image_url: String, card_type: String, stats: Dictionary, callback: Callable):
	var body = {
		"name": card_name,
		"image_url": image_url,
		"card_type": card_type,
		"stats": stats
	}
	var modifier = func(headers: PackedStringArray) -> PackedStringArray:
		headers.append("Prefer: return=representation")
		return headers
	request_supabase("/rest/v1/cards?id=eq." + uuid.uri_encode(), HTTPClient.METHOD_PATCH, body, modifier, func(status, data):
		if status == 200 or status == 201:
			if typeof(data) == TYPE_ARRAY and data.size() > 0:
				var row = data[0]
				if typeof(row) == TYPE_DICTIONARY and row.has("id"):
					card_cache[row["id"]] = row
			elif typeof(data) == TYPE_DICTIONARY and data.has("id"):
				card_cache[data["id"]] = data
		if callback.is_valid():
			callback.call(status, data)
	)

func fetch_all_cards(callback: Callable, include_local: bool = true):
	request_supabase("/rest/v1/cards?select=*", HTTPClient.METHOD_GET, null, Callable(), func(status, data):
		var local_rows = LocalLibrary.records("cards") if include_local else []
		if status == 200 and data is Array:
			data = data + local_rows
		elif not local_rows.is_empty():
			status = 200
			data = local_rows
		if status == 200 and typeof(data) == TYPE_ARRAY:
			for row in data:
				if typeof(row) == TYPE_DICTIONARY and row.has("id"):
					card_cache[row["id"]] = row
		if callback.is_valid():
			callback.call(status, data)
	)

func delete_card(uuid: String, callback: Callable):
	request_supabase("/rest/v1/cards?id=eq." + uuid.uri_encode(), HTTPClient.METHOD_DELETE, null, Callable(), func(status, data):
		if status == 200 or status == 204:
			card_cache.erase(uuid)
		if callback.is_valid():
			callback.call(status, data)
	)

# --- DECKS CRUD ---
func insert_deck(deck_name: String, cards_data: Dictionary, callback: Callable):
	var body = {
		"name": deck_name,
		"cards_data": cards_data
	}
	var modifier = func(headers: PackedStringArray) -> PackedStringArray:
		headers.append("Prefer: return=representation")
		return headers
	request_supabase("/rest/v1/decks", HTTPClient.METHOD_POST, body, modifier, callback)

func update_deck(uuid: String, deck_name: String, cards_data: Dictionary, callback: Callable):
	var body = {
		"name": deck_name,
		"cards_data": cards_data
	}
	request_supabase("/rest/v1/decks?id=eq." + uuid.uri_encode(), HTTPClient.METHOD_PATCH, body, _return_rows, callback)

func fetch_all_decks(callback: Callable, include_local: bool = false):
	fetch_all_cards(func(_card_status, _cards):
		request_supabase("/rest/v1/decks?select=*", HTTPClient.METHOD_GET, null, Callable(), func(status, data):
			var local_rows = LocalLibrary.records("decks") if include_local else []
			if status == 200 and data is Array:
				data = data + local_rows
			elif not local_rows.is_empty():
				status = 200
				data = local_rows
			if data is Array:
				for row in data:
					if row.get("cards_data") is Dictionary:
						row.cards_data = AssetBundle.pack_deck(row.cards_data)
			if callback.is_valid(): callback.call(status, data)
		)
	)

func delete_deck(uuid: String, callback: Callable):
	request_supabase("/rest/v1/decks?id=eq." + uuid.uri_encode(), HTTPClient.METHOD_DELETE, null, Callable(), callback)

# --- FIELDS CRUD ---
func insert_field(field_name: String, canvas_settings: Dictionary, components_layout: Array, callback: Callable):
	var body = {
		"name": field_name,
		"canvas_settings": canvas_settings,
		"components_layout": components_layout
	}
	var modifier = func(headers: PackedStringArray) -> PackedStringArray:
		headers.append("Prefer: return=representation")
		return headers
	request_supabase("/rest/v1/fields", HTTPClient.METHOD_POST, body, modifier, callback)

func update_field(uuid: String, field_name: String, canvas_settings: Dictionary, components_layout: Array, callback: Callable):
	var body = {
		"name": field_name,
		"canvas_settings": canvas_settings,
		"components_layout": components_layout
	}
	request_supabase("/rest/v1/fields?id=eq." + uuid.uri_encode(), HTTPClient.METHOD_PATCH, body, _return_rows, callback)

func fetch_all_fields(callback: Callable):
	request_supabase("/rest/v1/fields?select=*", HTTPClient.METHOD_GET, null, Callable(), callback)

func delete_field(uuid: String, callback: Callable):
	request_supabase("/rest/v1/fields?id=eq." + uuid.uri_encode(), HTTPClient.METHOD_DELETE, null, Callable(), callback)

# Room access is validated by server RPCs; there is intentionally no insecure REST fallback.
func insert_room(room_name: String, description: String, password: String, field_data: Dictionary, deck_data: Dictionary, host_name: String, callback: Callable):
	request_supabase("/rest/v1/rpc/cratable_create_room", HTTPClient.METHOD_POST,
		{"p_name": room_name, "p_description": description, "p_password": password,
		"p_field_data": field_data, "p_deck_data": deck_data, "p_player": host_name}, Callable(), callback)

func fetch_active_rooms(callback: Callable):
	request_supabase("/rest/v1/rpc/cratable_list_rooms", HTTPClient.METHOD_POST, {}, Callable(), callback)

func join_room(room_id: String, guest_name: String, callback: Callable, password: String = ""):
	request_supabase("/rest/v1/rpc/cratable_join_room", HTTPClient.METHOD_POST,
		{"p_room_id": room_id, "p_player": guest_name, "p_password": password}, Callable(), callback)

func leave_room(room_id: String, _role: String, callback: Callable = Callable()):
	request_supabase("/rest/v1/rpc/cratable_leave_room", HTTPClient.METHOD_POST,
		{"p_room_id": room_id, "p_token": Global.online_room_data.get("session_token", "")}, Callable(), callback)

func update_room_status(room_id: String, status: String, callback: Callable = Callable()):
	if status == "closed": leave_room(room_id, Global.online_player_role, callback)

func _return_rows(headers: PackedStringArray) -> PackedStringArray:
	headers.append("Prefer: return=representation")
	return headers

func upload_image_async(file_name: String, bytes: PackedByteArray) -> Dictionary:
	var completion = SignalAwaiter.new()
	add_child(completion)
	upload_card_image.call_deferred(file_name, bytes, func(ok, url): completion.completed.emit({"ok": ok, "url": url}))
	var result = await completion.completed
	completion.queue_free()
	return result

func sign_image(url: String) -> String:
	var object_path = url.trim_prefix(SUPABASE_URL + "/storage/v1/object/authenticated/")
	var result = await request_async("/storage/v1/object/sign/" + object_path, HTTPClient.METHOD_POST, {"expiresIn": 86400})
	if result.status != 200 or not result.data is Dictionary: return ""
	var signed_url = str(result.data.get("signedURL", result.data.get("signedUrl", "")))
	if signed_url.is_empty(): return ""
	return signed_url if signed_url.begins_with("https://") else SUPABASE_URL + "/storage/v1" + signed_url

class SignalAwaiter extends Node:
	signal completed(value)

func request_async(path: String, method: HTTPClient.Method, body = null) -> Dictionary:
	var completion = SignalAwaiter.new()
	add_child(completion)
	request_supabase.call_deferred(path, method, body, _return_rows, func(status, data): completion.completed.emit({"status": status, "data": data}))
	var result = await completion.completed
	completion.queue_free()
	return result
