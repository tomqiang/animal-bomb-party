extends SceneTree
## Two-device play without a browser.  Run with:
## godot --headless --fixed-fps 60 --path . --script res://tests/DuoTest.gd
## After "--" you may add "slow" (100 ms round trip) and the parts to run:
## campaign versus reloads boss leave.

func _init() -> void:
	call_deferred("run")

func run() -> void:
	# Loaded late: the game's scripts need the autoloads.
	root.add_child((load("res://tests/DuoParty.gd") as GDScript).new())
