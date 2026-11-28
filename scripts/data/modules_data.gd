class_name ModulesData
extends RefCounted

static func get_all() -> Array[Dictionary]:
	return [
		{
			"id": "gaslighting",
			"code": "MOD-GAS",
			"name": "Modul Gaslighting 2.0",
			"icon": "😈",
			"description": "+6 Profit tiap pilih opsi kejam/hemat, tapi -3 Kewarasan karyawan.",
			"flavor": "Mengubah kata \"eksploitasi\" menjadi \"kesempatan bertumbuh bersama\".",
			"trigger": "on_choice",
			"tags": ["kejam", "hemat"],
			"delta": {"profit": 6, "kewarasan": -3},
			"note": "MOD-GAS aktif: Profit +6, Kewarasan -3",
		},
		{
			"id": "basa-basi",
			"code": "MOD-BASA",
			"name": "Modul Basa-Basi Nusantara",
			"icon": "🙏",
			"description": "+4 Kemanusiaan otomatis setiap selesai memproses 1 kasus.",
			"flavor": "Menyisipkan \"siap Kak, aman ya\", \"semangat!\", dan stiker jempol di akhir chat.",
			"trigger": "on_complete",
			"tags": [],
			"delta": {"kemanusiaan": 4},
			"note": "MOD-BASA aktif: Kemanusiaan +4",
		},
		{
			"id": "hrd-healing",
			"code": "MOD-HEAL",
			"name": "Modul HRD Healing",
			"icon": "🧘",
			"description": "+5 Kewarasan tiap pilih opsi manusiawi, tapi -2 Profit operasional.",
			"flavor": "Otomatis memesan diffuser lavender dan voucher kopi susu buat tim.",
			"trigger": "on_choice",
			"tags": ["manusiawi"],
			"delta": {"kewarasan": 5, "profit": -2},
			"note": "MOD-HEAL aktif: Kewarasan +5, Profit -2",
		},
		{
			"id": "birokrasi-absurd",
			"code": "MOD-BIRO",
			"name": "Modul Birokrasi Absurd",
			"icon": "📎",
			"description": "+4 Profit dan +3 Kemanusiaan tiap pilih opsi birokratis/prosedural.",
			"flavor": "Manusia asli paling jago bikin form 7 rangkap bertanda tangan materai.",
			"trigger": "on_choice",
			"tags": ["birokratis"],
			"delta": {"profit": 4, "kemanusiaan": 3},
			"note": "MOD-BIRO aktif: Profit +4, Kemanusiaan +3",
		},
	]
