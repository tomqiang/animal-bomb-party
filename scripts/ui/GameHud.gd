class_name GameHud
extends CanvasLayer
## Presentation-only HUD. The controller supplies a compact view model.

const YIER_AVATAR: Texture2D = preload("res://assets/characters/yier_idle.png")
const BUBU_AVATAR: Texture2D = preload("res://assets/characters/bubu_idle.png")

signal primary_requested
signal level_next_requested
signal p1_style_next_requested
signal p2_style_next_requested
signal fullscreen_requested
signal boss_requested
signal versus_requested
signal guide_requested
signal menu_requested
signal versus_rule_requested
signal versus_map_requested
signal versus_config_requested
signal versus_lives_next_requested
signal versus_rounds_next_requested
signal versus_time_next_requested
signal versus_items_next_requested
signal versus_config_done_requested
signal versus_config_reset_requested
signal versus_opponent_next_requested
signal duo_requested

var mission_label := Label.new()
var objective_label := Label.new()
var p1_label := Label.new()
var p2_label := Label.new()
var p1_avatar := TextureRect.new()
var p2_avatar := TextureRect.new()
var rescue_label := Label.new()
var timer_label := Label.new()
var score_label := Label.new()
var help_label := Label.new()
var toast_label := Label.new()
var instruction_panel := Panel.new()
var instruction_title := Label.new()
var instruction_body := Label.new()
var instruction_time := 0.0
var help_time := 0.0
var flash_time := 0.0
var flash_duration := 0.15
var flash_tint := Color("fff2b8")
var flash_peak_alpha := 0.28
var help_panel := Panel.new()
var flash_rect := ColorRect.new()
var overlay := Control.new()
var menu_panel := Panel.new()
var menu_command_label := Label.new()
var main_menu_content := Control.new()
var duo_label := Label.new()
var versus_map_hint_label := Label.new()
var menu_title := Label.new()
var menu_detail := Label.new()
var primary_button := Button.new()
var level_button := Button.new()
var p1_button := Button.new()
var p2_button := Button.new()
var fullscreen_button := Button.new()
var boss_button := Button.new()
var boss_panel := Panel.new()
var boss_name_label := Label.new()
var boss_health_label := Label.new()
var boss_phase_label := Label.new()
var boss_indicators := Panel.new()
var target_icon := Label.new()
var bounce_icon := Label.new()
var core_icon := Label.new()
var spirit_icon := Label.new()
var versus_button := Button.new()
var versus_panel := Panel.new()
var versus_score_label := Label.new()
var versus_round_label := Label.new()
var versus_result_panel := Panel.new()
var versus_result_label := Label.new()
var versus_result_detail := Label.new()
var guide_button := Button.new()
var return_menu_button := Button.new()
var guide_open := false
var versus_rule_button := Button.new()
var versus_map_button := Button.new()
var versus_config_button := Button.new()
var versus_lives_button := Button.new()
var versus_rounds_button := Button.new()
var versus_time_button := Button.new()
var versus_items_button := Button.new()
var versus_config_done_button := Button.new()
var versus_config_reset_button := Button.new()
var versus_opponent_button := Button.new()
## Opens the "play on two devices" panel. Only on the website.
var duo_button := Button.new()
var duo_available := false

func _ready() -> void:
	layer = 10
	build_hud()
	build_menu()

func _process(delta: float) -> void:
	if instruction_time > 0.0:
		instruction_time -= delta
		if instruction_time <= 0.0:
			instruction_panel.visible = false
	if help_time > 0.0:
		help_time = maxf(0.0, help_time - delta)
		var help_alpha := clampf(help_time / 1.4, 0.0, 1.0) * 0.66
		help_panel.modulate = Color(1.0, 1.0, 1.0, help_alpha)
		if help_time <= 0.0:
			help_panel.visible = false
	if flash_time > 0.0:
		flash_time = maxf(0.0, flash_time - delta)
		var flash_ratio := flash_time / maxf(flash_duration, 0.001)
		flash_rect.color = Color(flash_tint, flash_ratio * flash_peak_alpha)
		if flash_time <= 0.0:
			flash_rect.visible = false

func panel_style(fill: Color, outline: Color, radius: int = 12, border_width: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0, 0, 0, .24)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	return style

func arcade_panel_style(fill: Color, outline: Color, radius: int = 16) -> StyleBoxFlat:
	var style := panel_style(fill, outline, radius, 2)
	style.border_width_bottom = 5
	style.shadow_color = Color(0.04, 0.16, 0.29, .22)
	return style

func configure_label(label: Label, size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color("0c1820"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)

func build_hud() -> void:
	flash_rect.color = Color(1.0, 0.95, 0.72, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.visible = false
	add_child(flash_rect)

	var mission_card := Panel.new()
	mission_card.position = Vector2(32, 20)
	mission_card.size = Vector2(438, 84)
	mission_card.add_theme_stylebox_override("panel", panel_style(Color(0.025, 0.11, 0.16, 0.84), Color("5c9f91"), 18, 1))
	add_child(mission_card)
	configure_label(mission_label, 23, Color("e3f8db"))
	mission_label.position = Vector2(20, 10)
	mission_label.size = Vector2(398, 30)
	mission_card.add_child(mission_label)
	configure_label(objective_label, 15, Color("aad9d1"))
	objective_label.position = Vector2(20, 48)
	objective_label.size = Vector2(400, 23)
	mission_card.add_child(objective_label)

	var party_card := Panel.new()
	party_card.position = Vector2(1338, 20)
	party_card.size = Vector2(550, 84)
	party_card.add_theme_stylebox_override("panel", panel_style(Color(0.025, 0.11, 0.16, 0.84), Color("5c9f91"), 18, 1))
	add_child(party_card)
	var p1_chip := Panel.new()
	p1_chip.position = Vector2(8, 9)
	p1_chip.size = Vector2(168, 66)
	p1_chip.add_theme_stylebox_override("panel", panel_style(Color(0.08, 0.24, 0.29, 0.75), Color("6fc6d7"), 14, 1))
	party_card.add_child(p1_chip)
	configure_avatar(p1_avatar, Vector2(7, 5))
	p1_chip.add_child(p1_avatar)
	configure_label(p1_label, 16, Color("bcefff"))
	p1_label.position = Vector2(60, 9)
	p1_label.size = Vector2(104, 50)
	p1_chip.add_child(p1_label)
	var p2_chip := Panel.new()
	p2_chip.position = Vector2(182, 9)
	p2_chip.size = Vector2(168, 66)
	p2_chip.add_theme_stylebox_override("panel", panel_style(Color(0.22, 0.16, 0.16, 0.72), Color("d69f6b"), 14, 1))
	party_card.add_child(p2_chip)
	configure_avatar(p2_avatar, Vector2(7, 5))
	p2_chip.add_child(p2_avatar)
	configure_label(p2_label, 16, Color("ffdaa9"))
	p2_label.position = Vector2(60, 9)
	p2_label.size = Vector2(104, 50)
	p2_chip.add_child(p2_label)
	configure_label(rescue_label, 14, Color("c7ed9d"))
	rescue_label.position = Vector2(362, 14)
	rescue_label.size = Vector2(108, 22)
	party_card.add_child(rescue_label)
	configure_label(timer_label, 18, Color("ffbf8c"))
	timer_label.position = Vector2(362, 43)
	timer_label.size = Vector2(108, 24)
	party_card.add_child(timer_label)
	configure_label(score_label, 14, Color("ffe3a9"))
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label.position = Vector2(465, 15)
	score_label.size = Vector2(76, 52)
	party_card.add_child(score_label)

	help_panel.position = Vector2(535, 1034)
	help_panel.size = Vector2(850, 29)
	help_panel.add_theme_stylebox_override("panel", panel_style(Color(0.05, 0.18, 0.25, 0.52), Color(0.48, 0.83, 0.94, 0.26), 12, 1))
	help_panel.visible = false
	add_child(help_panel)
	configure_label(help_label, 14, Color("d9f4ff"))
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_label.size = Vector2(850, 27)
	help_label.text = local_help_text()
	help_panel.add_child(help_label)

	configure_label(toast_label, 30, Color("fff3a8"))
	toast_label.add_theme_color_override("font_outline_color", Color("2b6688"))
	toast_label.add_theme_constant_override("outline_size", 5)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.position = Vector2(370, 152)
	toast_label.size = Vector2(1180, 52)
	add_child(toast_label)

	instruction_panel.position = Vector2(630, 198)
	instruction_panel.size = Vector2(660, 78)
	instruction_panel.add_theme_stylebox_override("panel", panel_style(Color(0.05, 0.18, 0.25, 0.92), Color("63bfe5"), 17, 2))
	instruction_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruction_panel.visible = false
	add_child(instruction_panel)
	configure_label(instruction_title, 22, Color("e8f8ff"))
	instruction_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instruction_title.position = Vector2(22, 9)
	instruction_title.size = Vector2(616, 28)
	instruction_panel.add_child(instruction_title)
	configure_label(instruction_body, 15, Color("bfe8f4"))
	instruction_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instruction_body.clip_text = true
	instruction_body.position = Vector2(22, 42)
	instruction_body.size = Vector2(616, 23)
	instruction_panel.add_child(instruction_body)

	boss_panel.position = Vector2(590, 20)
	boss_panel.size = Vector2(700, 62)
	boss_panel.add_theme_stylebox_override("panel", panel_style(Color(0.10, 0.23, 0.24, 0.90), Color("78d890"), 16, 2))
	boss_panel.visible = false
	add_child(boss_panel)
	configure_label(boss_name_label, 18, Color("d8ffcf"))
	boss_name_label.position = Vector2(20, 6)
	boss_name_label.size = Vector2(220, 25)
	boss_panel.add_child(boss_name_label)
	configure_label(boss_health_label, 22, Color("ffcf85"))
	boss_health_label.position = Vector2(244, 4)
	boss_health_label.size = Vector2(142, 30)
	boss_panel.add_child(boss_health_label)
	configure_label(boss_phase_label, 14, Color("d7f8ef"))
	boss_phase_label.position = Vector2(20, 35)
	boss_phase_label.size = Vector2(660, 19)
	boss_panel.add_child(boss_phase_label)

	boss_indicators.position = Vector2(735, 88)
	boss_indicators.size = Vector2(450, 38)
	boss_indicators.add_theme_stylebox_override("panel", panel_style(Color(0.07, 0.18, 0.20, 0.82), Color("507872"), 14, 1))
	boss_indicators.visible = false
	add_child(boss_indicators)
	configure_label(target_icon, 16, Color("ffad86"))
	target_icon.position = Vector2(14, 8)
	target_icon.size = Vector2(114, 24)
	boss_indicators.add_child(target_icon)
	configure_label(bounce_icon, 16, Color("ffd66d"))
	bounce_icon.position = Vector2(132, 8)
	bounce_icon.size = Vector2(112, 24)
	boss_indicators.add_child(bounce_icon)
	configure_label(core_icon, 16, Color("9cadac"))
	core_icon.position = Vector2(248, 8)
	core_icon.size = Vector2(82, 24)
	boss_indicators.add_child(core_icon)
	configure_label(spirit_icon, 16, Color("bde77a"))
	spirit_icon.position = Vector2(340, 8)
	spirit_icon.size = Vector2(84, 24)
	boss_indicators.add_child(spirit_icon)

	versus_panel.position = Vector2(630, 20)
	versus_panel.size = Vector2(660, 64)
	versus_panel.add_theme_stylebox_override("panel", panel_style(Color(0.12, 0.10, 0.20, 0.90), Color("c99eea"), 18, 2))
	versus_panel.visible = false
	add_child(versus_panel)
	configure_label(versus_score_label, 27, Color("fff1b1"))
	versus_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus_score_label.position = Vector2(190, 6)
	versus_score_label.size = Vector2(280, 33)
	versus_panel.add_child(versus_score_label)
	configure_label(versus_round_label, 14, Color("e1cff5"))
	versus_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus_round_label.position = Vector2(18, 38)
	versus_round_label.size = Vector2(624, 19)
	versus_panel.add_child(versus_round_label)

	versus_result_panel.position = Vector2(580, 412)
	versus_result_panel.size = Vector2(760, 162)
	versus_result_panel.add_theme_stylebox_override("panel", arcade_panel_style(Color(0.06, 0.13, 0.22, 0.94), Color("ffd678"), 24))
	versus_result_panel.visible = false
	versus_result_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(versus_result_panel)
	configure_label(versus_result_label, 42, Color("fff2ae"))
	versus_result_label.add_theme_color_override("font_outline_color", Color("312451"))
	versus_result_label.add_theme_constant_override("outline_size", 5)
	versus_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus_result_label.position = Vector2(25, 24)
	versus_result_label.size = Vector2(710, 56)
	versus_result_panel.add_child(versus_result_label)
	configure_label(versus_result_detail, 18, Color("d7eefa"))
	versus_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus_result_detail.position = Vector2(25, 96)
	versus_result_detail.size = Vector2(710, 30)
	versus_result_panel.add_child(versus_result_detail)

func configure_avatar(avatar: TextureRect, position: Vector2) -> void:
	avatar.position = position
	avatar.size = Vector2(48, 56)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE

func build_menu() -> void:
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var backdrop := TextureRect.new()
	backdrop.texture = load("res://assets/art/forest_menu_background.png") as Texture2D
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(backdrop)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.12, 0.20, .46)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	menu_panel.add_theme_stylebox_override("panel", arcade_panel_style(Color("f4fbf8f5"), Color("64b9d9"), 28))
	overlay.add_child(menu_panel)

	main_menu_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(main_menu_content)
	main_menu_content.add_child(create_menu_card(
		Vector2(280, 420), Vector2(400, 390), "合作远征",
		"清除敌人、寻找出口\n适合两人一起探索",
		Color("eaf8eff7"), Color("79bc8d"), Color("286d49")
	))
	main_menu_content.add_child(create_menu_card(
		Vector2(710, 420), Vector2(520, 390), "双人对战",
		"三局两胜 · 自选规则与地图\n每张地图都有独特机关",
		Color("fff5eaf7"), Color("e8a15d"), Color("99541f")
	))
	main_menu_content.add_child(create_menu_card(
		Vector2(1260, 420), Vector2(380, 390), "Boss 挑战",
		"合作迎战菇菇王·团团\n引诱、救援、抓住破绽",
		Color("f5effcf7"), Color("b38bd8"), Color("68428b")
	))
	configure_label(duo_label, 18, Color("39718c"))
	duo_label.text = "双人搭档"
	duo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	duo_label.position = Vector2(880, 320)
	duo_label.size = Vector2(160, 42)
	main_menu_content.add_child(duo_label)
	configure_label(versus_map_hint_label, 14, Color("8a5228"))
	versus_map_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus_map_hint_label.position = Vector2(750, 668)
	versus_map_hint_label.size = Vector2(440, 18)
	main_menu_content.add_child(versus_map_hint_label)

	menu_command_label.text = "森林远征指挥部"
	menu_command_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	configure_label(menu_command_label, 18, Color("2a9ad0"))
	overlay.add_child(menu_command_label)
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	configure_label(menu_title, 50, Color("17639a"))
	overlay.add_child(menu_title)
	menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	configure_label(menu_detail, 19, Color("39718c"))
	overlay.add_child(menu_detail)
	configure_menu_button(primary_button, _on_primary_pressed, "campaign")
	configure_menu_button(level_button, _on_level_pressed, "selector")
	configure_menu_button(p1_button, _on_p1_pressed, "player_one")
	configure_menu_button(p2_button, _on_p2_pressed, "player_two")
	configure_menu_button(versus_rule_button, _on_versus_rule_pressed, "selector_warm")
	configure_menu_button(versus_map_button, _on_versus_map_pressed, "selector_warm")
	configure_menu_button(versus_config_button, _on_versus_config_pressed, "selector_warm")
	configure_menu_button(versus_button, _on_versus_pressed, "versus")
	configure_menu_button(boss_button, _on_boss_pressed, "boss")
	configure_menu_button(guide_button, _on_guide_pressed, "tool")
	configure_menu_button(fullscreen_button, _on_fullscreen_pressed, "tool")
	configure_menu_button(return_menu_button, _on_return_menu_pressed, "selector")
	configure_menu_button(versus_lives_button, _on_versus_lives_pressed, "player_two")
	configure_menu_button(versus_rounds_button, _on_versus_rounds_pressed, "selector_warm")
	configure_menu_button(versus_time_button, _on_versus_time_pressed, "selector_warm")
	configure_menu_button(versus_items_button, _on_versus_items_pressed, "selector_warm")
	configure_menu_button(versus_config_done_button, _on_versus_config_done_pressed, "versus")
	configure_menu_button(versus_config_reset_button, _on_versus_config_reset_pressed, "selector")
	configure_menu_button(duo_button, func() -> void: duo_requested.emit(), "player_one")
	duo_button.text = "双设备一起玩"
	configure_menu_button(versus_opponent_button, _on_versus_opponent_pressed, "player_two")
	for button in [primary_button, level_button, p1_button, p2_button, versus_rule_button, versus_map_button, versus_config_button, versus_button, boss_button, guide_button, fullscreen_button, return_menu_button, versus_lives_button, versus_rounds_button, versus_time_button, versus_items_button, versus_config_done_button, versus_config_reset_button, versus_opponent_button, duo_button]:
		overlay.add_child(button)
	apply_main_menu_layout()

func create_menu_card(card_position: Vector2, card_size: Vector2, title: String, description: String, fill: Color, outline: Color, title_color: Color) -> Panel:
	var card := Panel.new()
	card.position = card_position
	card.size = card_size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", arcade_panel_style(fill, outline, 22))
	var card_title := Label.new()
	card_title.text = title
	card_title.position = Vector2(24, 22)
	card_title.size = Vector2(card_size.x - 48, 40)
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	configure_label(card_title, 27, title_color)
	card.add_child(card_title)
	var card_description := Label.new()
	card_description.text = description
	card_description.position = Vector2(24, 72)
	card_description.size = Vector2(card_size.x - 48, 62)
	card_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	configure_label(card_description, 16, Color("537382"))
	card.add_child(card_description)
	return card

func configure_menu_button(button: Button, callback: Callable, palette: String) -> void:
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.pressed.connect(callback)
	set_menu_button_palette(button, palette)

func set_menu_button_palette(button: Button, palette: String) -> void:
	var normal := Color("dff5ffff")
	var hover := Color("f4fcffff")
	var pressed := Color("bee9fbff")
	var outline := Color("72c7ee")
	var text_color := Color("276383")
	match palette:
		"campaign":
			normal = Color("4fa96f")
			hover = Color("68bd84")
			pressed = Color("348653")
			outline = Color("effff2")
			text_color = Color.WHITE
		"versus":
			normal = Color("e88843")
			hover = Color("f2a05e")
			pressed = Color("c66b2f")
			outline = Color("fff2df")
			text_color = Color.WHITE
		"boss":
			normal = Color("9568c3")
			hover = Color("ad80d6")
			pressed = Color("754c9f")
			outline = Color("f6eaff")
			text_color = Color.WHITE
		"selector_warm":
			normal = Color("fff4e5")
			hover = Color("fffaf2")
			pressed = Color("f4d8b6")
			outline = Color("e8a15d")
			text_color = Color("8a5228")
		"player_one":
			normal = Color("e6f7ff")
			hover = Color("f5fcff")
			pressed = Color("ccecf8")
			outline = Color("67b8dc")
			text_color = Color("226586")
		"player_two":
			normal = Color("fff1e5")
			hover = Color("fff9f2")
			pressed = Color("f4d9c2")
			outline = Color("d69f6b")
			text_color = Color("80512f")
		"tool":
			normal = Color("173e52dd")
			hover = Color("255970ee")
			pressed = Color("102f40ee")
			outline = Color("73b9cc")
			text_color = Color("e8faff")
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_stylebox_override("normal", arcade_panel_style(normal, outline, 15))
	button.add_theme_stylebox_override("hover", arcade_panel_style(hover, Color.WHITE, 15))
	button.add_theme_stylebox_override("pressed", arcade_panel_style(pressed, Color.WHITE, 15))

func place_menu_control(control: Control, control_position: Vector2, control_size: Vector2) -> void:
	control.position = control_position
	control.size = control_size

func apply_main_menu_layout() -> void:
	menu_panel.position = Vector2(230, 80)
	menu_panel.size = Vector2(1460, 920)
	main_menu_content.visible = true
	menu_command_label.visible = true
	place_menu_control(menu_command_label, Vector2(320, 110), Vector2(1280, 28))
	place_menu_control(menu_title, Vector2(320, 142), Vector2(1280, 68))
	place_menu_control(menu_detail, Vector2(320, 218), Vector2(1280, 36))
	place_menu_control(p1_button, Vector2(410, 286), Vector2(450, 98))
	place_menu_control(p2_button, Vector2(1060, 286), Vector2(450, 98))
	place_menu_control(level_button, Vector2(310, 570), Vector2(340, 58))
	place_menu_control(primary_button, Vector2(310, 720), Vector2(340, 66))
	place_menu_control(versus_rule_button, Vector2(750, 548), Vector2(440, 52))
	place_menu_control(versus_map_button, Vector2(750, 610), Vector2(440, 52))
	place_menu_control(versus_config_button, Vector2(750, 692), Vector2(440, 44))
	place_menu_control(versus_button, Vector2(750, 746), Vector2(440, 44))
	place_menu_control(boss_button, Vector2(1300, 720), Vector2(300, 66))
	if duo_available:
		place_menu_control(guide_button, Vector2(430, 875), Vector2(340, 56))
		place_menu_control(duo_button, Vector2(790, 875), Vector2(340, 56))
		place_menu_control(fullscreen_button, Vector2(1150, 875), Vector2(340, 56))
	else:
		place_menu_control(guide_button, Vector2(600, 875), Vector2(340, 56))
		place_menu_control(fullscreen_button, Vector2(980, 875), Vector2(340, 56))
	menu_title.add_theme_font_size_override("font_size", 50)
	menu_detail.add_theme_font_size_override("font_size", 19)
	menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_detail.custom_minimum_size = Vector2.ZERO
	primary_button.visible = true
	set_versus_config_buttons(false)
	set_menu_button_palette(primary_button, "campaign")
	set_menu_button_palette(versus_button, "versus")
	set_menu_button_palette(boss_button, "boss")
	set_menu_button_palette(fullscreen_button, "tool")
	return_menu_button.visible = false
	primary_button.visible = true
	versus_config_button.visible = true
	set_versus_config_buttons(false)

func apply_compact_menu_layout(has_return_button: bool) -> void:
	menu_panel.position = Vector2(610, 280)
	menu_panel.size = Vector2(700, 520)
	main_menu_content.visible = false
	menu_command_label.visible = false
	place_menu_control(menu_title, Vector2(656, 325), Vector2(608, 66))
	place_menu_control(menu_detail, Vector2(656, 415), Vector2(608, 112))
	place_menu_control(primary_button, Vector2(656, 560), Vector2(608, 62))
	if has_return_button:
		place_menu_control(fullscreen_button, Vector2(656, 654), Vector2(294, 56))
		place_menu_control(return_menu_button, Vector2(970, 654), Vector2(294, 56))
	else:
		place_menu_control(fullscreen_button, Vector2(656, 654), Vector2(608, 56))
	return_menu_button.visible = has_return_button
	set_menu_button_palette(primary_button, "selector")
	set_menu_button_palette(fullscreen_button, "tool")
	set_menu_button_palette(return_menu_button, "selector")
	menu_title.add_theme_font_size_override("font_size", 46)
	menu_detail.add_theme_font_size_override("font_size", 20)
	menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_detail.custom_minimum_size = Vector2.ZERO
	primary_button.visible = true
	set_versus_config_buttons(false)

func apply_guide_menu_layout() -> void:
	menu_panel.position = Vector2(510, 55)
	menu_panel.size = Vector2(900, 970)
	main_menu_content.visible = false
	menu_command_label.visible = false
	place_menu_control(menu_title, Vector2(556, 92), Vector2(808, 58))
	place_menu_control(menu_detail, Vector2(556, 170), Vector2(808, 650))
	place_menu_control(primary_button, Vector2(556, 850), Vector2(808, 58))
	place_menu_control(fullscreen_button, Vector2(556, 930), Vector2(808, 54))
	return_menu_button.visible = false
	set_menu_button_palette(primary_button, "selector")
	set_menu_button_palette(fullscreen_button, "tool")
	primary_button.visible = true
	set_versus_config_buttons(false)

func apply_versus_config_layout() -> void:
	menu_panel.position = Vector2(560, 120)
	menu_panel.size = Vector2(800, 700)
	main_menu_content.visible = false
	menu_command_label.visible = false
	place_menu_control(menu_title, Vector2(610, 160), Vector2(700, 64))
	place_menu_control(menu_detail, Vector2(610, 235), Vector2(700, 70))
	place_menu_control(versus_opponent_button, Vector2(630, 315), Vector2(660, 60))
	place_menu_control(versus_lives_button, Vector2(630, 390), Vector2(660, 60))
	place_menu_control(versus_rounds_button, Vector2(630, 465), Vector2(660, 60))
	place_menu_control(versus_time_button, Vector2(630, 540), Vector2(660, 60))
	place_menu_control(versus_items_button, Vector2(630, 615), Vector2(660, 60))
	place_menu_control(versus_config_reset_button, Vector2(630, 715), Vector2(310, 58))
	place_menu_control(versus_config_done_button, Vector2(980, 715), Vector2(310, 58))
	set_versus_config_buttons(true)
	primary_button.visible = false
	fullscreen_button.visible = false
	return_menu_button.visible = false
	menu_title.add_theme_font_size_override("font_size", 46)
	menu_detail.add_theme_font_size_override("font_size", 18)
	menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_detail.add_theme_color_override("font_color", Color("537382"))
	menu_detail.custom_minimum_size = Vector2.ZERO

func set_versus_config_buttons(is_visible: bool) -> void:
	for button in [versus_opponent_button, versus_lives_button, versus_rounds_button, versus_time_button, versus_items_button, versus_config_done_button, versus_config_reset_button]:
		button.visible = is_visible

func show_main_menu(level_name: String, p1_kind: String, p2_kind: String, versus_rule: String = "经典对战", versus_map: String = "花田竞技场", versus_lives: int = 1, versus_rounds: int = 2, versus_time_label: String = "规则默认", versus_vs_bot: bool = false) -> void:
	guide_open = false
	overlay.visible = true
	help_panel.visible = false
	set_secondary_buttons(true)
	apply_main_menu_layout()
	menu_title.add_theme_font_size_override("font_size", 50)
	menu_detail.add_theme_font_size_override("font_size", 19)
	menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_detail.add_theme_color_override("font_color", Color("39718c"))
	menu_detail.add_theme_color_override("font_shadow_color", Color("0c1820"))
	menu_detail.add_theme_constant_override("shadow_offset_x", 1)
	menu_detail.add_theme_constant_override("shadow_offset_y", 2)
	menu_detail.add_theme_constant_override("line_spacing", 0)
	menu_detail.custom_minimum_size = Vector2.ZERO
	menu_title.text = "动物爆爆派对"
	menu_detail.text = "合作冒险  ·  本地对战  ·  Boss 挑战     最高分  %d" % GameSession.best_score
	var record := GameSession.versus_record_text()
	if not record.is_empty():
		menu_detail.text += "\n" + record
	primary_button.text = "开始远征"
	level_button.text = "关卡  ·  %s     点击切换" % level_name
	p1_button.text = "P1  ·  %s\n点击切换角色" % p1_kind
	p1_button.icon = YIER_AVATAR if p1_kind == "一二" else BUBU_AVATAR
	p1_button.expand_icon = true
	p1_button.add_theme_constant_override("icon_max_width", 72)
	p1_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	p2_button.text = "P2  ·  %s\n点击切换角色" % p2_kind
	p2_button.icon = YIER_AVATAR if p2_kind == "一二" else BUBU_AVATAR
	p2_button.expand_icon = true
	p2_button.add_theme_constant_override("icon_max_width", 72)
	p2_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	boss_button.text = "挑战团团"
	versus_button.text = "开始对战"
	versus_rule_button.text = "规则  ·  %s     点击切换" % versus_rule
	versus_map_button.text = "地图  ·  %s     点击切换" % versus_map
	versus_config_button.add_theme_font_size_override("font_size", 17)
	if versus_rule == "经典对战":
		versus_config_button.text = "对战设置  ·  先胜 %d  ·  %s" % [versus_rounds, versus_time_label]
	else:
		versus_config_button.text = "对战设置  ·  生命 %d  ·  先胜 %d" % [versus_lives, versus_rounds]
	if versus_vs_bot:
		versus_config_button.text = "对手：电脑  ·  " + versus_config_button.text.trim_prefix("对战设置  ·  ")
	match versus_map:
		"蘑菇迷林":
			versus_map_hint_label.text = "地图特色：玩家与滚动炸弹双向传送"
		"月光城堡":
			versus_map_hint_label.text = "地图特色：抢月光加速并强化下一枚炸弹"
		_:
			versus_map_hint_label.text = "地图特色：中央花坛每 7 秒刷新补给"
	guide_button.text = "游戏指南"
	fullscreen_button.text = "显示设置  ·  切换全屏"

func show_versus_config(is_party_mode: bool, lives_per_player: int, rounds_to_win: int, round_time_label: String, item_amount_label: String, versus_vs_bot: bool = false) -> void:
	guide_open = false
	overlay.visible = true
	help_panel.visible = false
	set_secondary_buttons(false)
	apply_versus_config_layout()
	menu_title.text = "开局前对战设置"
	menu_detail.text = "点击选项循环调整；默认配置与原有玩法一致。\n派对生命只影响派对乱斗和技能乱斗。"
	versus_lives_button.disabled = not is_party_mode
	versus_lives_button.text = "派对生命  ·  每人 %d 条" % lives_per_player if is_party_mode else "派对生命  ·  仅派对／技能规则可用"
	versus_rounds_button.text = "获胜局数  ·  先赢 %d 局" % rounds_to_win
	versus_time_button.text = "回合时间  ·  %s" % round_time_label
	versus_items_button.text = "道具数量  ·  %s" % item_amount_label
	versus_opponent_button.text = "P2 对手  ·  %s" % ("电脑（一个人也能玩）" if versus_vs_bot else "玩家")
	versus_config_reset_button.text = "恢复默认"
	versus_config_done_button.text = "保存并返回"

func show_pause() -> void:
	overlay.visible = true
	help_time = 5.0
	help_panel.visible = true
	help_panel.modulate = Color(1.0, 1.0, 1.0, 0.66)
	set_secondary_buttons(false)
	apply_compact_menu_layout(true)
	menu_title.text = "游戏暂停"
	menu_detail.text = "查看局势，准备下一次精准爆破。"
	primary_button.text = "继续冒险"
	return_menu_button.text = "返回主菜单"

func show_round_end(players_win: bool, score: int) -> void:
	overlay.visible = true
	set_secondary_buttons(false)
	apply_compact_menu_layout(false)
	menu_title.text = "成功撤离！" if players_win else "队伍需要重整"
	menu_detail.text = "本局得分：%d\n%s" % [score, "出口已经记录在探险日志中。" if players_win else "利用木箱制造掩体，不要堵住退路。"]
	primary_button.text = "返回远征菜单"

func show_versus_match_end(winner_name: String, p1_wins: int, p2_wins: int) -> void:
	versus_result_panel.visible = false
	overlay.visible = true
	set_secondary_buttons(false)
	apply_compact_menu_layout(true)
	menu_title.text = "%s 赢得派对！" % winner_name
	menu_detail.text = "最终比分：%d : %d\n一场精彩的本地对战，下一次再来反杀！" % [p1_wins, p2_wins]
	# Primary is a fast rematch; returning to the menu remains explicit and safe.
	primary_button.text = "再来一局（同规则）"
	return_menu_button.text = "返回主菜单"

func set_secondary_buttons(is_main_menu: bool) -> void:
	main_menu_content.visible = is_main_menu
	menu_command_label.visible = is_main_menu
	level_button.visible = is_main_menu
	p1_button.visible = is_main_menu
	p2_button.visible = is_main_menu
	boss_button.visible = is_main_menu
	versus_button.visible = is_main_menu
	versus_rule_button.visible = is_main_menu
	versus_map_button.visible = is_main_menu
	versus_config_button.visible = is_main_menu
	guide_button.visible = is_main_menu
	duo_button.visible = is_main_menu and duo_available
	set_versus_config_buttons(false)
	return_menu_button.visible = false
	fullscreen_button.visible = true
	fullscreen_button.text = "显示设置  ·  切换全屏"

## One line at the bottom about who you are and which keys you have.
func set_duo_role(player_name: String) -> void:
	if player_name.is_empty():
		help_label.text = local_help_text()
	else:
		help_label.text = "本机是 %s · 移动 WASD 或方向键 · 炸弹 F/Space/Enter · 救援技能 E/Shift · 遥控 G" % player_name

func local_help_text() -> String:
	return "P1 WASD + F/Space · 救援 E    P2 方向键 + %s · 救援 Shift    Esc 暂停 · F11 全屏" % InputAdapter.p2_bomb_key_label()

func hide_overlay() -> void:
	guide_open = false
	overlay.visible = false
	help_time = 5.0
	help_panel.visible = true
	help_panel.modulate = Color(1.0, 1.0, 1.0, 0.66)

func show_versus_status() -> void:
	hide_boss_status()
	versus_panel.visible = true

func hide_versus_status() -> void:
	versus_panel.visible = false
	versus_result_panel.visible = false

func update_versus_status(p1_name: String, p2_name: String, p1_wins: int, p2_wins: int, round_number: int, seconds_left: int, map_name: String, state_text: String, p1_stats: String, p2_stats: String, p1_lives: int = 1, p2_lives: int = 1, show_lives: bool = false, rounds_to_win: int = 2) -> void:
	show_versus_status()
	mission_label.text = "✦ 对战 · %s" % map_name
	objective_label.text = state_text
	var p1_result_text := "♥%d ★%d" % [p1_lives, p1_wins] if show_lives else "★%d" % p1_wins
	var p2_result_text := "♥%d ★%d" % [p2_lives, p2_wins] if show_lives else "★%d" % p2_wins
	p1_label.text = "%s %s\n%s" % [p1_name, p1_result_text, p1_stats]
	p2_label.text = "%s %s\n%s" % [p2_name, p2_result_text, p2_stats]
	p1_label.add_theme_font_size_override("font_size", 13)
	p2_label.add_theme_font_size_override("font_size", 13)
	p1_label.add_theme_color_override("font_color", Color("bcefff"))
	p2_label.add_theme_color_override("font_color", Color("ffdaa9"))
	p1_avatar.texture = YIER_AVATAR if p1_name == "一二" else BUBU_AVATAR
	p2_avatar.texture = YIER_AVATAR if p2_name == "一二" else BUBU_AVATAR
	rescue_label.text = "生命 %d:%d" % [p1_lives, p2_lives] if show_lives else "1v1 对战"
	timer_label.text = "%02d:%02d" % [int(seconds_left / 60), seconds_left % 60]
	score_label.text = "第 %d 局\nBO3" % round_number
	versus_score_label.text = "%s  ★ %d   :   %d ☆  %s" % [p1_name, p1_wins, p2_wins, p2_name]
	versus_round_label.text = "第 %d 局 · 先赢 %d 局获胜%s" % [round_number, rounds_to_win, " · 生命 %d : %d" % [p1_lives, p2_lives] if show_lives else ""]

func show_guide() -> void:
	guide_open = true
	overlay.visible = true
	set_secondary_buttons(false)
	apply_guide_menu_layout()
	menu_title.text = "游戏指南"
	menu_title.add_theme_font_size_override("font_size", 42)
	menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	menu_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_detail.add_theme_font_size_override("font_size", 18)
	menu_detail.add_theme_color_override("font_color", Color("174d6d"))
	menu_detail.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.0))
	menu_detail.add_theme_constant_override("shadow_offset_x", 0)
	menu_detail.add_theme_constant_override("shadow_offset_y", 0)
	menu_detail.add_theme_constant_override("line_spacing", 4)
	menu_detail.custom_minimum_size = Vector2(0, 515)
	menu_detail.text = "【合作远征】\n清除敌人 → 炸开木箱 → 找到出口；队友倒地时站在相邻格长按救援。\n\n【Boss 战】\n把团团引到发光弹弹菇旁；粉红核心露出后用十字火焰攻击。\n\n【双人对战】\n三局两胜；经典模式 90 秒平局。派对／技能炸弹 1.8 秒爆炸，可见火焰会持续封路。\n派对命中后会把对手困进泡泡，直接碰到泡泡即可完成补刀。\n默认 75 秒后预警 3 秒，再每 4.5 秒收一圈；下一条生命会重置场地与计时。\n花田：中央花坛每 7 秒刷新补给。\n蘑菇：玩家与踢出的滚动炸弹会双向传送。\n月城：踩月光踏板可加速，并强化下一枚炸弹（火力 +2、短引信）。\n派对额外道具：护盾 · 踢炸弹 · 遥控 · 诅咒；技能模式可用一二冲刺／布布护盾。\n\n【键位】\nP1：WASD 移动｜F / Space 放炸弹｜E 救援／技能\nP2：方向键移动｜%s 放炸弹｜Shift 救援／技能\n遥控：P1 G｜P2 ,　　Esc 暂停｜F11 全屏" % InputAdapter.p2_bomb_key_label()
	primary_button.text = "返回主菜单"

func is_guide_open() -> bool:
	return guide_open

func show_versus_round_result(text: String, detail: String) -> void:
	versus_result_label.text = text
	versus_result_detail.text = detail
	versus_result_panel.visible = true

func hide_versus_round_result() -> void:
	versus_result_panel.visible = false

func show_level_instruction(title: String, body: String) -> void:
	instruction_title.text = title
	var first_line: String = body.split("\n", false)[0]
	instruction_body.text = "%s   ·   点击或按任意键跳过" % first_line
	instruction_panel.visible = true
	instruction_time = 3.0

func dismiss_instruction() -> void:
	instruction_time = 0.0
	instruction_panel.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not instruction_panel.visible:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			dismiss_instruction()
	elif event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed:
			dismiss_instruction()

func update_status(p1_name: String, p1_status: String, p2_name: String, p2_status: String, enemy_count: int, score: int, level_name: String, objective: String, rescue_tokens: int, round_seconds: int) -> void:
	mission_label.text = "✦ %s  ·  敌军 %d" % [level_name, enemy_count]
	objective_label.text = objective.left(27) + ("…" if objective.length() > 27 else "")
	p1_label.text = "%s · %s" % [p1_name, p1_status]
	p2_label.text = "%s · %s" % [p2_name, p2_status]
	p1_label.add_theme_font_size_override("font_size", 16)
	p2_label.add_theme_font_size_override("font_size", 16)
	p1_label.add_theme_color_override("font_color", Color("ffb3a0") if p1_status.begins_with("待救") else Color("bcefff"))
	p2_label.add_theme_color_override("font_color", Color("ffb3a0") if p2_status.begins_with("待救") else Color("ffdaa9"))
	p1_avatar.texture = YIER_AVATAR if p1_name == "一二" else BUBU_AVATAR
	p2_avatar.texture = YIER_AVATAR if p2_name == "一二" else BUBU_AVATAR
	rescue_label.text = "🍃 × %d" % rescue_tokens
	timer_label.text = "%02d:%02d" % [int(round_seconds / 60), round_seconds % 60]
	score_label.text = "%06d\n★%06d" % [score, GameSession.best_score]

func show_boss_status() -> void:
	hide_versus_status()
	boss_panel.visible = true
	boss_indicators.visible = true

func hide_boss_status() -> void:
	boss_panel.visible = false
	boss_indicators.visible = false

func update_boss_status(name: String, health: int, phase: String, target_name: String, bounce_ready: bool, core_seconds: float, spirit_rescues: int) -> void:
	show_boss_status()
	var hearts := ""
	for index in 3:
		hearts += "♥" if index < health else "♡"
	boss_name_label.text = name
	boss_health_label.text = hearts
	boss_phase_label.text = phase if core_seconds <= 0.0 else "核心暴露 %d 秒" % ceili(core_seconds)
	target_icon.text = "◎ 目标 %s" % target_name
	target_icon.add_theme_color_override("font_color", Color("ff8f74") if target_name != "—" else Color("9cadac"))
	bounce_icon.text = "🍄 %s" % ("弹弹菇就绪" if bounce_ready else "弹弹菇休眠")
	bounce_icon.add_theme_color_override("font_color", Color("ffe57c") if bounce_ready else Color("829392"))
	core_icon.text = "◈ 核心 %d" % ceili(core_seconds) if core_seconds > 0.0 else "◇ 核心"
	core_icon.add_theme_color_override("font_color", Color("ff8b73") if core_seconds > 0.0 else Color("9cadac"))
	spirit_icon.text = "🍃 × %d" % spirit_rescues

func trigger_explosion_flash() -> void:
	start_flash(Color("fff2b8"), 0.15, 0.28)

func trigger_guard_flash() -> void:
	start_flash(Color("baf7ff"), 0.10, 0.25)

func trigger_bubble_flash() -> void:
	start_flash(Color("aeeeff"), 0.13, 0.30)

func trigger_finish_flash() -> void:
	start_flash(Color("fff1a1"), 0.18, 0.38)

func start_flash(color: Color, duration: float, peak_alpha: float) -> void:
	flash_duration = duration
	flash_time = duration
	flash_tint = color
	flash_peak_alpha = peak_alpha
	flash_rect.visible = true

func show_toast(text: String) -> void:
	toast_label.text = text

func _on_primary_pressed() -> void: primary_requested.emit()
func _on_level_pressed() -> void: level_next_requested.emit()
func _on_p1_pressed() -> void: p1_style_next_requested.emit()
func _on_p2_pressed() -> void: p2_style_next_requested.emit()
func _on_boss_pressed() -> void: boss_requested.emit()
func _on_versus_pressed() -> void: versus_requested.emit()
func _on_versus_rule_pressed() -> void: versus_rule_requested.emit()
func _on_versus_map_pressed() -> void: versus_map_requested.emit()
func _on_versus_config_pressed() -> void: versus_config_requested.emit()
func _on_versus_lives_pressed() -> void: versus_lives_next_requested.emit()
func _on_versus_rounds_pressed() -> void: versus_rounds_next_requested.emit()
func _on_versus_time_pressed() -> void: versus_time_next_requested.emit()
func _on_versus_items_pressed() -> void: versus_items_next_requested.emit()
func _on_versus_config_done_pressed() -> void: versus_config_done_requested.emit()
func _on_versus_config_reset_pressed() -> void: versus_config_reset_requested.emit()
func _on_versus_opponent_pressed() -> void: versus_opponent_next_requested.emit()
func _on_guide_pressed() -> void: guide_requested.emit()
func _on_return_menu_pressed() -> void: menu_requested.emit()
func _on_fullscreen_pressed() -> void: fullscreen_requested.emit()
