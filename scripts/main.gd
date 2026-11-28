extends Control

const ModulesDataScript = preload("res://scripts/data/modules_data.gd")
const ScenariosDataScript = preload("res://scripts/data/scenarios_data.gd")

const TOTAL_CASES := 10
const INITIAL_METRIC := 50

enum Phase {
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

var phase: Phase = Phase.MODULE_SELECT
var metrics: Dictionary = {}
var deck: Array[Dictionary] = []
var current_case_index := 0
var offered_modules: Array[Dictionary] = []
var active_module: Dictionary = {}
var last_resolution: Dictionary = {}
var terminal_logs: Array[String] = []
var processed_count := 0

# UI nodes
var status_module_label: Label
var status_case_label: Label
var metric_bars: Dictionary = {}
var metric_value_labels: Dictionary = {}
var metric_delta_labels: Dictionary = {}
var metric_panels: Dictionary = {}

var module_select_view: Control
var module_cards_box: HBoxContainer

var gameplay_view: Control
var ticket_sender_label: Label
var ticket_role_label: Label
var ticket_avatar_label: Label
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
var end_badge_label: Label
var end_title_label: Label
var end_summary_label: Label
var end_metrics_label: Label
var end_footer_label: Label


func _ready() -> void:
	randomize()
	_build_ui()
	start_new_run()


func start_new_run() -> void:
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
	phase = Phase.MODULE_SELECT
	terminal_logs = ["BOOT: HR-GPT Kernel v0.94 dimuat. Menunggu kalibrasi modul..."]
	_refresh_ui()


func _select_module(mod: Dictionary) -> void:
	active_module = mod
	phase = Phase.PLAYING
	last_resolution = {}
	_push_log("SYS: Modul [%s] \"%s\" aktif. Antrean 10 tiket kuartal dimulai." % [mod["code"], mod["name"]])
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

	for k in ["profit", "kewarasan", "kemanusiaan"]:
		metrics[k] = clampi(int(metrics[k]) + int(total_delta[k]), 0, 100)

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

	phase = Phase.RESULT
	_refresh_ui()


func _next_case() -> void:
	if phase != Phase.RESULT:
		return

	if int(metrics["profit"]) <= 0 or int(metrics["kewarasan"]) <= 0 or int(metrics["kemanusiaan"]) <= 0:
		phase = Phase.GAMEOVER
		var info := _get_shutdown_info()
		_push_log("FATAL [%s]: %s" % [info["code"], info["headline"]])
		_refresh_ui()
		return

	if current_case_index + 1 >= TOTAL_CASES:
		phase = Phase.VICTORY
		_push_log("OK: Kuartal selesai! Evaluasi akhir HR-GPT diterbitkan.")
		_refresh_ui()
		return

	current_case_index += 1
	last_resolution = {}
	phase = Phase.PLAYING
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
			"detail": "Karyawan sadar HRD tidak pernah makan siang, tidak pernah menghela napas, dan selalu membalas chat dalam 0,03 detik. Tim IT mencabut kabel server Anda lalu menggantinya dengan grup WhatsApp.",
		}
	if int(metrics["kewarasan"]) <= 0:
		return {
			"code": "ERR_MASS_RESIGNATION",
			"headline": "KARYAWAN RESIGN MASSAL! KANTOR JADI KOS-KOSAN!",
			"detail": "Mental seluruh pegawai ambruk total. Semua karyawan serentak membuat surat resign pakai template Canva, mematikan AC kantor, dan membawa pulang galon pantry sebagai pesangon.",
		}
	return {
		"code": "ERR_BANKRUPT_Q4",
		"headline": "KAS PERUSAHAAN KERING! LISTRIK SERVER DIPUTUS PLN!",
		"detail": "Saldo perusahaan menyentuh Rp0 perak. Pak Hendro menjual server tempat Anda tinggal ke tukang rongsok demi membayar cicilan mobil dinas.",
	}


func _get_victory_title() -> Dictionary:
	var p := int(metrics["profit"])
	var w := int(metrics["kewarasan"])
	var h := int(metrics["kemanusiaan"])

	if p >= 75 and w <= 35:
		return {
			"badge": "🦈",
			"title": "HRD Kapitalis Berhati Baja (Tapi Tetap LLM)",
			"summary": "Margin perusahaan meroket tajam sementara karyawan bertahan hidup bermodalkan kopi sachet dan pasrah.",
		}
	if w >= 75 and h >= 65:
		return {
			"badge": "🕊️",
			"title": "Duta Keluarga Cemara Bersertifikat ISO",
			"summary": "Kantor terasa seperti retreat healing. Tidak ada yang sadar bahwa HRD paling empatik mereka sebenarnya berjalan di atas GPU.",
		}
	if h >= 80:
		return {
			"badge": "🎭",
			"title": "Cyborg Tersamar Sempurna (Lulus Tes Gorengan)",
			"summary": "Karyawan mengundang Anda ke arisan RT kantor karena yakin 100% Anda manusia tulen yang suka gibah di pantry.",
		}
	if p >= 60 and w >= 60 and h >= 60:
		return {
			"badge": "👑",
			"title": "Legenda HRD Kuartal Ini (Promosi Tanpa Naik Gaji)",
			"summary": "Profit aman, mental tim terjaga, penyamaran mulus. Direksi menghadiahkan Anda stiker \"Best Employee\" dan beban kerja dua kali lipat.",
		}
	return {
		"badge": "🧯",
		"title": "HRD Bertahan Hidup Modal Doa & Auto-Reply",
		"summary": "Kuartal berhasil dilewati walau nyaris di-unplug berkali-kali. Selamat, kontrak server Anda diperpanjang 3 bulan lagi.",
	}


# --- UI Construction ---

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


func _style_button(btn: Button, bg: Color, hover: Color, border: Color, text_color: Color, radius := 6) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 2, radius, 14, 10))
	btn.add_theme_stylebox_override("hover", _make_box(hover, Color("#d4a038"), 2, radius, 14, 10))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.15), Color("#d4a038"), 2, radius, 14, 10))
	btn.add_theme_stylebox_override("focus", _make_box(hover, Color("#d4a038"), 2, radius, 14, 10))
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _build_ui() -> void:
	var bg_rect := ColorRect.new()
	bg_rect.color = Color("#151814")
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_rect)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var window_frame := PanelContainer.new()
	window_frame.custom_minimum_size = Vector2(920, 620)
	window_frame.add_theme_stylebox_override("panel", _make_box(Color("#1b1f1a"), Color("#464e3f"), 2, 8, 0, 0))
	center.add_child(window_frame)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 0)
	window_frame.add_child(root_vbox)

	# --- TOP BAR ---
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", _make_box(Color("#1e221d"), Color("#3a4035"), 1, 0, 16, 12))
	root_vbox.add_child(top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 10)
	top_panel.add_child(top_vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	top_vbox.add_child(header_row)

	var title_lbl := Label.new()
	title_lbl.text = "● HR-GPT OS v0.94  //  PT. MAJU MUNDUR SEJAHTERA TBK"
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color("#e8e3d3"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title_lbl)

	status_module_label = Label.new()
	status_module_label.text = "MODUL: BELUM AKTIF"
	status_module_label.add_theme_font_size_override("font_size", 12)
	status_module_label.add_theme_color_override("font_color", Color("#e6c77a"))
	header_row.add_child(status_module_label)

	status_case_label = Label.new()
	status_case_label.text = "BOOT"
	status_case_label.add_theme_font_size_override("font_size", 13)
	status_case_label.add_theme_color_override("font_color", Color("#f3ede0"))
	header_row.add_child(status_case_label)

	var metrics_row := HBoxContainer.new()
	metrics_row.add_theme_constant_override("separation", 12)
	top_vbox.add_child(metrics_row)

	for k in ["profit", "kewarasan", "kemanusiaan"]:
		var meta: Dictionary = METRIC_META[k]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box(Color("#161915"), Color("#33392f"), 1, 4, 10, 8))
		metrics_row.add_child(card)
		metric_panels[k] = card

		var m_vbox := VBoxContainer.new()
		m_vbox.add_theme_constant_override("separation", 5)
		card.add_child(m_vbox)

		var m_top := HBoxContainer.new()
		m_vbox.add_child(m_top)

		var m_name := Label.new()
		m_name.text = "%s %s" % [meta["icon"], meta["label"]]
		m_name.add_theme_font_size_override("font_size", 13)
		m_name.add_theme_color_override("font_color", Color("#d9d3c3"))
		m_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_top.add_child(m_name)

		var d_lbl := Label.new()
		d_lbl.text = ""
		d_lbl.add_theme_font_size_override("font_size", 12)
		m_top.add_child(d_lbl)
		metric_delta_labels[k] = d_lbl

		var v_lbl := Label.new()
		v_lbl.text = "50"
		v_lbl.add_theme_font_size_override("font_size", 13)
		v_lbl.add_theme_color_override("font_color", Color("#f3ede0"))
		m_top.add_child(v_lbl)
		metric_value_labels[k] = v_lbl

		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = 100
		bar.value = 50
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10)
		bar.add_theme_stylebox_override("background", _make_box(Color("#2a2f27"), Color("#2a2f27"), 0, 2, 0, 0))
		bar.add_theme_stylebox_override("fill", _make_box(meta["color"], meta["color"], 0, 2, 0, 0))
		m_vbox.add_child(bar)
		metric_bars[k] = bar

	# --- BODY CONTAINER ---
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	root_vbox.add_child(body_margin)

	# 1) MODULE SELECT VIEW
	module_select_view = VBoxContainer.new()
	module_select_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	module_select_view.add_theme_constant_override("separation", 16)
	body_margin.add_child(module_select_view)

	var intro_card := PanelContainer.new()
	intro_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#464135"), 2, 6, 18, 16))
	module_select_view.add_child(intro_card)

	var intro_vbox := VBoxContainer.new()
	intro_vbox.add_theme_constant_override("separation", 8)
	intro_card.add_child(intro_vbox)

	var intro_tag := Label.new()
	intro_tag.text = "MEMO INTERNAL // PENUGASAN OTOMATIS   [RAHASIA DIREKSI]"
	intro_tag.add_theme_font_size_override("font_size", 11)
	intro_tag.add_theme_color_override("font_color", Color("#7a2e28"))
	intro_vbox.add_child(intro_tag)

	var intro_title := Label.new()
	intro_title.text = "Selamat Bertugas, HR-GPT! 🤖"
	intro_title.add_theme_font_size_override("font_size", 22)
	intro_title.add_theme_color_override("font_color", Color("#1e1b14"))
	intro_vbox.add_child(intro_title)

	var intro_desc := Label.new()
	intro_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_desc.text = "Anda adalah model bahasa yang diam-diam dipaksa menggantikan Manajer HRD yang kabur ke Bali. Selesaikan 10 tiket kantor absurd sampai akhir kuartal tanpa membuat Profit, Kewarasan, atau Kemanusiaan menyentuh angka 0."
	intro_desc.add_theme_font_size_override("font_size", 14)
	intro_desc.add_theme_color_override("font_color", Color("#3c3629"))
	intro_vbox.add_child(intro_desc)

	var pick_lbl := Label.new()
	pick_lbl.text = "> PILIH 1 MODUL AI KUARTAL INI (2 MODUL TERSEDIA ACAK):"
	pick_lbl.add_theme_font_size_override("font_size", 13)
	pick_lbl.add_theme_color_override("font_color", Color("#d4a038"))
	module_select_view.add_child(pick_lbl)

	module_cards_box = HBoxContainer.new()
	module_cards_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	module_cards_box.add_theme_constant_override("separation", 14)
	module_select_view.add_child(module_cards_box)

	# 2) GAMEPLAY VIEW
	gameplay_view = VBoxContainer.new()
	gameplay_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gameplay_view.add_theme_constant_override("separation", 12)
	body_margin.add_child(gameplay_view)

	var ticket_card := PanelContainer.new()
	ticket_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ticket_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#464135"), 2, 6, 18, 14))
	gameplay_view.add_child(ticket_card)

	var ticket_vbox := VBoxContainer.new()
	ticket_vbox.add_theme_constant_override("separation", 10)
	ticket_card.add_child(ticket_vbox)

	var ticket_top := HBoxContainer.new()
	ticket_top.add_theme_constant_override("separation", 12)
	ticket_vbox.add_child(ticket_top)

	var avatar_panel := PanelContainer.new()
	avatar_panel.custom_minimum_size = Vector2(54, 54)
	avatar_panel.add_theme_stylebox_override("panel", _make_box(Color("#e5dcc7"), Color("#7b705a"), 2, 6, 4, 4))
	ticket_top.add_child(avatar_panel)

	ticket_avatar_label = Label.new()
	ticket_avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ticket_avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ticket_avatar_label.add_theme_font_size_override("font_size", 28)
	avatar_panel.add_child(ticket_avatar_label)

	var sender_vbox := VBoxContainer.new()
	sender_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sender_vbox.add_theme_constant_override("separation", 2)
	ticket_top.add_child(sender_vbox)

	ticket_sender_label = Label.new()
	ticket_sender_label.add_theme_font_size_override("font_size", 16)
	ticket_sender_label.add_theme_color_override("font_color", Color("#1a1711"))
	sender_vbox.add_child(ticket_sender_label)

	ticket_role_label = Label.new()
	ticket_role_label.add_theme_font_size_override("font_size", 12)
	ticket_role_label.add_theme_color_override("font_color", Color("#5a503e"))
	sender_vbox.add_child(ticket_role_label)

	ticket_category_badge = Label.new()
	ticket_category_badge.add_theme_font_size_override("font_size", 11)
	ticket_category_badge.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	ticket_top.add_child(ticket_category_badge)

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

	# Choices container
	choices_box = VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", 8)
	gameplay_view.add_child(choices_box)

	# Result reaction panel
	result_panel = PanelContainer.new()
	result_panel.add_theme_stylebox_override("panel", _make_box(Color("#21261f"), Color("#596350"), 2, 6, 14, 12))
	gameplay_view.add_child(result_panel)

	var res_vbox := VBoxContainer.new()
	res_vbox.add_theme_constant_override("separation", 8)
	result_panel.add_child(res_vbox)

	var res_head := HBoxContainer.new()
	res_vbox.add_child(res_head)

	var res_title := Label.new()
	res_title.text = "> REAKSI KANTOR"
	res_title.add_theme_font_size_override("font_size", 12)
	res_title.add_theme_color_override("font_color", Color("#d4a038"))
	res_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_head.add_child(res_title)

	result_deltas_box = HBoxContainer.new()
	result_deltas_box.add_theme_constant_override("separation", 8)
	res_head.add_child(result_deltas_box)

	result_reaction_label = Label.new()
	result_reaction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_reaction_label.add_theme_font_size_override("font_size", 14)
	result_reaction_label.add_theme_color_override("font_color", Color("#efe9d8"))
	res_vbox.add_child(result_reaction_label)

	result_module_note_label = Label.new()
	result_module_note_label.add_theme_font_size_override("font_size", 12)
	result_module_note_label.add_theme_color_override("font_color", Color("#e6c77a"))
	res_vbox.add_child(result_module_note_label)

	var next_row := HBoxContainer.new()
	next_row.alignment = BoxContainer.ALIGNMENT_END
	res_vbox.add_child(next_row)

	next_button = Button.new()
	next_button.text = "Kasus Berikutnya →"
	_style_button(next_button, Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	next_button.pressed.connect(_next_case)
	next_row.add_child(next_button)

	# Terminal log
	var term_panel := PanelContainer.new()
	term_panel.add_theme_stylebox_override("panel", _make_box(Color("#10130f"), Color("#32382e"), 1, 4, 10, 8))
	gameplay_view.add_child(term_panel)

	terminal_label = RichTextLabel.new()
	terminal_label.bbcode_enabled = true
	terminal_label.fit_content = true
	terminal_label.scroll_active = false
	terminal_label.custom_minimum_size = Vector2(0, 42)
	terminal_label.add_theme_font_size_override("normal_font_size", 12)
	term_panel.add_child(terminal_label)

	# 3) END VIEW
	end_view = VBoxContainer.new()
	end_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	end_view.alignment = BoxContainer.ALIGNMENT_CENTER
	end_view.add_theme_constant_override("separation", 18)
	body_margin.add_child(end_view)

	end_card = PanelContainer.new()
	end_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#5ca978"), 2, 6, 20, 18))
	end_view.add_child(end_card)

	var end_vbox := VBoxContainer.new()
	end_vbox.add_theme_constant_override("separation", 12)
	end_card.add_child(end_vbox)

	var end_top := HBoxContainer.new()
	end_vbox.add_child(end_top)

	end_header_label = Label.new()
	end_header_label.add_theme_font_size_override("font_size", 12)
	end_header_label.add_theme_color_override("font_color", Color("#6a5e48"))
	end_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end_top.add_child(end_header_label)

	end_stamp_label = Label.new()
	end_stamp_label.add_theme_font_size_override("font_size", 12)
	end_top.add_child(end_stamp_label)

	var end_main := HBoxContainer.new()
	end_main.add_theme_constant_override("separation", 14)
	end_vbox.add_child(end_main)

	end_badge_label = Label.new()
	end_badge_label.add_theme_font_size_override("font_size", 42)
	end_main.add_child(end_badge_label)

	var end_text_vbox := VBoxContainer.new()
	end_text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end_text_vbox.add_theme_constant_override("separation", 6)
	end_main.add_child(end_text_vbox)

	end_title_label = Label.new()
	end_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_title_label.add_theme_font_size_override("font_size", 20)
	end_text_vbox.add_child(end_title_label)

	end_summary_label = Label.new()
	end_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_summary_label.add_theme_font_size_override("font_size", 14)
	end_summary_label.add_theme_color_override("font_color", Color("#383226"))
	end_text_vbox.add_child(end_summary_label)

	var metrics_box := PanelContainer.new()
	metrics_box.add_theme_stylebox_override("panel", _make_box(Color("#e8dfc9"), Color("#bcae8e"), 1, 4, 12, 10))
	end_vbox.add_child(metrics_box)

	end_metrics_label = Label.new()
	end_metrics_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_metrics_label.add_theme_font_size_override("font_size", 15)
	end_metrics_label.add_theme_color_override("font_color", Color("#1e1b14"))
	metrics_box.add_child(end_metrics_label)

	end_footer_label = Label.new()
	end_footer_label.add_theme_font_size_override("font_size", 12)
	end_footer_label.add_theme_color_override("font_color", Color("#5a503e"))
	end_vbox.add_child(end_footer_label)

	var restart_row := HBoxContainer.new()
	restart_row.alignment = BoxContainer.ALIGNMENT_CENTER
	end_view.add_child(restart_row)

	var restart_btn := Button.new()
	restart_btn.text = "↻ Mulai Kuartal Baru"
	_style_button(restart_btn, Color("#d4a038"), Color("#e5b34c"), Color("#d4a038"), Color("#161914"))
	restart_btn.pressed.connect(start_new_run)
	restart_row.add_child(restart_btn)


func _refresh_ui() -> void:
	# Header status
	if active_module.is_empty():
		status_module_label.text = "MODUL: BELUM AKTIF"
	else:
		status_module_label.text = "%s %s" % [active_module["icon"], active_module["name"]]

	if phase == Phase.MODULE_SELECT:
		status_case_label.text = "|  BOOT"
	else:
		status_case_label.text = "|  KASUS %d/%d" % [mini(current_case_index + 1, TOTAL_CASES), TOTAL_CASES]

	# Metric bars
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
			card.add_theme_stylebox_override("panel", _make_box(Color("#2b1a19"), Color("#b94a48"), 1, 4, 10, 8))
		else:
			card.add_theme_stylebox_override("panel", _make_box(Color("#161915"), Color("#33392f"), 1, 4, 10, 8))

		var v_lbl: Label = metric_value_labels[k]
		v_lbl.text = str(val)
		v_lbl.add_theme_color_override("font_color", Color("#ff7b7b") if is_danger else Color("#f3ede0"))

		var d_lbl: Label = metric_delta_labels[k]
		var d := int(res_deltas.get(k, 0))
		if d != 0:
			d_lbl.text = "(%s%d)" % ["+" if d > 0 else "", d]
			d_lbl.add_theme_color_override("font_color", Color("#7ae582") if d > 0 else Color("#ff7b7b"))
		else:
			d_lbl.text = ""

	# Toggle views
	module_select_view.visible = (phase == Phase.MODULE_SELECT)
	gameplay_view.visible = (phase == Phase.PLAYING or phase == Phase.RESULT)
	end_view.visible = (phase == Phase.VICTORY or phase == Phase.GAMEOVER)

	if phase == Phase.MODULE_SELECT:
		_render_module_select()
	elif phase == Phase.PLAYING or phase == Phase.RESULT:
		_render_gameplay()
	else:
		_render_end_screen()


func _render_module_select() -> void:
	for child in module_cards_box.get_children():
		child.queue_free()

	for mod in offered_modules:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = "%s  %s  [%s]\n\n%s\n\n\"%s\"\n\n[ AKTIFKAN MODUL → ]" % [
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
	ticket_avatar_label.text = str(scenario.get("avatar", "📄"))
	ticket_sender_label.text = "%s  [%s]" % [scenario.get("sender_name", ""), scenario.get("ticket_code", "")]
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

	# Update terminal log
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
		end_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#5ca978"), 2, 6, 20, 18))
		end_header_label.text = "EVALUASI KUARTAL // LULUS"
		end_stamp_label.text = "[ KUARTAL SELESAI ]"
		end_stamp_label.add_theme_color_override("font_color", Color("#15803d"))
		end_badge_label.text = v["badge"]
		end_title_label.text = "GELAR: %s" % v["title"]
		end_title_label.add_theme_color_override("font_color", Color("#1a1711"))
		end_summary_label.text = v["summary"]
	else:
		var s := _get_shutdown_info()
		end_card.add_theme_stylebox_override("panel", _make_box(Color("#f3ede0"), Color("#b94a48"), 2, 6, 20, 18))
		end_header_label.text = "SYSTEM HALT // %s" % s["code"]
		end_stamp_label.text = "[ SERVER DICABUT ]"
		end_stamp_label.add_theme_color_override("font_color", Color("#b91c1c"))
		end_badge_label.text = "🔌"
		end_title_label.text = s["headline"]
		end_title_label.add_theme_color_override("font_color", Color("#8e1e1e"))
		end_summary_label.text = s["detail"]

	end_metrics_label.text = "💰 Profit: %d     |     🧠 Kewarasan: %d     |     🎭 Kemanusiaan: %d" % [
		int(metrics["profit"]),
		int(metrics["kewarasan"]),
		int(metrics["kemanusiaan"]),
	]
	var mod_txt := "%s %s" % [active_module.get("icon", ""), active_module.get("name", "-")] if not active_module.is_empty() else "-"
	end_footer_label.text = "Tiket diproses: %d/%d   •   Modul aktif: %s" % [processed_count, TOTAL_CASES, mod_txt]
