extends Node
## Persistent session state. This is intentionally small so menus, campaigns,
## unlocks, and save data can grow without leaking into arena gameplay code.
## On bubuqishi.com the record is also kept in the signed-in account, so it
## follows the player to another computer or browser.

signal account_stats_changed

var round_number := 1
var p1_score := 0
var p2_score := 0
var best_score := 0
const SAVE_PATH := "user://animal_bomb_profile.cfg"
const STATS_PATH := "/api/animal-bomb-party/stats"

## Last stats the site returned. Empty when offline or not on the site.
var account_stats: Dictionary = {}

func _ready() -> void:
	load_profile()
	if uses_account():
		send_to_account(HTTPClient.METHOD_GET, {})

func reset_round() -> void:
	round_number = 1
	p1_score = 0
	p2_score = 0

func register_score(score: int) -> void:
	if uses_account() and score > 0:
		send_to_account(HTTPClient.METHOD_POST, {"type": "campaign", "score": score})
	if score > best_score:
		best_score = score
		var profile := ConfigFile.new()
		profile.set_value("progress", "best_score", best_score)
		var save_error := profile.save(SAVE_PATH)
		if save_error != OK:
			push_warning("无法保存最高分（错误码 %d）" % save_error)

## Called once per finished versus match (not per round).
func register_versus_match(winner_kind: String, vs_computer: bool, winner_is_computer: bool) -> void:
	if not uses_account() or not (winner_kind in ["yier", "bubu"]):
		return
	send_to_account(HTTPClient.METHOD_POST, {"type": "versus", "winner": winner_kind, "vsComputer": vs_computer, "winnerIsComputer": winner_is_computer})

func load_profile() -> void:
	var profile := ConfigFile.new()
	var load_error := profile.load(SAVE_PATH)
	if load_error == OK:
		best_score = maxi(0, int(profile.get_value("progress", "best_score", 0)))
	elif load_error != ERR_FILE_NOT_FOUND:
		push_warning("无法读取最高分存档（错误码 %d）" % load_error)

func uses_account() -> bool:
	return OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")

## One line for the main menu, or "" when there is nothing from the account yet.
func versus_record_text() -> String:
	if account_stats.is_empty():
		return ""
	var wins: Dictionary = account_stats.get("wins", {})
	var text := "对战 %d 场 · 一二赢 %d · 布布赢 %d" % [int(account_stats.get("matches", 0)), int(wins.get("yier", 0)), int(wins.get("bubu", 0))]
	var computer: Dictionary = account_stats.get("vsComputer", {})
	if int(computer.get("played", 0)) > 0:
		text += " · 打电脑 %d/%d 胜" % [int(computer.get("won", 0)), int(computer.get("played", 0))]
	return text

func send_to_account(method: int, body: Dictionary) -> void:
	var origin = JavaScriptBridge.eval("window.location.origin", true)
	if typeof(origin) != TYPE_STRING or String(origin).is_empty():
		return
	var request := HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(_on_account_reply.bind(request))
	var headers := PackedStringArray(["Content-Type: application/json"])
	var payload := "" if method == HTTPClient.METHOD_GET else JSON.stringify(body)
	if request.request(String(origin) + STATS_PATH, headers, method, payload) != OK:
		request.queue_free()

func _on_account_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("stats")) != TYPE_DICTIONARY:
		return
	account_stats = parsed["stats"]
	# The account keeps the best score from every device; show the higher one.
	best_score = maxi(best_score, int(account_stats.get("bestScore", 0)))
	account_stats_changed.emit()
