extends RefCounted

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

const METRIC_KEYS: Array[String] = ["profit", "kewarasan", "kemanusiaan"]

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


static func escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


static func build_terminal_bbcode(logs: Array[String], max_recent := 2) -> String:
	var recent := logs.slice(maxi(0, logs.size() - max_recent))
	var bb := ""
	for i in range(recent.size()):
		var col := "#9bf0ad" if i == recent.size() - 1 else "#558f61"
		bb += "[color=#d4a038]$[/color] [color=%s]%s[/color]\n" % [col, escape_bbcode(recent[i])]
	return bb.strip_edges()


static func make_label(
	text: String,
	font_size: int,
	color: Color,
	align := HORIZONTAL_ALIGNMENT_LEFT,
	wrap := false
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func make_card(
	bg: Color,
	border: Color,
	border_width := 2,
	radius := 8,
	pad_x := 14,
	pad_y := 14
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", make_box(bg, border, border_width, radius, pad_x, pad_y))
	return panel


static func has_depleted_metric(metrics: Dictionary) -> bool:
	for k in METRIC_KEYS:
		if int(metrics.get(k, 0)) <= 0:
			return true
	return false


static func format_delta_summary(delta: Dictionary) -> String:
	var parts: Array[String] = []
	for k in METRIC_KEYS:
		var val := int(delta.get(k, 0))
		if val != 0:
			var meta: Dictionary = METRIC_META.get(k, {})
			var label: String = str(meta.get("label", k))
			parts.append("%s %s%d" % [label, "+" if val > 0 else "", val])
	return " | ".join(parts) if parts.size() > 0 else "Tidak ada perubahan"


static func get_shutdown_info(metrics: Dictionary) -> Dictionary:
	if int(metrics.get("kemanusiaan", 0)) <= 0:
		return {
			"code": "ERR_CAPTCHA_FAILED",
			"headline": "PENYAMARAN TERBONGKAR! SERVER DICABUT!",
			"detail": "Karyawan sadar HRD tidak pernah makan siang dan selalu membalas chat dalam 0,03 detik. Tim IT mencabut kabel server Anda lalu menggantinya dengan grup WhatsApp.",
		}
	if int(metrics.get("kewarasan", 0)) <= 0:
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


static func get_victory_title(metrics: Dictionary) -> Dictionary:
	var p := int(metrics.get("profit", 0))
	var w := int(metrics.get("kewarasan", 0))
	var h := int(metrics.get("kemanusiaan", 0))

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


static func make_box(bg: Color, border: Color, border_width := 2, radius := 6, pad_x := 12, pad_y := 10) -> StyleBoxFlat:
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


static func style_button(btn: Button, bg: Color, hover: Color, border: Color, text_color: Color, radius := 8) -> void:
	btn.add_theme_stylebox_override("normal", make_box(bg, border, 2, radius, 14, 12))
	btn.add_theme_stylebox_override("hover", make_box(hover, Color("#d4a038"), 2, radius, 14, 12))
	btn.add_theme_stylebox_override("pressed", make_box(bg.darkened(0.15), Color("#d4a038"), 2, radius, 14, 12))
	btn.add_theme_stylebox_override("focus", make_box(hover, Color("#d4a038"), 2, radius, 14, 12))
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func create_button(text: String, font_size: int, min_size: Vector2, bg: Color, hover: Color, border: Color, text_color: Color, radius := 8) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.add_theme_font_size_override("font_size", font_size)
	style_button(btn, bg, hover, border, text_color, radius)
	return btn


static func create_framed_image(size_px: Vector2) -> Dictionary:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = size_px
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel", make_box(Color("#e5dcc7"), Color("#5c5240"), 2, 8, 4, 4))

	var tex_rect := TextureRect.new()
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.custom_minimum_size = size_px - Vector2(8, 8)
	frame.add_child(tex_rect)

	return {"frame": frame, "rect": tex_rect}


static func build_metric_card(meta: Dictionary) -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", make_box(Color("#161915"), Color("#33392f"), 1, 4, 8, 6))

	var m_vbox := VBoxContainer.new()
	m_vbox.add_theme_constant_override("separation", 4)
	card.add_child(m_vbox)

	var m_top := HBoxContainer.new()
	m_vbox.add_child(m_top)

	var m_name := Label.new()
	m_name.text = "%s %s" % [meta.get("icon", ""), meta.get("label", "")]
	m_name.add_theme_font_size_override("font_size", 11)
	m_name.add_theme_color_override("font_color", Color("#d9d3c3"))
	m_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_top.add_child(m_name)

	var d_lbl := Label.new()
	d_lbl.text = ""
	d_lbl.add_theme_font_size_override("font_size", 10)
	m_top.add_child(d_lbl)

	var v_lbl := Label.new()
	v_lbl.text = "50"
	v_lbl.add_theme_font_size_override("font_size", 12)
	v_lbl.add_theme_color_override("font_color", Color("#f3ede0"))
	m_top.add_child(v_lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 100
	bar.value = 50
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.add_theme_stylebox_override("background", make_box(Color("#2a2f27"), Color("#2a2f27"), 0, 2, 0, 0))
	var fill_color: Color = meta.get("color", Color("#d4a038"))
	bar.add_theme_stylebox_override("fill", make_box(fill_color, fill_color, 0, 2, 0, 0))
	m_vbox.add_child(bar)

	return {
		"card": card,
		"delta_label": d_lbl,
		"value_label": v_lbl,
		"bar": bar,
	}
