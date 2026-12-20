extends Node
## Persistent session state. This is intentionally small so menus, campaigns,
## unlocks, and save data can grow without leaking into arena gameplay code.

var round_number := 1
var p1_score := 0
var p2_score := 0
var best_score := 0
const SAVE_PATH := "user://animal_bomb_profile.cfg"

func _ready() -> void:
	load_profile()

func reset_round() -> void:
	round_number = 1
	p1_score = 0
	p2_score = 0

func register_score(score: int) -> void:
	if score > best_score:
		best_score = score
		var profile := ConfigFile.new()
		profile.set_value("progress", "best_score", best_score)
		var save_error := profile.save(SAVE_PATH)
		if save_error != OK:
			push_warning("无法保存最高分（错误码 %d）" % save_error)

func load_profile() -> void:
	var profile := ConfigFile.new()
	var load_error := profile.load(SAVE_PATH)
	if load_error == OK:
		best_score = maxi(0, int(profile.get_value("progress", "best_score", 0)))
	elif load_error != ERR_FILE_NOT_FOUND:
		push_warning("无法读取最高分存档（错误码 %d）" % load_error)
