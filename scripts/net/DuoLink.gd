class_name DuoLink
extends Node
## Two devices, one game.  Thin wrapper around window.DuoGame, which the web
## page provides (tomqiang/ai-chatbot-mvp public/games/online/godot.js).
## Outside the browser nothing is available and the game stays single-device.
##
## Values survive the trip through var_to_str, so Vector2, Dictionary and so on
## may be sent as they are.

signal started(role: int, fresh: bool, is_host: bool)
signal left
signal mate_joined(fresh: bool)
signal mate_away
signal lobby_toggled(shown: bool)
signal received(kind: String, data: Variant)

var page: JavaScriptObject
var active: bool = false
var is_host: bool = false
var role: int = 0
var mate_here: bool = false
## Tests connect two links directly instead of going through a browser.
var test_peer: DuoLink
var test_inbox: Array[Dictionary] = []
## Tests can make the line slow: one-way delay in frames.
var test_delay: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Take messages in before the game moves.
	process_priority = -100
	find_page()

func find_page() -> bool:
	# The page script is a module and may be ready a moment after the engine.
	if page == null and OS.has_feature("web"):
		page = JavaScriptBridge.get_interface("DuoGame")
	return page != null

func is_available() -> bool:
	return test_peer != null or OS.has_feature("web")

func open_lobby() -> void:
	if find_page():
		page.open()

func lag_seconds() -> float:
	if test_peer != null:
		return test_delay / 60.0
	if page == null:
		return 0.0
	return clampf(float(page.ping()) * 0.0005, 0.0, 0.25)

func send(kind: String, data: Variant = null) -> void:
	_post(kind, data, false)

## Newest wins; may be dropped. Use for snapshots.
func send_fast(kind: String, data: Variant = null) -> void:
	_post(kind, data, true)

func _post(kind: String, data: Variant, fast: bool) -> void:
	if not active:
		return
	var text: String = JSON.stringify({"k": kind, "d": var_to_str(data)})
	if test_peer != null:
		var letter: Dictionary = JSON.parse_string(text)
		letter["due"] = Engine.get_process_frames() + test_delay
		test_peer.test_inbox.append(letter)
	elif page != null:
		if fast:
			page.fast(text)
		else:
			page.send(text)

func _process(_delta: float) -> void:
	var messages: Array = []
	if test_peer != null:
		while not test_inbox.is_empty() and int(test_inbox[0].get("due", 0)) <= Engine.get_process_frames():
			messages.append(test_inbox.pop_front())
	elif find_page():
		var text: Variant = page.take()
		if text is String and not (text as String).is_empty():
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Array:
				messages = parsed
	for message: Variant in messages:
		if message is Dictionary:
			_handle(message)

func _handle(message: Dictionary) -> void:
	var kind: String = str(message.get("k", ""))
	match kind:
		"@start":
			active = true
			mate_here = true
			role = clampi(int(message.get("role", 0)), 0, 1)
			is_host = bool(message.get("host", false))
			started.emit(role, bool(message.get("fresh", true)), is_host)
		"@leave":
			var was_active: bool = active
			active = false
			mate_here = false
			if was_active:
				left.emit()
		"@lobby":
			lobby_toggled.emit(bool(message.get("shown", false)))
		"@mate":
			mate_here = true
			if active:
				mate_joined.emit(bool(message.get("fresh", true)))
		"@away", "@bye", "hidden":
			if kind != "hidden":
				mate_here = false
			if active:
				mate_away.emit()
		_:
			if active:
				# str_to_var can build objects only from "Object(" text; refuse it.
				var text: String = str(message.get("d", "null"))
				if text.contains("Object("):
					return
				received.emit(kind, str_to_var(text))
