extends ScrollContainer

signal continue_as_guest
const Style = preload("res://scripts/PlatformStyle.gd")
var registration = false
var username_registration = true
var pending = false

func _ready():
	%Title.add_theme_font_override("font", Style.display_font())
	var glass := Style.glass(Color(0.045, 0.078, 0.14, 0.94), 24)
	glass.border_color = Color(0.43, 0.72, 1.0, 0.34)
	glass.set_content_margin_all(30)
	%Form.add_theme_stylebox_override("panel", glass)
	%Visibility.toggled.connect(_toggle_password)
	%Email.text_submitted.connect(func(_value): %Password.grab_focus())
	%Password.text_submitted.connect(func(_value): _submit())
	%ConfirmLogin.pressed.connect(_submit)
	%Guest.pressed.connect(func(): continue_as_guest.emit())
	%SwitchMode.pressed.connect(func():
		registration = not registration
		%Feedback.hide()
		_update_mode()
	)
	%ResetPassword.pressed.connect(_reset_password)
	%RegistrationMethod.pressed.connect(func():
		username_registration = not username_registration
		%Email.clear()
		%Feedback.hide()
		_update_mode()
	)
	%Email.text_changed.connect(_clear_feedback)
	%Password.text_changed.connect(_clear_feedback)
	AccountSession.changed.connect(_update_mode)
	resized.connect(_fit)
	_update_mode()
	_fit()

func _fit():
	%Artwork.visible = size.x >= 1100
	%Artwork.custom_minimum_size.x = clampf(size.x - 700.0, 380.0, 780.0)
	%Form.custom_minimum_size.x = clampf(size.x - 56.0, 220.0, 548.0)

func _update_mode():
	var active = AccountSession.signed_in()
	%Title.text = "NEW PASSWORD" if AccountSession.recovery else "YOUR ACCOUNT" if active else "SIGN UP" if registration else "LOG IN"
	%Hint.text = AccountSession.display_name() if active else "ตั้งชื่อผู้ใช้และรหัสผ่านเพื่อเก็บผลงานของคุณ" if registration and username_registration else "บันทึกการ์ด เด็ค และสนามไว้ในบัญชีของคุณ"
	%EmailLabel.visible = not active
	%Email.visible = not active
	%EmailLabel.text = ("ชื่อผู้ใช้" if username_registration else "อีเมล") if registration else "ชื่อผู้ใช้หรืออีเมล"
	%Email.placeholder_text = ("เช่น ผู้เล่น01 หรือ player_01" if username_registration else "name@example.com") if registration else "ชื่อผู้ใช้หรืออีเมลที่ใช้สมัคร"
	%Email.accessibility_name = %EmailLabel.text
	%Email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS if registration and not username_registration else LineEdit.KEYBOARD_TYPE_DEFAULT
	%UsernameHelp.visible = registration and username_registration and not active
	%UsernameHelp.text = AccountSession.USERNAME_GUIDANCE + "\nไม่ต้องใช้อีเมล · บัญชีนี้กู้รหัสผ่านทางอีเมลไม่ได้"
	%RegistrationMethod.visible = registration and not active
	%RegistrationMethod.text = "ใช้อีเมลสมัครแทน" if username_registration else "ใช้ชื่อผู้ใช้แทน · ไม่ต้องมีอีเมล"
	%PasswordLabel.visible = not active or AccountSession.recovery
	%PasswordRow.visible = not active or AccountSession.recovery
	%ConfirmLogin.text = "บันทึกรหัสผ่านใหม่" if AccountSession.recovery else "ออกจากระบบ" if active else "สมัครบัญชี" if registration else "เข้าสู่ระบบ"
	%SwitchMode.visible = not active
	%SwitchMode.text = "มีบัญชีแล้ว · เข้าสู่ระบบ" if registration else "ยังไม่มีบัญชี · สมัครบัญชี"
	%ResetPassword.visible = not registration and not AccountSession.recovery
	%ResetPassword.text = "เปลี่ยนรหัสผ่าน" if active else "ลืมรหัสผ่าน"
	%Password.placeholder_text = "อย่างน้อย 8 ตัวอักษร" if registration or AccountSession.recovery else "รหัสผ่าน"
	%Guest.text = "ไปเล่นเกม  →" if active else "เล่นในเครื่องก่อน  →"

func _toggle_password(reveal: bool):
	%Password.secret = not reveal
	%Visibility.text = "ซ่อน" if reveal else "แสดง"
	%Visibility.tooltip_text = "ซ่อนรหัสผ่าน" if reveal else "แสดงรหัสผ่าน"
	%Visibility.accessibility_name = %Visibility.tooltip_text

func _clear_feedback(_value: String):
	%Feedback.hide()

func _feedback(message: String, ok: bool = false):
	%Feedback.text = message
	%Feedback.add_theme_color_override("font_color", Style.ACCENT if ok else Color("ffc7ab"))
	%Feedback.show()

func _set_pending(value: bool):
	pending = value
	for control in [%ConfirmLogin, %SwitchMode, %RegistrationMethod, %ResetPassword, %Guest]:
		control.disabled = value
	%Email.editable = not value
	%Password.editable = not value

func _submit():
	if pending: return
	if AccountSession.signed_in() and not AccountSession.recovery:
		_set_pending(true)
		await AccountSession.sign_out()
		if not is_instance_valid(self): return
		_set_pending(false)
		%Password.clear()
		_feedback("ออกจากระบบแล้ว", true)
		return
	var address = %Email.text.strip_edges()
	if not AccountSession.recovery:
		var needs_username = (registration and username_registration) or (not registration and not address.contains("@"))
		if (needs_username and not AccountSession.valid_username(address)) or (not needs_username and not AccountSession.valid_email(address)):
			_feedback(AccountSession.USERNAME_GUIDANCE if needs_username else "กรอกอีเมลในรูปแบบ name@example.com")
			%Email.grab_focus()
			return
	if %Password.text.is_empty() or ((registration or AccountSession.recovery) and %Password.text.length() < 8):
		_feedback("กรุณากรอกรหัสผ่านอย่างน้อย 8 ตัวอักษร" if registration or AccountSession.recovery else "กรุณากรอกรหัสผ่าน")
		%Password.grab_focus()
		return
	_set_pending(true)
	_feedback("กำลังดำเนินการ…", true)
	var result: Dictionary
	if AccountSession.recovery:
		result = await AccountSession.update_password(%Password.text)
	elif registration:
		result = await AccountSession.sign_up_username(address, %Password.text) if username_registration else await AccountSession.sign_up(address, %Password.text)
	else:
		result = await AccountSession.sign_in(address, %Password.text)
	if not is_instance_valid(self): return
	_set_pending(false)
	if result.ok:
		%Password.clear()
		%Visibility.set_pressed_no_signal(false)
		_toggle_password(false)
		registration = false
		_update_mode()
	_feedback(result.message, result.ok)

func _reset_password():
	if pending: return
	if AccountSession.signed_in():
		AccountSession.recovery = true
		%Password.clear()
		_update_mode()
		%Password.grab_focus()
		return
	if %Email.text.strip_edges().is_empty():
		_feedback("กรอกอีเมลที่ผูกกับบัญชีก่อนขอตั้งรหัสผ่านใหม่ บัญชีชื่อผู้ใช้กู้รหัสผ่านทางอีเมลไม่ได้")
		return
	_set_pending(true)
	var result = await AccountSession.reset_password(%Email.text.strip_edges())
	if not is_instance_valid(self): return
	_set_pending(false)
	_feedback(result.message, result.ok)
