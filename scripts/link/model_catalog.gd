extends RefCounted

const OLLAMA := "http://127.0.0.1:11434"
const OPENROUTER := "https://openrouter.ai/api/v1/models"
const GEMINI := "https://generativelanguage.googleapis.com/v1beta/models"


static func request(provider: String, key: String) -> Dictionary:
	var headers := PackedStringArray()
	match provider:
		"ollama":
			return {"url": OLLAMA + "/api/tags", "headers": headers}
		"openrouter":
			return {"url": OPENROUTER + "?input_modalities=text&output_modalities=text", "headers": headers}
		"gemini":
			headers.append("x-goog-api-key: " + key)
			return {"url": GEMINI + "?pageSize=1000", "headers": headers}
	return {}


static func parse(provider: String, body: String) -> Dictionary:
	var response: Variant = JSON.parse_string(body)
	var field := "data" if provider == "openrouter" else "models"
	if not response is Dictionary or not response.get(field) is Array:
		return {"error": "モデル一覧を読み取れませんでした。"}
	var models := {}
	for item in response[field]:
		if not item is Dictionary:
			continue
		var model: Variant
		match provider:
			"ollama":
				model = item.get("model", item.get("name"))
				if not String(item.get("remote_host", "")).is_empty() or not String(item.get("remote_model", "")).is_empty():
					continue
			"openrouter":
				model = item.get("id")
			"gemini":
				var methods: Variant = item.get("supportedGenerationMethods")
				if not methods is Array or "generateContent" not in methods:
					continue
				var name: Variant = item.get("name")
				if name is String and name.begins_with("models/"):
					model = name.trim_prefix("models/")
		if not model is String or not valid_id(model, provider):
			continue
		var entry := {"id": model}
		if provider == "openrouter":
			var pricing: Variant = item.get("pricing")
			if pricing is Dictionary:
				for key in ["prompt", "completion"]:
					var price := parse_price(pricing.get(key))
					if price >= 0.0:
						entry[key + "_usd"] = price * 1000000.0
		models[model] = entry
	var ids := models.keys()
	ids.sort()
	var sorted: Array[Dictionary] = []
	for id in ids:
		sorted.append(models[id])
	return {"models": sorted}


static func valid_id(model: String, provider: String) -> bool:
	if model.is_empty() or model.length() > 120:
		return false
	if provider == "ollama" and (model.to_lower().ends_with("-cloud") or model.to_lower().ends_with(":cloud")):
		return false
	var alphabet := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_"
	if provider in ["openrouter", "ollama"]:
		alphabet += "/:"
	if provider == "openrouter":
		alphabet += "@~"
	for character in model:
		if character not in alphabet:
			return false
	return true


static func parse_price(value: Variant) -> float:
	if value is String and value.is_valid_float():
		value = value.to_float()
	if (value is int or value is float) and is_finite(value) and value >= 0.0:
		return value
	return -1.0
