extends Control
class_name DraggableControl

var dragging = false
var drag_offset = Vector2()
var locked: bool = false

# base_scale เก็บครั้งเดียวตอน _ready ไม่เปลี่ยนระหว่าง hover
var base_scale: Vector2 = Vector2.ONE
var is_hovering = false
var original_z_index = 0
var hover_tween: Tween

signal right_clicked
signal left_clicked
signal double_clicked
signal drag_started
signal drag_ended
signal drag_moved
signal drag_scrolled(button_index)
signal pile_clicked(anchor: Control)
var pile_anchor_at_press: Callable
var _pending_pile: Control
var _press_point := Vector2.ZERO

var _click_start_pos = Vector2.ZERO
var _is_double_clicking = false

static var _hovered_instance: DraggableControl = null  # track ทั่วกลางว่าใครกำลัง hover

func _ready():
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	original_z_index = z_index
	pivot_offset = size / 2.0
	base_scale = scale  # บันทึกครั้งเดียว ไม่อัปเดตใหม่อีก

func update_base_scale(new_scale: Vector2):
	base_scale = new_scale
	scale = new_scale

func force_exit_hover():
	if not is_hovering: return
	is_hovering = false
	if DraggableControl._hovered_instance == self:
		DraggableControl._hovered_instance = null
	z_index = original_z_index
	if hover_tween: hover_tween.kill()
	hover_tween = create_tween()
	hover_tween.tween_property(self, "scale", base_scale, 0.1)

func _on_mouse_entered():
	if locked or dragging: return
	if pile_anchor_at_press.is_valid() and is_instance_valid(pile_anchor_at_press.call()): return
	if is_hovering: return
	# บังคับให้ instance ก่อนหน้า exit ก่อน → มีแค่ใบเดียวที่ hover ได้ในเวลาเดียวกัน
	if DraggableControl._hovered_instance and DraggableControl._hovered_instance != self:
		DraggableControl._hovered_instance.force_exit_hover()
	DraggableControl._hovered_instance = self
	is_hovering = true
	original_z_index = z_index
	z_index = 200 if has_meta("in_hand") and get_meta("in_hand") else 100
	if hover_tween: hover_tween.kill()
	hover_tween = create_tween()
	var factor = 1.3 if has_meta("in_hand") and get_meta("in_hand") else 1.05
	hover_tween.tween_property(self, "scale", base_scale * factor, 0.1)

func _on_mouse_exited():
	if dragging: return
	if not is_hovering: return
	# ตรวจว่าเมาส์ยังอยู่ใน bounds ของ control นี้หรือเปล่า
	# (กรณีชี้ไป child node เช่น label, overlay ข้างใน deck)
	# adjacent card จะถูก force_exit_hover() จัดการจาก _on_mouse_entered ของ card ถัดไปแทน
	var local_mouse = get_local_mouse_position()
	if Rect2(Vector2.ZERO, size).has_point(local_mouse):
		return
	is_hovering = false
	if DraggableControl._hovered_instance == self:
		DraggableControl._hovered_instance = null
	z_index = original_z_index
	if hover_tween: hover_tween.kill()
	hover_tween = create_tween()
	hover_tween.tween_property(self, "scale", base_scale, 0.1)

func _gui_input(event):
	if locked:
		var category = get_meta("component_category", "")
		if category == "zone" and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			right_clicked.emit()
			return
		if event is InputEventMouseButton and category in ["dice", "deck"]:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					_click_start_pos = event.position
				elif event.position.distance_to(_click_start_pos) < 15.0:
					left_clicked.emit()
			elif category == "deck" and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
				right_clicked.emit()
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pending_pile = pile_anchor_at_press.call() if pile_anchor_at_press.is_valid() else null
				if is_instance_valid(_pending_pile):
					_press_point = get_global_mouse_position()
					return
				# Decks and dice have no double-click action: rapid clicks must still act.
				if event.double_click and get_meta("component_category", "") not in ["deck", "dice"]:
					dragging = false
					_is_double_clicking = true
					double_clicked.emit()
					return
				_is_double_clicking = false
				_begin_drag(get_global_mouse_position())
			else:
				if is_instance_valid(_pending_pile):
					var pile := _pending_pile
					_pending_pile = null
					pile_clicked.emit(pile)
					return
				if dragging:
					dragging = false
					queue_redraw()
					z_index = original_z_index
					var end_pos = global_position
					drag_ended.emit()
					if not _is_double_clicking and end_pos.distance_to(_click_start_pos) < 15.0:
						left_clicked.emit()
				_is_double_clicking = false
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if not event.pressed:
				right_clicked.emit()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if dragging:
				drag_scrolled.emit(event.button_index)

	if event is InputEventMouseMotion:
		if is_instance_valid(_pending_pile) and _press_point.distance_to(get_global_mouse_position()) > 5.0:
			_pending_pile = null
			_begin_drag(_press_point)
		if dragging:
			global_position = get_global_mouse_position() + drag_offset
			drag_moved.emit()

func _begin_drag(point: Vector2):
	force_exit_hover()
	if hover_tween: hover_tween.kill()
	scale = base_scale
	dragging = true
	queue_redraw()
	_click_start_pos = global_position
	pivot_offset = size / 2.0
	z_index = 1000
	drag_offset = global_position - point
	drag_started.emit()
	move_to_front()

func _get_tooltip(_at_position: Vector2) -> String:
	if pile_anchor_at_press.is_valid():
		var target = pile_anchor_at_press.call()
		if is_instance_valid(target):
			var count := preload("res://scripts/CardPiles.gd").members(target).size()
			return "กองการ์ด %d ใบ · คลิกเพื่อจั่ว · คลิกขวาเพื่อจัดการกอง" % count
	return tooltip_text

func _draw():
	if not dragging: return
	var shadow = StyleBoxFlat.new()
	shadow.bg_color = Color.TRANSPARENT
	shadow.set_border_width_all(2)
	shadow.border_color = Color("73ceff")
	shadow.set_corner_radius_all(6)
	shadow.shadow_color = Color(0, 0, 0, 0.5)
	shadow.shadow_size = 12
	shadow.shadow_offset = Vector2(0, 7)
	draw_style_box(shadow, Rect2(Vector2.ZERO, size))
