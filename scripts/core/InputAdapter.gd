class_name InputAdapter
## One input boundary for the game. Replace this with Godot InputMap bindings
## when adding a rebinding menu or controller support; gameplay code stays unchanged.

const JOYPAD_DEADZONE := 0.35

static func joypad_device_for(player_id: int) -> int:
	var joypads: Array[int] = Input.get_connected_joypads()
	var joypad_index := player_id - 1
	if joypad_index < 0 or joypad_index >= joypads.size():
		return -1
	# Device IDs are assigned by the OS and are not guaranteed to be 0, 1, 2….
	return joypads[joypad_index]

static func movement_for(player_id: int) -> Vector2i:
	var device := joypad_device_for(player_id)
	if device >= 0:
		var horizontal: float = Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
		var vertical: float = Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
		if absf(horizontal) > absf(vertical) and absf(horizontal) > JOYPAD_DEADZONE:
			return Vector2i.RIGHT if horizontal > 0.0 else Vector2i.LEFT
		if absf(vertical) > JOYPAD_DEADZONE:
			return Vector2i.DOWN if vertical > 0.0 else Vector2i.UP
	if player_id == 1:
		if Input.is_physical_key_pressed(KEY_A): return Vector2i.LEFT
		if Input.is_physical_key_pressed(KEY_D): return Vector2i.RIGHT
		if Input.is_physical_key_pressed(KEY_W): return Vector2i.UP
		if Input.is_physical_key_pressed(KEY_S): return Vector2i.DOWN
	else:
		if Input.is_physical_key_pressed(KEY_LEFT): return Vector2i.LEFT
		if Input.is_physical_key_pressed(KEY_RIGHT): return Vector2i.RIGHT
		if Input.is_physical_key_pressed(KEY_UP): return Vector2i.UP
		if Input.is_physical_key_pressed(KEY_DOWN): return Vector2i.DOWN
	return Vector2i.ZERO

static func bomb_pressed(player_id: int) -> bool:
	var device := joypad_device_for(player_id)
	var gamepad_pressed := device >= 0 and Input.is_joy_button_pressed(device, JOY_BUTTON_A)
	var keyboard_pressed: bool = (Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_SPACE)) if player_id == 1 else p2_keyboard_bomb_pressed()
	return keyboard_pressed or gamepad_pressed

static func p2_keyboard_bomb_pressed() -> bool:
	if Input.is_physical_key_pressed(KEY_SLASH) or Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER):
		return true
	# In a browser, Ctrl held by P2 while P1 presses W becomes Ctrl+W, which
	# closes the tab and cannot be blocked by the page. Ctrl stays desktop-only.
	return not OS.has_feature("web") and Input.is_physical_key_pressed(KEY_CTRL)

static func p2_bomb_key_label() -> String:
	return "Enter 或 /" if OS.has_feature("web") else "Ctrl 或 /（Enter 也行）"

static func bomb_just_pressed(player_id: int) -> bool:
	# Kept as a compatibility alias for future callers. Player turns this held
	# state into a real press edge, preventing a held key from auto-placing.
	return bomb_pressed(player_id)

static func special_pressed(player_id: int) -> bool:
	var device := joypad_device_for(player_id)
	var gamepad_pressed := device >= 0 and Input.is_joy_button_pressed(device, JOY_BUTTON_B)
	return (Input.is_physical_key_pressed(KEY_G) if player_id == 1 else Input.is_physical_key_pressed(KEY_COMMA)) or gamepad_pressed

static func rescue_pressed(player_id: int) -> bool:
	var device := joypad_device_for(player_id)
	var gamepad_pressed := device >= 0 and Input.is_joy_button_pressed(device, JOY_BUTTON_X)
	var keyboard_pressed := Input.is_physical_key_pressed(KEY_E) if player_id == 1 else Input.is_physical_key_pressed(KEY_SHIFT)
	return keyboard_pressed or gamepad_pressed
