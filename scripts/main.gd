extends Control

const ModulesDataScript = preload("res://scripts/data/modules_data.gd")
const ScenariosDataScript = preload("res://scripts/data/scenarios_data.gd")
const UIHelpers = preload("res://scripts/ui_helpers.gd")
const GameStateScript = preload("res://scripts/game_state.gd")

const TOTAL_CASES := GameStateScript.TOTAL_CASES
const INITIAL_METRIC := GameStateScript.INITIAL_METRIC

enum Phase {
	MAIN_MENU,
	STORY_INTRO,
	MODULE_SELECT,
	PLAYING,
	RESULT,
	VICTORY,
	GAMEOVER,
}

var phase: Phase = Phase.MAIN_MENU
var story_index := 0
var sound_enabled := true
var metrics: Dictionary = {}
var deck: Array[Dictionary] = []
var current_case_index := 0
var offered_modules: Array[Dictionary] = []
var active_module: Dictionary = {}
var last_resolution: Dictionary = {}
var terminal_logs: Array[String] = []
var processed_count := 0
var _texture_cache: Dictionary = {}
var _sfx_cache: Dictionary = {}

# Audio
var sfx_player: AudioStreamPlayer

# UI nodes
var top_panel: PanelContainer
var status_module_label: Label
var status_case_label: Label
var top_mute_button: Button
var metric_bars: Dictionary = {}
var metric_value_labels: Dictionary = {}
var metric_delta_labels: Dictionary = {}
var metric_panels: Dictionary = {}

var main_menu_view: Control
var menu_mascot_rect: TextureRect
var menu_sound_btn: Button

var story_view: Control
var story_tag_label: Label
var story_portrait_rect: TextureRect
var story_title_label: Label
var story_body_label: Label
var story_next_btn: Button

var module_select_view: Control
var module_mascot_rect: TextureRect
var module_cards_box: VBoxContainer

var gameplay_view: Control
var ticket_portrait_rect: TextureRect
var ticket_sender_label: Label
var ticket_role_label: Label
var ticket_category_badge: Label
var ticket_subject_label: Label
var ticket_body_label: Label

var choices_box: VBoxContainer
var result_panel: PanelContainer
var result_deltas_box: HBoxContainer
var result_reaction_label: Label
var result_module_note_label: Label
var next_button: Button
var terminal_label: RichTextLabel

var end_view: Control
var end_card: PanelContainer
var end_header_label: Label
var end_stamp_label: Label
var end_art_rect: TextureRect
var end_title_label: Label
var end_summary_label: Label
var end_metrics_label: Label
var end_footer_label: Label


func _ready() -> void:
	randomize()
	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)
	_build_ui()
	_reset_run_data()
	phase = Phase.MAIN_MENU
	_refresh_ui()


func _load_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		return _texture_cache[path]
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			_texture_cache[path] = tex
			return tex
	return null


func _play_sfx(sfx_name: String) -> void:
	if not sound_enabled or sfx_player == null:
		return
	var path: String = UIHelpers.SFX_PATHS.get(sfx_name, "")
	if path.is_empty():
		return
	var stream: AudioStream = _sfx_cache.get(path, null)
	if stream == null and ResourceLoader.exists(path):
		stream = load(path) as AudioStream
		if stream != null:
			_sfx_cache[path] = stream
	if stream != null:
		sfx_player.stream = stream
		sfx_player.play()


func _toggle_sound() -> void:
	sound_enabled = not sound_enabled
	if sound_enabled:
		_play_sfx("click")
	_refresh_sound_buttons()


func _refresh_sound_buttons() -> void:
	if menu_sound_btn != null:
		menu_sound_btn.text = "🔊 SUARA: AKTIF" if sound_enabled else "🔇 SUARA: BISU"
	if top_mute_button != null:
		top_mute_button.text = "🔊" if sound_enabled else "🔇"


func _reset_run_data() -> void:
	var state := GameStateScript.create_run_state(ScenariosDataScript.get_all(), ModulesDataScript.get_all())
	metrics = state["metrics"]
	deck = state["deck"]
	offered_modules = state["offered_modules"]
	active_module = state["active_module"]
	current_case_index = state["current_case_index"]
	processed_count = state["processed_count"]
	last_resolution = state["last_resolution"]
	terminal_logs = state["terminal_logs"]


func _start_story_intro() -> void:
	_reset_run_data()
	story_index = 0
	phase = Phase.STORY_INTRO
	_play_sfx("boot")
	_refresh_ui()


func _start_quick_run() -> void:
	_reset_run_data()
	phase = Phase.MODULE_SELECT
	_play_sfx("boot")
	_refresh_ui()


func start_new_run() -> void:
	_reset_run_data()
	phase = Phase.MODULE_SELECT
	_play_sfx("click")
	_refresh_ui()


func _go_main_menu() -> void:
	phase = Phase.MAIN_MENU
	_play_sfx("click")
	_refresh_ui()


func _advance_story() -> void:
	_play_sfx("click")
	if story_index + 1 < UIHelpers.STORY_SLIDES.size():
		story_index += 1
	else:
		phase = Phase.MODULE_SELECT
	_refresh_ui()


func _skip_story() -> void:
	_play_sfx("click")
	phase = Phase.MODULE_SELECT
	_refresh_ui()


func _select_module(mod: Dictionary) -> void:
	active_module = mod
	phase = Phase.PLAYING
	last_resolution = {}
	_push_log("SYS: [%s] aktif. Antrean %d tiket dimulai." % [mod.get("code", "MOD"), _get_deck_limit()])
	_play_sfx("boot")
	_refresh_ui()


func _get_deck_limit() -> int:
	return GameStateScript.get_deck_limit(deck, TOTAL_CASES)


func _choose_option(choice: Dictionary) -> void:
	if phase != Phase.PLAYING or deck.is_empty():
		return
	if current_case_index < 0 or current_case_index >= deck.size():
		return

	var outcome := GameStateScript.resolve_choice(metrics, active_module, deck[current_case_index], choice)
	metrics = outcome["metrics"]
	last_resolution = outcome["resolution"]
	processed_count += 1
	_push_log(str(outcome["log_line"]))
	_play_sfx(str(outcome["sfx"]))

	phase = Phase.RESULT
	_refresh_ui()


func _next_case() -> void:
	if phase != Phase.RESULT:
		return

	var step := GameStateScript.evaluate_next_step(metrics, current_case_index, deck.size(), TOTAL_CASES)
	if step == "gameover":
		phase = Phase.GAMEOVER
		var info := UIHelpers.get_shutdown_info(metrics)
		_push_log("FATAL [%s]: %s" % [info.get("code", "ERR"), info.get("headline", "SYSTEM HALT")])
		_play_sfx("shutdown")
	elif step == "victory":
		phase = Phase.VICTORY
		_push_log("OK: Kuartal selesai! Evaluasi akhir diterbitkan.")
		_play_sfx("victory")
	else:
		current_case_index += 1
		last_resolution = {}
		phase = Phase.PLAYING
		_play_sfx("click")
	_refresh_ui()


func _push_log(entry: String) -> void:
	terminal_logs = GameStateScript.append_terminal_log(terminal_logs, entry)


# --- UI Construction (Vertical Mobile 540x960) ---


func _build_ui() -> void:
	var bg_rect := ColorRect.new()
	bg_rect.color = Color("#151814")
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_rect)

	var safe_margin := MarginContainer.new()
	safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		safe_margin.add_theme_constant_override(side, 10)
	add_child(safe_margin)

	var phone_shell := UIHelpers.make_card(Color("#1b1f1a"), Color("#464e3f"), 2, 10, 0, 0)
	phone_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phone_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	safe_margin.add_child(phone_shell)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 0)
	phone_shell.add_child(root_vbox)

	# --- TOP BAR ---
	top_panel = UIHelpers.make_card(Color("#1e221d"), Color("#3a4035"), 1, 0, 12, 10)
	root_vbox.add_child(top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 8)
	top_panel.add_child(top_vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	top_vbox.add_child(header_row)

	var title_lbl := UIHelpers.make_label("● HR-GPT OS v0.94", 14, Color("#e8e3d3"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title_lbl)

	status_case_label = UIHelpers.make_label("BOOT", 13, Color("#f3ede0"))
	header_row.add_child(status_case_label)

	top_mute_button = UIHelpers.create_button("🔊", 13, Vector2(36, 28), Color("#242922"), Color("#2c3329"), Color("#464e3f"), Color("#f3ede0"), 6)
	top_mute_button.pressed.connect(_toggle_sound)
	header_row.add_child(top_mute_button)

	status_module_label = UIHelpers.make_label("MODUL: BELUM AKTIF", 11, Color("#e6c77a"))
	top_vbox.add_child(status_module_label)

	var metrics_row := HBoxContainer.new()
	metrics_row.add_theme_constant_override("separation", 8)
	top_vbox.add_child(metrics_row)

	for k in UIHelpers.METRIC_KEYS:
		var ui := UIHelpers.build_metric_card(UIHelpers.METRIC_META[k])
		metrics_row.add_child(ui["card"])
		metric_panels[k] = ui["card"]
		metric_delta_labels[k] = ui["delta_label"]
		metric_value_labels[k] = ui["value_label"]
		metric_bars[k] = ui["bar"]

	# --- BODY CONTAINER ---
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		body_margin.add_theme_constant_override(side, 14)
	root_vbox.add_child(body_margin)

	_build_main_menu_view(body_margin)
	_build_story_view(body_margin)
	_build_module_select_view(body_margin)
	_build_gameplay_view(body_margin)
	_build_end_view(body_margin)


func _build_main_menu_view(parent: Control) -> void:
	main_menu_view = VBoxContainer.new()
	main_menu_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_menu_view.alignment = BoxContainer.ALIGNMENT_CENTER
	main_menu_view.add_theme_constant_override("separation", 18)
	parent.add_child(main_menu_view)

	main_menu_view.add_child(UIHelpers.make_label("PT. MAJU MUNDUR SEJAHTERA TBK  //  TERMINAL HRD", 11, Color("#9ca494"), HORIZONTAL_ALIGNMENT_CENTER))

	var menu_hero_card := UIHelpers.make_card(Color("#f3ede0"), Color("#464135"), 2, 10, 18, 20)
	main_menu_view.add_child(menu_hero_card)

	var menu_hero_vbox := VBoxContainer.new()
	menu_hero_vbox.add_theme_constant_override("separation", 12)
	menu_hero_card.add_child(menu_hero_vbox)

	var menu_mascot_box := UIHelpers.create_framed_image(Vector2(170, 170))
	menu_mascot_rect = menu_mascot_box["rect"]
	menu_hero_vbox.add_child(menu_mascot_box["frame"])

	menu_hero_vbox.add_child(UIHelpers.make_label("HR-GPT", 38, Color("#1b1811"), HORIZONTAL_ALIGNMENT_CENTER))
	menu_hero_vbox.add_child(UIHelpers.make_label("AI HR SIMULATOR", 15, Color("#9f332b"), HORIZONTAL_ALIGNMENT_CENTER))
	menu_hero_vbox.add_child(UIHelpers.make_label(
		"Dipaksa jadi HRD di kantor kacau.\nBertahan 10 kasus tanpa ketahuan kamu cuma bot!",
		14, Color("#3c3629"), HORIZONTAL_ALIGNMENT_CENTER, true
	))

	var menu_btn_box := VBoxContainer.new()
	menu_btn_box.add_theme_constant_override("separation", 10)
	main_menu_view.add_child(menu_btn_box)

	var play_story_btn := UIHelpers.create_button("▶  MULAI KUARTAL BARU", 16, Vector2(0, 58), Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	play_story_btn.pressed.connect(_start_story_intro)
	menu_btn_box.add_child(play_story_btn)

	var quick_play_btn := UIHelpers.create_button("⚡  LANGSUNG MAIN (LEWATI PROLOG)", 14, Vector2(0, 50), Color("#242922"), Color("#2c3329"), Color("#545d4c"), Color("#f3ede0"))
	quick_play_btn.pressed.connect(_start_quick_run)
	menu_btn_box.add_child(quick_play_btn)

	menu_sound_btn = UIHelpers.create_button("🔊 SUARA: AKTIF", 13, Vector2(0, 46), Color("#1e221d"), Color("#272d25"), Color("#3e4538"), Color("#c8c2b2"))
	menu_sound_btn.pressed.connect(_toggle_sound)
	menu_btn_box.add_child(menu_sound_btn)

	main_menu_view.add_child(UIHelpers.make_label("v0.94 Mobile Portrait Edition • Godot 4.7", 11, Color("#6b7365"), HORIZONTAL_ALIGNMENT_CENTER))


func _build_story_view(parent: Control) -> void:
	story_view = VBoxContainer.new()
	story_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	story_view.alignment = BoxContainer.ALIGNMENT_CENTER
	story_view.add_theme_constant_override("separation", 18)
	parent.add_child(story_view)

	var story_card := UIHelpers.make_card(Color("#f3ede0"), Color("#464135"), 2, 10, 18, 18)
	story_view.add_child(story_card)

	var story_vbox := VBoxContainer.new()
	story_vbox.add_theme_constant_override("separation", 14)
	story_card.add_child(story_vbox)

	story_tag_label = UIHelpers.make_label("", 12, Color("#9f332b"), HORIZONTAL_ALIGNMENT_CENTER)
	story_vbox.add_child(story_tag_label)

	var story_art_box := UIHelpers.create_framed_image(Vector2(170, 170))
	story_portrait_rect = story_art_box["rect"]
	story_vbox.add_child(story_art_box["frame"])

	story_title_label = UIHelpers.make_label("", 21, Color("#1e1b14"), HORIZONTAL_ALIGNMENT_CENTER, true)
	story_vbox.add_child(story_title_label)

	story_body_label = UIHelpers.make_label("", 15, Color("#332d22"), HORIZONTAL_ALIGNMENT_CENTER, true)
	story_vbox.add_child(story_body_label)

	var story_actions := HBoxContainer.new()
	story_actions.add_theme_constant_override("separation", 10)
	story_view.add_child(story_actions)

	var skip_btn := UIHelpers.create_button("Lewati", 14, Vector2(120, 54), Color("#242922"), Color("#2c3329"), Color("#545d4c"), Color("#d9d3c3"))
	skip_btn.pressed.connect(_skip_story)
	story_actions.add_child(skip_btn)

	story_next_btn = UIHelpers.create_button("Lanjut →", 15, Vector2(0, 54), Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	story_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_next_btn.pressed.connect(_advance_story)
	story_actions.add_child(story_next_btn)


func _build_module_select_view(parent: Control) -> void:
	module_select_view = VBoxContainer.new()
	module_select_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	module_select_view.add_theme_constant_override("separation", 12)
	parent.add_child(module_select_view)

	var intro_card := UIHelpers.make_card(Color("#f3ede0"), Color("#464135"), 2, 8, 14, 14)
	module_select_view.add_child(intro_card)

	var intro_top := HBoxContainer.new()
	intro_top.add_theme_constant_override("separation", 12)
	intro_card.add_child(intro_top)

	var mascot_box := UIHelpers.create_framed_image(Vector2(92, 92))
	module_mascot_rect = mascot_box["rect"]
	intro_top.add_child(mascot_box["frame"])

	var intro_head_vbox := VBoxContainer.new()
	intro_head_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_head_vbox.add_theme_constant_override("separation", 4)
	intro_top.add_child(intro_head_vbox)

	intro_head_vbox.add_child(UIHelpers.make_label("KALIBRASI KERNEL // HR-GPT", 11, Color("#9f332b")))
	intro_head_vbox.add_child(UIHelpers.make_label("Pilih Modul Kepribadian", 19, Color("#1e1b14"), HORIZONTAL_ALIGNMENT_LEFT, true))
	intro_head_vbox.add_child(UIHelpers.make_label("Memberikan efek pasif sepanjang kuartal (10 kasus).", 12, Color("#5a503e"), HORIZONTAL_ALIGNMENT_LEFT, true))

	module_select_view.add_child(UIHelpers.make_label("> PILIH 1 MODUL AI KUARTAL INI:", 13, Color("#d4a038")))

	module_cards_box = VBoxContainer.new()
	module_cards_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	module_cards_box.add_theme_constant_override("separation", 10)
	module_select_view.add_child(module_cards_box)


func _build_gameplay_view(parent: Control) -> void:
	gameplay_view = VBoxContainer.new()
	gameplay_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gameplay_view.add_theme_constant_override("separation", 10)
	parent.add_child(gameplay_view)

	var ticket_card := UIHelpers.make_card(Color("#f3ede0"), Color("#464135"), 2, 8, 14, 14)
	ticket_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gameplay_view.add_child(ticket_card)

	var ticket_vbox := VBoxContainer.new()
	ticket_vbox.add_theme_constant_override("separation", 10)
	ticket_card.add_child(ticket_vbox)

	var ticket_top := HBoxContainer.new()
	ticket_top.add_theme_constant_override("separation", 12)
	ticket_vbox.add_child(ticket_top)

	var portrait_box := UIHelpers.create_framed_image(Vector2(92, 92))
	ticket_portrait_rect = portrait_box["rect"]
	ticket_top.add_child(portrait_box["frame"])

	var sender_vbox := VBoxContainer.new()
	sender_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sender_vbox.add_theme_constant_override("separation", 4)
	ticket_top.add_child(sender_vbox)

	ticket_category_badge = UIHelpers.make_label("", 11, Color("#5b21b6"))
	sender_vbox.add_child(ticket_category_badge)

	ticket_sender_label = UIHelpers.make_label("", 16, Color("#1a1711"), HORIZONTAL_ALIGNMENT_LEFT, true)
	sender_vbox.add_child(ticket_sender_label)

	ticket_role_label = UIHelpers.make_label("", 12, Color("#5a503e"), HORIZONTAL_ALIGNMENT_LEFT, true)
	sender_vbox.add_child(ticket_role_label)

	ticket_vbox.add_child(HSeparator.new())

	ticket_subject_label = UIHelpers.make_label("", 12, Color("#6b5f49"), HORIZONTAL_ALIGNMENT_LEFT, true)
	ticket_vbox.add_child(ticket_subject_label)

	ticket_body_label = UIHelpers.make_label("", 15, Color("#252118"), HORIZONTAL_ALIGNMENT_LEFT, true)
	ticket_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ticket_vbox.add_child(ticket_body_label)

	choices_box = VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", 8)
	gameplay_view.add_child(choices_box)

	result_panel = UIHelpers.make_card(Color("#21261f"), Color("#596350"), 2, 8, 14, 12)
	gameplay_view.add_child(result_panel)

	var res_vbox := VBoxContainer.new()
	res_vbox.add_theme_constant_override("separation", 8)
	result_panel.add_child(res_vbox)

	res_vbox.add_child(UIHelpers.make_label("> REAKSI KANTOR", 12, Color("#d4a038")))

	result_deltas_box = HBoxContainer.new()
	result_deltas_box.add_theme_constant_override("separation", 10)
	res_vbox.add_child(result_deltas_box)

	result_reaction_label = UIHelpers.make_label("", 14, Color("#efe9d8"), HORIZONTAL_ALIGNMENT_LEFT, true)
	res_vbox.add_child(result_reaction_label)

	result_module_note_label = UIHelpers.make_label("", 12, Color("#e6c77a"), HORIZONTAL_ALIGNMENT_LEFT, true)
	res_vbox.add_child(result_module_note_label)

	next_button = UIHelpers.create_button("Kasus Berikutnya →", 15, Vector2(0, 52), Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	next_button.pressed.connect(_next_case)
	res_vbox.add_child(next_button)

	var term_panel := UIHelpers.make_card(Color("#10130f"), Color("#32382e"), 1, 6, 10, 8)
	gameplay_view.add_child(term_panel)

	terminal_label = RichTextLabel.new()
	terminal_label.bbcode_enabled = true
	terminal_label.fit_content = true
	terminal_label.scroll_active = false
	terminal_label.custom_minimum_size = Vector2(0, 38)
	terminal_label.add_theme_font_size_override("normal_font_size", 11)
	term_panel.add_child(terminal_label)


func _build_end_view(parent: Control) -> void:
	end_view = VBoxContainer.new()
	end_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	end_view.alignment = BoxContainer.ALIGNMENT_CENTER
	end_view.add_theme_constant_override("separation", 14)
	parent.add_child(end_view)

	end_card = UIHelpers.make_card(Color("#f3ede0"), Color("#5ca978"), 2, 8, 16, 16)
	end_view.add_child(end_card)

	var end_vbox := VBoxContainer.new()
	end_vbox.add_theme_constant_override("separation", 12)
	end_card.add_child(end_vbox)

	var end_top := HBoxContainer.new()
	end_vbox.add_child(end_top)

	end_header_label = UIHelpers.make_label("", 11, Color("#6a5e48"))
	end_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end_top.add_child(end_header_label)

	end_stamp_label = UIHelpers.make_label("", 11, Color("#15803d"))
	end_top.add_child(end_stamp_label)

	var end_art_box := UIHelpers.create_framed_image(Vector2(128, 128))
	end_art_rect = end_art_box["rect"]
	end_vbox.add_child(end_art_box["frame"])

	end_title_label = UIHelpers.make_label("", 19, Color("#1a1711"), HORIZONTAL_ALIGNMENT_CENTER, true)
	end_vbox.add_child(end_title_label)

	end_summary_label = UIHelpers.make_label("", 14, Color("#383226"), HORIZONTAL_ALIGNMENT_CENTER, true)
	end_vbox.add_child(end_summary_label)

	var metrics_box := UIHelpers.make_card(Color("#e8dfc9"), Color("#bcae8e"), 1, 6, 10, 10)
	end_vbox.add_child(metrics_box)

	end_metrics_label = UIHelpers.make_label("", 14, Color("#1e1b14"), HORIZONTAL_ALIGNMENT_CENTER)
	metrics_box.add_child(end_metrics_label)

	end_footer_label = UIHelpers.make_label("", 12, Color("#5a503e"), HORIZONTAL_ALIGNMENT_CENTER, true)
	end_vbox.add_child(end_footer_label)

	var end_btn_box := VBoxContainer.new()
	end_btn_box.add_theme_constant_override("separation", 8)
	end_view.add_child(end_btn_box)

	var restart_btn := UIHelpers.create_button("↻ Mulai Kuartal Baru", 15, Vector2(0, 54), Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	restart_btn.pressed.connect(start_new_run)
	end_btn_box.add_child(restart_btn)

	var menu_btn := UIHelpers.create_button("🏠 Kembali ke Menu Utama", 13, Vector2(0, 46), Color("#242922"), Color("#2c3329"), Color("#545d4c"), Color("#e8e3d3"))
	menu_btn.pressed.connect(_go_main_menu)
	end_btn_box.add_child(menu_btn)


func _refresh_ui() -> void:
	_refresh_sound_buttons()

	var show_top_bar := (phase != Phase.MAIN_MENU and phase != Phase.STORY_INTRO)
	top_panel.visible = show_top_bar

	if show_top_bar:
		status_module_label.text = GameStateScript.format_active_module_status(active_module)
		status_case_label.text = GameStateScript.format_case_status(phase == Phase.MODULE_SELECT, current_case_index, _get_deck_limit())
		var res_deltas: Dictionary = last_resolution.get("total_delta", {}) if phase == Phase.RESULT else {}
		for k in UIHelpers.METRIC_KEYS:
			var val := int(metrics.get(k, 50))
			var is_danger := val <= 20
			var bar: ProgressBar = metric_bars[k]
			bar.value = val
			var bar_color: Color = Color("#d9534f") if is_danger else UIHelpers.METRIC_META[k]["color"]
			bar.add_theme_stylebox_override("fill", UIHelpers.make_box(bar_color, bar_color, 0, 2, 0, 0))

			var card: PanelContainer = metric_panels[k]
			card.add_theme_stylebox_override("panel", UIHelpers.make_box(
				Color("#2b1a19") if is_danger else Color("#161915"),
				Color("#b94a48") if is_danger else Color("#33392f"),
				1, 4, 8, 6
			))

			var v_lbl: Label = metric_value_labels[k]
			v_lbl.text = str(val)
			v_lbl.add_theme_color_override("font_color", Color("#ff7b7b") if is_danger else Color("#f3ede0"))

			var d_lbl: Label = metric_delta_labels[k]
			var d := int(res_deltas.get(k, 0))
			d_lbl.text = "%s%d" % ["+" if d > 0 else "", d] if d != 0 else ""
			if d != 0:
				d_lbl.add_theme_color_override("font_color", Color("#7ae582") if d > 0 else Color("#ff7b7b"))

	main_menu_view.visible = (phase == Phase.MAIN_MENU)
	story_view.visible = (phase == Phase.STORY_INTRO)
	module_select_view.visible = (phase == Phase.MODULE_SELECT)
	gameplay_view.visible = (phase == Phase.PLAYING or phase == Phase.RESULT)
	end_view.visible = (phase == Phase.VICTORY or phase == Phase.GAMEOVER)

	if phase == Phase.MAIN_MENU:
		menu_mascot_rect.texture = _load_tex(UIHelpers.MASCOT_IMG_PATH)
	elif phase == Phase.STORY_INTRO:
		_render_story_slide()
	elif phase == Phase.MODULE_SELECT:
		_render_module_select()
	elif phase == Phase.PLAYING or phase == Phase.RESULT:
		_render_gameplay()
	else:
		_render_end_screen()


func _render_story_slide() -> void:
	if UIHelpers.STORY_SLIDES.is_empty():
		return
	var slide: Dictionary = UIHelpers.STORY_SLIDES[clampi(story_index, 0, UIHelpers.STORY_SLIDES.size() - 1)]
	story_tag_label.text = str(slide.get("tag", ""))
	story_portrait_rect.texture = _load_tex(str(slide.get("portrait", "")))
	story_title_label.text = str(slide.get("title", ""))
	story_body_label.text = str(slide.get("body", ""))
	story_next_btn.text = "Pilih Modul AI →" if story_index + 1 >= UIHelpers.STORY_SLIDES.size() else "Lanjut →"


func _render_module_select() -> void:
	module_mascot_rect.texture = _load_tex(UIHelpers.MASCOT_IMG_PATH)
	for child in module_cards_box.get_children():
		child.queue_free()

	for mod in offered_modules:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 132)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = GameStateScript.format_module_card_text(mod)
		btn.add_theme_font_size_override("font_size", 14)
		UIHelpers.style_button(btn, Color("#242922"), Color("#2c3329"), Color("#4e5647"), Color("#f3ede0"))
		var selected_mod: Dictionary = mod
		btn.pressed.connect(func(): _select_module(selected_mod))
		module_cards_box.add_child(btn)


func _render_gameplay() -> void:
	if deck.is_empty() or current_case_index < 0 or current_case_index >= deck.size():
		return
	var scenario: Dictionary = deck[current_case_index]
	ticket_portrait_rect.texture = _load_tex(str(scenario.get("portrait", "")))
	ticket_sender_label.text = "%s [%s]" % [scenario.get("sender_name", ""), scenario.get("ticket_code", "")]
	ticket_role_label.text = str(scenario.get("sender_role", ""))
	var cat := str(scenario.get("category", "OPERASIONAL"))
	ticket_category_badge.text = "[ %s ]" % cat
	ticket_category_badge.add_theme_color_override("font_color", UIHelpers.CATEGORY_COLORS.get(cat, Color("#5b21b6")))
	ticket_subject_label.text = "PERIHAL: %s" % scenario.get("subject", "")
	ticket_body_label.text = "\"%s\"" % scenario.get("body", "")

	choices_box.visible = (phase == Phase.PLAYING)
	result_panel.visible = (phase == Phase.RESULT)

	if phase == Phase.PLAYING:
		for child in choices_box.get_children():
			child.queue_free()
		var choices: Array = scenario.get("choices", [])
		for i in range(choices.size()):
			var choice: Dictionary = choices[i]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(0, 56)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn.text = "[%d]  %s" % [i + 1, choice.get("label", "")]
			btn.add_theme_font_size_override("font_size", 14)
			UIHelpers.style_button(btn, Color("#252b23"), Color("#2f372c"), Color("#545d4c"), Color("#f1ecde"))
			var picked: Dictionary = choice
			btn.pressed.connect(func(): _choose_option(picked))
			choices_box.add_child(btn)
	else:
		for child in result_deltas_box.get_children():
			child.queue_free()
		var total_delta: Dictionary = last_resolution.get("total_delta", {})
		for k in UIHelpers.METRIC_KEYS:
			var d := int(total_delta.get(k, 0))
			if d != 0:
				var txt := "%s %s %s%d" % [UIHelpers.METRIC_META[k]["icon"], UIHelpers.METRIC_META[k]["label"], "+" if d > 0 else "", d]
				result_deltas_box.add_child(UIHelpers.make_label(txt, 12, Color("#7ae582") if d > 0 else Color("#ff8585")))

		result_reaction_label.text = str(last_resolution.get("reaction", ""))
		var note := str(last_resolution.get("module_note", ""))
		result_module_note_label.visible = not note.is_empty()
		result_module_note_label.text = "⚡ %s" % note
		next_button.text = GameStateScript.format_next_button_text(UIHelpers.has_depleted_metric(metrics), current_case_index, _get_deck_limit())

	terminal_label.text = UIHelpers.build_terminal_bbcode(terminal_logs)


func _render_end_screen() -> void:
	if phase == Phase.VICTORY:
		var v := UIHelpers.get_victory_title(metrics)
		end_card.add_theme_stylebox_override("panel", UIHelpers.make_box(Color("#f3ede0"), Color("#5ca978"), 2, 8, 16, 16))
		end_header_label.text = "EVALUASI KUARTAL // LULUS"
		end_stamp_label.text = "[ KUARTAL SELESAI ]"
		end_stamp_label.add_theme_color_override("font_color", Color("#15803d"))
		end_art_rect.texture = _load_tex(UIHelpers.MASCOT_IMG_PATH)
		end_title_label.text = "GELAR: %s" % v["title"]
		end_title_label.add_theme_color_override("font_color", Color("#1a1711"))
		end_summary_label.text = v["summary"]
	else:
		var s := UIHelpers.get_shutdown_info(metrics)
		end_card.add_theme_stylebox_override("panel", UIHelpers.make_box(Color("#f3ede0"), Color("#b94a48"), 2, 8, 16, 16))
		end_header_label.text = "SYSTEM HALT // %s" % s["code"]
		end_stamp_label.text = "[ SERVER DICABUT ]"
		end_stamp_label.add_theme_color_override("font_color", Color("#b91c1c"))
		end_art_rect.texture = _load_tex(UIHelpers.SHUTDOWN_IMG_PATH)
		end_title_label.text = s["headline"]
		end_title_label.add_theme_color_override("font_color", Color("#8e1e1e"))
		end_summary_label.text = s["detail"]

	end_metrics_label.text = GameStateScript.format_metrics_summary(metrics)
	end_footer_label.text = GameStateScript.format_end_footer(processed_count, _get_deck_limit(), active_module)
