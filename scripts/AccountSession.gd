extends Node

signal changed
signal refreshed

# Supabase password Auth requires an email-shaped identifier. This reserved,
# non-deliverable namespace is an internal ID, never a user's email address.
# Keep the mapping stable: changing it would break existing username logins.
const USERNAME_DOMAIN = "users.cratable.invalid"
const USERNAME_GUIDANCE = "ชื่อผู้ใช้ 3–24 ตัว ใช้ภาษาไทย อังกฤษ ตัวเลข หรือ _ และไม่เว้นวรรค"

static func normalize_username(value: String) -> String:
	return value.strip_edges().to_lower()

static func valid_username(value: String) -> bool:
	return RegEx.create_from_string(r"^[A-Za-z0-9_\x{0E01}-\x{0E3A}\x{0E40}-\x{0E4E}\x{0E50}-\x{0E59}]{3,24}$").search(normalize_username(value)) != null

static func username_address(value: String) -> String:
	return normalize_username(value).sha256_text() + "@" + USERNAME_DOMAIN

static func is_username_address(value: String) -> bool:
	return value.strip_edges().to_lower().ends_with("@" + USERNAME_DOMAIN)

static func valid_email(value: String) -> bool:
	return not is_username_address(value) and RegEx.create_from_string(r"^[^\s@]+@[^\s@]+\.[^\s@]+$").search(value.strip_edges()) != null

var user: Dictionary = {}
var access_token = ""
var refresh_token = ""
var expires_at = 0.0
var revision = 0
var refreshing = false
var busy = false
var recovery = false

func _ready():
	var timer = Timer.new()
	timer.wait_time = 30.0
	timer.timeout.connect(ensure_fresh)
	add_child(timer)
	timer.start()
	call_deferred("_restore")

func signed_in() -> bool:
	return not user.get("id", "").is_empty() and not access_token.is_empty()

func user_id() -> String:
	return str(user.get("id", ""))

func display_name() -> String:
	var address = str(user.get("email", ""))
	if not is_username_address(address): return address
	var metadata = user.get("user_metadata", {})
	var username = str(metadata.get("username", "")) if metadata is Dictionary else ""
	# Metadata is display-only, never an ownership or authorization claim.
	if valid_username(username) and username_address(username) == address.to_lower():
		return normalize_username(username)
	return "บัญชีชื่อผู้ใช้"

func _request(path: String, body: Dictionary, bearer: String = "", method: HTTPClient.Method = HTTPClient.METHOD_POST) -> Dictionary:
	var http = HTTPRequest.new()
	http.accept_gzip = not OS.has_feature("web")
	http.timeout = 20.0
	add_child(http)
	var headers = PackedStringArray(["apikey: " + SupabaseService.SUPABASE_KEY, "Content-Type: application/json"])
	if not bearer.is_empty(): headers.append("Authorization: Bearer " + bearer)
	var error = http.request(SupabaseService.SUPABASE_URL + "/auth/v1/" + path, headers, method,
		"" if method == HTTPClient.METHOD_GET else JSON.stringify(body))
	if error != OK:
		http.queue_free()
		return {"status": 0, "data": {}}
	var response = await http.request_completed
	http.queue_free()
	var json = JSON.new()
	var parsed = json.data if json.parse(response[3].get_string_from_utf8()) == OK else {}
	return {"status": int(response[1]) if response[0] == HTTPRequest.RESULT_SUCCESS else 0,
		"data": parsed if parsed is Dictionary else {}}

func sign_in(identifier: String, password: String) -> Dictionary:
	if busy: return {"ok": false, "message": "กำลังดำเนินการ กรุณารอสักครู่"}
	var email = identifier.strip_edges()
	if not email.contains("@"):
		if not valid_username(email): return {"ok": false, "message": USERNAME_GUIDANCE}
		email = username_address(email)
	elif not valid_email(email):
		return {"ok": false, "message": "กรอกชื่อผู้ใช้หรืออีเมลที่ใช้สมัคร"}
	busy = true
	var result = await _request("token?grant_type=password", {"email": email, "password": password})
	busy = false
	if result.status == 200 and _accept(result.data):
		return {"ok": true, "message": "เข้าสู่ระบบแล้ว"}
	return {"ok": false, "message": error_message(result)}

func _email_endpoint(endpoint: String) -> String:
	if OS.has_feature("web"):
		var target = str(JavaScriptBridge.eval("location.origin + location.pathname"))
		if target.begins_with("https://") or target.begins_with("http://127.0.0.1:") or target.begins_with("http://localhost:"):
			return endpoint + "?redirect_to=" + target.uri_encode()
	return endpoint

func sign_up(email: String, password: String) -> Dictionary:
	if not valid_email(email): return {"ok": false, "message": "กรอกอีเมลในรูปแบบ name@example.com"}
	if busy: return {"ok": false, "message": "กำลังดำเนินการ กรุณารอสักครู่"}
	busy = true
	var result = await _request(_email_endpoint("signup"), {"email": email, "password": password})
	busy = false
	if result.status in [200, 201]:
		if result.data.has("access_token"): _accept(result.data)
		return {"ok": true, "message": "สมัครแล้ว กรุณาเปิดอีเมลยืนยัน จากนั้นกลับมาเข้าสู่ระบบ" if not signed_in() else "สมัครและเข้าสู่ระบบแล้ว"}
	return {"ok": false, "message": error_message(result)}

func sign_up_username(username: String, password: String) -> Dictionary:
	if not valid_username(username): return {"ok": false, "message": USERNAME_GUIDANCE}
	if password.length() < 8: return {"ok": false, "message": "กรุณากรอกรหัสผ่านอย่างน้อย 8 ตัวอักษร"}
	if busy: return {"ok": false, "message": "กำลังดำเนินการ กรุณารอสักครู่"}
	busy = true
	var result = await _request("signup", {"email": username_address(username), "password": password,
		"data": {"username": normalize_username(username), "account_kind": "username"}})
	busy = false
	if result.status in [200, 201] and _accept(result.data):
		return {"ok": true, "message": "สมัครและเข้าสู่ระบบแล้ว"}
	var code = str(result.data.get("error_code", ""))
	if code in ["user_already_exists", "email_exists"]:
		return {"ok": false, "message": "ชื่อผู้ใช้นี้มีคนใช้แล้ว กรุณาเลือกชื่ออื่น"}
	if result.status in [200, 201] or code == "email_address_invalid":
		return {"ok": false, "message": "ระบบสมัครด้วยชื่อผู้ใช้ยังไม่พร้อม กรุณาแจ้งผู้ดูแล"}
	return {"ok": false, "message": error_message(result)}

func reset_password(email: String) -> Dictionary:
	if not valid_email(email):
		return {"ok": false, "message": "บัญชีชื่อผู้ใช้ไม่ได้ผูกอีเมล จึงกู้รหัสผ่านทางอีเมลไม่ได้ หากยังเข้าสู่ระบบอยู่ให้เลือกเปลี่ยนรหัสผ่าน"}
	var result = await _request(_email_endpoint("recover"), {"email": email})
	return {"ok": result.status in [200, 204], "message": "ส่งคำขอแล้ว กรุณาตรวจอีเมลสำหรับตั้งรหัสผ่านใหม่" if result.status in [200, 204] else error_message(result)}

func update_password(password: String) -> Dictionary:
	await ensure_fresh()
	if not signed_in(): return {"ok": false, "message": "กรุณาเข้าสู่ระบบหรือเปิดลิงก์ตั้งรหัสผ่านจากอีเมล"}
	var result = await _request("user", {"password": password}, access_token, HTTPClient.METHOD_PUT)
	if result.status == 200:
		recovery = false
		changed.emit()
	return {"ok": result.status == 200, "message": "เปลี่ยนรหัสผ่านแล้ว" if result.status == 200 else error_message(result)}

func sign_out():
	var old_token = access_token
	_clear()
	if not old_token.is_empty(): await _request("logout?scope=local", {}, old_token)

func ensure_fresh():
	if refreshing:
		await refreshed
		return
	if refresh_token.is_empty() or expires_at > Time.get_unix_time_from_system() + 60.0: return
	refreshing = true
	var generation = revision
	var result = await _request("token?grant_type=refresh_token", {"refresh_token": refresh_token})
	if generation == revision:
		if result.status == 200:
			_accept(result.data)
		elif result.status in [400, 401, 403]:
			_clear()
	refreshing = false
	refreshed.emit()

func _accept(data: Dictionary) -> bool:
	if str(data.get("access_token", "")).is_empty() or not data.get("user") is Dictionary or str(data.user.get("id", "")).is_empty():
		return false
	var identity_changed = user_id() != str(data.user.id)
	user = data.user
	access_token = str(data.access_token)
	refresh_token = str(data.get("refresh_token", ""))
	expires_at = float(data.get("expires_at", Time.get_unix_time_from_system() + float(data.get("expires_in", 3600))))
	if identity_changed:
		revision += 1
		_clear_private_cache()
	_store()
	changed.emit()
	return true

func _clear():
	user = {}
	access_token = ""
	refresh_token = ""
	expires_at = 0.0
	recovery = false
	revision += 1
	_clear_private_cache()
	_store()
	changed.emit()

func _clear_private_cache():
	SupabaseService.card_cache.clear()
	SupabaseService.texture_cache.clear()
	Global.card_library.clear()
	Global.saved_decks.clear()
	Global.custom_fields.clear()
	Global.current_card_data = {}
	Global.selected_deck_data = {}
	Global.loaded_field_data = {}
	Global.loaded_field_path = ""
	Global.selected_deck_path = ""

func _store():
	# A tab owns its session, allowing Host and Guest to use different accounts.
	if OS.has_feature("web"):
		var value = JSON.stringify({"refresh_token": refresh_token}) if not refresh_token.is_empty() else ""
		JavaScriptBridge.eval("try { sessionStorage.setItem('cratable.session', " + JSON.stringify(value) + "); } catch (_) {}")

func _restore():
	if not OS.has_feature("web"): return
	var raw = JavaScriptBridge.eval("""(() => {
		const params = new URLSearchParams(location.hash.slice(1));
		if (params.has('refresh_token')) {
			const result = JSON.stringify({refresh_token: params.get('refresh_token'), recovery: params.get('type') === 'recovery'});
			history.replaceState(null, '', location.pathname + location.search);
			return result;
		}
		try { return sessionStorage.getItem('cratable.session') || ''; } catch (_) { return ''; }
	})()""")
	if raw == null or str(raw).is_empty(): return
	var json = JSON.new()
	var stored = json.data if json.parse(str(raw)) == OK else {}
	if stored is Dictionary and not str(stored.get("refresh_token", "")).is_empty():
		refresh_token = str(stored.refresh_token)
		recovery = bool(stored.get("recovery", false))
		if recovery: Global.main_menu_tab = "LOGIN"
		await ensure_fresh()

static func error_message(result: Dictionary) -> String:
	var code = str(result.get("data", {}).get("error_code", ""))
	match code:
		"email_not_confirmed": return "กรุณายืนยันอีเมลก่อนเข้าสู่ระบบ"
		"invalid_credentials": return "ชื่อผู้ใช้ อีเมล หรือรหัสผ่านไม่ถูกต้อง"
		"user_already_exists", "email_exists": return "อีเมลนี้มีบัญชีแล้ว กรุณาเข้าสู่ระบบ"
		"weak_password": return "รหัสผ่านยังไม่ผ่านเกณฑ์ กรุณาใช้รหัสผ่านที่ยาวและเดายากขึ้น"
		"email_address_invalid": return "อีเมลนี้รับข้อความยืนยันไม่ได้ กรุณาตรวจที่อยู่อีเมล"
		"email_address_not_authorized": return "ระบบส่งอีเมลยังไม่ได้ตั้งค่าให้ผู้ใช้ทั่วไป กรุณาแจ้งผู้ดูแล"
	if result.status == 0: return "เชื่อมต่อไม่ได้ กรุณาตรวจอินเทอร์เน็ตแล้วลองอีกครั้ง"
	if result.status == 429: return "ส่งคำขอบ่อยเกินไป กรุณารอสักครู่แล้วลองใหม่"
	if result.status in [400, 401, 403]: return "ดำเนินการไม่สำเร็จ กรุณาตรวจอีเมล รหัสผ่าน และการยืนยันอีเมล"
	return "ระบบบัญชียังไม่พร้อม กรุณาลองอีกครั้งภายหลัง"
