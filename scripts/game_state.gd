class_name GameState
extends RefCounted

const UIHelpers = preload("res://scripts/ui_helpers.gd")

const TOTAL_CASES := 10
const INITIAL_METRIC := 50
const OFFERED_MODULE_COUNT := 2
const MAX_TERMINAL_LOGS := 6
const BOOT_LOG := "BOOT: HR-GPT Mobile OS v0.94 siap. Pilih modul..."


static func create_initial_metrics(initial_value: int = INITIAL_METRIC) -> Dictionary:
	return {
		"profit": initial_value,
		"kewarasan": initial_value,
		"kemanusiaan": initial_value,
	}


static func build_scenario_deck(all_scenarios: Array[Dictionary], limit: int = TOTAL_CASES) -> Array[Dictionary]:
	var pool: Array[Dictionary] = all_scenarios.duplicate()
	pool.shuffle()
	var result: Array[Dictionary] = []
	for i in range(mini(limit, pool.size())):
		result.append(pool[i])
	return result


static func pick_offered_modules(all_modules: Array[Dictionary], count: int = OFFERED_MODULE_COUNT) -> Array[Dictionary]:
	var pool: Array[Dictionary] = all_modules.duplicate()
	pool.shuffle()
	var result: Array[Dictionary] = []
	for i in range(mini(count, pool.size())):
		result.append(pool[i])
	return result


static func create_run_state(all_scenarios: Array[Dictionary], all_modules: Array[Dictionary]) -> Dictionary:
	return {
		"metrics": create_initial_metrics(INITIAL_METRIC),
		"deck": build_scenario_deck(all_scenarios, TOTAL_CASES),
		"offered_modules": pick_offered_modules(all_modules, OFFERED_MODULE_COUNT),
		"active_module": {},
		"current_case_index": 0,
		"processed_count": 0,
		"last_resolution": {},
		"terminal_logs": [BOOT_LOG] as Array[String],
	}


static func get_deck_limit(deck: Array[Dictionary], total_cases: int = TOTAL_CASES) -> int:
	return mini(total_cases, deck.size())


static func compute_module_delta(
	active_module: Dictionary,
	choice: Dictionary,
	metric_keys: Array[String] = UIHelpers.METRIC_KEYS
) -> Dictionary:
	var module_delta := {}
	for k in metric_keys:
		module_delta[k] = 0
	var notes: Array[String] = []

	if active_module.is_empty():
		return {"delta": module_delta, "notes": notes}

	var trigger: String = str(active_module.get("trigger", ""))
	var applies := false
	if trigger == "on_choice":
		var raw_tags: Variant = active_module.get("tags", [])
		var tags: Array = raw_tags if raw_tags is Array else []
		applies = tags.has(choice.get("tag", ""))
	elif trigger == "on_complete":
		applies = true

	if applies:
		var raw_mod_d: Variant = active_module.get("delta", {})
		var mod_d: Dictionary = raw_mod_d if raw_mod_d is Dictionary else {}
		for k in metric_keys:
			module_delta[k] += int(mod_d.get(k, 0))
		notes.append(str(active_module.get("note", "")))

	return {"delta": module_delta, "notes": notes}


static func compute_total_delta(
	base_delta: Dictionary,
	module_delta: Dictionary,
	metric_keys: Array[String] = UIHelpers.METRIC_KEYS
) -> Dictionary:
	var total_delta := {}
	for k in metric_keys:
		total_delta[k] = int(base_delta.get(k, 0)) + int(module_delta.get(k, 0))
	return total_delta


static func apply_metric_deltas(
	metrics: Dictionary,
	total_delta: Dictionary,
	metric_keys: Array[String] = UIHelpers.METRIC_KEYS
) -> Dictionary:
	var updated := metrics.duplicate()
	var net_sum := 0
	for k in metric_keys:
		var d := int(total_delta.get(k, 0))
		updated[k] = clampi(int(updated.get(k, 0)) + d, 0, 100)
		net_sum += d
	return {"metrics": updated, "net_sum": net_sum}


static func get_outcome_sfx(has_depleted: bool, net_sum: int) -> String:
	if has_depleted or net_sum < -4:
		return "bad"
	if net_sum >= 6:
		return "good"
	return "stamp"


static func format_resolution_log(scenario: Dictionary, total_delta: Dictionary, module_note: String) -> String:
	var log_line := "%s: %s" % [scenario.get("ticket_code", "TKT"), UIHelpers.format_delta_summary(total_delta)]
	if not module_note.is_empty():
		log_line += " (%s)" % module_note
	return log_line


static func resolve_choice(
	metrics: Dictionary,
	active_module: Dictionary,
	scenario: Dictionary,
	choice: Dictionary,
	metric_keys: Array[String] = UIHelpers.METRIC_KEYS
) -> Dictionary:
	var raw_base_delta: Variant = choice.get("effects", {})
	var base_delta: Dictionary = raw_base_delta if raw_base_delta is Dictionary else {}
	var mod_result := compute_module_delta(active_module, choice, metric_keys)
	var module_delta: Dictionary = mod_result["delta"]
	var notes: Array[String] = mod_result["notes"]

	var total_delta := compute_total_delta(base_delta, module_delta, metric_keys)
	var applied := apply_metric_deltas(metrics, total_delta, metric_keys)
	var updated_metrics: Dictionary = applied["metrics"]
	var net_sum: int = applied["net_sum"]

	var module_note := " • ".join(notes) if notes.size() > 0 else ""
	var resolution := {
		"choice_label": choice.get("label", ""),
		"reaction": choice.get("reaction", ""),
		"total_delta": total_delta,
		"module_note": module_note,
	}
	var log_line := format_resolution_log(scenario, total_delta, module_note)
	var sfx := get_outcome_sfx(UIHelpers.has_depleted_metric(updated_metrics), net_sum)

	return {
		"metrics": updated_metrics,
		"total_delta": total_delta,
		"net_sum": net_sum,
		"module_note": module_note,
		"resolution": resolution,
		"log_line": log_line,
		"sfx": sfx,
	}


static func evaluate_next_step(
	metrics: Dictionary,
	current_case_index: int,
	deck_size: int,
	total_cases: int = TOTAL_CASES
) -> String:
	if UIHelpers.has_depleted_metric(metrics):
		return "gameover"
	if current_case_index + 1 >= mini(total_cases, deck_size):
		return "victory"
	return "next"


static func append_terminal_log(logs: Array[String], entry: String, max_entries: int = MAX_TERMINAL_LOGS) -> Array[String]:
	var updated: Array[String] = logs.duplicate()
	updated.append(entry)
	if updated.size() > max_entries:
		updated = updated.slice(updated.size() - max_entries)
	return updated


static func format_active_module_status(active_module: Dictionary) -> String:
	if active_module.is_empty():
		return "MODUL: BELUM AKTIF"
	return "MODUL AKTIF: %s %s" % [active_module.get("icon", ""), active_module.get("name", "")]


static func format_case_status(is_module_select: bool, current_case_index: int, deck_limit: int) -> String:
	if is_module_select:
		return "BOOT"
	var total := maxi(1, deck_limit)
	return "KASUS %d/%d" % [mini(current_case_index + 1, total), total]


static func format_next_button_text(has_depleted: bool, current_case_index: int, deck_limit: int) -> String:
	if has_depleted:
		return "Lihat Status Server →"
	if current_case_index + 1 >= deck_limit:
		return "Lihat Evaluasi Kuartal →"
	return "Kasus Berikutnya →"


static func format_module_card_text(mod: Dictionary) -> String:
	return "%s  %s  [%s]\n%s\n\"%s\"   [ AKTIFKAN → ]" % [
		mod.get("icon", ""),
		mod.get("name", "Modul"),
		mod.get("code", "MOD"),
		mod.get("description", ""),
		mod.get("flavor", ""),
	]


static func format_metrics_summary(metrics: Dictionary) -> String:
	return "💰 %d   |   🧠 %d   |   🎭 %d" % [
		int(metrics.get("profit", 0)),
		int(metrics.get("kewarasan", 0)),
		int(metrics.get("kemanusiaan", 0)),
	]


static func format_end_footer(processed_count: int, deck_limit: int, active_module: Dictionary) -> String:
	var mod_txt := "%s %s" % [active_module.get("icon", ""), active_module.get("name", "-")] if not active_module.is_empty() else "-"
	return "Tiket: %d/%d  •  Modul: %s" % [processed_count, maxi(1, deck_limit), mod_txt]
