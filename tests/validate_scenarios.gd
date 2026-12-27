extends SceneTree

const ScenariosDataScript = preload("res://scripts/data/scenarios_data.gd")
const ModulesDataScript = preload("res://scripts/data/modules_data.gd")
const UIHelpers = preload("res://scripts/ui_helpers.gd")
const GameStateScript = preload("res://scripts/game_state.gd")

const REQUIRED_SCENARIO_STR_KEYS: Array[String] = [
	"id",
	"ticket_code",
	"category",
	"sender_name",
	"sender_role",
	"avatar",
	"portrait",
	"subject",
	"body",
]

const REQUIRED_CHOICE_STR_KEYS: Array[String] = [
	"id",
	"label",
	"tag",
	"reaction",
]

const REQUIRED_MODULE_STR_KEYS: Array[String] = [
	"id",
	"code",
	"name",
	"icon",
	"description",
	"flavor",
	"trigger",
	"note",
]

const VALID_MODULE_TRIGGERS: Array[String] = ["on_choice", "on_complete"]
const MIN_EFFECT_DELTA := -50
const MAX_EFFECT_DELTA := 50

var _errors: Array[String] = []
var _warnings: Array[String] = []


func _init() -> void:
	var scenarios: Array[Dictionary] = ScenariosDataScript.get_all()
	var modules: Array[Dictionary] = ModulesDataScript.get_all()

	var used_tags := _validate_scenarios(scenarios)
	_validate_modules(modules, used_tags)
	_validate_ui_assets()
	_validate_resolution_matrix(scenarios, modules)

	for w in _warnings:
		print("[WARN] %s" % w)
	for e in _errors:
		printerr("[FAIL] %s" % e)

	if _errors.is_empty():
		print(
			"SCENARIO_VALIDATION_OK: %d scenarios, %d modules, %d tags, %d warnings, 0 errors"
			% [scenarios.size(), modules.size(), used_tags.size(), _warnings.size()]
		)
		quit(0)
	else:
		printerr(
			"SCENARIO_VALIDATION_FAILED: %d errors, %d warnings"
			% [_errors.size(), _warnings.size()]
		)
		quit(1)


func _err(msg: String) -> void:
	_errors.append(msg)


func _warn(msg: String) -> void:
	_warnings.append(msg)


func _is_non_empty_string(val: Variant) -> bool:
	return val is String and not str(val).strip_edges().is_empty()


func _validate_asset_path(label: String, path_val: Variant) -> void:
	if not _is_non_empty_string(path_val):
		_err("%s: asset path must be a non-empty String" % label)
		return
	var path := str(path_val)
	if not path.begins_with("res://assets/"):
		_err("%s: asset path '%s' must start with res://assets/" % [label, path])
		return
	if not ResourceLoader.exists(path):
		_err("%s: asset does not exist: '%s'" % [label, path])


func _validate_scenarios(scenarios: Array[Dictionary]) -> Dictionary:
	var used_tags: Dictionary = {}
	var seen_ids: Dictionary = {}
	var seen_tickets: Dictionary = {}

	if scenarios.is_empty():
		_err("ScenariosData.get_all() returned an empty array")
		return used_tags

	if scenarios.size() < GameStateScript.TOTAL_CASES:
		_err(
			"ScenariosData has %d scenarios, fewer than TOTAL_CASES (%d)"
			% [scenarios.size(), GameStateScript.TOTAL_CASES]
		)

	for i in range(scenarios.size()):
		var s: Dictionary = scenarios[i]
		var ctx := "scenario[%d]" % i
		var sid := str(s.get("id", ""))
		if not sid.is_empty():
			ctx = "scenario[%d:%s]" % [i, sid]

		for key in REQUIRED_SCENARIO_STR_KEYS:
			if not s.has(key) or not _is_non_empty_string(s[key]):
				_err("%s: missing or empty required string key '%s'" % [ctx, key])

		if seen_ids.has(sid) and not sid.is_empty():
			_err("%s: duplicate scenario id '%s'" % [ctx, sid])
		seen_ids[sid] = true

		var ticket := str(s.get("ticket_code", ""))
		if seen_tickets.has(ticket) and not ticket.is_empty():
			_err("%s: duplicate ticket_code '%s'" % [ctx, ticket])
		seen_tickets[ticket] = true

		var cat := str(s.get("category", ""))
		if not cat.is_empty() and not UIHelpers.CATEGORY_COLORS.has(cat):
			_err("%s: unknown category '%s' (not in UIHelpers.CATEGORY_COLORS)" % [ctx, cat])

		_validate_asset_path("%s.portrait" % ctx, s.get("portrait", null))

		var raw_choices: Variant = s.get("choices", null)
		if not (raw_choices is Array):
			_err("%s: 'choices' must be an Array" % ctx)
			continue
		var choices: Array = raw_choices
		if choices.size() < 2:
			_err("%s: expected at least 2 choices, got %d" % [ctx, choices.size()])

		var seen_choice_ids: Dictionary = {}
		for j in range(choices.size()):
			var raw_c: Variant = choices[j]
			if not (raw_c is Dictionary):
				_err("%s.choices[%d]: choice must be a Dictionary" % [ctx, j])
				continue
			var c: Dictionary = raw_c
			var cid := str(c.get("id", ""))
			var cctx := "%s.choices[%d:%s]" % [ctx, j, cid]

			for key in REQUIRED_CHOICE_STR_KEYS:
				if not c.has(key) or not _is_non_empty_string(c[key]):
					_err("%s: missing or empty required string key '%s'" % [cctx, key])

			if seen_choice_ids.has(cid) and not cid.is_empty():
				_err("%s: duplicate choice id '%s' in scenario" % [cctx, cid])
			seen_choice_ids[cid] = true

			var tag := str(c.get("tag", ""))
			if not tag.is_empty():
				used_tags[tag] = int(used_tags.get(tag, 0)) + 1

			_validate_delta_dict("%s.effects" % cctx, c.get("effects", null), false)

	return used_tags


func _validate_modules(modules: Array[Dictionary], used_tags: Dictionary) -> void:
	var seen_ids: Dictionary = {}
	var seen_codes: Dictionary = {}

	if modules.is_empty():
		_err("ModulesData.get_all() returned an empty array")
		return

	if modules.size() < GameStateScript.OFFERED_MODULE_COUNT:
		_err(
			"ModulesData has %d modules, fewer than OFFERED_MODULE_COUNT (%d)"
			% [modules.size(), GameStateScript.OFFERED_MODULE_COUNT]
		)

	for i in range(modules.size()):
		var m: Dictionary = modules[i]
		var mid := str(m.get("id", ""))
		var ctx := "module[%d:%s]" % [i, mid]

		for key in REQUIRED_MODULE_STR_KEYS:
			if not m.has(key) or not _is_non_empty_string(m[key]):
				_err("%s: missing or empty required string key '%s'" % [ctx, key])

		if seen_ids.has(mid) and not mid.is_empty():
			_err("%s: duplicate module id '%s'" % [ctx, mid])
		seen_ids[mid] = true

		var code := str(m.get("code", ""))
		if seen_codes.has(code) and not code.is_empty():
			_err("%s: duplicate module code '%s'" % [ctx, code])
		seen_codes[code] = true

		var trigger := str(m.get("trigger", ""))
		if not VALID_MODULE_TRIGGERS.has(trigger):
			_err("%s: invalid trigger '%s' (expected one of %s)" % [ctx, trigger, VALID_MODULE_TRIGGERS])

		var raw_tags: Variant = m.get("tags", null)
		if not (raw_tags is Array):
			_err("%s: 'tags' must be an Array" % ctx)
		else:
			var tags: Array = raw_tags
			if trigger == "on_choice" and tags.is_empty():
				_err("%s: trigger 'on_choice' requires at least one tag" % ctx)
			for t_idx in range(tags.size()):
				var t_val: Variant = tags[t_idx]
				if not _is_non_empty_string(t_val):
					_err("%s.tags[%d]: tag must be a non-empty String" % [ctx, t_idx])
				elif not used_tags.has(str(t_val)):
					_err("%s.tags[%d]: tag '%s' is not referenced by any scenario choice" % [ctx, t_idx, str(t_val)])

		_validate_delta_dict("%s.delta" % ctx, m.get("delta", null), true)


func _validate_delta_dict(ctx: String, raw_val: Variant, require_nonzero: bool) -> void:
	if not (raw_val is Dictionary):
		_err("%s: must be a Dictionary" % ctx)
		return
	var d: Dictionary = raw_val
	if d.is_empty():
		_err("%s: must not be empty" % ctx)
		return

	var has_nonzero := false
	for k in d.keys():
		var key_str := str(k)
		if not UIHelpers.METRIC_KEYS.has(key_str):
			_err("%s: unknown metric key '%s' (valid: %s)" % [ctx, key_str, UIHelpers.METRIC_KEYS])
			continue
		var v: Variant = d[k]
		if typeof(v) != TYPE_INT:
			_err("%s[%s]: value must be int, got type %d" % [ctx, key_str, typeof(v)])
			continue
		var iv: int = int(v)
		if iv < MIN_EFFECT_DELTA or iv > MAX_EFFECT_DELTA:
			_err("%s[%s]: value %d out of bounds [%d, %d]" % [ctx, key_str, iv, MIN_EFFECT_DELTA, MAX_EFFECT_DELTA])
		if iv != 0:
			has_nonzero = true

	if require_nonzero and not has_nonzero:
		_err("%s: module delta must have at least one non-zero value" % ctx)


func _validate_ui_assets() -> void:
	_validate_asset_path("UIHelpers.MASCOT_IMG_PATH", UIHelpers.MASCOT_IMG_PATH)
	_validate_asset_path("UIHelpers.SHUTDOWN_IMG_PATH", UIHelpers.SHUTDOWN_IMG_PATH)

	for sfx_key in UIHelpers.SFX_PATHS.keys():
		_validate_asset_path("UIHelpers.SFX_PATHS[%s]" % sfx_key, UIHelpers.SFX_PATHS[sfx_key])

	for i in range(UIHelpers.STORY_SLIDES.size()):
		var slide: Dictionary = UIHelpers.STORY_SLIDES[i]
		var ctx := "UIHelpers.STORY_SLIDES[%d]" % i
		for key in ["tag", "title", "body"]:
			if not _is_non_empty_string(slide.get(key, null)):
				_err("%s: missing or empty string key '%s'" % [ctx, key])
		_validate_asset_path("%s.portrait" % ctx, slide.get("portrait", null))


func _validate_resolution_matrix(scenarios: Array[Dictionary], modules: Array[Dictionary]) -> void:
	var base_metrics := GameStateScript.create_initial_metrics()
	var deck := GameStateScript.build_scenario_deck(scenarios, GameStateScript.TOTAL_CASES)
	if deck.size() != GameStateScript.TOTAL_CASES:
		_err("build_scenario_deck returned %d, expected %d" % [deck.size(), GameStateScript.TOTAL_CASES])
	var offered := GameStateScript.pick_offered_modules(modules, GameStateScript.OFFERED_MODULE_COUNT)
	if offered.size() != GameStateScript.OFFERED_MODULE_COUNT:
		_err("pick_offered_modules returned %d, expected %d" % [offered.size(), GameStateScript.OFFERED_MODULE_COUNT])

	for m in modules:
		for s in scenarios:
			var choices: Array = s.get("choices", [])
			for c in choices:
				var res := GameStateScript.resolve_choice(base_metrics, m, s, c)
				var updated: Dictionary = res.get("metrics", {})
				for k in UIHelpers.METRIC_KEYS:
					var val := int(updated.get(k, -1))
					if val < 0 or val > 100:
						_err(
							"resolve_choice(%s, %s, %s): metric '%s' out of [0,100]: %d"
							% [m.get("id", ""), s.get("id", ""), c.get("id", ""), k, val]
						)
				var sfx := str(res.get("sfx", ""))
				if not UIHelpers.SFX_PATHS.has(sfx):
					_err(
						"resolve_choice(%s, %s, %s): invalid sfx key '%s'"
						% [m.get("id", ""), s.get("id", ""), c.get("id", ""), sfx]
					)

	# Null-guard smoke check with empty/malformed dicts
	var safe_res := GameStateScript.resolve_choice(base_metrics, {"trigger": "on_choice", "tags": null, "delta": null}, {}, {"effects": null})
	if not (safe_res.get("metrics", null) is Dictionary):
		_err("resolve_choice null-guard failed for malformed dictionaries")
