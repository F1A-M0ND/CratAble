extends Node

class AuthDouble extends "res://scripts/AccountSession.gd":
	var requests: Array = []
	var answer = {"status": 400, "data": {"error_code": "invalid_credentials"}}
	func _request(path: String, body: Dictionary, bearer: String = "", method: HTTPClient.Method = HTTPClient.METHOD_POST) -> Dictionary:
		requests.append({"path": path, "body": body, "bearer": bearer, "method": method})
		return answer.duplicate(true)

var checks: Array = []
func check(label: String, passed: bool):
	checks.append({"test": label, "passed": passed})
	if not passed: push_error("USERNAME_ACCOUNTS: " + label)

func _ready(): call_deferred("run")

func run():
	check("ASCII username accepted", AccountSession.valid_username("Player_01"))
	check("Thai username accepted", AccountSession.valid_username("ผู้เล่น01"))
	check("short username rejected", not AccountSession.valid_username("ab"))
	check("long username rejected", not AccountSession.valid_username("a".repeat(25)))
	check("spaces rejected", not AccountSession.valid_username("player one"))
	check("email rejected as username", not AccountSession.valid_username("a@example.com"))
	check("punctuation rejected", not AccountSession.valid_username("a.b"))
	check("case and outer whitespace normalized", AccountSession.username_address(" PLAYER_01 ") == AccountSession.username_address("player_01"))
	check("distinct names have distinct identifiers", AccountSession.username_address("player_02") != AccountSession.username_address("player_01"))
	check("identifier uses non-deliverable domain", AccountSession.username_address("player_01").ends_with("@users.cratable.invalid"))
	check("ordinary email remains valid", AccountSession.valid_email("a@example.com"))
	check("internal address cannot be used as ordinary email", not AccountSession.valid_email(AccountSession.username_address("player_01")))
	var auth = AuthDouble.new()
	add_child(auth)
	var result = await auth.sign_up_username("bad name", "TestPass123!")
	check("bad username sends no request", not result.ok and auth.requests.is_empty())
	result = await auth.sign_up_username("player_01", "short")
	check("short password sends no request", not result.ok and auth.requests.is_empty())
	result = await auth.reset_password("player_01")
	check("username reset does not send email", not result.ok and auth.requests.is_empty())
	result = await auth.reset_password(AccountSession.username_address("player_01"))
	check("internal identifier reset also blocked", not result.ok and auth.requests.is_empty())
	await auth.sign_in(" Player_01 ", "TestPass123!")
	check("username login maps to stable identifier", auth.requests[-1].body.email == AccountSession.username_address("player_01"))
	await auth.sign_in("a@example.com", "TestPass123!")
	check("legacy email login preserves address", auth.requests[-1].body.email == "a@example.com")
	auth.answer = {"status": 422, "data": {"error_code": "user_already_exists"}}
	result = await auth.sign_up_username("PLAYER_01", "TestPass123!")
	check("duplicate username has clear error", not result.ok and result.message.contains("ชื่อผู้ใช้นี้มีคนใช้แล้ว"))
	check("username signup stores display metadata", auth.requests[-1].body.data.username == "player_01")
	auth.answer = {"status": 200, "data": {"access_token": "test-only", "user": {"id": "test-user", "email": AccountSession.username_address("player_01"), "user_metadata": {"username": "player_01"}}}}
	result = await auth.sign_up_username("player_01", "TestPass123!")
	check("username signup accepts authenticated session", result.ok and auth.signed_in())
	check("account label shows username", auth.display_name() == "player_01")
	auth.user.user_metadata.username = "someone_else"
	check("unmatched metadata cannot impersonate another name", auth.display_name() == "บัญชีชื่อผู้ใช้")
	auth.user = {"email": "legacy@example.com"}
	check("legacy account label keeps email", auth.display_name() == "legacy@example.com")
	auth.free()
	var page = load("res://scenes/LoginPage.tscn").instantiate()
	add_child(page)
	await get_tree().process_frame
	page.registration = true
	page._update_mode()
	check("registration defaults to username", page.get_node("%EmailLabel").text == "ชื่อผู้ใช้")
	check("registration explains no email recovery", page.get_node("%UsernameHelp").visible and page.get_node("%UsernameHelp").text.contains("กู้รหัสผ่านทางอีเมลไม่ได้"))
	page.get_node("%RegistrationMethod").pressed.emit()
	check("email signup remains available", page.get_node("%EmailLabel").text == "อีเมล" and not page.get_node("%UsernameHelp").visible)
	page.registration = false
	page._update_mode()
	check("login accepts either identifier", page.get_node("%EmailLabel").text == "ชื่อผู้ใช้หรืออีเมล")
	page.free()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("qa-output="):
			FileAccess.open(arg.trim_prefix("qa-output="), FileAccess.WRITE).store_string(JSON.stringify(checks, "\t"))
	var passed = checks.filter(func(item): return item.passed).size()
	print("USERNAME_ACCOUNTS_RESULT ", passed, "/", checks.size())
	get_tree().quit(0 if passed == checks.size() else 1)
