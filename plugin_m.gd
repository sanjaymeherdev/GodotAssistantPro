@tool
extends Control

# ========================================
# EXPORTS — all wired in plugin_m.tscn
# ========================================

@export_group("TopBar")
@export var model_dropdown:     OptionButton
@export var relay_status_label: Label

@export_group("GdScript Tab")
@export var gdscript_output:      TextEdit
@export var gdscript_output_copy: Button
@export var gdscript_output_clear: Button
@export var gdscript_output_save:  Button
@export var gdscript_output_saveas: Button
@export var gdscript_input:       TextEdit
@export var gdscript_input_open:  Button
@export var gdscript_input_copy:  Button
@export var gdscript_input_clear: Button
@export var gdscript_input_run:   Button

@export_group("SceneGenerator Tab")
@export var scene_output:       TextEdit
@export var scene_output_copy:  Button
@export var scene_output_clear: Button
@export var scene_output_save:  Button
@export var scene_output_saveas: Button
@export var scene_input:        TextEdit
@export var scene_input_open:   Button
@export var scene_input_copy:   Button
@export var scene_input_clear:  Button
@export var scene_input_run:    Button

@export_group("Chat Tab")
@export var chat_output:      TextEdit
@export var chat_input:       TextEdit
@export var chat_input_open:  Button
@export var chat_input_copy:  Button
@export var chat_input_clear: Button
@export var chat_input_run:   Button

# ========================================
# CONSTANTS
# ========================================

const CONFIG_PATH     = "res://addons/godotassistantpro/config.cfg"
const GROQ_CHAT_URL   = "https://api.groq.com/openai/v1/chat/completions"
const GROQ_MODELS_URL = "https://api.groq.com/openai/v1/models"

const FALLBACK_MODELS = [
	["Llama 3.3 70B — Default",     "llama-3.3-70b-versatile"],
	["Llama 3.1 8B — Fastest",      "llama-3.1-8b-instant"],
	["GPT-OSS 120B — Best Quality", "openai/gpt-oss-120b"],
	["GPT-OSS 20B — Balanced",      "openai/gpt-oss-20b"],
	["Qwen 3 32B — Reasoning",      "qwen/qwen3-32b"],
	["Kimi K2 — Coding",            "moonshotai/kimi-k2-instruct"],
	["Llama 4 Maverick — 128K",     "meta-llama/llama-4-maverick-17b-128e-instruct"],
	["Llama 4 Scout — Fast",        "meta-llama/llama-4-scout-17b-16e-instruct"],
]

const EXCLUDE_KEYWORDS = ["whisper", "guard", "vision", "distil", "tts", "embed"]

const PROVIDER_ACTION = {
	"claude":   "prompt",
	"deepseek": "prompt",
	"chatgpt":  "prompt",
	"gemini":   "prompt",
	"qwen":     "prompt",
	"kimi":     "prompt",
}

# ========================================
# SYSTEM PROMPTS
# ========================================

const SYSTEM_GDSCRIPT = """You are a Godot 4 GDScript expert.
Your ONLY job is to generate or modify GDScript code files.
Return ONLY valid GDScript — no explanations, no markdown, no backticks.
Start directly with 'extends', 'class_name', or code. End with the last line of code.

STRICT GODOT 4 SYNTAX:
- CharacterBody nodes have built-in 'velocity' — NEVER redeclare it.
- move_and_slide() takes NO arguments.
- Use @export, @onready instead of old keywords.
- Signals: signal_name.emit() and .connect()."""

const SYSTEM_TSCN = """You are a Godot 4 scene file expert.
Your ONLY job is to generate valid .tscn scene files.
Return ONLY valid .tscn format — no explanations, no markdown, no backticks.
Start with '[gd_scene format=3 uid="uid://xxxxxxxxxxxx"]'.
Never include script references or .gd files in the scene."""

const SYSTEM_CHAT = """You are a helpful Godot 4 assistant.
Help developers with GDScript, scenes, game logic, and Godot editor features.
Be conversational and practical. Use Godot 4 syntax in any code examples."""

# ========================================
# STATE
# ========================================

var _api_key:             String = ""
var _selected_model:      String = "llama-3.3-70b-versatile"
var _model_ids:           Array  = []
var _gdscript_open_path:  String = ""
var _scene_open_path:     String = ""
var _current_mode:        String = ""
var _chat_history:        Array  = []
var _http_request:        HTTPRequest
var _models_http_request: HTTPRequest

# Mode state — pushed from relay_panel via on_relay_status_changed()
var _is_relay_mode:   bool   = false
var _relay_connected: bool   = false
var _relay_provider:  String = "claude"
var _is_botforge_mode: bool  = false
var _relay_panel:     Object = null  # set by godotassistant.gd

# ========================================
# LIFECYCLE
# ========================================

func _ready() -> void:
	print("[GodotAssistant] Tool panel initializing...")

	_http_request = HTTPRequest.new()
	add_child(_http_request)
	_http_request.request_completed.connect(_on_request_completed)

	_models_http_request = HTTPRequest.new()
	add_child(_models_http_request)
	_models_http_request.request_completed.connect(_on_models_fetched)

	_load_config()
	_populate_dropdown_fallback()
	_connect_signals()
	_fetch_models()
	_update_status_label()
	print("[GodotAssistant] Tool panel ready")

# Called by godotassistant.gd after both panels are created
func set_relay_panel(panel: Object) -> void:
	_relay_panel = panel
	if panel:
		_is_relay_mode    = panel.is_relay_active()
		_relay_connected  = panel.get_relay_connection_status()
		_relay_provider   = panel.relay_provider
		_is_botforge_mode = panel.is_botforge_active() if panel.has_method("is_botforge_active") else false
	_update_status_label()
	print("[GodotAssistant] Relay panel reference set")

# Called by relay_panel whenever mode/connection changes — instant, no polling
func on_relay_status_changed(relay_mode: bool, connected: bool, provider: String, botforge_mode: bool = false) -> void:
	_is_relay_mode    = relay_mode
	_relay_connected  = connected
	_relay_provider   = provider
	_is_botforge_mode = botforge_mode
	_update_status_label()

func _update_status_label() -> void:
	if not relay_status_label:
		return
	if _is_botforge_mode:
		relay_status_label.text = "🤖 BotForge: %s — Ready" % _relay_provider
		relay_status_label.modulate = Color(0.6, 0.4, 0.9)
	elif _is_relay_mode:
		if _relay_connected:
			relay_status_label.text = "🟢 Relay: %s — Connected" % _relay_provider
			relay_status_label.modulate = Color(0.3, 0.9, 0.4)
		else:
			relay_status_label.text = "🔴 Relay: Not connected — open bottom panel → Start Server"
			relay_status_label.modulate = Color(0.9, 0.3, 0.3)
	else:
		if _api_key.is_empty():
			relay_status_label.text = "⚠️ Groq: No API key — add to config.cfg or save via bottom panel"
			relay_status_label.modulate = Color(0.9, 0.6, 0.2)
		else:
			relay_status_label.text = "⚡ Groq: Ready (%s)" % _selected_model
			relay_status_label.modulate = Color(0.3, 0.8, 0.9)

# ========================================
# CONFIG
# ========================================

func _load_config() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		push_error("[GodotAssistant] Could not load config.cfg")
		return
	_api_key = cfg.get_value("keys", "groq_api_key", "")
	print("[GodotAssistant] Config loaded — key length: %d" % _api_key.length())

# ========================================
# MODEL DROPDOWN
# ========================================

func _populate_dropdown_fallback() -> void:
	if not model_dropdown: return
	model_dropdown.clear()
	_model_ids.clear()
	for entry in FALLBACK_MODELS:
		model_dropdown.add_item(entry[0])
		_model_ids.append(entry[1])
	model_dropdown.selected = 0
	_selected_model = _model_ids[0]

func _fetch_models() -> void:
	if _api_key.is_empty(): return
	var headers = [
		"Authorization: Bearer " + _api_key,
		"Content-Type: application/json"
	]
	var err = _models_http_request.request(GROQ_MODELS_URL, headers, HTTPClient.METHOD_GET)
	if err != OK:
		print("[GodotAssistant] Could not fetch model list, using fallback")

func _on_models_fetched(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		print("[GodotAssistant] Model fetch failed (code %d)" % response_code)
		return
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK: return

	var models_raw: Array = json.get_data().get("data", [])
	var filtered: Array = []
	for m in models_raw:
		var id: String = m.get("id", "")
		if id.is_empty(): continue
		var skip = false
		for kw in EXCLUDE_KEYWORDS:
			if kw in id.to_lower():
				skip = true; break
		if not skip:
			filtered.append(id)

	if filtered.is_empty(): return
	filtered.sort()

	if not model_dropdown: return
	model_dropdown.clear()
	_model_ids.clear()
	for id in filtered:
		model_dropdown.add_item(id)
		_model_ids.append(id)

	var default_idx = _model_ids.find("llama-3.3-70b-versatile")
	if default_idx >= 0:
		model_dropdown.selected = default_idx
		_selected_model = _model_ids[default_idx]
	else:
		model_dropdown.selected = 0
		_selected_model = _model_ids[0]

	_update_status_label()
	print("[GodotAssistant] Loaded %d models from Groq API" % filtered.size())

func _on_model_selected(index: int) -> void:
	if index >= 0 and index < _model_ids.size():
		_selected_model = _model_ids[index]
		_update_status_label()
		print("[GodotAssistant] Model: %s" % _selected_model)

# ========================================
# SIGNAL CONNECTIONS
# ========================================

func _connect_signals() -> void:
	if model_dropdown:
		model_dropdown.item_selected.connect(_on_model_selected)

	if gdscript_input_run:      gdscript_input_run.pressed.connect(_on_gdscript_run)
	if gdscript_input_open:     gdscript_input_open.pressed.connect(_on_gdscript_open)
	if gdscript_input_copy:     gdscript_input_copy.pressed.connect(func(): _copy_text(gdscript_input))
	if gdscript_input_clear:    gdscript_input_clear.pressed.connect(func(): _clear_text(gdscript_input))
	if gdscript_output_copy:    gdscript_output_copy.pressed.connect(func(): _copy_text(gdscript_output))
	if gdscript_output_clear:   gdscript_output_clear.pressed.connect(func(): _clear_text(gdscript_output))
	if gdscript_output_save:    gdscript_output_save.pressed.connect(_on_gdscript_save)
	if gdscript_output_saveas:  gdscript_output_saveas.pressed.connect(_on_gdscript_saveas)

	if scene_input_run:         scene_input_run.pressed.connect(_on_scene_run)
	if scene_input_open:        scene_input_open.pressed.connect(_on_scene_open)
	if scene_input_copy:        scene_input_copy.pressed.connect(func(): _copy_text(scene_input))
	if scene_input_clear:       scene_input_clear.pressed.connect(func(): _clear_text(scene_input))
	if scene_output_copy:       scene_output_copy.pressed.connect(func(): _copy_text(scene_output))
	if scene_output_clear:      scene_output_clear.pressed.connect(func(): _clear_text(scene_output))
	if scene_output_save:       scene_output_save.pressed.connect(_on_scene_save)
	if scene_output_saveas:     scene_output_saveas.pressed.connect(_on_scene_saveas)

	if chat_input_run:          chat_input_run.pressed.connect(_on_chat_run)
	if chat_input_open:         chat_input_open.pressed.connect(_on_chat_open)
	if chat_input_copy:         chat_input_copy.pressed.connect(func(): _copy_text(chat_input))
	if chat_input_clear:        chat_input_clear.pressed.connect(func(): _clear_text(chat_input))

	# Tab detection — mode is set by which tab is active
	var parent = get_parent()
	if parent and parent is TabContainer:
		parent.tab_changed.connect(_on_tab_changed)
		_on_tab_changed(parent.current_tab)

func _on_tab_changed(tab_index: int) -> void:
	match tab_index:
		0: _current_mode = "gdscript"
		1: _current_mode = "scene"
		2: _current_mode = "chat"
		_: _current_mode = ""

# ========================================
# GDSCRIPT TAB
# ========================================

func _on_gdscript_open() -> void:
	_open_file_dialog(["*.gd ; GDScript Files", "*.tscn ; Scene Files"], func(path: String):
		_gdscript_open_path = path
		gdscript_input.text = FileAccess.get_file_as_string(path)
	)

func _on_gdscript_run() -> void:
	_current_mode = "gdscript"
	if not _validate_credentials(): return
	var prompt = gdscript_input.text.strip_edges()
	if prompt.is_empty(): _show_error("Prompt is empty."); return
	gdscript_output.text = "Generating GDScript..."
	_set_run_buttons_disabled(true)
	_send_request(SYSTEM_GDSCRIPT, prompt, "gdscript")

func _on_gdscript_save() -> void:
	if gdscript_output.text.is_empty(): _show_error("Nothing to save."); return
	if _gdscript_open_path.is_empty(): _on_gdscript_saveas(); return
	_write_file(_gdscript_open_path, gdscript_output.text)

func _on_gdscript_saveas() -> void:
	if gdscript_output.text.is_empty(): _show_error("Nothing to save."); return
	_save_file_dialog("*.gd ; GDScript Files", func(path: String):
		if not path.ends_with(".gd"): path += ".gd"
		_gdscript_open_path = path
		_write_file(path, gdscript_output.text)
	)

# ========================================
# SCENE TAB
# ========================================

func _on_scene_open() -> void:
	_open_file_dialog(["*.tscn ; Scene Files"], func(path: String):
		_scene_open_path = path
		scene_input.text = FileAccess.get_file_as_string(path)
	)

func _on_scene_run() -> void:
	_current_mode = "scene"
	if not _validate_credentials(): return
	var prompt = scene_input.text.strip_edges()
	if prompt.is_empty(): _show_error("Prompt is empty."); return
	scene_output.text = "Generating TSCN scene file..."
	_set_run_buttons_disabled(true)
	_send_request(SYSTEM_TSCN, prompt, "scene")

func _on_scene_save() -> void:
	if scene_output.text.is_empty(): _show_error("Nothing to save."); return
	if _scene_open_path.is_empty(): _on_scene_saveas(); return
	_write_file(_scene_open_path, scene_output.text)

func _on_scene_saveas() -> void:
	if scene_output.text.is_empty(): _show_error("Nothing to save."); return
	_save_file_dialog("*.tscn ; Scene Files", func(path: String):
		if not path.ends_with(".tscn"): path += ".tscn"
		_scene_open_path = path
		_write_file(path, scene_output.text)
	)

# ========================================
# CHAT TAB
# ========================================

func _on_chat_open() -> void:
	_open_file_dialog(["*.gd ; GDScript Files", "*.tscn ; Scene Files"], func(path: String):
		var file_content = FileAccess.get_file_as_string(path)
		chat_input.text = "[File: %s]\n%s\n\n%s" % [path.get_file(), file_content, chat_input.text]
	)

func _on_chat_run() -> void:
	_current_mode = "chat"
	if not _validate_credentials(): return
	var prompt = chat_input.text.strip_edges()
	if prompt.is_empty(): _show_error("Prompt is empty."); return
	_chat_history.append({"role": "user", "content": prompt})
	chat_output.text += "\n\nYou:\n%s\n\nThinking..." % prompt
	_set_run_buttons_disabled(true)
	_send_request(SYSTEM_CHAT, prompt, "chat")

# ========================================
# REQUEST HANDLING
# ========================================

func _validate_credentials() -> bool:
	# Re-read from relay panel in case state changed
	if _relay_panel:
		_is_relay_mode    = _relay_panel.is_relay_active()
		_relay_connected  = _relay_panel.get_relay_connection_status()
		_relay_provider   = _relay_panel.relay_provider
		_is_botforge_mode = _relay_panel.is_botforge_active() if _relay_panel.has_method("is_botforge_active") else false

	if _is_botforge_mode:
		if _relay_panel.botforge_api_key.is_empty():
			_show_error("BotForge API key not set.\n\nAdd it in the 'AI Assistant' bottom panel → Save Key")
			return false
		return true

	if _is_relay_mode:
		if not _relay_connected:
			_show_error("Relay mode active but extension not connected.\n\n1. Open the 'AI Assistant' bottom panel\n2. Click 'Start Server'\n3. Connect your Chrome extension to ws://localhost:9999")
			return false
		return true

	# Reload config in case key was saved from the bottom panel
	_load_config()
	if _api_key.is_empty():
		_show_error("No Groq API key found.\n\nAdd it via the 'AI Assistant' bottom panel → Save Key\nOr edit:  res://addons/godotassistant/config.cfg\n[keys]\ngroq_api_key=\"gsk_...\"")
		return false
	return true

func _send_request(system_prompt: String, user_prompt: String, mode: String) -> void:
	_current_mode = mode

	if _is_botforge_mode and _relay_panel:
		_relay_panel.send_botforge(_relay_provider,
			system_prompt + "\n\n" + user_prompt,
			func(success: bool, result: String, error: String):
				_set_run_buttons_disabled(false)
				if not success:
					_on_request_failed(error if not error.is_empty() else "BotForge returned no result")
					return
				_handle_response(result)
		)
		return

	if _is_relay_mode and _relay_panel:
		if _relay_panel.has_method("send_relay_custom"):
			var action = PROVIDER_ACTION.get(_relay_provider, "prompt")
			_relay_panel.send_relay_custom(_relay_provider, action,
				system_prompt + "\n\n" + user_prompt,
				func(success: bool, result: String, error: String):
					_set_run_buttons_disabled(false)
					if not success:
						_on_request_failed(error if not error.is_empty() else "Relay returned no result")
						return
					_handle_response(result)
			)
			return
		else:
			_on_request_failed("Relay panel missing send_relay_custom — check relay_panel.gd")
			return

	# ── Groq direct API ───────────────────────────────────────────────────────
	var messages: Array = [{"role": "system", "content": system_prompt}]
	if mode == "chat" and _chat_history.size() > 1:
		for i in range(_chat_history.size() - 1):
			messages.append(_chat_history[i])
	messages.append({"role": "user", "content": user_prompt})

	var headers = [
		"Content-Type: application/json",
		"Authorization: Bearer " + _api_key
	]
	var body = {
		"model":       _selected_model,
		"messages":    messages,
		"max_tokens":  4096,
		"temperature": 0.2
	}

	print("[GodotAssistant] Sending to Groq | model: %s | mode: %s" % [_selected_model, mode])
	var error = _http_request.request(GROQ_CHAT_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if error != OK:
		_on_request_failed("HTTP request error: %s" % error)

# ========================================
# RESPONSE
# ========================================

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_set_run_buttons_disabled(false)
	if result != HTTPRequest.RESULT_SUCCESS:
		_on_request_failed("HTTP transport error: %s" % result); return

	var raw = body.get_string_from_utf8()
	if response_code != 200:
		match response_code:
			401: _on_request_failed("Invalid Groq API key — check config.cfg")
			429: _on_request_failed("Rate limit hit — wait a moment or try a different model")
			400: _on_request_failed("Model not supported — pick a different model")
			_:   _on_request_failed("API error %d" % response_code)
		return

	var json = JSON.new()
	if json.parse(raw) != OK:
		_on_request_failed("Failed to parse API response."); return

	var choices = json.data.get("choices", [])
	if choices.is_empty():
		_on_request_failed("No choices in response."); return

	var content: String = choices[0].get("message", {}).get("content", "").strip_edges()
	if content.is_empty():
		_on_request_failed("Empty response."); return

	_handle_response(content)

func _handle_response(content: String) -> void:
	match _current_mode:
		"gdscript":
			content = _strip_code_fences(content)
			if not (content.begins_with("extends") or content.begins_with("class_name") or content.begins_with("@tool")):
				content = _extract_code_block(content)
				if content.is_empty():
					_on_request_failed("AI returned invalid GDScript — try rephrasing.")
					return
			gdscript_output.text = content
		"scene":
			content = _strip_code_fences(content)
			content = _sanitize_tscn(content)
			if not content.begins_with("[gd_scene"):
				_on_request_failed("AI returned invalid .tscn — try describing the scene more clearly.")
				return
			scene_output.text = content
		"chat":
			_chat_history.append({"role": "assistant", "content": content})
			var out = chat_output.text.trim_suffix("Thinking...")
			chat_output.text = out + "\nAssistant:\n%s" % content
			chat_input.text = ""

func _on_request_failed(message: String) -> void:
	push_error("[GodotAssistant] %s" % message)
	_set_run_buttons_disabled(false)
	match _current_mode:
		"gdscript": gdscript_output.text = "Error: %s" % message
		"scene":    scene_output.text    = "Error: %s" % message
		"chat":     chat_output.text    += "\nError: %s" % message

# ========================================
# SANITIZERS
# ========================================

func _strip_code_fences(text: String) -> String:
	var lines = text.split("\n")
	var result: PackedStringArray = []
	var in_code_block = false
	for line in lines:
		var stripped = line.strip_edges()
		if stripped.begins_with("```"):
			in_code_block = !in_code_block; continue
		if not in_code_block and stripped.begins_with("`") and stripped.ends_with("`"):
			continue
		result.append(line)
	return "\n".join(result).strip_edges()

func _extract_code_block(text: String) -> String:
	var lines = text.split("\n")
	var in_code_block = false
	var code_lines = []
	for line in lines:
		if line.strip_edges().begins_with("```"):
			in_code_block = !in_code_block; continue
		if in_code_block:
			code_lines.append(line)
	return "\n".join(code_lines).strip_edges() if code_lines.size() > 0 else ""

func _sanitize_tscn(tscn: String) -> String:
	var lines = tscn.split("\n")
	var cleaned: PackedStringArray = []
	for line in lines:
		var s = line.strip_edges()
		var skip = false
		if s.begins_with("[ext_resource") and ".gd" in s: skip = true
		if s.begins_with("script =") and ("ExtResource" in s or ".gd" in s): skip = true
		if s.begins_with("name = "): skip = true
		if not skip:
			var fixed = line
			if fixed.contains("uid=\"") and not fixed.contains("uid=\"uid://"):
				var uid_start = fixed.find("uid=\"") + 5
				var uid_end   = fixed.find("\"", uid_start)
				if uid_end > uid_start:
					var old_uid = fixed.substr(uid_start, uid_end - uid_start)
					var new_uid = "uid://" + old_uid.replace("-", "").left(12)
					fixed = fixed.substr(0, uid_start - 5) + "uid=\"" + new_uid + "\"" + fixed.substr(uid_end + 1)
			if fixed.contains("parent=\"$"):
				fixed = fixed.replace("parent=\"$", "parent=\"")
			if fixed.contains("load_steps=0"):
				fixed = fixed.replace(" load_steps=0", "")
			cleaned.append(fixed)
	return "\n".join(cleaned).strip_edges()

# ========================================
# HELPERS
# ========================================

func _set_run_buttons_disabled(disabled: bool) -> void:
	if gdscript_input_run: gdscript_input_run.disabled = disabled
	if scene_input_run:    scene_input_run.disabled    = disabled
	if chat_input_run:     chat_input_run.disabled     = disabled

func _open_file_dialog(filters: Array, callback: Callable) -> void:
	var dialog = EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	for f in filters: dialog.add_filter(f)
	dialog.file_selected.connect(callback)
	dialog.canceled.connect(func(): dialog.queue_free())
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_centered_ratio(0.7)

func _save_file_dialog(filter: String, callback: Callable) -> void:
	var dialog = EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	dialog.add_filter(filter)
	dialog.file_selected.connect(callback)
	dialog.canceled.connect(func(): dialog.queue_free())
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_centered_ratio(0.7)

func _write_file(path: String, content: String) -> void:
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(content)
		file.close()
		EditorInterface.get_resource_filesystem().scan()
		print("[GodotAssistant] Saved: %s" % path)
	else:
		_show_error("Failed to write file: %s" % path)

func _copy_text(target: TextEdit) -> void:
	if target and not target.text.is_empty():
		DisplayServer.clipboard_set(target.text)

func _clear_text(target: TextEdit) -> void:
	if target: target.text = ""

func _show_error(message: String) -> void:
	push_error("[GodotAssistant] %s" % message)
	var dialog = AcceptDialog.new()
	dialog.title = "GodotAssistant"
	dialog.dialog_text = message
	dialog.confirmed.connect(func(): dialog.queue_free())
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_centered()
