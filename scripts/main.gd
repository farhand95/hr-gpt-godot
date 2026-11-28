extends Control

const ModulesDataScript = preload("res://scripts/data/modules_data.gd")
const ScenariosDataScript = preload("res://scripts/data/scenarios_data.gd")

const MASCOT_IMG_PATH := "res://assets/images/hr_gpt_mascot.png"
const SHUTDOWN_IMG_PATH := "res://assets/images/server_shutdown.png"

const SFX_PATHS := {
	"click": "res://assets/audio/sfx_click.wav",
	"stamp": "res://assets/audio/sfx_stamp.wav",
	"boot": "res://assets/audio/sfx_boot.wav",
	"good": "res://assets/audio/sfx_good.wav",
	"bad": "res://assets/audio/sfx_bad.wav",
	"victory": "res://assets/audio/sfx_victory.wav",
	"shutdown": "res://assets/audio/sfx_shutdown.wav",
}

const STORY_SLIDES := [
	{
		"tag": "PROLOG 1/3 // KRISIS SENIN PAGI",
		"title": "Manajer HRD Kabur ke Bali!",
		"portrait": "res://assets/images/portrait_bos.png",
		"body": "Pagi ini Manajer HRD resmi resign lewat sticky note di kulkas pantry demi membuka kedai kopi di Canggu. Sementara itu, 10 tiket drama kantor sudah menumpuk sebelum audit investor.",
	},
	{
		"tag": "PROLOG 2/3 // SOLUSI HEMAT DIREKSI",
		"title": "Selamat Datang, HR-GPT!",
		"portrait": "res://assets/images/hr_gpt_mascot.png",
		"body": "Daripada bayar rekruter baru, Pak Hendro memasang Anda—model bahasa prototipe—ke komputer HRD lalu mengalungkan lanyard ke monitor. Tugas Anda: urus semua tiket tanpa ketahuan kalau Anda cuma AI.",
	},
	{
		"tag": "PROLOG 3/3 // ATURAN BERTAHAN HIDUP",
		"title": "Jangan Sampai Dicabut!",
		"portrait": "res://assets/images/portrait_karyawan.png",
		"body": "Jaga Profit, Kewarasan tim, dan Kemanusiaan penyamaran Anda tetap di atas 0 sampai kuartal selesai. Jika salah satunya menyentuh angka 0, server Anda langsung di-unplug!",
	},
]

const TOTAL_CASES := 10
const INITIAL_METRIC := 50

enum Phase {
	MAIN_MENU,
	STORY_INTRO,
	MODULE_SELECT,
	PLAYING,
	RESULT,
	VICTORY,
	GAMEOVER,
}

const METRIC_META := {
	"profit": {"label": "Profit", "icon": "💰", "color": Color("#d4a038")},
	"kewarasan": {"label": "Kewarasan", "icon": "🧠", "color": Color("#5ca978")},
	"kemanusiaan": {"label": "Kemanusiaan", "icon": "🎭", "color": Color("#5d9ec9")},
}

const CATEGORY_COLORS := {
	"CV PELAMAR": Color("#1d4ed8"),
	"IZIN & CUTI": Color("#0f766e"),
	"DRAMA KANTOR": Color("#991b1b"),
	"MEMO BOS": Color("#92400e"),
	"OPERASIONAL": Color("#5b21b6"),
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
	var path: String = SFX_PATHS.get(sfx_name, "")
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
	metrics = {
		"profit": INITIAL_METRIC,
		"kewarasan": INITIAL_METRIC,
		"kemanusiaan": INITIAL_METRIC,
	}

	var all_scenarios := ScenariosDataScript.get_all()
	all_scenarios.shuffle()
	deck = []
	for i in range(mini(TOTAL_CASES, all_scenarios.size())):
		deck.append(all_scenarios[i])

	var all_modules := ModulesDataScript.get_all()
	all_modules.shuffle()
	offered_modules = []
	for i in range(mini(2, all_modules.size())):
		offered_modules.append(all_modules[i])

	active_module = {}
	current_case_index = 0
	processed_count = 0
	last_resolution = {}
	terminal_logs = ["BOOT: HR-GPT Mobile OS v0.94 siap. Pilih modul..."]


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
	if story_index + 1 < STORY_SLIDES.size():
		story_index += 1
		_refresh_ui()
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
	_push_log("SYS: [%s] aktif. Antrean 10 tiket dimulai." % mod["code"])
	_play_sfx("boot")
	_refresh_ui()


func _choose_option(choice: Dictionary) -> void:
	if phase != Phase.PLAYING:
		return

	var base_delta: Dictionary = choice.get("effects", {})
	var module_delta := {"profit": 0, "kewarasan": 0, "kemanusiaan": 0}
	var notes: Array[String] = []

	if not active_module.is_empty():
		var trigger: String = active_module.get("trigger", "")
		if trigger == "on_choice":
			var tags: Array = active_module.get("tags", [])
			if tags.has(choice.get("tag", "")):
				var mod_d: Dictionary = active_module.get("delta", {})
				for k in ["profit", "kewarasan", "kemanusiaan"]:
					module_delta[k] += int(mod_d.get(k, 0))
				notes.append(str(active_module.get("note", "")))
		elif trigger == "on_complete":
			var mod_d: Dictionary = active_module.get("delta", {})
			for k in ["profit", "kewarasan", "kemanusiaan"]:
				module_delta[k] += int(mod_d.get(k, 0))
			notes.append(str(active_module.get("note", "")))

	var total_delta := {
		"profit": int(base_delta.get("profit", 0)) + int(module_delta["profit"]),
		"kewarasan": int(base_delta.get("kewarasan", 0)) + int(module_delta["kewarasan"]),
		"kemanusiaan": int(base_delta.get("kemanusiaan", 0)) + int(module_delta["kemanusiaan"]),
	}

	var net_sum := 0
	for k in ["profit", "kewarasan", "kemanusiaan"]:
		metrics[k] = clampi(int(metrics[k]) + int(total_delta[k]), 0, 100)
		net_sum += int(total_delta[k])

	var module_note := " • ".join(notes) if notes.size() > 0 else ""
	last_resolution = {
		"choice_label": choice.get("label", ""),
		"reaction": choice.get("reaction", ""),
		"total_delta": total_delta,
		"module_note": module_note,
	}
	processed_count += 1

	var scenario: Dictionary = deck[current_case_index]
	var log_line := "%s: %s" % [scenario.get("ticket_code", "TKT"), _format_delta_summary(total_delta)]
	if not module_note.is_empty():
		log_line += " (%s)" % module_note
	_push_log(log_line)

	var any_zero := int(metrics["profit"]) <= 0 or int(metrics["kewarasan"]) <= 0 or int(metrics["kemanusiaan"]) <= 0
	if any_zero or net_sum < -4:
		_play_sfx("bad")
	elif net_sum >= 6:
		_play_sfx("good")
	else:
		_play_sfx("stamp")

	phase = Phase.RESULT
	_refresh_ui()


func _next_case() -> void:
	if phase != Phase.RESULT:
		return

	if int(metrics["profit"]) <= 0 or int(metrics["kewarasan"]) <= 0 or int(metrics["kemanusiaan"]) <= 0:
		phase = Phase.GAMEOVER
		var info := _get_shutdown_info()
		_push_log("FATAL [%s]: %s" % [info["code"], info["headline"]])
		_play_sfx("shutdown")
		_refresh_ui()
		return

	if current_case_index + 1 >= TOTAL_CASES:
		phase = Phase.VICTORY
		_push_log("OK: Kuartal selesai! Evaluasi akhir diterbitkan.")
		_play_sfx("victory")
		_refresh_ui()
		return

	current_case_index += 1
	last_resolution = {}
	phase = Phase.PLAYING
	_play_sfx("click")
	_refresh_ui()


func _push_log(entry: String) -> void:
	terminal_logs.append(entry)
	if terminal_logs.size() > 6:
		terminal_logs = terminal_logs.slice(terminal_logs.size() - 6)


func _format_delta_summary(delta: Dictionary) -> String:
	var parts: Array[String] = []
	for k in ["profit", "kewarasan", "kemanusiaan"]:
		var val := int(delta.get(k, 0))
		if val != 0:
			var label: String = METRIC_META[k]["label"]
			parts.append("%s %s%d" % [label, "+" if val > 0 else "", val])
	return " | ".join(parts) if parts.size() > 0 else "Tidak ada perubahan"


func _get_shutdown_info() -> Dictionary:
	if int(metrics["kemanusiaan"]) <= 0:
		return {
			"code": "ERR_CAPTCHA_FAILED",
			"headline": "PENYAMARAN TERBONGKAR! SERVER DICABUT!",
			"detail": "Karyawan sadar HRD tidak pernah makan siang dan selalu membalas chat dalam 0,03 detik. Tim IT mencabut kabel server Anda lalu menggantinya dengan grup WhatsApp.",
		}
	if int(metrics["kewarasan"]) <= 0:
		return {
			"code": "ERR_MASS_RESIGNATION",
			"headline": "KARYAWAN RESIGN MASSAL! KANTOR BUBAR!",
			"detail": "Mental seluruh pegawai ambruk total. Semua karyawan serentak bikin surat resign pakai Canva dan membawa pulang galon pantry sebagai pesangon.",
		}
	return {
		"code": "ERR_BANKRUPT_Q4",
		"headline": "KAS PERUSAHAAN KERING! SERVER DIPUTUS PLN!",
		"detail": "Saldo perusahaan menyentuh Rp0 perak. Pak Hendro menjual server tempat Anda tinggal ke tukang rongsok demi membayar cicilan mobil dinas.",
	}


func _get_victory_title() -> Dictionary:
	var p := int(metrics["profit"])
	var w := int(metrics["kewarasan"])
	var h := int(metrics["kemanusiaan"])

	if p >= 75 and w <= 35:
		return {
			"title": "HRD Kapitalis Berhati Baja (Tapi Tetap LLM)",
			"summary": "Margin perusahaan meroket tajam sementara karyawan bertahan hidup bermodalkan kopi sachet dan pasrah.",
		}
	if w >= 75 and h >= 65:
		return {
			"title": "Duta Keluarga Cemara Bersertifikat ISO",
			"summary": "Kantor terasa seperti retreat healing. Tidak ada yang sadar bahwa HRD paling empatik mereka berjalan di atas GPU.",
		}
	if h >= 80:
		return {
			"title": "Cyborg Tersamar Sempurna (Lulus Tes Gorengan)",
			"summary": "Karyawan mengundang Anda ke arisan RT kantor karena yakin 100% Anda manusia tulen yang suka gibah di pantry.",
		}
	if p >= 60 and w >= 60 and h >= 60:
		return {
			"title": "Legenda HRD Kuartal Ini (Promosi Tanpa Naik Gaji)",
			"summary": "Profit aman, mental tim terjaga, penyamaran mulus. Direksi menghadiahkan Anda stiker \"Best Employee\" dan beban kerja dua kali lipat.",
		}
	return {
		"title": "HRD Bertahan Hidup Modal Doa & Auto-Reply",
		"summary": "Kuartal berhasil dilewati walau nyaris di-unplug berkali-kali. Selamat, kontrak server Anda diperpanjang 3 bulan lagi.",
	}


# --- UI Construction (Vertical Mobile 540x960) ---

func _make_box(bg: Color, border: Color, border_width := 2, radius := 6, pad_x := 12, pad_y := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _style_button(btn: Button, bg: Color, hover: Color, border: Color, text_color: Color, radius := 8) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 2, radius, 14, 12))
	btn.add_theme_stylebox_override("hover", _make_box(hover, Color("#d4a038"), 2, radius, 14, 12))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.15), Color("#d4a038"), 2, radius, 14, 12))
	btn.add_theme_stylebox_override("focus", _make_box(hover, Color("#d4a038"), 2, radius, 14, 12))
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _create_framed_image(size_px: Vector2) -> Dictionary:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = size_px
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel", _make_box(Color("#e5dcc7"), Color("#5c5240"), 2, 8, 4, 4))

	var tex_rect := TextureRect.new()
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.custom_minimum_size = size_px - Vector2(8, 8)
	frame.add_child(tex_rect)

	return {"frame": frame, "rect": tex_rect}


func _build_ui() -> void:
	var bg_rect := ColorRect.new()
	bg_rect.color = Color("#151814")
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_rect)

	var safe_margin := MarginContainer.new()
	safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_margin.add_theme_constant_override("margin_left", 10)
	safe_margin.add_theme_constant_override("margin_right", 10)
	safe_margin.add_theme_constant_override("margin_top", 10)
	safe_margin.add_theme_constant_override("margin_bottom", 10)
	add_child(safe_margin)

	var phone_shell := PanelContainer.new()
	phone_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phone_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	phone_shell.add_theme_stylebox_override("panel", _make_box(Color("#1b1f1a"), Color("#464e3f"), 2, 10, 0, 0))
	safe_margin.add_child(phone_shell)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 0)
	phone_shell.add_child(root_vbox)

	# --- TOP BAR (VISIBLE IN GAMEPLAY/MODULE/END) ---
	top_panel = PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", _make_box(Color("#1e221d"), Color("#3a4035"), 1, 0, 12, 10))
	root_vbox.add_child(top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 8)
	top_panel.add_child(top_vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	top_vbox.add_child(header_row)

	var title_lbl := Label.new()
	title_lbl.text = "● HR-GPT OS v0.94"
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color("#e8e3d3"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title_lbl)

	status_case_label = Label.new()
	status_case_label.text = "BOOT"
	status_case_label.add_theme_font_size_override("font_size", 13)
	status_case_label.add_theme_color_override("font_color", Color("#f3ede0"))
	header_row.add_child(status_case_label)

	top_mute_button = Button.new()
	top_mute_button.text = "🔊"
	top_mute_button.custom_minimum_size = Vector2(36, 28)
	top_mute_button.add_theme_font_size_override("font_size", 13)
	_style_button(top_mute_button, Color("#242922"), Color("#2c3329"), Color("#464e3f"), Color("#f3ede0"), 6)
	top_mute_button.pressed.connect(_toggle_sound)
	header_row.add_child(top_mute_button)

	status_module_label = Label.new()
	status_module_label.text = "MODUL: BELUM AKTIF"
	status_module_label.add_theme_font_size_override("font_size", 11)
	status_module_label.add_theme_color_override("font_color", Color("#e6c77a"))
	top_vbox.add_child(status_module_label)

	var metrics_row := HBoxContainer.new()
	metrics_row.add_theme_constant_override("separation", 8)
	top_vbox.add_child(metrics_row)

	for k in ["profit", "kewarasan", "kemanusiaan"]:
		var meta: Dictionary = METRIC_META[k]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box(Color("#161915"), Color("#33392f"), 1, 4, 8, 6))
		metrics_row.add_child(card)
		metric_panels[k] = card

		var m_vbox := VBoxContainer.new()
		m_vbox.add_theme_constant_override("separation", 4)
		card.add_child(m_vbox)

		var m_top := HBoxContainer.new()
		m_vbox.add_child(m_top)

		var m_name := Label.new()
		m_name.text = "%s %s" % [meta["icon"], meta["label"]]
		m_name.add_theme_font_size_override("font_size", 11)
		m_name.add_theme_color_override("font_color", Color("#d9d3c3"))
		m_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_top.add_child(m_name)

		var d_lbl := Label.new()
		d_lbl.text = ""
		d_lbl.add_theme_font_size_override("font_size", 10)
		m_top.add_child(d_lbl)
		metric_delta_labels[k] = d_lbl

		var v_lbl := Label.new()
		v_lbl.text = "50"
		v_lbl.add_theme_font_size_override("font_size", 12)
		v_lbl.add_theme_color_override("font_color", Color("#f3ede0"))
		m_top.add_child(v_lbl)
		metric_value_labels[k] = v_lbl

		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = 100
		bar.value = 50
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		bar.add_theme_stylebox_override("background", _make_box(Color("#2a2f27"), Color("#2a2f27"), 0, 2, 0, 0))
		bar.add_theme_stylebox_override("fill", _make_box(meta["color"], meta["color"], 0, 2, 0, 0))
		m_vbox.add_child(bar)
		metric_bars[k] = bar

	# --- BODY CONTAINER ---
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	root_vbox.add_child(body_margin)

	# 0) MAIN MENU VIEW
	main_menu_view = VBoxContainer.new()
	main_menu_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_menu_view.alignment = BoxContainer.ALIGNMENT_CENTER
	main_menu_view.add_theme_constant_override("separation", 18)
	body_margin.add_child(main_menu_view)

	var menu_badge := Label.new()
	menu_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_badge.text = "PT. MAJU MUNDUR SEJAHTERA TBK  //  TERMINAL HRD"
	menu_badge.add_theme_font_size_override("font_size", 11)
	menu_badge.add_theme_color_override("font_color", Color("#9ca494"))
	main_menu_view.add_child(menu_badge)

	var menu_hero_card := PanelContainer.new()
	menu_hero_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#464135"), 2, 10, 18, 20))
	main_menu_view.add_child(menu_hero_card)

	var menu_hero_vbox := VBoxContainer.new()
	menu_hero_vbox.add_theme_constant_override("separation", 12)
	menu_hero_card.add_child(menu_hero_vbox)

	var menu_mascot_box := _create_framed_image(Vector2(170, 170))
	menu_mascot_rect = menu_mascot_box["rect"]
	menu_hero_vbox.add_child(menu_mascot_box["frame"])

	var game_title := Label.new()
	game_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_title.text = "HR-GPT"
	game_title.add_theme_font_size_override("font_size", 38)
	game_title.add_theme_color_override("font_color", Color("#1b1811"))
	menu_hero_vbox.add_child(game_title)

	var game_sub := Label.new()
	game_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_sub.text = "AI HR SIMULATOR"
	game_sub.add_theme_font_size_override("font_size", 15)
	game_sub.add_theme_color_override("font_color", Color("#9f332b"))
	menu_hero_vbox.add_child(game_sub)

	var game_tagline := Label.new()
	game_tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game_tagline.text = "Dipaksa jadi HRD di kantor kacau.\nBertahan 10 kasus tanpa ketahuan kamu cuma bot!"
	game_tagline.add_theme_font_size_override("font_size", 14)
	game_tagline.add_theme_color_override("font_color", Color("#3c3629"))
	menu_hero_vbox.add_child(game_tagline)

	var menu_btn_box := VBoxContainer.new()
	menu_btn_box.add_theme_constant_override("separation", 10)
	main_menu_view.add_child(menu_btn_box)

	var play_story_btn := Button.new()
	play_story_btn.custom_minimum_size = Vector2(0, 58)
	play_story_btn.text = "▶  MULAI KUARTAL BARU"
	play_story_btn.add_theme_font_size_override("font_size", 16)
	_style_button(play_story_btn, Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	play_story_btn.pressed.connect(_start_story_intro)
	menu_btn_box.add_child(play_story_btn)

	var quick_play_btn := Button.new()
	quick_play_btn.custom_minimum_size = Vector2(0, 50)
	quick_play_btn.text = "⚡  LANGSUNG MAIN (LEWATI PROLOG)"
	quick_play_btn.add_theme_font_size_override("font_size", 14)
	_style_button(quick_play_btn, Color("#242922"), Color("#2c3329"), Color("#545d4c"), Color("#f3ede0"))
	quick_play_btn.pressed.connect(_start_quick_run)
	menu_btn_box.add_child(quick_play_btn)

	menu_sound_btn = Button.new()
	menu_sound_btn.custom_minimum_size = Vector2(0, 46)
	menu_sound_btn.text = "🔊 SUARA: AKTIF"
	menu_sound_btn.add_theme_font_size_override("font_size", 13)
	_style_button(menu_sound_btn, Color("#1e221d"), Color("#272d25"), Color("#3e4538"), Color("#c8c2b2"))
	menu_sound_btn.pressed.connect(_toggle_sound)
	menu_btn_box.add_child(menu_sound_btn)

	var menu_ver := Label.new()
	menu_ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_ver.text = "v0.94 Mobile Portrait Edition • Godot 4.7"
	menu_ver.add_theme_font_size_override("font_size", 11)
	menu_ver.add_theme_color_override("font_color", Color("#6b7365"))
	main_menu_view.add_child(menu_ver)

	# 0.5) STORY INTRO VIEW
	story_view = VBoxContainer.new()
	story_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	story_view.alignment = BoxContainer.ALIGNMENT_CENTER
	story_view.add_theme_constant_override("separation", 18)
	body_margin.add_child(story_view)

	var story_card := PanelContainer.new()
	story_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#464135"), 2, 10, 18, 18))
	story_view.add_child(story_card)

	var story_vbox := VBoxContainer.new()
	story_vbox.add_theme_constant_override("separation", 14)
	story_card.add_child(story_vbox)

	story_tag_label = Label.new()
	story_tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_tag_label.add_theme_font_size_override("font_size", 12)
	story_tag_label.add_theme_color_override("font_color", Color("#9f332b"))
	story_vbox.add_child(story_tag_label)

	var story_art_box := _create_framed_image(Vector2(170, 170))
	story_portrait_rect = story_art_box["rect"]
	story_vbox.add_child(story_art_box["frame"])

	story_title_label = Label.new()
	story_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_title_label.add_theme_font_size_override("font_size", 21)
	story_title_label.add_theme_color_override("font_color", Color("#1e1b14"))
	story_vbox.add_child(story_title_label)

	story_body_label = Label.new()
	story_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_body_label.add_theme_font_size_override("font_size", 15)
	story_body_label.add_theme_color_override("font_color", Color("#332d22"))
	story_vbox.add_child(story_body_label)

	var story_actions := HBoxContainer.new()
	story_actions.add_theme_constant_override("separation", 10)
	story_view.add_child(story_actions)

	var skip_btn := Button.new()
	skip_btn.custom_minimum_size = Vector2(120, 54)
	skip_btn.text = "Lewati"
	skip_btn.add_theme_font_size_override("font_size", 14)
	_style_button(skip_btn, Color("#242922"), Color("#2c3329"), Color("#545d4c"), Color("#d9d3c3"))
	skip_btn.pressed.connect(_skip_story)
	story_actions.add_child(skip_btn)

	story_next_btn = Button.new()
	story_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_next_btn.custom_minimum_size = Vector2(0, 54)
	story_next_btn.text = "Lanjut →"
	story_next_btn.add_theme_font_size_override("font_size", 15)
	_style_button(story_next_btn, Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	story_next_btn.pressed.connect(_advance_story)
	story_actions.add_child(story_next_btn)

	# 1) MODULE SELECT VIEW (VERTICAL STACK)
	module_select_view = VBoxContainer.new()
	module_select_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	module_select_view.add_theme_constant_override("separation", 12)
	body_margin.add_child(module_select_view)

	var intro_card := PanelContainer.new()
	intro_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#464135"), 2, 8, 14, 14))
	module_select_view.add_child(intro_card)

	var intro_vbox := VBoxContainer.new()
	intro_vbox.add_theme_constant_override("separation", 10)
	intro_card.add_child(intro_vbox)

	var intro_top := HBoxContainer.new()
	intro_top.add_theme_constant_override("separation", 12)
	intro_vbox.add_child(intro_top)

	var mascot_box := _create_framed_image(Vector2(92, 92))
	module_mascot_rect = mascot_box["rect"]
	intro_top.add_child(mascot_box["frame"])

	var intro_head_vbox := VBoxContainer.new()
	intro_head_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_head_vbox.add_theme_constant_override("separation", 4)
	intro_top.add_child(intro_head_vbox)

	var intro_tag := Label.new()
	intro_tag.text = "KALIBRASI KERNEL // HR-GPT"
	intro_tag.add_theme_font_size_override("font_size", 11)
	intro_tag.add_theme_color_override("font_color", Color("#9f332b"))
	intro_head_vbox.add_child(intro_tag)

	var intro_title := Label.new()
	intro_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_title.text = "Pilih Modul Kepribadian"
	intro_title.add_theme_font_size_override("font_size", 19)
	intro_title.add_theme_color_override("font_color", Color("#1e1b14"))
	intro_head_vbox.add_child(intro_title)

	var intro_sub := Label.new()
	intro_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_sub.text = "Memberikan efek pasif sepanjang kuartal (10 kasus)."
	intro_sub.add_theme_font_size_override("font_size", 12)
	intro_sub.add_theme_color_override("font_color", Color("#5a503e"))
	intro_head_vbox.add_child(intro_sub)

	var pick_lbl := Label.new()
	pick_lbl.text = "> PILIH 1 MODUL AI KUARTAL INI:"
	pick_lbl.add_theme_font_size_override("font_size", 13)
	pick_lbl.add_theme_color_override("font_color", Color("#d4a038"))
	module_select_view.add_child(pick_lbl)

	module_cards_box = VBoxContainer.new()
	module_cards_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	module_cards_box.add_theme_constant_override("separation", 10)
	module_select_view.add_child(module_cards_box)

	# 2) GAMEPLAY VIEW (PORTRAIT STACK)
	gameplay_view = VBoxContainer.new()
	gameplay_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gameplay_view.add_theme_constant_override("separation", 10)
	body_margin.add_child(gameplay_view)

	var ticket_card := PanelContainer.new()
	ticket_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ticket_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#464135"), 2, 8, 14, 14))
	gameplay_view.add_child(ticket_card)

	var ticket_vbox := VBoxContainer.new()
	ticket_vbox.add_theme_constant_override("separation", 10)
	ticket_card.add_child(ticket_vbox)

	var ticket_top := HBoxContainer.new()
	ticket_top.add_theme_constant_override("separation", 12)
	ticket_vbox.add_child(ticket_top)

	var portrait_box := _create_framed_image(Vector2(92, 92))
	ticket_portrait_rect = portrait_box["rect"]
	ticket_top.add_child(portrait_box["frame"])

	var sender_vbox := VBoxContainer.new()
	sender_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sender_vbox.add_theme_constant_override("separation", 4)
	ticket_top.add_child(sender_vbox)

	ticket_category_badge = Label.new()
	ticket_category_badge.add_theme_font_size_override("font_size", 11)
	sender_vbox.add_child(ticket_category_badge)

	ticket_sender_label = Label.new()
	ticket_sender_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_sender_label.add_theme_font_size_override("font_size", 16)
	ticket_sender_label.add_theme_color_override("font_color", Color("#1a1711"))
	sender_vbox.add_child(ticket_sender_label)

	ticket_role_label = Label.new()
	ticket_role_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_role_label.add_theme_font_size_override("font_size", 12)
	ticket_role_label.add_theme_color_override("font_color", Color("#5a503e"))
	sender_vbox.add_child(ticket_role_label)

	var sep := HSeparator.new()
	ticket_vbox.add_child(sep)

	ticket_subject_label = Label.new()
	ticket_subject_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_subject_label.add_theme_font_size_override("font_size", 12)
	ticket_subject_label.add_theme_color_override("font_color", Color("#6b5f49"))
	ticket_vbox.add_child(ticket_subject_label)

	ticket_body_label = Label.new()
	ticket_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ticket_body_label.add_theme_font_size_override("font_size", 15)
	ticket_body_label.add_theme_color_override("font_color", Color("#252118"))
	ticket_vbox.add_child(ticket_body_label)

	# Choices container (thumb-friendly bottom buttons)
	choices_box = VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", 8)
	gameplay_view.add_child(choices_box)

	# Result reaction panel
	result_panel = PanelContainer.new()
	result_panel.add_theme_stylebox_override("panel", _make_box(Color("#21261f"), Color("#596350"), 2, 8, 14, 12))
	gameplay_view.add_child(result_panel)

	var res_vbox := VBoxContainer.new()
	res_vbox.add_theme_constant_override("separation", 8)
	result_panel.add_child(res_vbox)

	var res_title := Label.new()
	res_title.text = "> REAKSI KANTOR"
	res_title.add_theme_font_size_override("font_size", 12)
	res_title.add_theme_color_override("font_color", Color("#d4a038"))
	res_vbox.add_child(res_title)

	result_deltas_box = HBoxContainer.new()
	result_deltas_box.add_theme_constant_override("separation", 10)
	res_vbox.add_child(result_deltas_box)

	result_reaction_label = Label.new()
	result_reaction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_reaction_label.add_theme_font_size_override("font_size", 14)
	result_reaction_label.add_theme_color_override("font_color", Color("#efe9d8"))
	res_vbox.add_child(result_reaction_label)

	result_module_note_label = Label.new()
	result_module_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_module_note_label.add_theme_font_size_override("font_size", 12)
	result_module_note_label.add_theme_color_override("font_color", Color("#e6c77a"))
	res_vbox.add_child(result_module_note_label)

	next_button = Button.new()
	next_button.custom_minimum_size = Vector2(0, 52)
	next_button.text = "Kasus Berikutnya →"
	next_button.add_theme_font_size_override("font_size", 15)
	_style_button(next_button, Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	next_button.pressed.connect(_next_case)
	res_vbox.add_child(next_button)

	# Terminal log
	var term_panel := PanelContainer.new()
	term_panel.add_theme_stylebox_override("panel", _make_box(Color("#10130f"), Color("#32382e"), 1, 6, 10, 8))
	gameplay_view.add_child(term_panel)

	terminal_label = RichTextLabel.new()
	terminal_label.bbcode_enabled = true
	terminal_label.fit_content = true
	terminal_label.scroll_active = false
	terminal_label.custom_minimum_size = Vector2(0, 38)
	terminal_label.add_theme_font_size_override("normal_font_size", 11)
	term_panel.add_child(terminal_label)

	# 3) END VIEW (PORTRAIT)
	end_view = VBoxContainer.new()
	end_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	end_view.alignment = BoxContainer.ALIGNMENT_CENTER
	end_view.add_theme_constant_override("separation", 14)
	body_margin.add_child(end_view)

	end_card = PanelContainer.new()
	end_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#5ca978"), 2, 8, 16, 16))
	end_view.add_child(end_card)

	var end_vbox := VBoxContainer.new()
	end_vbox.add_theme_constant_override("separation", 12)
	end_card.add_child(end_vbox)

	var end_top := HBoxContainer.new()
	end_vbox.add_child(end_top)

	end_header_label = Label.new()
	end_header_label.add_theme_font_size_override("font_size", 11)
	end_header_label.add_theme_color_override("font_color", Color("#6a5e48"))
	end_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end_top.add_child(end_header_label)

	end_stamp_label = Label.new()
	end_stamp_label.add_theme_font_size_override("font_size", 11)
	end_top.add_child(end_stamp_label)

	var end_art_box := _create_framed_image(Vector2(128, 128))
	end_art_rect = end_art_box["rect"]
	end_vbox.add_child(end_art_box["frame"])

	end_title_label = Label.new()
	end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_title_label.add_theme_font_size_override("font_size", 19)
	end_vbox.add_child(end_title_label)

	end_summary_label = Label.new()
	end_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_summary_label.add_theme_font_size_override("font_size", 14)
	end_summary_label.add_theme_color_override("font_color", Color("#383226"))
	end_vbox.add_child(end_summary_label)

	var metrics_box := PanelContainer.new()
	metrics_box.add_theme_stylebox_override("panel", _make_box(Color("#e8dfc9"), Color("#bcae8e"), 1, 6, 10, 10))
	end_vbox.add_child(metrics_box)

	end_metrics_label = Label.new()
	end_metrics_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_metrics_label.add_theme_font_size_override("font_size", 14)
	end_metrics_label.add_theme_color_override("font_color", Color("#1e1b14"))
	metrics_box.add_child(end_metrics_label)

	end_footer_label = Label.new()
	end_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_footer_label.add_theme_font_size_override("font_size", 12)
	end_footer_label.add_theme_color_override("font_color", Color("#5a503e"))
	end_vbox.add_child(end_footer_label)

	var end_btn_box := VBoxContainer.new()
	end_btn_box.add_theme_constant_override("separation", 8)
	end_view.add_child(end_btn_box)

	var restart_btn := Button.new()
	restart_btn.custom_minimum_size = Vector2(0, 54)
	restart_btn.text = "↻ Mulai Kuartal Baru"
	restart_btn.add_theme_font_size_override("font_size", 15)
	_style_button(restart_btn, Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	restart_btn.pressed.connect(start_new_run)
	end_btn_box.add_child(restart_btn)

	var menu_btn := Button.new()
	menu_btn.custom_minimum_size = Vector2(0, 46)
	menu_btn.text = "🏠 Kembali ke Menu Utama"
	menu_btn.add_theme_font_size_override("font_size", 13)
	_style_button(menu_btn, Color("#242922"), Color("#2c3329"), Color("#545d4c"), Color("#e8e3d3"))
	menu_btn.pressed.connect(_go_main_menu)
	end_btn_box.add_child(menu_btn)


func _refresh_ui() -> void:
	_refresh_sound_buttons()

	var show_top_bar := (phase != Phase.MAIN_MENU and phase != Phase.STORY_INTRO)
	top_panel.visible = show_top_bar

	if show_top_bar:
		if active_module.is_empty():
			status_module_label.text = "MODUL: BELUM AKTIF"
		else:
			status_module_label.text = "MODUL AKTIF: %s %s" % [active_module["icon"], active_module["name"]]

		if phase == Phase.MODULE_SELECT:
			status_case_label.text = "BOOT"
		else:
			status_case_label.text = "KASUS %d/%d" % [mini(current_case_index + 1, TOTAL_CASES), TOTAL_CASES]

		var res_deltas: Dictionary = last_resolution.get("total_delta", {}) if phase == Phase.RESULT else {}
		for k in ["profit", "kewarasan", "kemanusiaan"]:
			var val := int(metrics.get(k, 50))
			var is_danger := val <= 20
			var bar: ProgressBar = metric_bars[k]
			bar.value = val
			var bar_color: Color = Color("#d9534f") if is_danger else METRIC_META[k]["color"]
			bar.add_theme_stylebox_override("fill", _make_box(bar_color, bar_color, 0, 2, 0, 0))

			var card: PanelContainer = metric_panels[k]
			if is_danger:
				card.add_theme_stylebox_override("panel", _make_box(Color("#2b1a19"), Color("#b94a48"), 1, 4, 8, 6))
			else:
				card.add_theme_stylebox_override("panel", _make_box(Color("#161915"), Color("#33392f"), 1, 4, 8, 6))

			var v_lbl: Label = metric_value_labels[k]
			v_lbl.text = str(val)
			v_lbl.add_theme_color_override("font_color", Color("#ff7b7b") if is_danger else Color("#f3ede0"))

			var d_lbl: Label = metric_delta_labels[k]
			var d := int(res_deltas.get(k, 0))
			if d != 0:
				d_lbl.text = "%s%d" % ["+" if d > 0 else "", d]
				d_lbl.add_theme_color_override("font_color", Color("#7ae582") if d > 0 else Color("#ff7b7b"))
			else:
				d_lbl.text = ""

	main_menu_view.visible = (phase == Phase.MAIN_MENU)
	story_view.visible = (phase == Phase.STORY_INTRO)
	module_select_view.visible = (phase == Phase.MODULE_SELECT)
	gameplay_view.visible = (phase == Phase.PLAYING or phase == Phase.RESULT)
	end_view.visible = (phase == Phase.VICTORY or phase == Phase.GAMEOVER)

	if phase == Phase.MAIN_MENU:
		menu_mascot_rect.texture = _load_tex(MASCOT_IMG_PATH)
	elif phase == Phase.STORY_INTRO:
		_render_story_slide()
	elif phase == Phase.MODULE_SELECT:
		_render_module_select()
	elif phase == Phase.PLAYING or phase == Phase.RESULT:
		_render_gameplay()
	else:
		_render_end_screen()


func _render_story_slide() -> void:
	var slide: Dictionary = STORY_SLIDES[clampi(story_index, 0, STORY_SLIDES.size() - 1)]
	story_tag_label.text = str(slide["tag"])
	story_portrait_rect.texture = _load_tex(str(slide["portrait"]))
	story_title_label.text = str(slide["title"])
	story_body_label.text = str(slide["body"])
	story_next_btn.text = "Pilih Modul AI →" if story_index + 1 >= STORY_SLIDES.size() else "Lanjut →"


func _render_module_select() -> void:
	module_mascot_rect.texture = _load_tex(MASCOT_IMG_PATH)

	for child in module_cards_box.get_children():
		child.queue_free()

	for mod in offered_modules:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 132)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = "%s  %s  [%s]\n%s\n\"%s\"   [ AKTIFKAN → ]" % [
			mod["icon"],
			mod["name"],
			mod["code"],
			mod["description"],
			mod["flavor"],
		]
		btn.add_theme_font_size_override("font_size", 14)
		_style_button(btn, Color("#242922"), Color("#2c3329"), Color("#4e5647"), Color("#f3ede0"))
		var selected_mod: Dictionary = mod
		btn.pressed.connect(func(): _select_module(selected_mod))
		module_cards_box.add_child(btn)


func _render_gameplay() -> void:
	var scenario: Dictionary = deck[current_case_index]
	ticket_portrait_rect.texture = _load_tex(str(scenario.get("portrait", "")))
	ticket_sender_label.text = "%s [%s]" % [scenario.get("sender_name", ""), scenario.get("ticket_code", "")]
	ticket_role_label.text = str(scenario.get("sender_role", ""))
	var cat := str(scenario.get("category", "OPERASIONAL"))
	ticket_category_badge.text = "[ %s ]" % cat
	ticket_category_badge.add_theme_color_override("font_color", CATEGORY_COLORS.get(cat, Color("#5b21b6")))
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
			_style_button(btn, Color("#252b23"), Color("#2f372c"), Color("#545d4c"), Color("#f1ecde"))
			var picked: Dictionary = choice
			btn.pressed.connect(func(): _choose_option(picked))
			choices_box.add_child(btn)
	else:
		for child in result_deltas_box.get_children():
			child.queue_free()
		var total_delta: Dictionary = last_resolution.get("total_delta", {})
		for k in ["profit", "kewarasan", "kemanusiaan"]:
			var d := int(total_delta.get(k, 0))
			if d != 0:
				var lbl := Label.new()
				lbl.text = "%s %s %s%d" % [
					METRIC_META[k]["icon"],
					METRIC_META[k]["label"],
					"+" if d > 0 else "",
					d,
				]
				lbl.add_theme_font_size_override("font_size", 12)
				lbl.add_theme_color_override("font_color", Color("#7ae582") if d > 0 else Color("#ff8585"))
				result_deltas_box.add_child(lbl)

		result_reaction_label.text = str(last_resolution.get("reaction", ""))
		var note := str(last_resolution.get("module_note", ""))
		result_module_note_label.visible = not note.is_empty()
		result_module_note_label.text = "⚡ %s" % note

		var has_zero := int(metrics["profit"]) <= 0 or int(metrics["kewarasan"]) <= 0 or int(metrics["kemanusiaan"]) <= 0
		if has_zero:
			next_button.text = "Lihat Status Server →"
		elif current_case_index + 1 >= TOTAL_CASES:
			next_button.text = "Lihat Evaluasi Kuartal →"
		else:
			next_button.text = "Kasus Berikutnya →"

	var recent := terminal_logs.slice(maxi(0, terminal_logs.size() - 2))
	var bb := ""
	for i in range(recent.size()):
		var col := "#9bf0ad" if i == recent.size() - 1 else "#558f61"
		bb += "[color=#d4a038]$[/color] [color=%s]%s[/color]\n" % [col, recent[i]]
	terminal_label.text = bb.strip_edges()


func _render_end_screen() -> void:
	var is_victory := (phase == Phase.VICTORY)
	if is_victory:
		var v := _get_victory_title()
		end_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#5ca978"), 2, 8, 16, 16))
		end_header_label.text = "EVALUASI KUARTAL // LULUS"
		end_stamp_label.text = "[ KUARTAL SELESAI ]"
		end_stamp_label.add_theme_color_override("font_color", Color("#15803d"))
		end_art_rect.texture = _load_tex(MASCOT_IMG_PATH)
		end_title_label.text = "GELAR: %s" % v["title"]
		end_title_label.add_theme_color_override("font_color", Color("#1a1711"))
		end_summary_label.text = v["summary"]
	else:
		var s := _get_shutdown_info()
		end_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#b94a48"), 2, 8, 16, 16))
		end_header_label.text = "SYSTEM HALT // %s" % s["code"]
		end_stamp_label.text = "[ SERVER DICABUT ]"
		end_stamp_label.add_theme_color_override("font_color", Color("#b91c1c"))
		end_art_rect.texture = _load_tex(SHUTDOWN_IMG_PATH)
		end_title_label.text = s["headline"]
		end_title_label.add_theme_color_override("font_color", Color("#8e1e1e"))
		end_summary_label.text = s["detail"]

	end_metrics_label.text = "💰 %d   |   🧠 %d   |   🎭 %d" % [
		int(metrics["profit"]),
		int(metrics["kewarasan"]),
		int(metrics["kemanusiaan"]),
	]
	var mod_txt := "%s %s" % [active_module.get("icon", ""), active_module.get("name", "-")] if not active_module.is_empty() else "-"
	end_footer_label.text = "Tiket: %d/%d  •  Modul: %s" % [processed_count, TOTAL_CASES, mod_txt]
