extends Node

signal expired
var service: Node
var room_id = ""
var token = ""
var timer: Timer
var pending = false
var stopped = false
var quitting = false
const HEARTBEAT_SECONDS = 12.0
var browser_presence
var browser_reply

func start(api: Node, id: String, session_token: String):
	if id.is_empty() or session_token.is_empty(): return
	service = api
	room_id = id
	token = session_token
	if OS.has_feature("web") and api == SupabaseService:
		_start_browser_presence()
		return
	timer = Timer.new()
	timer.wait_time = HEARTBEAT_SECONDS
	timer.timeout.connect(send_heartbeat)
	add_child(timer)
	timer.start()
	get_tree().auto_accept_quit = false
	send_heartbeat()

func send_heartbeat():
	if stopped or pending or not is_instance_valid(service): return
	pending = true
	var self_ref = weakref(self)
	service.request_supabase("/rest/v1/rpc/cratable_room_heartbeat", HTTPClient.METHOD_POST,
		{"p_room_id": room_id, "p_token": token}, Callable(), func(status, data):
			var session = self_ref.get_ref()
			if not is_instance_valid(session): return
			session.pending = false
			session._handle_presence(status, data is Dictionary and data.get("active") == false)
	)

func _handle_presence(status: int, inactive: bool):
	if stopped: return
	if status == 404:
		stop()
	elif status == 200 and inactive:
		stop()
		expired.emit()

func _start_browser_presence():
	# A hidden tab can stop rendering Godot frames. Send the heartbeat on the browser clock.
	JavaScriptBridge.eval(r"""
	window.cratableStartRoomPresence = (base, key, room, token, period, reply) => {
		// The publishable API key is not a JWT. This RPC authenticates the seat token.
		const headers = {apikey: key, 'Content-Type': 'application/json'};
		const body = JSON.stringify({p_room_id: room, p_token: token});
		const rpc = (name, options = {}) => fetch(base + '/rest/v1/rpc/cratable_' + name,
			{method: 'POST', headers, body, ...options});
		let active = true, busy = false, supported = false;
		const pulse = async () => {
			if (!active || busy) return;
			busy = true;
			const controller = new AbortController();
			const timeout = setTimeout(() => controller.abort(), 8000);
			try {
				const response = await rpc('room_heartbeat', {signal: controller.signal});
				const data = response.ok ? await response.json() : {};
				if (!active) return;
				if (response.ok && data.active === true) supported = true;
				reply(response.status, data.active === false);
			} catch (_) {
				// A temporary network loss is retried on the next tick.
			} finally { clearTimeout(timeout); busy = false; }
		};
		const leave = () => {
			if (active && supported) rpc('leave_room', {keepalive: true}).catch(() => {});
		};
		const tick = setInterval(pulse, period);
		window.addEventListener('pagehide', leave);
		window.addEventListener('pageshow', pulse);
		document.addEventListener('visibilitychange', pulse);
		pulse();
		return {stop() {
			active = false;
			clearInterval(tick);
			window.removeEventListener('pagehide', leave);
			window.removeEventListener('pageshow', pulse);
			document.removeEventListener('visibilitychange', pulse);
		}};
	};
	""", true)
	browser_reply = JavaScriptBridge.create_callback(func(args):
		_handle_presence(int(args[0]), bool(args[1]))
	)
	browser_presence = JavaScriptBridge.get_interface("window").cratableStartRoomPresence(
		SupabaseService.SUPABASE_URL, SupabaseService.SUPABASE_KEY, room_id, token,
		int(HEARTBEAT_SECONDS * 1000), browser_reply)

func stop():
	stopped = true
	if is_instance_valid(timer): timer.stop()
	if browser_presence != null:
		browser_presence.stop()
		browser_presence = null

func _notification(what):
	if what != NOTIFICATION_WM_CLOSE_REQUEST or quitting or room_id.is_empty(): return
	quitting = true
	stop()
	var tree = get_tree()
	# Give graceful exit a short window. A killed/offline process is handled by server expiry.
	service.request_supabase("/rest/v1/rpc/cratable_leave_room", HTTPClient.METHOD_POST,
		{"p_room_id": room_id, "p_token": token}, Callable(), func(_status, _data):
			if is_instance_valid(tree): tree.quit()
	)
	tree.create_timer(2.0).timeout.connect(func():
		if is_instance_valid(tree): tree.quit()
	)

func _exit_tree():
	stop()
	get_tree().auto_accept_quit = true
