class_name BossBase
extends Node2D
## Shared state contract for every boss. Individual bosses own their attacks;
## the encounter controller owns arena objects, player checks and victory flow.

signal health_changed(current_health: int, maximum_health: int)
signal phase_changed(phase_name: String)
signal attack_telegraphed(attack_name: String)
signal attack_resolved(attack_name: String, impact_cell: Vector2i)
signal defeated

enum State { INTRO, SHIELDED, CORE_EXPOSED, HURT, ENRAGED, DEFEATED, FAILED }

var state: int = State.INTRO
var maximum_health := 3
var health := 3
var core_cell := Vector2i.ZERO
var core_window_left := 0.0
var is_shielded := true

func configure(new_health: int, new_core_cell: Vector2i) -> void:
	maximum_health = new_health
	health = new_health
	core_cell = new_core_cell
	health_changed.emit(health, maximum_health)

func expose_core(duration: float) -> void:
	if state == State.DEFEATED or state == State.FAILED:
		return
	is_shielded = false
	core_window_left = duration
	set_state(State.CORE_EXPOSED)

func receive_core_flame(cell: Vector2i) -> bool:
	if is_shielded or state != State.CORE_EXPOSED or cell != core_cell:
		return false
	health = max(0, health - 1)
	health_changed.emit(health, maximum_health)
	if health <= 0:
		is_shielded = false
		set_state(State.DEFEATED)
		defeated.emit()
		return true
	set_state(State.HURT)
	return true

func close_core() -> void:
	if state == State.DEFEATED or state == State.FAILED:
		return
	is_shielded = true
	core_window_left = 0.0
	set_state(State.ENRAGED if health == 1 else State.SHIELDED)

func fail_battle() -> void:
	set_state(State.FAILED)

func phase_text() -> String:
	match state:
		State.INTRO: return "菇菇王正在入场"
		State.SHIELDED: return "护盾开启 · 等待锁定大跳"
		State.CORE_EXPOSED: return "核心暴露 · 快用火焰攻击！"
		State.HURT: return "核心受伤！"
		State.ENRAGED: return "菇菇王暴走 · 核心窗口缩短"
		State.DEFEATED: return "菇菇王被击败"
		_: return "战斗失败"

func set_state(next_state: int) -> void:
	state = next_state
	phase_changed.emit(phase_text())
